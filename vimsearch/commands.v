// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync.arc

pub fn find_command(owner &arc.Arc[vimsearch.VimCell], action &FindCommand) {
	host := owner.get().host
	pane := host.find_entity(&owner.get().native, .pane) or { return }
	defer { drop_owned(pane) }
	bar := host.search_bar(pane.get()) or { return }
	defer { drop_owned(bar) }
	if !host.bar_show(bar.get()) { return }
	mut query := action.query.clone()
	if query.len == 0 { query = host.bar_query(bar.get()) }
	mut options := SearchOptions.regex | SearchOptions.case_sensitive
	if host.bar_smartcase(bar.get()) {
		if host.bar_uppercase(bar.get(), &query) {
			options.set(.case_sensitive)
		} else {
			options.clear(.case_sensitive)
		}
	}
	future := host.bar_search(bar.get(), &query, options, true)
	direction := if action.backwards { Direction.previous } else { Direction.next }
	host.schedule(Job{ kind: .find, host: host, futures: [future], bar: [bar.downgrade()], direction: direction })
}

struct ReplacementPlan implements Owned {
	replacement    string
	case_sensitive ?bool
	flag_n         bool
	flag_g         bool
	flag_c         bool
mut:
	query []string
}

fn replacement_plan(replacement &Replacement) ReplacementPlan {
	// This is the source action.replacement.clone(): clone each owned string
	// once directly into its eventual slot, then copy the scalar flags.
	return ReplacementPlan{ query: [replacement.search.clone()], replacement: replacement.replacement.clone(), case_sensitive: replacement.case_sensitive, flag_n: replacement.flag_n, flag_g: replacement.flag_g, flag_c: replacement.flag_c }
}

pub fn replace_command(owner &arc.Arc[vimsearch.VimCell], action &ReplaceCommand) {
	mut replacement := replacement_plan(&action.replacement)
	host := owner.get().host
	// Option::zip evaluates all three imported entity lookups before testing the
	// combined result; do not short-circuit the workspace/editor lookups.
	mut panes := []arc.Arc[vimsearch.Entity]{}
	mut workspaces := []arc.Arc[vimsearch.Entity]{}
	mut editors := []arc.Arc[vimsearch.Entity]{}
	if pane := host.find_entity(&owner.get().native, .pane) { panes << pane }
	if workspace := host.find_entity(&owner.get().native, .workspace) { workspaces << workspace }
	if editor := host.find_entity(&owner.get().native, .editor) { editors << editor }
	if panes.len == 0 || workspaces.len == 0 || editors.len == 0 { return }
	pane := panes.pop()
	workspace := workspaces.pop()
	defer {
		drop_owned(pane)
		drop_owned(workspace)
	}
	resolution := host.resolve_range(&owner.get().native, editors[0].get(), &action.range) or {
		notify_native_error(&host, workspace.get(), err)
		RangeResolution{}
	}
	if resolution.available {
		snapshot := host.snapshot(editors[0].get())
		end_point := Point{ row: resolution.range.end, column: host.line_len(&snapshot, resolution.range.end) }
		start := host.anchor(&snapshot, Point{ row: resolution.range.start, column: 0 }, .before)
		end := host.anchor(&snapshot, end_point, .after)
		ranges := [AnchorRange{ start: start, end: end }]
		host.set_search_ranges(editors[0].get(), &ranges)
		drop_owned(snapshot)
	}
	bar := host.search_bar(pane.get()) or { return }
	defer { drop_owned(bar) }
	mut options := SearchOptions.regex
	mut searches := []Resource{}
	if host.bar_show(bar.get()) {
		mut query := replacement.query.pop()
		if query.len == 0 { query = host.bar_query(bar.get()) }
		if case_sensitive := replacement.case_sensitive {
			if case_sensitive {
				options.set(.case_sensitive)
			} else {
				options.clear(.case_sensitive)
			}
		} else if host.bar_smartcase(bar.get()) {
			if host.bar_uppercase(bar.get(), &query) {
				options.set(.case_sensitive)
			} else {
				options.clear(.case_sensitive)
			}
		} else {
			// Fallback: no explicit i/I flags and smartcase disabled;
			// use global editor.search.case_sensitive.
			if host.settings().case_sensitive {
				options.set(.case_sensitive)
			} else {
				options.clear(.case_sensitive)
			}
		}
		// gdefault inverts the behavior of the 'g' flag.
		replace_all := host.settings().gdefault != replacement.flag_g
		if !replace_all { options.set(.one_match_per_line) }
		host.bar_replacement(bar.get(), true, &replacement.replacement)
		if replacement.flag_c { host.bar_command(bar.get(), .focus_replace) }
		searches << host.bar_search(bar.get(), &query, options, true)
	}
	if replacement.flag_n {
		host.vim_command(&owner.get().native, .move_start_of_line)
		return
	}
	if searches.len == 0 { return }
	host.schedule(Job{ kind: .replace, host: host, futures: [searches.pop()], bar: [bar.downgrade()], weak_vim: [owner.downgrade()], editors: [editors.pop()], confirm: replacement.flag_c, options: options })
}

fn notify_native_error(host &Host, workspace &Entity, failure IError) {
	message := failure.msg().clone()
	host.notify_error(workspace, &message)
	drop_owned(message)
	drop_owned(failure)
}
