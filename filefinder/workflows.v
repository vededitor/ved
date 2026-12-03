// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import sync.arc

pub struct UpdateTask {
	host        Host
	finder      WeakTarget
	in_flight   arc.Atomic[bool]
	raw_query   string
	diff_prefix string
	delay_ms    u64
	ready       bool
}

pub fn (mut d FileFinderDelegate) update_matches(raw_query string) !UpdateTask {
	return file_finder_file_finder_delegate_update_matches(mut d, raw_query)
}

// BEGIN file_finder adapted L2222
// if there was no query before, and we already have some (history) matches
// END file_finder adapted
// BEGIN file_finder adapted L2223
// there's no need to update anything, since nothing has changed.
// END file_finder adapted
// BEGIN file_finder adapted L2224
// We also want to populate matches set from history entries on the first update.
// END file_finder adapted
// BEGIN file_finder adapted L2310
// Only check for relative paths if no absolute paths were
// END file_finder adapted
// BEGIN file_finder adapted L2311
// found.
// END file_finder adapted
fn file_finder_file_finder_delegate_update_matches(mut d FileFinderDelegate, raw_query string) !UpdateTask {
	debounce := d.debounce_next_refresh
	d.debounce_next_refresh = false
	trimmed := trim_rust_space(&raw_query)
	mut query := trimmed.clone()
	mut diff_prefix := ''
	mut first_separator := -1
	for i, ch in query.bytes() {
		if ch == `/` || ch == `\\` {
			first_separator = i
			break
		}
	}
	if first_separator >= 0 {
		prefix := query[..first_separator]
		if prefix == '.' {
			query = query[first_separator + 1..]
		} else if prefix in ['a', 'b'] {
			diff_prefix = prefix.clone()
		}
	}
	if query.len == 0 {
		if d.latest_search_query.present || d.first_update {
			project := d.host.api().snapshot()!
			settings := d.host.api().settings()
			d.latest_search_id = d.search_count
			d.search_count++
			d.latest_search_query = CurrentQuery{}
			d.matches = Matches{ separate_history: d.separate_history }
			mut history := []FoundPath{}
			for p in d.history_items {
				if _ := project.worktree(p.project.worktree_id) {
					history << p.clone()
				} else if project.local || project.via_remote_server {
					history << p.clone()
				}
			}
			d.matches.push_new_matches(&project, &settings, &history, &d.currently_opened_path, &CurrentQuery{}, &[]PathMatch{}, false, &d.host)!
			d.first_update = false
			d.selected = 0
		}
		d.prepend_selected_matches()!
		d.host.api().notify(.changed)!
		d.search_in_flight.store(false)
		return UpdateTask{ host: d.host.clone(), finder: d.file_finder.clone(), in_flight: d.search_in_flight.clone(), ready: true }
	}
	was_in_flight := d.search_in_flight.swap(true)
	delay := if debounce {
		worktree_update_refresh_debounce_ms
	} else if was_in_flight {
		search_debounce_ms
	} else {
		u64(0)
	}
	return UpdateTask{d.host.clone(), d.file_finder.clone(), d.search_in_flight.clone(), query, diff_prefix, delay, false}
}

pub fn (task UpdateTask) run(mut d FileFinderDelegate) ! {
	file_finder_update_task_run(task, mut d)!
}

fn file_finder_update_task_run(task UpdateTask, mut d FileFinderDelegate) ! {
	if task.ready { return }
	defer { task.in_flight.store(false) }
	if task.delay_ms > 0 { task.host.api().wait_ms(task.delay_ms)! }
	if !same_target(&task.finder, &d.file_finder) { return }
	mut raw := task.raw_query.clone()
	if task.diff_prefix.len > 0 && d.should_strip_diff_prefix(&task.diff_prefix)! {
		for i, ch in raw.bytes() {
			if ch == `/` || ch == `\\` {
				raw = raw[i + 1..]
				break
			}
		}
	}
	if raw.len == 0 {
		empty := d.update_matches('')!
		empty.run(mut d)!
		return
	}
	query := parse_file_search_query(&raw, &task.host)!
	project := task.host.api().snapshot()!
	absolute := is_absolute(&query.path_position, project.style)
	mut resolved := false
	if absolute {
		lookup := d.lookup_absolute_path(query.clone())!
		resolved = lookup.run(mut d)!
	}
	// Relative fuzzy matching only runs when no absolute path was resolved.
	if !resolved {
		search := d.spawn_search(query.clone())!
		completion := search.run()!
		d.apply_search(completion)!
	}
}

