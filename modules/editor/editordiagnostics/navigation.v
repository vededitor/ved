// SPDX-License-Identifier: GPL-3.0-or-later
module editordiagnostics

@[noinit]
pub struct DiagnosticIterator['a] implements Drop {
	origin   &'a BufferSnapshot
	snapshot BufferSnapshot
	cursor   u64
	severity SeverityFilter
	before   bool
mut:
	sources []DiagnosticSource
	dropped bool
}

fn snapshot_origin['a](snapshot &'a BufferSnapshot) &'a BufferSnapshot { return snapshot }

pub fn diagnostics_before_cursor['a](buffer &'a BufferSnapshot, cursor u64, severity SeverityFilter, mut host Host) DiagnosticIterator['a] {
	return DiagnosticIterator['a]{
		origin:   snapshot_origin(buffer)
		snapshot: buffer.clone()
		cursor:   cursor
		severity: severity
		before:   true
		sources:  [host.diagnostic_source(buffer, OffsetRange{ start: 0, end: cursor })]
	}
}

pub fn diagnostics_after_cursor['a](buffer &'a BufferSnapshot, cursor u64, severity SeverityFilter, mut host Host) DiagnosticIterator['a] {
	return DiagnosticIterator['a]{
		origin:   snapshot_origin(buffer)
		snapshot: buffer.clone()
		cursor:   cursor
		severity: severity
		before:   false
		sources:  [host.diagnostic_source(buffer, OffsetRange{ start: cursor, end: buffer.len() })]
	}
}

pub fn (mut iterator DiagnosticIterator['a]) next['a]() ?int {
	for {
		index := iterator.sources[0].next() or { return none }
		entry := iterator.snapshot.entry(index)
		if iterator.before && entry.range.start > iterator.cursor { continue }
		if !iterator.before && entry.range.start < iterator.cursor { continue }
		if !iterator.severity.matches(entry.diagnostic.severity) { continue }
		if entry.range.start == entry.range.end || entry.diagnostic.is_unnecessary { continue }
		return index
	}
	return none
}

@[markused]
fn (mut iterator DiagnosticIterator['a]) drop['a]() {
	if iterator.dropped { return }
	iterator.dropped = true
	for iterator.sources.len > 0 {
		source := iterator.sources.pop()
		drop_owned(source)
	}
	iterator.snapshot.drop()
	unsafe { iterator.sources.free() }
}

pub fn (mut editor EditorState) go_to_diagnostic(severity SeverityFilter, mut host Host) {
	if !editor.diagnostics_enabled() { return }
	editor.go_to_diagnostic_at_cursor(.next, severity, mut host)
}

pub fn (mut editor EditorState) go_to_prev_diagnostic(severity SeverityFilter, mut host Host) {
	if !editor.diagnostics_enabled() { return }
	editor.go_to_diagnostic_at_cursor(.prev, severity, mut host)
}

/// Attempts to expand the diagnostic at the current cursor position,
/// updating the cursor position to the diagnostic's start point.
///
/// In case there's no diagnostic at the current cursor position, this will
/// fallback to finding the next or previous diagnostic instead, depending
/// on the provided `direction`.
pub fn (mut editor EditorState) go_to_diagnostic_at_cursor(direction Direction, severity SeverityFilter, mut host Host) {
	mut buffer := host.buffer_snapshot(editor.id)
	selection := host.newest_selection(editor.id)
	mut before := diagnostics_before_cursor(&buffer, selection.start, severity, mut host)
	mut after := diagnostics_after_cursor(&buffer, selection.start, severity, mut host)
	defer {
		after.drop()
		before.drop()
		buffer.drop()
	}
	active_group_id := editor.active_diagnostic_group_id()
	mut cursor_on_active := false
	mut target := ?int(none)
	for phase in 0 .. 2 {
		for {
			index := (if phase == 0 { after.next() } else { before.next() }) or { break }
			diagnostic := buffer.entry(index)
			contains := (diagnostic.range.start <= selection.start && selection.start < diagnostic.range.end) || diagnostic.range.end == selection.head()
			if !contains { continue }
			if active_group_id == ?u64(diagnostic.diagnostic.group_id) {
				cursor_on_active = true
			} else if target == none {
				target = index
			}
		}
	}
	if index := target {
		if !cursor_on_active {
			editor.activate_diagnostic(&buffer, buffer.entry(index), mut host)
			return
		}
	}
	editor.go_to_diagnostic_in_direction(&buffer, selection, direction, severity, mut host)
}

pub fn (mut editor EditorState) activate_diagnostic(buffer &BufferSnapshot, diagnostic &DiagnosticEntry, mut host Host) {
	start := host.anchor_after(buffer.id(), diagnostic.range.start)
	buffer_id := host.anchor_to_buffer_id(buffer.id(), start) or { return }
	if host.intersects_fold(editor.id, diagnostic.range.start) {
		host.unfold(editor.id, diagnostic.range, true, false)
	}
	host.select_cursor(editor.id, diagnostic.range.start)
	editor.activate_diagnostics(buffer_id, diagnostic, mut host)
	host.refresh_edit_prediction(editor.id, true, false, .diagnostic_navigation)
}

pub fn (mut editor EditorState) go_to_diagnostic_in_direction(buffer &BufferSnapshot, selection Selection, direction Direction, severity SeverityFilter, mut host Host) {
	mut active_group_id := ?u64(none)
	if editor.active == .group && host.anchor_to_offset(buffer.id(), editor.groups[0].active_range.start) == selection.start {
		active_group_id = editor.groups[0].group_id
	}
	mut before := diagnostics_before_cursor(buffer, selection.start, severity, mut host)
	mut after := diagnostics_after_cursor(buffer, selection.start, severity, mut host)
	defer {
		after.drop()
		before.drop()
	}
	mut found := ?int(none)
	if direction == .prev {
		// Both source iterators are collected before reverse traversal.
		mut previous := []int{}
		mut following := []int{}
		for {
			index := before.next() or { break }
			previous << index
		}
		for {
			index := after.next() or { break }
			following << index
		}
		for phase in 0 .. 2 {
			count := if phase == 0 { previous.len } else { following.len }
			for n := count - 1; n >= 0; n-- {
				index := if phase == 0 { previous[n] } else { following[n] }
				entry := buffer.entry(index)
				same_allowed := if active := active_group_id {
					entry.diagnostic.group_id < active
				} else {
					false
				}
				if entry.range.start != selection.start || same_allowed {
					found = index
					break
				}
			}
			if found != none { break }
		}
	} else {
		for phase in 0 .. 2 {
			for {
				index := (if phase == 0 { after.next() } else { before.next() }) or { break }
				entry := buffer.entry(index)
				same_allowed := if active := active_group_id {
					entry.diagnostic.group_id > active
				} else {
					false
				}
				if entry.range.start != selection.start || same_allowed {
					found = index
					break
				}
			}
			if found != none { break }
		}
	}
	index := found or { return }
	editor.activate_diagnostic(buffer, buffer.entry(index), mut host)
}
