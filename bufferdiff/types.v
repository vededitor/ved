// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

pub const max_word_diff_line_count = 5

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub mut:
	start Point
	end   Point
}

pub struct ByteRange implements Copy {
pub mut:
	start u64
	end   u64
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub enum Bias {
	left
	right
}

// The native timestamp/offset/bias identity is preserved. local_id is used only
// by the explicit immutable-text adapter, never to resolve native CRDT anchors.
pub struct Anchor implements Copy {
pub:
	timestamp_replica_id u16
	timestamp_value      u32
	offset               u32
	bias                 Bias
	buffer_id            u64
	local_id             u64
}

pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end   Anchor
}

pub fn min_anchor(buffer_id u64) Anchor { return Anchor{ buffer_id: buffer_id } }

pub fn max_anchor(buffer_id u64) Anchor {
	return Anchor{ timestamp_replica_id: u16(0xffff), timestamp_value: u32(0xffffffff), offset: u32(0xffffffff), bias: .right, buffer_id: buffer_id }
}

// Explicit scalar reconstruction prevents the pinned checker's conservative
// borrow provenance from attaching an owner lifetime to a Copy anchor.
pub fn copy_anchor(value Anchor) Anchor {
	return Anchor{ timestamp_replica_id: value.timestamp_replica_id, timestamp_value: value.timestamp_value, offset: value.offset, bias: value.bias, buffer_id: value.buffer_id, local_id: value.local_id }
}

pub fn copy_anchor_range(value AnchorRange) AnchorRange {
	return AnchorRange{ start: copy_anchor(value.start), end: copy_anchor(value.end) }
}

pub fn anchor_is_min(value Anchor) bool { return value == min_anchor(value.buffer_id) }

pub fn anchor_is_max(value Anchor) bool { return value == max_anchor(value.buffer_id) }

pub struct Version implements IClone {
pub:
	values []u32
}

pub fn version_equal(a &Version, b &Version) bool { return a.values == b.values }

pub fn version_changed_since(a &Version, b &Version) bool {
	if a.values.len > b.values.len { return true }
	for i in 0 .. a.values.len { if a.values[i] > b.values[i] { return true } }
	return false
}

pub struct PointEdit implements Copy {
pub mut:
	old PointRange
	new PointRange
}

pub struct PointPatch implements Owned, IClone {
pub mut:
	edits []PointEdit
}

pub struct AnchorEdits implements Owned, IClone {
pub:
	ranges []AnchorRange
}

pub enum SecondaryStatus {
	has_secondary_hunk
	overlaps_with_secondary_hunk
	no_secondary_hunk
	secondary_hunk_addition_pending
	secondary_hunk_removal_pending
}

pub enum HunkKind {
	added
	modified
	deleted
}

pub struct HunkStatus implements Copy {
pub:
	kind      HunkKind
	secondary SecondaryStatus
}

pub struct DiffHunk implements IClone {
pub:
	range                PointRange
	buffer_range         AnchorRange
	diff_base_byte_range ByteRange
	secondary_status     SecondaryStatus = .no_secondary_hunk
	buffer_word_diffs    []AnchorRange
	base_word_diffs      []ByteRange
}

pub struct InternalHunk implements IClone {
pub:
	buffer_range          AnchorRange
	diff_base_byte_range  ByteRange
	diff_base_point_range PointRange
	buffer_word_diffs     []AnchorRange
	base_word_diffs       []ByteRange
}

pub enum PendingSense {
	set_secondary_status
	suppress
}

pub struct PendingHunk implements IClone {
pub:
	buffer_range         AnchorRange
	diff_base_byte_range ByteRange
	buffer_version       Version
	sense                PendingSense
	stage                bool
}

pub fn pending_hunk_new(buffer_range AnchorRange, diff_base_byte_range ByteRange, version Version, sense PendingSense, stage bool) PendingHunk {
	return PendingHunk{ buffer_range: buffer_range, diff_base_byte_range: diff_base_byte_range, buffer_version: version, sense: sense, stage: stage }
}

pub struct HunkSummary implements Copy {
pub mut:
	buffer_range         AnchorRange
	diff_base_byte_range ByteRange
	added_rows           u32
	removed_rows         u32
}

pub struct Hunks implements Owned, IClone {
pub mut:
	values []DiffHunk
}