fn is_absolute(path &string, style PathStyle) bool {
	if path.len == 0 { return false }
	if style == .unix { return (*path)[0] == `/` }
	if path.starts_with('\\\\') || path.starts_with('//') { return true }
	return path.len >= 3 && (*path)[1] == `:` && is_separator((*path)[2], style)
}

pub fn (d &FileFinderDelegate) should_strip_diff_prefix(prefix &string) !bool {
	return file_finder_file_finder_delegate_should_strip_diff_prefix(d, prefix)
}

fn file_finder_file_finder_delegate_should_strip_diff_prefix(d &FileFinderDelegate, prefix &string) !bool {
	normalized := relative_path(prefix, .unix) or { return false }
	project := d.host.api().snapshot()!
	mut checks := []PendingResolution{}
	for w in project.worktrees {
		if entry := w.entry(&normalized) {
			if !entry.is_file { return false }
			continue
		}
		pp := ProjectPath{w.id, normalized.clone()}
		if d.host.api().is_path_excluded(&pp) {
			path := w.absolutize(&normalized, project.style)
			if valid_utf8(&path) { checks << begin_resolution(&d.host, &path, .absolute)! }
		}
	}
	// Start every excluded-prefix lookup before waiting, just as join_all does.
	for i in 0 .. checks.len {
		result := checks[i].wait()!
		if result.present && result.is_dir { return false }
	}
	return true
}

pub struct AbsoluteTask {
	host    Host
	finder  WeakTarget
	id      u64
	query   FileSearchQuery
	pending PendingResolution
}

pub fn (mut d FileFinderDelegate) lookup_absolute_path(query FileSearchQuery) !AbsoluteTask {
	return file_finder_file_finder_delegate_lookup_absolute_path(mut d, query)
}

fn file_finder_file_finder_delegate_lookup_absolute_path(mut d FileFinderDelegate, query FileSearchQuery) !AbsoluteTask {
	id := d.search_count
	d.search_count++
	pending := begin_resolution(&d.host, query.path_query(), .file_only)!
	return AbsoluteTask{d.host.clone(), d.file_finder.clone(), id, query, pending}
}

pub fn (task AbsoluteTask) run(mut d FileFinderDelegate) !bool {
	return file_finder_absolute_task_run(task, mut d)
}

fn file_finder_absolute_task_run(task AbsoluteTask, mut d FileFinderDelegate) !bool {
	resolved := task.pending.wait()!
	if !resolved.present { return false }
	if !same_target(&task.finder, &d.file_finder) { return true }
	if task.id < d.latest_search_id { return true }
	project := task.host.api().snapshot()!
	mut path_matches := []PathMatch{}
	if pp := project.project_path_for_absolute(&resolved.absolute) {
		if w := project.worktree(pp.worktree_id) {
			if w.visible {
				path_matches << PathMatch{ score: 1, worktree_id: w.id, path: if w.single_file {
					w.root_name.clone()
				} else {
					pp.path.clone()
				} }
			}
		}
	}
	outside := path_matches.len == 0
	d.set_search_matches(task.id, false, task.query.clone(), &path_matches)!
	if outside {
		mut kept := []Match{}
		for entry in d.matches.items {
			if p := entry.abs_path(&project) {
				if p == resolved.absolute { continue }
			}
			kept << entry.clone()
		}
		d.matches.items = kept
		d.matches.items.insert(0, Match{ kind: .absolute, absolute: resolved.absolute.clone() })
		d.prepend_selected_matches()!
		d.selected = 0
	}
	return true
}

