// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn regex_search_for_query(query &SearchQuery, mut host Host) ![]NativeHandle {
	if query.regex && query.text == '.' { return []NativeHandle{} }
	pattern := if query.regex { query.text.clone() } else { escape_regex(&query.text) }
	reply := host.call(HostCall{ kind: .compile_search, texts: [pattern] })!
	return reply.handles.clone()
}

fn escape_regex(text &string) string {
	mut result := ''
	for value in text.runes() {
		if value in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`, `#`,
			`&`, `-`, `~`] {
			result += '\\'
		}
		result += value.str()
	}
	return result
}

pub fn terminal_view_supported_options(_ &TerminalView) SearchOptions {
	return SearchOptions{ regex: true }
}

pub fn terminal_view_clear_matches(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .clear_matches }, mut host)!
}

pub fn terminal_view_update_matches(view &TerminalView, matches &[]TerminalRange, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .update_matches, matches: matches.clone() }, mut host)!
}

pub fn terminal_view_query_suggestion(view &TerminalView, mut host Host) !string {
	terminal := host.read_terminal(&view.terminal)!
	return if terminal.selection_text.len > 0 { terminal.selection_text[0].clone() } else { '' }
}

pub fn terminal_view_activate_match(view &TerminalView, index u64, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .activate_match, index: index }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_select_matches(view &TerminalView, matches &[]TerminalRange, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .select_matches, matches: matches.clone() }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_find_matches(view &TerminalView, query SearchQuery, mut host Host) !AsyncTask {
	return find_with_search(regex_search_for_query(&query, mut host)!, view, mut host)
}

fn find_with_search(search []NativeHandle, view &TerminalView, mut host Host) !AsyncTask {
	defer { drop_owned(search) }
	if search.len == 0 { return ready_task() }
	receiver := reply_handle(host.call(HostCall{
		kind:    .begin_find_matches
		handles: [
			clone_native(&view.terminal),
			clone_native(&search[0]),
		]
	})!)!
	return new_task(Work{ kind: .native_search, receiver: [receiver] })
}

pub fn terminal_view_active_match_index(view &TerminalView, direction Direction, matches &[]TerminalRange, mut host Host) !OptionalIndex {
	if matches.len == 0 { return OptionalIndex{} }
	terminal := host.read_terminal(&view.terminal)!
	head := terminal.selection_head or { return OptionalIndex{ value: u64(matches.len - 1) } }
	if direction == .prev {
		for i := matches.len - 1; i >= 0; i-- {
			if range_contains(matches[i], head) || point_cmp(matches[i].start, head) < 0 {
				return OptionalIndex{ value: u64(i) }
			}
		}
		return OptionalIndex{ value: u64(0) }
	}
	for i in 0 .. matches.len {
		if range_contains(matches[i], head) || point_cmp(matches[i].start, head) > 0 {
			return OptionalIndex{ value: u64(i) }
		}
	}
	return OptionalIndex{ value: u64(matches.len - 1) }
}

pub fn terminal_view_replace(_ &TerminalView, _ TerminalRange, _ &SearchQuery) {
	// Replacement is not supported in terminal view, so this is a no-op.
}
