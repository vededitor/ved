// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

// These are the genuinely external text::BufferSnapshot operations. A native
// snapshot must supply CRDT-aware functions; offsets are never guessed across
// versions. The default adapter is deliberately limited to immutable text.
pub struct TextApi {
pub:
	anchor_at          fn (&TextSnapshot, u64, Bias) Anchor                  = local_anchor_at
	resolve            fn (&TextSnapshot, Anchor) u64                        = local_resolve
	compare            fn (&TextSnapshot, Anchor, Anchor) int                = local_compare
	valid              fn (&TextSnapshot, Anchor) bool                       = local_valid
	edits_since        fn (&TextSnapshot, &Version) PointPatch               = local_edits_since
	has_edits_in_range fn (&TextSnapshot, &Version, AnchorRange) bool        = local_has_edits
	anchored_edits     fn (&TextSnapshot, &Version, AnchorRange) AnchorEdits = local_anchored_edits
}

pub struct TextSnapshot implements IClone {
pub:
	id             u64
	buffer_id      u64
	version        Version
	text           string
	native         bool
	api            TextApi
	owners         NativeOwners
	language_name  OptionalText
	language_scope OptionalText
}

pub fn local_text_snapshot(id u64, buffer_id u64, text string) TextSnapshot {
	return TextSnapshot{ id: id, buffer_id: buffer_id, text: text }
}

pub fn text_len(snapshot &TextSnapshot) u64 { return u64(snapshot.text.len) }

pub fn text_max_point(snapshot &TextSnapshot) Point {
	return offset_to_point(snapshot, text_len(snapshot))
}

pub fn point_to_offset(snapshot &TextSnapshot, point Point) u64 {
	mut row := u32(0)
	mut start := 0
	for i, byte in snapshot.text {
		if row == point.row { break }
		if byte == `\n` {
			row++
			start = i + 1
		}
	}
	if row < point.row { return text_len(snapshot) }
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] != `\n` { end++ }
	return u64(start) + min_u64(u64(point.column), u64(end - start))
}

pub fn offset_to_point(snapshot &TextSnapshot, offset u64) Point {
	assert offset <= text_len(snapshot)
	mut result := Point{}
	for byte in snapshot.text[..int(offset)] {
		if byte == `\n` {
			result.row++
			result.column = 0
		} else {
			result.column++
		}
	}
	return result
}

pub fn text_slice(snapshot &TextSnapshot, range ByteRange) string {
	assert range.start <= range.end && range.end <= text_len(snapshot)
	return snapshot.text[int(range.start)..int(range.end)].clone()
}

pub fn anchor_before(snapshot &TextSnapshot, offset u64) Anchor {
	return snapshot.api.anchor_at(snapshot, offset, .left)
}

pub fn anchor_after(snapshot &TextSnapshot, offset u64) Anchor {
	return snapshot.api.anchor_at(snapshot, offset, .right)
}

pub fn anchor_before_point(snapshot &TextSnapshot, point Point) Anchor {
	return anchor_before(snapshot, point_to_offset(snapshot, point))
}

pub fn anchor_after_point(snapshot &TextSnapshot, point Point) Anchor {
	return anchor_after(snapshot, point_to_offset(snapshot, point))
}

pub fn anchor_offset(snapshot &TextSnapshot, anchor Anchor) u64 {
	return snapshot.api.resolve(snapshot, anchor)
}

pub fn anchor_point(snapshot &TextSnapshot, anchor Anchor) Point {
	return offset_to_point(snapshot, anchor_offset(snapshot, anchor))
}

pub fn anchor_cmp(snapshot &TextSnapshot, a Anchor, b Anchor) int {
	return snapshot.api.compare(snapshot, a, b)
}

pub fn anchor_valid(snapshot &TextSnapshot, anchor Anchor) bool {
	return snapshot.api.valid(snapshot, anchor)
}

pub fn anchor_min(snapshot &TextSnapshot, a Anchor, b Anchor) Anchor {
	return if anchor_cmp(snapshot, a, b) <= 0 { a } else { b }
}

pub fn anchor_max(snapshot &TextSnapshot, a Anchor, b Anchor) Anchor {
	return if anchor_cmp(snapshot, a, b) >= 0 { a } else { b }
}

pub fn anchor_range_offsets(snapshot &TextSnapshot, range AnchorRange) ByteRange {
	return ByteRange{ start: anchor_offset(snapshot, range.start), end: anchor_offset(snapshot, range.end) }
}

pub fn anchor_range_points(snapshot &TextSnapshot, range AnchorRange) PointRange {
	return PointRange{ start: anchor_point(snapshot, range.start), end: anchor_point(snapshot, range.end) }
}

fn require_local(snapshot &TextSnapshot) {
	if snapshot.native { panic('missing native CRDT TextApi adapter') }
}

fn local_anchor_at(snapshot &TextSnapshot, offset u64, bias Bias) Anchor {
	require_local(snapshot)
	assert offset <= text_len(snapshot)
	if bias == .left && offset == 0 { return min_anchor(snapshot.buffer_id) }
	if bias == .right && offset == text_len(snapshot) { return max_anchor(snapshot.buffer_id) }
	assert offset <= u64(0xffffffff)
	return Anchor{ buffer_id: snapshot.buffer_id, local_id: snapshot.id, timestamp_value: 1, offset: u32(offset), bias: bias }
}

fn local_resolve(snapshot &TextSnapshot, anchor Anchor) u64 {
	require_local(snapshot)
	assert local_valid(snapshot, anchor)
	if anchor_is_min(anchor) { return 0 }
	if anchor_is_max(anchor) { return text_len(snapshot) }
	return u64(anchor.offset)
}

fn local_compare(snapshot &TextSnapshot, a Anchor, b Anchor) int {
	require_local(snapshot)
	assert local_valid(snapshot, a) && local_valid(snapshot, b)
	if a == b { return 0 }
	if anchor_is_min(a) || anchor_is_max(b) { return -1 }
	if anchor_is_max(a) || anchor_is_min(b) { return 1 }
	if a.offset < b.offset || (a.offset == b.offset && a.bias == .left && b.bias == .right) {
		return -1
	}
	return 1
}

fn local_valid(snapshot &TextSnapshot, anchor Anchor) bool {
	require_local(snapshot)
	return anchor.buffer_id == snapshot.buffer_id && (anchor_is_min(anchor) || anchor_is_max(anchor) || (anchor.local_id == snapshot.id && u64(anchor.offset) <= text_len(snapshot)))
}

fn local_edits_since(snapshot &TextSnapshot, version &Version) PointPatch {
	require_local(snapshot)
	if !version_equal(&snapshot.version, version) {
		panic('immutable text adapter cannot answer cross-version edits')
	}
	return PointPatch{}
}

fn local_has_edits(snapshot &TextSnapshot, version &Version, range AnchorRange) bool {
	_ = range
	patch := local_edits_since(snapshot, version)
	return patch.edits.len > 0
}

fn local_anchored_edits(snapshot &TextSnapshot, version &Version, range AnchorRange) AnchorEdits {
	_ = range
	patch := local_edits_since(snapshot, version)
	assert patch.edits.len == 0
	return AnchorEdits{}
}
