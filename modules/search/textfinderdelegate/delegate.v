// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

pub struct Delegate implements Drop {
pub mut:
	runtime                      arc.Arc[Runtime] @[required]
	project_search_view          arc.Arc[Entity]  @[required]
	project_owner                arc.Arc[Entity]  @[required]
	workspace                    arc.Weak[Entity]
	picker                       arc.Weak[Entity]
	focus_handle                 arc.Arc[Entity] @[required]
	matches                      []SearchMatch
	entries                      []Entry
	selected_index               int
	cancel_flag                  arc.Arc[Flag] @[required]
	turning_into_project_search  arc.Arc[Flag] @[required]
	last_selection_change_time   ?i64
	last_click                   ?Click
	search_options               SearchOptions
	active_query                 []SearchQuery
	imported_from_project_search bool
	in_progress_search           InProgressSearch
	unique_files                 []ProjectPath
	max_line_number              u32
	selected_matches             []SelectedMatch
	collapsed_paths              []ProjectPath
	query_editor                 []arc.Arc[Entity]
	regex_language               []arc.Arc[Entity]
	closed                       bool
}

@[markused]
pub fn (mut delegate Delegate) drop() {
	if delegate.closed { return }
	delegate.closed = true
	delegate.in_progress_search.drop()
	delegate.matches = []SearchMatch{}
	delegate.entries = []Entry{}
	delegate.selected_matches = []SelectedMatch{}
	delegate.unique_files = []ProjectPath{}
	delegate.collapsed_paths = []ProjectPath{}
	delegate.active_query = []SearchQuery{}
	delegate.query_editor = []arc.Arc[Entity]{}
	delegate.regex_language = []arc.Arc[Entity]{}
	delegate.focus_handle.drop()
	delegate.workspace.drop()
	delegate.picker.drop()
	delegate.project_owner.drop()
	delegate.project_search_view.drop()
	delegate.cancel_flag.drop()
	delegate.turning_into_project_search.drop()
	delegate.runtime.drop()
}

pub fn (mut delegate Delegate) attach_picker(picker arc.Weak[Entity]) { delegate.picker = picker }

pub fn (delegate &'a Delegate) project['a]() &'a arc.Arc[Entity] { return &delegate.project_owner }

pub fn (delegate &Delegate) notify() {
	if mut picker := delegate.picker.upgrade() {
		delegate.runtime.get().api().notify(&picker)
		picker.drop()
	}
}

pub fn (delegate &Delegate) dismiss() {
	if mut picker := delegate.picker.upgrade() {
		delegate.runtime.get().api().dismiss(&picker)
		picker.drop()
	}
}

fn path_index(paths &[]ProjectPath, path &ProjectPath) int {
	for i in 0 .. paths.len { if (*paths)[i].same(path) { return i } }
	return -1
}

fn (mut delegate Delegate) add_unique(path &ProjectPath) {
	if path_index(&delegate.unique_files, path) < 0 { delegate.unique_files << path.clone() }
}

pub fn (mut delegate Delegate) rebuild_entries() {
	mut previously_selected := -1
	if delegate.selected_index >= 0 && delegate.selected_index < delegate.entries.len {
		entry := &delegate.entries[delegate.selected_index]
		if entry.kind == .match_ { previously_selected = entry.match_index }
	}
	mut entries := []Entry{}
	mut last := []ProjectPath{}
	mut maximum := u32(0)
	for i in 0 .. delegate.matches.len {
		item := &delegate.matches[i]
		if last.len == 0 || !last[0].same(&item.path) {
			if last.len > 0 { entries << Entry{ kind: .separator } }
			entries << Entry{ kind: .header, path: [item.path.clone()] }
			last = [item.path.clone()]
		}
		if path_index(&delegate.collapsed_paths, &item.path) < 0 {
			entries << Entry{ kind: .match_, match_index: i }
		}
		if item.line_number > maximum { maximum = item.line_number }
	}
	delegate.entries = entries
	delegate.max_line_number = maximum
	mut selected := -1
	if previously_selected >= 0 {
		for i, entry in &delegate.entries {
			if entry.kind == .match_ && entry.match_index == previously_selected {
				selected = i
				break
			}
		}
	}
	delegate.selected_index = if selected >= 0 {
		selected
	} else {
		delegate.first_selectable_index() or { 0 }
	}
}