pub struct OpenTask {
	host               Host
	finder             WeakTarget
	workspace          WeakTarget
	item               Match
	query              CurrentQuery
	request            OpenRequest
	resolve            bool
	dismiss_after_open bool
}

pub fn (task OpenTask) run() ! { file_finder_open_task_run(task)! }

fn file_finder_open_task_run(task OpenTask) ! {
	live_workspace := task.workspace.upgrade() or { return }
	_ = live_workspace.id()
	project := task.host.api().snapshot()!
	path := if task.resolve {
		task.item.resolve_project_path(&task.host, &project)!
	} else {
		task.request.path.clone()
	}
	request := OpenRequest{ path: path, split: task.request.split, direction: task.request.direction, pane_id: task.request.pane_id, focus: task.request.focus, allow_preview: task.request.allow_preview, activate: task.request.activate }
	item := task.host.api().open_path(&request)!
	if item.is_editor && item.singleton && task.query.present {
		if range := task.query.value.selection_range(&item.buffer) {
			task.host.api().go_to_range(item.item_id, range)!
		}
	}
	if task.dismiss_after_open {
		if live := task.finder.upgrade() {
			_ = live.id()
			task.host.api().notify(.dismiss)!
		}
	}
}

pub fn (mut d FileFinderDelegate) open_selected_file(secondary bool, dismiss_after_open bool) ! {
	file_finder_file_finder_delegate_open_selected_file(mut d, secondary, dismiss_after_open)!
}

// BEGIN file_finder adapted L1909
// Shared file-opening logic for both `confirm` and `confirm_without_dismiss`.
// END file_finder adapted
// BEGIN file_finder adapted L1910
// Continue the explanation below.
// END file_finder adapted
// BEGIN file_finder adapted L1911
// When `dismiss_after_open` is true this behaves like a normal confirm: the file is focused
// END file_finder adapted
// BEGIN file_finder adapted L1912
// and the finder is dismissed.  When false the finder stays open so the user can continue
// END file_finder adapted
// BEGIN file_finder adapted L1913
// opening more files.
// END file_finder adapted
fn file_finder_file_finder_delegate_open_selected_file(mut d FileFinderDelegate, secondary bool, dismiss_after_open bool) ! {
	m := d.matches.get(d.selected) or { return }
	item := m.clone()
	settings := d.host.api().settings()
	d.open_match(item, secondary, dismiss_after_open, settings.enable_preview_from_file_finder)!
}

pub fn (mut d FileFinderDelegate) open_match(item Match, secondary bool, dismiss_after_open bool, allow_preview bool) ! {
	file_finder_file_finder_delegate_open_match(mut d, item, secondary, dismiss_after_open, allow_preview)!
}

// BEGIN file_finder adapted L1928
// `allow_preview` is forced off for batch opens so every file gets its
// END file_finder adapted
// BEGIN file_finder adapted L1929
// own tab instead of consecutive opens reusing one preview tab.
// END file_finder adapted
// BEGIN file_finder adapted L1943
// Channel matches always dismiss the finder.
// END file_finder adapted
// BEGIN file_finder adapted L1952
// Focus the new item only when dismissing — this avoids stealing focus from the modal.
// END file_finder adapted
// BEGIN file_finder adapted L1953
// Always activate (make the tab current) so every opened file is visually reflected.
// END file_finder adapted
fn file_finder_file_finder_delegate_open_match(mut d FileFinderDelegate, item Match, secondary bool, dismiss_after_open bool, allow_preview bool) ! {
	live_workspace := d.workspace.upgrade() or { return }
	_ = live_workspace.id()
	if item.kind == .channel {
		d.host.api().dispatch(.channel_notes, item.channel_id)!
		if live := d.file_finder.upgrade() {
			_ = live.id()
			d.host.api().notify(.dismiss)!
		}
		return
	}
	project := d.host.api().snapshot()!
	mut path := ProjectPath{}
	mut resolve := false
	match item.kind {
		.create_new { path = item.create_path.clone() }
		.search {
			pm := item.panel_match() or { return error('search match has no path') }
			path = project_path_for_search_match(&project, &pm)
		}
		.history, .absolute { resolve = true }
		.channel {}
	}
	request := OpenRequest{ path: path, split: secondary, focus: dismiss_after_open, allow_preview: allow_preview && item.kind != .create_new }
	task := OpenTask{d.host.clone(), d.file_finder.clone(), d.workspace.clone(), item, d.latest_search_query.clone(), request, resolve, dismiss_after_open}
	// The native executor consumes the task. Its owner retains captures until
	// completion or cancellation, instead of borrowing the picker stack frame.
	d.host.api().schedule_open(task)!
}

