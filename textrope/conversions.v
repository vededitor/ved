// SPDX-License-Identifier: GPL-3.0-or-later
module textrope

pub fn (rope &Rope) offset_to_offset_utf16(offset int) OffsetUtf16 {
	assert offset >= 0
	if offset >= rope.len() { return rope.summary().len_utf16 }
	found := rope.find_chunk[int](offset, .left)
	chunk := &rope.owner.get().chunks[found.index]
	local := chunk.offset_to_utf16(offset - found.start.len)
	return found.start.len_utf16.add(&local)
}

pub fn (rope &Rope) offset_utf16_to_offset(offset OffsetUtf16) int {
	assert offset.value >= 0
	if offset.value >= rope.summary().len_utf16.value { return rope.len() }
	found := rope.find_chunk[OffsetUtf16](offset, .left)
	return found.start.len + rope.owner.get().chunks[found.index].utf16_to_offset(OffsetUtf16{offset.value - found.start.len_utf16.value})
}

pub fn (rope &Rope) offset_to_point(offset int) Point {
	assert offset >= 0
	if offset >= rope.len() { return rope.max_point() }
	found := rope.find_chunk[int](offset, .left)
	local := rope.owner.get().chunks[found.index].offset_to_point(offset - found.start.len)
	return found.start.lines.add(&local)
}

pub fn (rope &Rope) offset_to_point_utf16(offset int) PointUtf16 {
	assert offset >= 0
	if offset >= rope.len() { return rope.max_point_utf16() }
	found := rope.find_chunk[int](offset, .left)
	local := rope.owner.get().chunks[found.index].offset_to_point_utf16(offset - found.start.len)
	return found.start.lines_utf16().add(&local)
}

pub fn (rope &Rope) point_to_offset(p Point) int {
	maximum_point := rope.max_point()
	if p.cmp(&maximum_point) >= 0 { return rope.len() }
	found := rope.find_chunk[Point](p, .left)
	return found.start.len + rope.owner.get().chunks[found.index].point_to_offset(p.sub(&found.start.lines))
}

pub fn (rope &Rope) point_to_offset_utf16(p Point) OffsetUtf16 {
	maximum_point := rope.max_point()
	if p.cmp(&maximum_point) >= 0 { return rope.summary().len_utf16 }
	found := rope.find_chunk[Point](p, .left)
	chunk := &rope.owner.get().chunks[found.index]
	local := chunk.offset_to_utf16(chunk.point_to_offset(p.sub(&found.start.lines)))
	return found.start.len_utf16.add(&local)
}

pub fn (rope &Rope) point_to_point_utf16(p Point) PointUtf16 {
	maximum_point := rope.max_point()
	if p.cmp(&maximum_point) >= 0 { return rope.max_point_utf16() }
	found := rope.find_chunk[Point](p, .left)
	chunk := &rope.owner.get().chunks[found.index]
	local := chunk.offset_to_point_utf16(chunk.point_to_offset(p.sub(&found.start.lines)))
	return found.start.lines_utf16().add(&local)
}

pub fn (rope &Rope) point_utf16_to_point(p PointUtf16) Point {
	maximum_point := rope.max_point_utf16()
	if p.cmp(&maximum_point) >= 0 { return rope.max_point() }
	found := rope.find_chunk[PointUtf16](p, .left)
	chunk := &rope.owner.get().chunks[found.index]
	start_point := found.start.lines_utf16()
	local := chunk.offset_to_point(chunk.utf16_point_to_offset(p.sub(&start_point), false))
	return found.start.lines.add(&local)
}

pub fn (rope &Rope) point_utf16_to_offset(p PointUtf16) int {
	return rope.point_utf16_to_offset_impl(p, false)
}

pub fn (rope &Rope) point_utf16_to_offset_utf16(p PointUtf16) OffsetUtf16 {
	return rope.point_utf16_to_offset_utf16_impl(p, false)
}

pub fn (rope &Rope) unclipped_point_utf16_to_offset(p UnclippedPointUtf16) int {
	return rope.point_utf16_to_offset_impl(p.point, true)
}

fn (rope &Rope) point_utf16_to_offset_impl(p PointUtf16, clip bool) int {
	maximum_point := rope.max_point_utf16()
	if p.cmp(&maximum_point) >= 0 { return rope.len() }
	found := rope.find_chunk[PointUtf16](p, .left)
	start_point := found.start.lines_utf16()
	return found.start.len + rope.owner.get().chunks[found.index].utf16_point_to_offset(p.sub(&start_point), clip)
}

fn (rope &Rope) point_utf16_to_offset_utf16_impl(p PointUtf16, clip bool) OffsetUtf16 {
	maximum_point := rope.max_point_utf16()
	if p.cmp(&maximum_point) >= 0 { return rope.summary().len_utf16 }
	found := rope.find_chunk[PointUtf16](p, .left)
	chunk := &rope.owner.get().chunks[found.index]
	start_point := found.start.lines_utf16()
	local := chunk.offset_to_utf16(chunk.utf16_point_to_offset(p.sub(&start_point), clip))
	return found.start.len_utf16.add(&local)
}

pub fn (rope &Rope) unclipped_point_utf16_to_point(p UnclippedPointUtf16) Point {
	maximum_point := rope.max_point_utf16()
	if p.point.cmp(&maximum_point) >= 0 { return rope.max_point() }
	found := rope.find_chunk[PointUtf16](p.point, .left)
	chunk := &rope.owner.get().chunks[found.index]
	start_point := found.start.lines_utf16()
	local := chunk.offset_to_point(chunk.utf16_point_to_offset(p.point.sub(&start_point), true))
	return found.start.lines.add(&local)
}

pub fn (rope &Rope) clip_offset(offset int, bias Bias) int {
	return if bias == .left {
		rope.floor_char_boundary(offset)
	} else {
		rope.ceil_char_boundary(offset)
	}
}

pub fn (rope &Rope) clip_offset_utf16(offset OffsetUtf16, bias Bias) OffsetUtf16 {
	assert offset.value >= 0
	found := rope.find_chunk[OffsetUtf16](offset, .right)
	if found.index >= rope.owner.get().chunks.len { return rope.summary().len_utf16 }
	local := rope.owner.get().chunks[found.index].clip_utf16(OffsetUtf16{offset.value - found.start.len_utf16.value}, bias)
	return found.start.len_utf16.add(&local)
}

pub fn (rope &Rope) clip_point(p Point, bias Bias) Point {
	found := rope.find_chunk[Point](p, .right)
	if found.index >= rope.owner.get().chunks.len { return rope.max_point() }
	local := rope.owner.get().chunks[found.index].clip_point(p.sub(&found.start.lines), bias)
	return found.start.lines.add(&local)
}

pub fn (rope &Rope) clip_point_utf16(p UnclippedPointUtf16, bias Bias) PointUtf16 {
	found := rope.find_chunk[PointUtf16](p.point, .right)
	if found.index >= rope.owner.get().chunks.len { return rope.max_point_utf16() }
	start_point := found.start.lines_utf16()
	local := rope.owner.get().chunks[found.index].clip_point_utf16(p.point.sub(&start_point), bias)
	return found.start.lines_utf16().add(&local)
}

pub fn (rope &Rope) line_len(row u32) u32 {
	return rope.clip_point(Point{row, ~u32(0)}, .left).column
}