pub struct InternalHunks implements Owned, IClone {
pub mut:
	values []InternalHunk
}

pub struct PendingHunks implements Owned, IClone {
pub mut:
	values []PendingHunk
}

pub struct DiffSnapshot implements IClone {
pub mut:
	hunks            []InternalHunk
	pending_hunks    []PendingHunk
	base_text        TextSnapshot
	base_text_exists bool
	buffer_snapshot  TextSnapshot
	secondary_diff   []SharedSnapshot
}

pub struct DiffUpdate implements IClone {
pub mut:
	hunks            []InternalHunk
	base_text        TextSnapshot
	base_text_exists bool
	buffer_snapshot  TextSnapshot
}

pub struct DiffChanged implements Copy {
pub mut:
	changed_range           ?AnchorRange
	base_text_changed_range ?ByteRange
	extended_range          ?AnchorRange
	base_text_changed       bool
}

pub enum DiffEventKind {
	base_text_changed
	diff_changed
}

pub struct DiffEvent implements Copy {
pub:
	kind   DiffEventKind
	change DiffChanged
}

pub struct EventQueue implements Owned {
pub mut:
	events         []DiffEvent
	debug_messages []string
}

pub struct HunkRange implements Copy {
pub:
	buffer ?AnchorRange
	base   ?ByteRange
}

pub struct ChangedRowCounts implements Copy {
pub:
	added   u32
	removed u32
}

pub fn point_cmp(a Point, b Point) int {
	if a.row < b.row || (a.row == b.row && a.column < b.column) { return -1 }
	if a == b { return 0 }
	return 1
}

pub fn point_min(a Point, b Point) Point { return if point_cmp(a, b) <= 0 { a } else { b } }

pub fn point_max(a Point, b Point) Point { return if point_cmp(a, b) >= 0 { a } else { b } }

pub fn point_add(a Point, b Point) Point {
	return if b.row == 0 {
		Point{ row: a.row, column: a.column + b.column }
	} else {
		Point{ row: a.row + b.row, column: b.column }
	}
}

pub fn point_sub(a Point, b Point) Point {
	assert point_cmp(a, b) >= 0
	return if a.row == b.row {
		Point{ column: a.column - b.column }
	} else {
		Point{ row: a.row - b.row, column: a.column }
	}
}

fn sat_sub(a u64, b u64) u64 { return if a >= b { a - b } else { 0 } }

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn max_u64(a u64, b u64) u64 { return if a > b { a } else { b } }

pub fn hunk_is_created_file(hunk &DiffHunk) bool {
	return hunk.diff_base_byte_range == ByteRange{} && anchor_is_min(hunk.buffer_range.start) && anchor_is_max(hunk.buffer_range.end)
}

pub fn hunk_status(hunk &DiffHunk) HunkStatus {
	kind := if hunk.buffer_range.start == hunk.buffer_range.end {
		HunkKind.deleted
	} else if hunk.diff_base_byte_range.start == hunk.diff_base_byte_range.end {
		HunkKind.added
	} else {
		HunkKind.modified
	}
	return HunkStatus{ kind: kind, secondary: hunk.secondary_status }
}

pub fn status_has_secondary_hunk(status HunkStatus) bool {
	return status.secondary in [.has_secondary_hunk, .secondary_hunk_addition_pending,
		.overlaps_with_secondary_hunk]
}

pub fn status_is_pending(status HunkStatus) bool {
	return status.secondary in [.secondary_hunk_addition_pending, .secondary_hunk_removal_pending]
}

pub fn status_is_deleted(status HunkStatus) bool { return status.kind == .deleted }

pub fn status_is_modified(status HunkStatus) bool { return status.kind == .modified }

pub fn status_added(secondary SecondaryStatus) HunkStatus {
	return HunkStatus{ kind: .added, secondary: secondary }
}

pub fn status_modified(secondary SecondaryStatus) HunkStatus {
	return HunkStatus{ kind: .modified, secondary: secondary }
}

pub fn status_deleted(secondary SecondaryStatus) HunkStatus {
	return HunkStatus{ kind: .deleted, secondary: secondary }
}

pub fn status_deleted_none() HunkStatus { return status_deleted(.no_secondary_hunk) }

pub fn status_added_none() HunkStatus { return status_added(.no_secondary_hunk) }

pub fn status_modified_none() HunkStatus { return status_modified(.no_secondary_hunk) }
