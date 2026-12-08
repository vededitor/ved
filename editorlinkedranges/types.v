// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/linked_editing_ranges.rs.
module editorlinkedranges

import sync.arc

pub const update_debounce_ms = 50

// Typed GPUI entity/task boundaries. A strong Arc retains the native entity;
// Weak handles in the pending refresh never keep an editor or project alive.
pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub fn entity(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id, release})
}

pub struct Anchor {
pub:
	id u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end Anchor
}

pub struct Point {
pub:
	row u32
	column u32
}

pub fn (left Point) compare(right Point) int {
	if left.row != right.row { return if left.row < right.row { -1 } else { 1 } }
	if left.column != right.column { return if left.column < right.column { -1 } else { 1 } }
	return 0
}

pub struct PointRange {
pub:
	start Point
	end Point
}

// A text-module snapshot adapter supplies current resolved anchor offsets.
// Storing opaque anchor IDs until apply time preserves tracking across edits.
pub struct BufferSnapshot implements IClone {
pub:
	text string
	anchor_offsets map[u64]int
	// Optional exact text::Anchor ordering supplied by the text adapter. This
	// distinguishes same-offset anchors with different CRDT positions/biases.
	anchor_order map[u64]u64
}

pub fn (snapshot &BufferSnapshot) offset(anchor Anchor) int {
	return snapshot.anchor_offsets[anchor.id] or { panic('anchor is absent from text snapshot') }
}

pub fn (snapshot &BufferSnapshot) point(anchor Anchor) Point {
	return snapshot.point_at_offset(snapshot.offset(anchor))
}

pub fn (snapshot &BufferSnapshot) point_at_offset(offset int) Point {
	assert offset >= 0 && offset <= snapshot.text.len
	mut row := u32(0)
	mut column := u32(0)
	for index in 0 .. offset {
		if snapshot.text[index] == `\n` { row++; column = 0 } else { column++ }
	}
	return Point{row, column}
}

pub fn (snapshot &BufferSnapshot) clip_offset_left(offset int) int {
	mut result := if offset < 0 { 0 } else if offset > snapshot.text.len { snapshot.text.len } else { offset }
	for result > 0 && result < snapshot.text.len && snapshot.text[result] & 0xc0 == 0x80 {
		result--
	}
	return result
}

pub fn (snapshot &BufferSnapshot) compare(left Anchor, right Anchor) int {
	if left.id in snapshot.anchor_order && right.id in snapshot.anchor_order {
		left_order := snapshot.anchor_order[left.id]
		right_order := snapshot.anchor_order[right.id]
		return if left_order < right_order { -1 } else if left_order > right_order { 1 } else { 0 }
	}
	l := snapshot.offset(left)
	r := snapshot.offset(right)
	return if l < r { -1 } else if l > r { 1 } else { 0 }
}

pub fn (snapshot &BufferSnapshot) compare_ranges(left AnchorRange, right AnchorRange) int {
	start := snapshot.compare(left.start, right.start)
	return if start == 0 { snapshot.compare(left.end, right.end) } else { start }
}

pub struct RangeGroup implements IClone {
pub:
	range AnchorRange
pub mut:
	siblings []AnchorRange
}

pub struct LinkedEditingRanges implements IClone {
pub mut:
	by_buffer map[u64][]RangeGroup
}

pub struct Editor {
pub mut:
	identity arc.Arc[NativeLease] @[required]
	project []arc.Arc[NativeLease]
	lsp_data_enabled bool = true
	pending_rename bool
	pending_refresh []RefreshTask
}

pub struct BufferSelection {
pub:
	buffer_id u64
	range AnchorRange
}

struct ApplicableSelection {
	buffer arc.Arc[NativeLease]
	range AnchorRange
}

struct LinkedRequest {
	buffer arc.Arc[NativeLease]
	range AnchorRange
	task NativeLease
}

pub struct BufferGroups {
pub:
	buffer_id u64
	groups []RangeGroup
}

pub struct RefreshTask implements Owned {
	editor arc.Weak[NativeLease]
	project arc.Weak[NativeLease]
	task NativeLease
}

pub struct SharedText implements Drop {
pub mut:
	value string
}

@[markused]
pub fn (mut text SharedText) drop() { text.value = '' }

pub fn shared_text(value string) arc.Arc[SharedText] { return arc.new(SharedText{value}) }

pub struct BufferRanges {
pub:
	buffer arc.Arc[NativeLease]
	ranges []AnchorRange
}

struct AnchorEdit {
	range AnchorRange
	text arc.Arc[SharedText]
}

struct BufferEdits {
	buffer arc.Arc[NativeLease]
mut:
	edits []AnchorEdit
}

pub struct PointEdit {
pub:
	range PointRange
	text arc.Arc[SharedText]
}

pub struct LinkedEdits implements Owned {
mut:
	buffers []BufferEdits
}