pub fn (delegate &Delegate) first_selectable_index() ?int {
	for i, entry in &delegate.entries { if entry.kind == .match_ { return i } }
	return none
}

pub fn (mut delegate Delegate) toggle_group_collapsed(path &ProjectPath) {
	index := path_index(&delegate.collapsed_paths, path)
	if index >= 0 {
		delegate.collapsed_paths.delete(index)
	} else {
		delegate.collapsed_paths << path.clone()
	}
	delegate.rebuild_entries()
}

pub fn (mut delegate Delegate) set_selected_group_collapsed(collapsed bool) {
	if delegate.selected_index < 0 || delegate.selected_index >= delegate.entries.len { return }
	entry := &delegate.entries[delegate.selected_index]
	mut paths := []ProjectPath{}
	if entry.kind == .header { paths = entry.path.clone() }
	if entry.kind == .match_ && entry.match_index >= 0 && entry.match_index < delegate.matches.len {
		paths = [delegate.matches[entry.match_index].path.clone()]
	}
	if paths.len == 0 { return }
	path := paths.pop()
	if collapsed == (path_index(&delegate.collapsed_paths, &path) >= 0) { return }
	delegate.toggle_group_collapsed(&path)
	for i, candidate in &delegate.entries {
		if candidate.kind == .header && collapsed && candidate.path[0].same(&path) {
			delegate.selected_index = i
			break
		}
		if candidate.kind == .match_ && !collapsed && candidate.match_index < delegate.matches.len && delegate.matches[candidate.match_index].path.same(&path) {
			delegate.selected_index = i
			break
		}
	}
	delegate.notify()
}

pub fn (mut delegate Delegate) toggle_all_collapsed() {
	if delegate.collapsed_paths.len == 0 {
		for item in &delegate.matches {
			if path_index(&delegate.collapsed_paths, &item.path) < 0 {
				delegate.collapsed_paths << item.path.clone()
			}
		}
	} else {
		delegate.collapsed_paths = []ProjectPath{}
	}
	delegate.rebuild_entries()
	delegate.notify()
}

pub fn (delegate &'a Delegate) selected_search_match['a]() ?&'a SearchMatch {
	return delegate.search_match_for_entry(delegate.selected_index)
}

pub fn (delegate &'a Delegate) search_match_for_entry['a](index int) ?&'a SearchMatch {
	if index < 0 || index >= delegate.entries.len { return none }
	entry := &delegate.entries[index]
	if entry.kind != .match_ || entry.match_index < 0 || entry.match_index >= delegate.matches.len {
		return none
	}
	return &delegate.matches[entry.match_index]
}

pub fn (mut delegate Delegate) prepend_selected_matches() {
	if delegate.selected_matches.len == 0 { return }
	mut matches := []SearchMatch{}
	for selection in &delegate.selected_matches { matches << selection.value.clone() }
	for item in &delegate.matches {
		mut selected := false
		for selection in &delegate.selected_matches {
			if selection.equals_match(item) {
				selected = true
				break
			}
		}
		if !selected { matches << item.clone() }
	}
	for selection in &delegate.selected_matches { delegate.add_unique(&selection.value.path) }
	delegate.matches = matches
}

pub fn (mut delegate Delegate) clear_results() {
	delegate.matches = []SearchMatch{}
	delegate.entries = []Entry{}
	delegate.unique_files = []ProjectPath{}
	delegate.collapsed_paths = []ProjectPath{}
	delegate.selected_index = 0
}

