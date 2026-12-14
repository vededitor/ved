// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import math

import sync.arc

pub fn new_delegate(kind PickerKind, all_matches []LocationMatch, project arc.Arc[NativeEntity], editor arc.Weak[NativeEntity], origin []NavigationEntry) LspLocationsDelegate {
	mut candidates := []StringMatchCandidate{cap: all_matches.len}
	for index in 0 .. all_matches.len {
		item := &all_matches[index]
		candidates << StringMatchCandidate{id: index, text: '${item.display_text} ${item.path.path}'}
	}
	indices := []int{len: all_matches.len, init: index}
	mut delegate := LspLocationsDelegate{kind: kind, project: project, editor: editor, origin: origin, all_matches: all_matches, candidates: arc.new(CandidateSet{items: candidates}), matches: indices}
	delegate.rebuild_entries()
	return delegate
}
pub fn (mut delegate LspLocationsDelegate) rebuild_entries() {
	mut entries := []Entry{cap: delegate.matches.len}
	mut last_index := -1
	mut max_line := u32(0)
	for index in delegate.matches {
		item := &delegate.all_matches[index]
		if last_index < 0 || delegate.all_matches[last_index].path != item.path {
			if last_index >= 0 { entries << Entry{kind: .separator} }
			entries << Entry{kind: .header, path: item.path.clone()}
			last_index = index
		}
		max_line = math.max(max_line, item.line_number)
		entries << Entry{kind: .matched, match_index: index}
	}
	delegate.entries = entries
	delegate.max_line_number = max_line
	delegate.selected = delegate.first_selectable_index() or { 0 }
}
pub fn (delegate &LspLocationsDelegate) first_selectable_index() ?int {
	for index in 0 .. delegate.entries.len { if delegate.entries[index].kind == .matched { return index } }
	return none
}
pub fn (delegate &'a LspLocationsDelegate) selected_location_match['a]() ?&'a LocationMatch {
	if delegate.selected < 0 || delegate.selected >= delegate.entries.len { return none }
	entry := &delegate.entries[delegate.selected]
	if entry.kind != .matched || entry.match_index < 0 || entry.match_index >= delegate.all_matches.len { return none }
	return &delegate.all_matches[entry.match_index]
}
pub fn (mut delegate LspLocationsDelegate) open_selected(split bool, mut host Host) {
	item := delegate.selected_location_match() or { return }
	location := Location{buffer: item.buffer.clone(), range: item.anchor_range}
	mut editor := delegate.editor.upgrade() or { drop_owned(location); return }
	defer { editor.drop() }
	assert delegate.origin.len <= 1
	if delegate.origin.len == 1 {
		origin := delegate.origin.pop()
		host.detach_and_log_error(host.navigate_hover_location(editor.get().id, location, origin, split))
	} else {
		host.detach_and_log_error(host.open_location(editor.get().id, location, split))
	}
	host.emit_dismiss()
}
pub fn delegate_name() string { return 'lsp locations picker' }
pub fn (delegate &LspLocationsDelegate) placeholder_text() string { return delegate.kind.placeholder() }
pub fn (delegate &LspLocationsDelegate) match_count() int { return delegate.entries.len }
pub fn (delegate &LspLocationsDelegate) can_select(index int) bool { return index >= 0 && index < delegate.entries.len && delegate.entries[index].kind == .matched }
pub fn (delegate &LspLocationsDelegate) selected_index() int { return delegate.selected }
pub fn (_ &LspLocationsDelegate) select_on_hover() bool { return false }
pub fn (mut delegate LspLocationsDelegate) set_selected_index(index int) { delegate.selected = index }
pub fn (mut delegate LspLocationsDelegate) confirm(secondary bool, mut host Host) { delegate.open_selected(secondary, mut host) }
pub fn (_ &LspLocationsDelegate) dismissed(mut host Host) { host.emit_dismiss() }
pub fn (delegate &LspLocationsDelegate) try_get_preview_data_for_match() ?PreviewData {
	item := delegate.selected_location_match() or { return none }
	return PreviewData{buffer: item.buffer.clone(), anchor_range: item.anchor_range, range: item.range}
}

pub struct FilterTask {
	candidates arc.Arc[CandidateSet]
	picker arc.Weak[NativeEntity]
	query string
mut:
	started bool
	done bool
	native []arc.Arc[NativeEntity]
}
pub fn (delegate &LspLocationsDelegate) update_matches(query string, picker arc.Weak[NativeEntity]) FilterTask {
	return FilterTask{candidates: delegate.candidates.clone(), picker: picker, query: trim_query(&query)}
}
pub fn (mut task FilterTask) poll(mut delegate LspLocationsDelegate, mut host Host) bool {
	if task.done { return true }
	mut indices := []int{}
	if task.query.len == 0 {
		indices = []int{len: task.candidates.get().items.len, init: index}
	} else {
		if !task.started {
			task.native << host.begin_fuzzy(task.candidates.clone(), task.query.clone(), false, true, task.candidates.get().items.len)
			task.started = true
		}
		result := host.poll_fuzzy(task.native[0].get().id)
		if !result.ready { return false }
		indices = result.indices.clone()
		indices.sort()
	}
	task.done = true
	task.native.clear()
	if mut picker := task.picker.upgrade() {
		defer { picker.drop() }
		delegate.matches = indices.clone()
		delegate.rebuild_entries()
		host.notify()
	}
	return true
}

// Rust drops the owned delegate fields at the end of its scope. An explicit
// Drop contract also makes returned selected-row references borrow that scope.
@[markused]
pub fn (mut delegate LspLocationsDelegate) drop() {
	if delegate.dropped {return}
	delegate.dropped=true
	delegate.project.drop()
	delegate.editor.drop()
	delegate.candidates.drop()
	unsafe {
		delegate.all_matches.free()
		delegate.origin.free()
		delegate.matches.free()
		delegate.entries.free()
	}
}
