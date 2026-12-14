// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

pub interface ToOffset {
	to_offset(snapshot &BufferSnapshot) int
}

pub interface ToPoint {
	to_point(snapshot &BufferSnapshot) Point
}

pub interface ToPointUtf16 {
	to_point_utf16(snapshot &BufferSnapshot) PointUtf16
}

pub interface ToOffsetUtf16 {
	to_offset_utf16(snapshot &BufferSnapshot) OffsetUtf16
}

pub interface FromAnchor {
	from_anchor(anchor &Anchor, snapshot &BufferSnapshot) int
}

// text.rs adapted L3437-L3437
// Advance to the next UTF-8 boundary after the position, clamping at the buffer end.
// end text.rs adapted
pub fn to_next_offset(value ToOffset, snapshot &BufferSnapshot) int {
	return snapshot.clip_offset(value.to_offset(snapshot) + 1, .right)
}

// text.rs adapted L3443-L3443
// Move to the preceding UTF-8 boundary, saturating subtraction at the start of the buffer.
// end text.rs adapted
pub fn to_previous_offset(value ToOffset, snapshot &BufferSnapshot) int {
	return snapshot.clip_offset(max(0, value.to_offset(snapshot) - 1), .left)
}

pub fn (p Point) to_offset(snapshot &BufferSnapshot) int { return snapshot.point_to_offset(p) }

pub fn (p ByteOffset) to_offset(snapshot &BufferSnapshot) int {
	return snapshot.clip_offset(p.value, .left)
}

pub fn (p Anchor) to_offset(snapshot &BufferSnapshot) int { return snapshot.offset_for_anchor(&p) }

pub fn borrowed_to_offset(p &ToOffset, snapshot &BufferSnapshot) int {
	return p.to_offset(snapshot)
}

pub fn (p PointUtf16) to_offset(snapshot &BufferSnapshot) int {
	return snapshot.point_utf16_to_offset(p)
}

pub fn (p UnclippedPointUtf16) to_offset(snapshot &BufferSnapshot) int {
	return snapshot.unclipped_point_utf16_to_offset(p)
}

pub fn (p Anchor) to_point(snapshot &BufferSnapshot) Point {
	return snapshot.summary_for_anchor[Point](&p)
}

pub fn (p ByteOffset) to_point(snapshot &BufferSnapshot) Point {
	return snapshot.offset_to_point(p.value)
}

pub fn (p Point) to_point(snapshot &BufferSnapshot) Point { return p }

pub fn (p UnclippedPointUtf16) to_point(snapshot &BufferSnapshot) Point {
	return snapshot.unclipped_point_utf16_to_point(p)
}

pub fn (p Anchor) to_point_utf16(snapshot &BufferSnapshot) PointUtf16 {
	return snapshot.summary_for_anchor[PointUtf16](&p)
}

pub fn (p ByteOffset) to_point_utf16(snapshot &BufferSnapshot) PointUtf16 {
	return snapshot.offset_to_point_utf16(p.value)
}

pub fn (p PointUtf16) to_point_utf16(snapshot &BufferSnapshot) PointUtf16 { return p }

pub fn (p Point) to_point_utf16(snapshot &BufferSnapshot) PointUtf16 {
	return snapshot.point_to_point_utf16(p)
}

pub fn (p Anchor) to_offset_utf16(snapshot &BufferSnapshot) OffsetUtf16 {
	return snapshot.summary_for_anchor[OffsetUtf16](&p)
}

pub fn (p ByteOffset) to_offset_utf16(snapshot &BufferSnapshot) OffsetUtf16 {
	return snapshot.offset_to_offset_utf16(p.value)
}

pub fn (p OffsetUtf16) to_offset_utf16(snapshot &BufferSnapshot) OffsetUtf16 { return p }

pub fn Anchor.from_anchor(anchor &Anchor, snapshot &BufferSnapshot) Anchor { return *anchor }

pub fn Point.from_anchor(anchor &Anchor, snapshot &BufferSnapshot) Point {
	return snapshot.summary_for_anchor[Point](anchor)
}

pub fn PointUtf16.from_anchor(anchor &Anchor, snapshot &BufferSnapshot) PointUtf16 {
	return snapshot.summary_for_anchor[PointUtf16](anchor)
}

pub fn ByteOffset.from_anchor(anchor &Anchor, snapshot &BufferSnapshot) ByteOffset {
	return ByteOffset{snapshot.offset_for_anchor(anchor)}
}

pub fn (p ByteOffset) from_anchor(anchor &Anchor, snapshot &BufferSnapshot) int {
	return snapshot.offset_for_anchor(anchor)
}

pub fn (a Point) - (b Point) Point {
	assert a.row >= b.row
	return Point{a.row - b.row, if a.row == b.row { a.column - b.column } else { a.column }}
}

pub fn (a PointUtf16) - (b PointUtf16) PointUtf16 {
	assert a.row >= b.row
	return PointUtf16{a.row - b.row, if a.row == b.row { a.column - b.column } else { a.column }}
}

pub fn (a OffsetUtf16) - (b OffsetUtf16) OffsetUtf16 {
	return OffsetUtf16{a.value - b.value}
}
