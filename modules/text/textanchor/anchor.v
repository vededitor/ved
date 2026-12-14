// SPDX-License-Identifier: GPL-3.0-or-later
// Rust source: crates/text/src/anchor.rs
module textanchor

import modules.runtime.clock
import modules.text.textbuffer as tb

/// A timestamped position in a buffer.
// The buffer owns the shared Anchor type. Rust's layout notes follow.
// /// The timestamp of the operation that inserted the text
// /// in which this anchor is located.
// pub(crate) timestamp: clock::Lamport,
// we store the replica id and sequence number of the timestamp inline
// to avoid the alignment of our fields from increasing the size of this struct
// This saves 8 bytes, by allowing replica id, value and bias to occupy the padding
/// The byte offset into the text inserted in the operation
/// at `timestamp`.
/// Whether this anchor stays attached to the character *before* or *after*
/// the offset.
pub fn new(time tb.Lamport, offset u32, side tb.Bias, id tb.BufferId) tb.Anchor {
	a := tb.Anchor.new(time, offset, side, id)
	if is_min(&a) { return min_for_buffer(id) }
	if is_max(&a) { return max_for_buffer(id) }
	return a
}

pub fn timestamp(a &tb.Anchor) tb.Lamport {
	return a.timestamp
}

pub fn is_min(a &tb.Anchor) bool {
	return a.timestamp == tb.Lamport{} && a.offset == 0 && a.bias == .left
}

pub fn is_max(a &tb.Anchor) bool {
	return a.timestamp == tb.Lamport{~u32(0), ~u16(0)} && a.offset == ~u32(0) && a.bias == .right
}

pub fn fmt(a &tb.Anchor) string {
	if is_min(a) { return 'Anchor::min(BufferId(${a.buffer_id.value}))' }
	if is_max(a) { return 'Anchor::max(BufferId(${a.buffer_id.value}))' }
	t := clock.Lamport{clock.Seq(a.timestamp.value), clock.ReplicaId(a.timestamp.replica_id)}
	side := if a.bias == .left { 'Left' } else { 'Right' }
	return 'Anchor { timestamp: ${t.fmt()}, offset: ${a.offset}, bias: ${side}, buffer_id: BufferId(${a.buffer_id.value}) }'
}

pub fn min_for_buffer(id tb.BufferId) tb.Anchor {
	return tb.anchor_min(id)
}

pub fn max_for_buffer(id tb.BufferId) tb.Anchor {
	return tb.anchor_max(id)
}

pub fn min_min_range_for_buffer(id tb.BufferId) tb.Range[tb.Anchor] {
	start := min_for_buffer(id)
	return tb.Range[tb.Anchor]{start, start}
}

pub fn min_max_range_for_buffer(id tb.BufferId) tb.Range[tb.Anchor] {
	return tb.Range[tb.Anchor]{min_for_buffer(id), max_for_buffer(id)}
}

pub fn cmp(a &tb.Anchor, b &tb.Anchor, buffer &tb.BufferSnapshot) int {
	if a.timestamp != b.timestamp {
		left := buffer.fragment_id_for_anchor(a)
		right := buffer.fragment_id_for_anchor(b)
		order := left.cmp(&right)
		if order != 0 { return order }
	}
	if a.offset < b.offset { return -1 }
	if a.offset > b.offset { return 1 }
	return int(a.bias) - int(b.bias)
}

pub fn min['a](a &'a tb.Anchor, b &'a tb.Anchor, buffer &tb.BufferSnapshot) &'a tb.Anchor {
	if cmp(a, b, buffer) <= 0 { return a }
	return b
}

pub fn max['a](a &'a tb.Anchor, b &'a tb.Anchor, buffer &tb.BufferSnapshot) &'a tb.Anchor {
	if cmp(a, b, buffer) >= 0 { return a }
	return b
}

pub fn bias(a &tb.Anchor, side tb.Bias, buffer &tb.BufferSnapshot) tb.Anchor {
	return if side == .left { bias_left(a, buffer) } else { bias_right(a, buffer) }
}

pub fn bias_left(a &tb.Anchor, buffer &tb.BufferSnapshot) tb.Anchor {
	if a.bias == .left { return *a }
	return buffer.anchor_before(buffer.offset_for_anchor(a))
}

pub fn bias_right(a &tb.Anchor, buffer &tb.BufferSnapshot) tb.Anchor {
	if a.bias == .right { return *a }
	return buffer.anchor_after(buffer.offset_for_anchor(a))
}

pub fn summary[D](a &tb.Anchor, buffer &tb.BufferSnapshot) D {
	return buffer.summary_for_anchor[D](a)
}

/// Returns true when the [`Anchor`] is located inside a visible fragment.
pub fn is_valid(a &tb.Anchor, buffer &tb.BufferSnapshot) bool {
	if a.buffer_id != buffer.remote_id_value { return false }
	if is_min(a) || is_max(a) { return true }
	id := buffer.try_fragment_id_for_anchor(a) or { return false }
	for f in buffer.fragments {
		if f.id.cmp(&id) == 0 { return f.visible }
	}
	return false
}

pub fn opaque_id(a &tb.Anchor) [20]u8 {
	mut bytes := [20]u8{}
	for i in 0 .. 8 {
		bytes[i] = u8(a.buffer_id.value >> (8 * i))
	}
	for i in 0 .. 4 {
		bytes[8 + i] = u8(a.offset >> (8 * i))
		bytes[12 + i] = u8(a.timestamp.value >> (8 * i))
	}
	bytes[16] = u8(a.timestamp.replica_id)
	bytes[17] = u8(a.timestamp.replica_id >> 8)
	bytes[18] = u8(a.bias)
	return bytes
}

pub fn to_offset[T](r tb.Range[T], buffer &tb.BufferSnapshot) tb.Range[int] {
	$if T is int {
		return r
	} $else {
		return tb.Range[int]{r.start.to_offset(buffer), r.end.to_offset(buffer)}
	}
}

pub fn to_point[T](r tb.Range[T], buffer &tb.BufferSnapshot) tb.Range[tb.Point] {
	offsets := to_offset[T](r, buffer)
	return tb.Range[tb.Point]{buffer.offset_to_point(offsets.start), buffer.offset_to_point(offsets.end)}
}

pub fn to_point_utf16[T](r tb.Range[T], buffer &tb.BufferSnapshot) tb.Range[tb.PointUtf16] {
	offsets := to_offset[T](r, buffer)
	return tb.Range[tb.PointUtf16]{buffer.offset_to_point_utf16(offsets.start), buffer.offset_to_point_utf16(offsets.end)}
}

pub fn range_cmp(a tb.Range[tb.Anchor], b tb.Range[tb.Anchor], buffer &tb.BufferSnapshot) int {
	order := cmp(&a.start, &b.start, buffer)
	if order != 0 { return order }
	return cmp(&b.end, &a.end, buffer)
}

pub fn overlaps(a tb.Range[tb.Anchor], b tb.Range[tb.Anchor], buffer &tb.BufferSnapshot) bool {
	return cmp(&a.start, &b.end, buffer) < 0 && cmp(&b.start, &a.end, buffer) < 0
}

pub fn contains_anchor(r tb.Range[tb.Anchor], a tb.Anchor, buffer &tb.BufferSnapshot) bool {
	return cmp(&r.start, &a, buffer) <= 0 && cmp(&r.end, &a, buffer) >= 0
}
