// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

pub struct OpenWork implements Drop {
mut:
	runtime    arc.Arc[Runtime] @[required]
	operations []Operation
	point      Point
	done       bool
}

fn open_work(runtime &arc.Arc[Runtime], request NativeRequest, point Point) ?OpenWork {
	operation := start_operation(runtime, request) or {
		message := err.msg()
		runtime.get().api().log_error(&message)
		return none
	}
	return OpenWork{ runtime: runtime.clone(), operations: [operation], point: point }
}

@[markused]
pub fn (mut work OpenWork) drop() {
	work.operations = []Operation{}
	work.runtime.drop()
	work.done = true
}

pub fn (mut work OpenWork) poll() bool {
	if work.done { return true }
	mut result := work.operations[0].poll() or {
		message := err.msg()
		work.runtime.get().api().log_error(&message)
		work.operations[0].complete()
		work.drop()
		return true
	}
	if result.pending { return false }
	work.operations[0].complete()
	if result.is_editor && result.item.len > 0 {
		mut editor := result.item.pop()
		weak := editor.downgrade()
		if mut live := weak.upgrade() {
			work.runtime.get().api().go_to_point(&live, work.point)
			live.drop()
		}
		editor.drop()
	}
	work.drop()
	return true
}

pub fn (delegate &Delegate) open_match(item &SearchMatch, pane []arc.Weak[Entity], focus bool) {
	mut workspace := delegate.workspace.upgrade() or { return }
	defer { workspace.drop() }
	point := Point{ row: if item.line_number > 0 { item.line_number - 1 } else { 0 }, column: item.match_start_byte_column }
	request := NativeRequest{ kind: .open_preview, owners: [workspace.clone()], path: [item.path.clone()], pane: pane, focus: focus }
	work := open_work(&delegate.runtime, request, point) or { return }
	delegate.runtime.get().api().schedule_open(work)
}

fn (mut delegate Delegate) take_selected() []SelectedMatch {
	mut selected := []SelectedMatch{}
	for delegate.selected_matches.len > 0 { selected << delegate.selected_matches.pop() }
	selected.reverse_in_place()
	return selected
}

pub fn (mut delegate Delegate) open_in_split(direction SplitDirection) {
	if delegate.selected_matches.len > 0 {
		mut workspace := delegate.workspace.upgrade() or { return }
		defer { workspace.drop() }
		mut selected := delegate.take_selected()
		defer { selected = []SelectedMatch{} }
		mut pane := delegate.runtime.get().api().split_pane(&workspace, direction)
		defer { pane.drop() }
		for i, item in &selected {
			delegate.open_match(&item.value, [pane.downgrade()], i + 1 == selected.len)
		}
		delegate.dismiss()
		return
	}
	item := delegate.selected_search_match() or { return }
	path := item.path.clone()
	point := Point{ row: if item.line_number > 0 { item.line_number - 1 } else { 0 }, column: item.match_start_byte_column }
	mut workspace := delegate.workspace.upgrade() or { return }
	defer { workspace.drop() }
	request := NativeRequest{ kind: .split_preview, owners: [workspace.clone()], path: [path], direction: direction }
	if work := open_work(&delegate.runtime, request, point) {
		delegate.runtime.get().api().schedule_open(work)
	}
	delegate.dismiss()
}

pub fn (mut delegate Delegate) confirm(_ bool) {
	now := delegate.runtime.get().api().now_ms()
	is_click := if previous := delegate.last_selection_change_time {
		now - previous < click_threshold_ms
	} else {
		false
	}
	if is_click {
		double_click := if previous := delegate.last_click {
			previous.index == delegate.selected_index && now - previous.time_ms < double_click_threshold_ms
		} else {
			false
		}
		delegate.last_click = Click{ index: delegate.selected_index, time_ms: now }
		if !double_click {
			if mut picker := delegate.picker.upgrade() {
				delegate.runtime.get().api().focus_picker(&picker)
				picker.drop()
			}
			return
		}
	}
	item := delegate.selected_search_match() or { return }
	delegate.open_match(item, []arc.Weak[Entity]{}, true)
	delegate.dismiss()
}

pub fn (mut delegate Delegate) confirm_multi(_ bool) {
	mut selected := delegate.take_selected()
	defer { selected = []SelectedMatch{} }
	if selected.len == 0 { return }
	for i, item in &selected {
		delegate.open_match(&item.value, []arc.Weak[Entity]{}, i + 1 == selected.len)
	}
	delegate.dismiss()
}

pub fn point_for_offset(text &string, offset int) Point {
	assert offset >= 0 && offset <= text.len
	mut row := u32(0)
	mut start := 0
	for i in 0 .. offset {
		if (*text)[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{ row: row, column: u32(offset - start) }
}

fn match_from_snapshot(buffer &arc.Arc[Entity], snapshot &BufferSnapshot, anchors AnchorRange) ?SearchMatch {
	if snapshot.path.len == 0 { return none }
	point := point_for_offset(&snapshot.text, anchors.start.offset)
	assert anchors.end.offset >= anchors.start.offset && anchors.end.offset <= snapshot.text.len
	return SearchMatch{
		path:                    snapshot.path[0].clone()
		buffer:                  buffer.clone()
		anchor_range:            anchors
		range:                   ByteRange{ start: anchors.start.offset, end: anchors.end.offset }
		match_start_byte_column: point.column
		line_number:             point.row + 1
	}
}

pub fn process_search_result(buffer &arc.Arc[Entity], ranges &[]AnchorRange) []SearchMatch {
	if ranges.len == 0 { return []SearchMatch{} }
	snapshot := buffer.get().runtime.get().api().buffer_snapshot(buffer)
	mut matches := []SearchMatch{}
	for range in ranges {
		if item := match_from_snapshot(buffer, &snapshot, range) { matches << item }
	}
	return matches
}

pub fn multibuffer_ranges_to_search_matches(view &arc.Arc[Entity], ranges &[]MultiRange) []SearchMatch {
	mut matches := []SearchMatch{}
	for range in ranges {
		if resolved := view.get().runtime.get().api().resolve_multibuffer_range(view, range) {
			if item := match_from_snapshot(&resolved.buffer, &resolved.snapshot, resolved.anchors) {
				matches << item
			}
		}
	}
	return matches
}