pub fn (delegate &Delegate) adjust_query_regex_language() {
	if delegate.query_editor.len == 0 { return }
	mut buffers := delegate.runtime.get().api().query_buffer(&delegate.query_editor[0])
	defer { buffers = []arc.Arc[Entity]{} }
	if buffers.len == 0 { return }
	assert buffers.len == 1
	mut buffer := buffers.pop()
	defer { buffer.drop() }
	language := if delegate.search_options.regex {
		delegate.regex_language.clone()
	} else {
		[]arc.Arc[Entity]{}
	}
	delegate.runtime.get().api().set_language(&buffer, language)
}

pub fn toggle_search_option(mut delegate Delegate, options SearchOptions) {
	delegate.search_options.toggle(options)
	delegate.adjust_query_regex_language()
	if mut picker := delegate.picker.upgrade() {
		delegate.runtime.get().api().refresh(&picker)
		picker.drop()
	}
}

pub fn (mut delegate Delegate) build_search_query(text &string) []SearchQuery {
	if text.len == 0 { return []SearchQuery{} }
	filters := delegate.runtime.get().api().file_path_filters(&delegate.project_search_view)
	full_paths := delegate.runtime.get().api().visible_worktrees(&delegate.project_owner) > 1
	query := delegate.runtime.get().api().build_query(text, &filters, full_paths, delegate.search_options) or {
		message := err.msg()
		delegate.runtime.get().api().log_error(&message)
		return []SearchQuery{}
	}
	return [query]
}

pub fn name() string { return 'text finder' }

pub fn (delegate &Delegate) placeholder_text() string { return 'Search all files…'.to_owned() }

pub fn (delegate &Delegate) match_count() int { return delegate.entries.len }

pub fn (delegate &Delegate) can_select(index int) bool {
	if index < 0 || index >= delegate.entries.len { return false }
	entry := &delegate.entries[index]
	return match entry.kind {
		.match_ { true }
		.header { path_index(&delegate.collapsed_paths, &entry.path[0]) >= 0 }
		.separator { false }
	}
}

pub fn (delegate &Delegate) selected_index() int { return delegate.selected_index }

pub fn (delegate &Delegate) select_on_hover() bool { return false }

pub fn (mut delegate Delegate) set_selected_index(index int) {
	delegate.selected_index = index
	delegate.last_selection_change_time = delegate.runtime.get().api().now_ms()
}

pub fn (delegate &Delegate) supports_multi_select() bool { return true }

pub fn (delegate &Delegate) is_item_selected(index int) bool {
	item := delegate.search_match_for_entry(index) or { return false }
	for selected in &delegate.selected_matches { if selected.equals_match(item) { return true } }
	return false
}

pub fn (mut delegate Delegate) toggle_item_selected(index int) {
	item := delegate.search_match_for_entry(index) or { return }
	selected := SelectedMatch{ value: item.clone() }
	mut found := -1
	for i, existing in &delegate.selected_matches {
		if existing.equals(&selected) {
			found = i
			break
		}
	}
	if found >= 0 {
		delegate.selected_matches.delete(found)
	} else {
		delegate.selected_matches << selected
	}
	delegate.notify()
}

pub fn (delegate &Delegate) selected_item_count() int { return delegate.selected_matches.len }

pub fn (mut delegate Delegate) clear_selection() { delegate.selected_matches = []SelectedMatch{} }

pub fn (delegate &Delegate) dismissed() { delegate.dismiss() }

pub struct Preview implements IClone {
pub:
	buffer       arc.Arc[Entity] @[required]
	anchor_range AnchorRange
	range        ByteRange
}

pub fn (delegate &Delegate) try_get_preview_data_for_match() ?Preview {
	item := delegate.selected_search_match() or { return none }
	return Preview{ buffer: item.buffer.clone(), anchor_range: item.anchor_range, range: item.range }
}