pub fn (mut d FileFinderDelegate) confirm_without_dismiss() ! {
	file_finder_file_finder_delegate_confirm_without_dismiss(mut d)!
}

fn file_finder_file_finder_delegate_confirm_without_dismiss(mut d FileFinderDelegate) ! {
	d.open_selected_file(false, false)!
}

pub fn (mut d FileFinderDelegate) confirm(secondary bool) ! {
	file_finder_file_finder_delegate_confirm(mut d, secondary)!
}

fn file_finder_file_finder_delegate_confirm(mut d FileFinderDelegate, secondary bool) ! {
	d.open_selected_file(secondary, true)!
}

pub fn (mut d FileFinderDelegate) confirm_multi(secondary bool) ! {
	file_finder_file_finder_delegate_confirm_multi(mut d, secondary)!
}

fn file_finder_file_finder_delegate_confirm_multi(mut d FileFinderDelegate, secondary bool) ! {
	selected := d.selected_matches.clone()
	d.selected_matches = []SelectedMatch{}
	for i, item in selected {
		d.open_match(item.item.clone(), secondary, i + 1 == selected.len, false)!
	}
}

pub fn (mut d FileFinderDelegate) open_selected_in_one_split(direction SplitDirection) ! {
	file_finder_file_finder_delegate_open_selected_in_one_split(mut d, direction)!
}

// BEGIN file_finder adapted L2056
// Opens every multi-selected file as a tab in a single new split, then
// END file_finder adapted
// BEGIN file_finder adapted L2057
// dismisses the finder.
// END file_finder adapted
// BEGIN file_finder adapted L2103
// Deferred because this runs from a `FileFinder` action handler, so
// END file_finder adapted
// BEGIN file_finder adapted L2104
// the entity is already being updated.
// END file_finder adapted
fn file_finder_file_finder_delegate_open_selected_in_one_split(mut d FileFinderDelegate, direction SplitDirection) ! {
	live_workspace := d.workspace.upgrade() or { return }
	_ = live_workspace.id()
	selected := d.selected_matches.clone()
	d.selected_matches = []SelectedMatch{}
	if selected.len == 0 { return }
	pane_id := d.host.api().split_pane(direction)!
	for i, selected_match in selected {
		last := i + 1 == selected.len
		request := OpenRequest{ pane_id: pane_id, focus: last, allow_preview: false, activate: last }
		task := OpenTask{d.host.clone(), d.file_finder.clone(), d.workspace.clone(), selected_match.item.clone(), CurrentQuery{}, request, true, false}
		d.host.api().schedule_open(task)!
	}
	// This action starts while the finder is already being updated. Defer the
	// dismissal event to avoid reentering that entity's mutable update.
	d.host.api().notify(.deferred_dismiss)!
}

pub fn (d &FileFinderDelegate) supports_multi_select() bool {
	return file_finder_file_finder_delegate_supports_multi_select(d)
}

fn file_finder_file_finder_delegate_supports_multi_select(_ &FileFinderDelegate) bool {
	return true
}

pub fn (d &FileFinderDelegate) is_item_selected(index int) bool {
	return file_finder_file_finder_delegate_is_item_selected(d, index)
}

fn file_finder_file_finder_delegate_is_item_selected(d &FileFinderDelegate, index int) bool {
	m := d.matches.get(index) or { return false }
	for s in d.selected_matches { if s.equals_match(&m) { return true } }
	return false
}

