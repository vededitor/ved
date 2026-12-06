// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc
import encoding.utf8

pub const max_uncommitted_diff_size = uint(64 * 1024)
pub const cursor_position_marker = '[CURSOR_POSITION]'

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Owned, IClone {
pub:
	start Point
	end   Point
}

pub struct OffsetRange implements Owned, IClone {
pub:
	start uint
	end   uint
}

pub struct Anchor implements Copy {
pub:
	native_id u64
}

pub enum PathStyle {
	unix
	windows
}

pub interface NativePayload {
	native_type_name() string
mut:
	drop()
}

pub struct MissingPayload implements Owned, Drop {}

pub fn (mut _ MissingPayload) drop() {}

pub fn (_ &MissingPayload) native_type_name() string { return 'unavailable native object' }

pub struct SnapshotData implements Drop {
pub:
	text        string
	buffer_id   u64
	worktree_id ?u64
mut:
	closed bool
}

pub fn (mut data SnapshotData) drop() {
	if data.closed { return }
	data.closed = true
	unsafe { data.text.free() }
}

pub struct BufferSnapshot implements Drop {
	data arc.Arc[SnapshotData] @[required]
}

pub fn snapshot(text string, buffer_id u64, worktree_id ?u64) BufferSnapshot {
	assert utf8.validate_str(text)
	return BufferSnapshot{ data: arc.new(SnapshotData{ text: text, buffer_id: buffer_id, worktree_id: worktree_id }) }
}

pub fn (value &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ data: value.data.clone() }
}

pub fn (mut value BufferSnapshot) drop() { value.data.drop() }

pub fn (value &'a BufferSnapshot) text['a]() &'a string { return &value.data.get().text }

pub fn (value &BufferSnapshot) buffer_id() u64 { return value.data.get().buffer_id }

pub fn (value &BufferSnapshot) max_point() Point {
	return value.offset_to_point(uint(value.text().len))
}

pub fn (value &BufferSnapshot) offset_to_point(offset uint) Point {
	text := value.text()
	assert offset <= uint(text.len)
	assert offset == uint(text.len) || ((*text)[int(offset)] & 0xc0) != 0x80
	mut row := u32(0)
	mut column := u32(0)
	for i in 0 .. int(offset) {
		if (*text)[i] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn (value &BufferSnapshot) point_to_offset(point Point) uint {
	text := value.text()
	mut row := u32(0)
	mut start := 0
	for row < point.row && start < text.len {
		if (*text)[start] == `\n` { row++ }
		start++
	}
	assert row == point.row
	offset := uint(start) + uint(point.column)
	assert offset <= uint(text.len)
	assert offset == uint(text.len) || ((*text)[int(offset)] & 0xc0) != 0x80
	return offset
}

pub fn (value &BufferSnapshot) text_for_range(range PointRange) string {
	start := value.point_to_offset(range.start)
	end := value.point_to_offset(range.end)
	assert start <= end
	return (*value.text())[int(start)..int(end)].clone()
}

pub struct DiffHunk implements Owned, IClone {
pub:
	old_bytes  OffsetRange
	new_points PointRange
}

pub struct DiffSnapshot implements Drop {
pub:
	base        BufferSnapshot @[required]
	base_exists bool
	hunks       []DiffHunk
}

pub fn (mut diff DiffSnapshot) drop() {
	diff.base.drop()
	unsafe { diff.hunks.free() }
}

pub struct DiffEntry implements Drop {
pub:
	path   arc.Arc[string]
	buffer BufferSnapshot @[required]
	diff   DiffSnapshot   @[required]
}

pub fn (mut entry DiffEntry) drop() {
	entry.path.drop()
	entry.buffer.drop()
	entry.diff.drop()
}

pub struct UncommittedDiffSnapshot implements Drop {
pub mut:
	entries []DiffEntry
mut:
	closed bool
}

pub fn (mut value UncommittedDiffSnapshot) drop() {
	if value.closed { return }
	value.closed = true
	for value.entries.len > 0 {
		mut entry := value.entries.pop()
		entry.drop()
	}
	unsafe { value.entries.free() }
}

pub struct Project implements Drop {
pub:
	native arc.Arc[NativePayload]
}

pub fn (mut value Project) drop() { value.native.drop() }

pub struct Buffer implements Drop {
pub:
	native arc.Arc[NativePayload]
}

pub fn (mut value Buffer) drop() { value.native.drop() }

pub struct GitStore implements Drop {
pub:
	native arc.Arc[NativePayload]
}

pub fn (mut value GitStore) drop() { value.native.drop() }

pub struct Diff implements Drop {
pub:
	buffer_id u64
	native    arc.Arc[NativePayload]
}

pub fn (mut value Diff) drop() { value.native.drop() }

pub struct FileContext implements Drop {
pub:
	native arc.Arc[NativePayload]
}

pub fn (mut value FileContext) drop() { value.native.drop() }

pub struct Event implements Drop {
pub:
	path   string
	native arc.Arc[NativePayload]
mut:
	closed bool
}

pub fn (mut event Event) drop() {
	if event.closed { return }
	event.closed = true
	event.native.drop()
	unsafe { event.path.free() }
}

pub struct StoredEvent implements Drop {
pub:
	event        arc.Arc[Event]
	file_context []arc.Arc[FileContext]
}

pub fn (mut event StoredEvent) drop() {
	event.event.drop()
	for event.file_context.len > 0 {
		mut context := event.file_context.pop()
		context.drop()
	}
	unsafe { event.file_context.free() }
}

pub struct StoredEvents implements Drop {
pub mut:
	values []StoredEvent
mut:
	closed bool
}

pub fn (mut events StoredEvents) drop() {
	if events.closed { return }
	events.closed = true
	for events.values.len > 0 {
		mut event := events.values.pop()
		event.drop()
	}
	unsafe { events.values.free() }
}

pub struct Worktree {
pub:
	root_name     string
	absolute_path string
	path_style    PathStyle
}

pub struct ProjectPath {
pub:
	worktree_id u64
	path        string
}

pub interface RelatedFile {
	native_path() string
mut:
	drop()
}

pub interface ActiveBufferDiagnostic {
	native_message() string
mut:
	drop()
}

pub struct CapturedPredictionContext implements Owned, Drop {
pub mut:
	repository_url     ?string
	revision           ?string
	uncommitted_diff   ?string
	buffer_diagnostics []arc.Arc[ActiveBufferDiagnostic]
	editable_context   []arc.Arc[RelatedFile]
mut:
	closed bool
}

pub fn (mut context CapturedPredictionContext) drop() {
	if context.closed { return }
	context.closed = true
	if mut text := context.repository_url { unsafe { text.free() } }
	if mut text := context.revision { unsafe { text.free() } }
	if mut text := context.uncommitted_diff { unsafe { text.free() } }
	for context.buffer_diagnostics.len > 0 {
		mut value := context.buffer_diagnostics.pop()
		value.drop()
	}
	for context.editable_context.len > 0 {
		mut value := context.editable_context.pop()
		value.drop()
	}
	unsafe {
		context.buffer_diagnostics.free()
		context.editable_context.free()
	}
}

fn release_optional_string(value ?string) {
	if text := value {
		mut owned := text
		unsafe { owned.free() }
	}
}
