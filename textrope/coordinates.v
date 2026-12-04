// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete projections of the sibling rope point/offset types.
module textrope

pub enum Bias {
	left
	right
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct OffsetUtf16 implements Copy {
pub mut:
	value int
}

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub struct PointUtf16 implements Copy {
pub mut:
	row    u32
	column u32
}

pub struct UnclippedPointUtf16 implements Copy {
pub:
	point PointUtf16
}

pub fn point(row u32, column u32) Point { return Point{row, column} }

pub fn point_utf16(row u32, column u32) PointUtf16 { return PointUtf16{row, column} }

pub fn offset_utf16(value int) OffsetUtf16 {
	assert value >= 0
	return OffsetUtf16{value}
}

pub fn (p &Point) cmp(other &Point) int {
	return if p.row < other.row {
		-1
	} else if p.row > other.row {
		1
	} else if p.column < other.column {
		-1
	} else if p.column > other.column {
		1
	} else {
		0
	}
}

pub fn (p &PointUtf16) cmp(other &PointUtf16) int {
	return if p.row < other.row {
		-1
	} else if p.row > other.row {
		1
	} else if p.column < other.column {
		-1
	} else if p.column > other.column {
		1
	} else {
		0
	}
}

pub fn (p &OffsetUtf16) cmp(other &OffsetUtf16) int {
	return if p.value < other.value {
		-1
	} else if p.value > other.value {
		1
	} else {
		0
	}
}

pub fn (mut p Point) add_assign(other &Point) {
	if other.row == 0 {
		p.column += other.column
	} else {
		p.row += other.row
		p.column = other.column
	}
}

pub fn (mut p PointUtf16) add_assign(other &PointUtf16) {
	if other.row == 0 {
		p.column += other.column
	} else {
		p.row += other.row
		p.column = other.column
	}
}

pub fn (mut p OffsetUtf16) add_assign(other &OffsetUtf16) { p.value += other.value }

pub fn (p &Point) add(other &Point) Point {
	mut result := *p
	result.add_assign(other)
	return result
}

pub fn (p &PointUtf16) add(other &PointUtf16) PointUtf16 {
	mut result := *p
	result.add_assign(other)
	return result
}

pub fn (p &OffsetUtf16) add(other &OffsetUtf16) OffsetUtf16 {
	return OffsetUtf16{p.value + other.value}
}

pub fn (p &Point) sub(other &Point) Point {
	assert p.cmp(other) >= 0
	return if p.row == other.row {
		Point{0, p.column - other.column}
	} else {
		Point{p.row - other.row, p.column}
	}
}

pub fn (p &PointUtf16) sub(other &PointUtf16) PointUtf16 {
	assert p.cmp(other) >= 0
	return if p.row == other.row {
		PointUtf16{0, p.column - other.column}
	} else {
		PointUtf16{p.row - other.row, p.column}
	}
}

pub fn (p &OffsetUtf16) sub(other &OffsetUtf16) OffsetUtf16 {
	assert p.value >= other.value
	return OffsetUtf16{p.value - other.value}
}

fn minimum(a int, b int) int { return if a < b { a } else { b } }

fn maximum(a int, b int) int { return if a > b { a } else { b } }

fn clamp(value int, low int, high int) int {
	assert low <= high
	return minimum(maximum(value, low), high)
}