pub fn (mut d FileFinderDelegate) toggle_item_selected(index int) ! {
	file_finder_file_finder_delegate_toggle_item_selected(mut d, index)!
}

// BEGIN file_finder adapted L2356
// `new` rejects channels and the `create-new` placeholder.
// END file_finder adapted
fn file_finder_file_finder_delegate_toggle_item_selected(mut d FileFinderDelegate, index int) ! {
	m := d.matches.get(index) or { return }
	selected := new_selected_match(m.clone()) or { return }
	for i, item in d.selected_matches {
		if item.equals(&selected) {
			d.selected_matches.delete(i)
			d.host.api().notify(.changed)!
			return
		}
	}
	d.selected_matches << selected
	d.host.api().notify(.changed)!
}

pub fn (d &FileFinderDelegate) selected_item_count() int {
	return file_finder_file_finder_delegate_selected_item_count(d)
}

fn file_finder_file_finder_delegate_selected_item_count(d &FileFinderDelegate) int {
	return d.selected_matches.len
}

pub fn (mut d FileFinderDelegate) clear_selection() {
	file_finder_file_finder_delegate_clear_selection(mut d)
}

fn file_finder_file_finder_delegate_clear_selection(mut d FileFinderDelegate) {
	d.selected_matches = []SelectedMatch{}
}

pub fn (d &FileFinderDelegate) dismissed() ! { file_finder_file_finder_delegate_dismissed(d)! }

fn file_finder_file_finder_delegate_dismissed(d &FileFinderDelegate) ! {
	if live := d.file_finder.upgrade() {
		_ = live.id()
		d.host.api().notify(.dismiss)!
	}
}

pub fn (d &FileFinderDelegate) match_count() int {
	return file_finder_file_finder_delegate_match_count(d)
}

fn file_finder_file_finder_delegate_match_count(d &FileFinderDelegate) int {
	return d.matches.len()
}

pub fn (d &FileFinderDelegate) selected_index() int {
	return file_finder_file_finder_delegate_selected_index(d)
}

fn file_finder_file_finder_delegate_selected_index(d &FileFinderDelegate) int { return d.selected }

pub fn (mut d FileFinderDelegate) set_hovered_index(index int) ! {
	file_finder_file_finder_delegate_set_hovered_index(mut d, index)!
}

fn file_finder_file_finder_delegate_set_hovered_index(mut d FileFinderDelegate, index int) ! {
	d.selected = index
	d.host.api().notify(.changed)!
}

pub fn (mut d FileFinderDelegate) set_selected_index(index int) ! {
	file_finder_file_finder_delegate_set_selected_index(mut d, index)!
}

fn file_finder_file_finder_delegate_set_selected_index(mut d FileFinderDelegate, index int) ! {
	d.has_changed_selected_index = true
	d.selected = index
	d.host.api().notify(.changed)!
}

pub fn (d &FileFinderDelegate) separators_after_indices() []int {
	return file_finder_file_finder_delegate_separators_after_indices(d)
}

fn file_finder_file_finder_delegate_separators_after_indices(d &FileFinderDelegate) []int {
	if d.separate_history {
		for i, m in d.matches.items {
			if m.kind != .history {
				if i > 0 { return [i - 1] }
				break
			}
		}
	}
	return []int{}
}

pub fn (d &FileFinderDelegate) key_context() string {
	return file_finder_file_finder_delegate_key_context(d)
}

fn file_finder_file_finder_delegate_key_context(d &FileFinderDelegate) string {
	settings := d.host.api().settings()
	return if settings.key_context_defaults.len == 0 {
		'FileFinder'
	} else {
		settings.key_context_defaults + ' FileFinder'
	}
}

pub fn delegate_name() string { return 'file finder' }

pub fn (d &FileFinderDelegate) placeholder_text() string {
	return file_finder_file_finder_delegate_placeholder_text(d)
}

fn file_finder_file_finder_delegate_placeholder_text(_ &FileFinderDelegate) string {
	return 'Search project files...'
}
