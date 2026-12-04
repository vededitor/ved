// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

import math.bits

pub const min_base = 64
pub const max_base = 128
pub const mask_bits = 128

// Two limbs preserve the production u128 bitmap, including unbounded shifts.
pub struct Bitmap implements Copy {
pub:
	low  u64
	high u64
}

pub fn (value Bitmap) shl(shift u32) Bitmap {
	if shift == 0 { return value }
	if shift >= 128 { return Bitmap{} }
	if shift >= 64 { return Bitmap{ high: value.low << (shift - 64) } }
	return Bitmap{ low: value.low << shift, high: (value.high << shift) | (value.low >> (64 - shift)) }
}

pub fn (value Bitmap) shr(shift u32) Bitmap {
	if shift == 0 { return value }
	if shift >= 128 { return Bitmap{} }
	if shift >= 64 { return Bitmap{ low: value.high >> (shift - 64) } }
	return Bitmap{ low: (value.low >> shift) | (value.high << (64 - shift)), high: value.high >> shift }
}

pub fn (value Bitmap) and_bits(other Bitmap) Bitmap {
	return Bitmap{ low: value.low & other.low, high: value.high & other.high }
}

pub fn (value Bitmap) or_bits(other Bitmap) Bitmap {
	return Bitmap{ low: value.low | other.low, high: value.high | other.high }
}

pub fn (value Bitmap) xor_bits(other Bitmap) Bitmap {
	return Bitmap{ low: value.low ^ other.low, high: value.high ^ other.high }
}

fn (value Bitmap) invert() Bitmap { return Bitmap{ low: ~value.low, high: ~value.high } }

fn (value Bitmap) subtract_one() Bitmap {
	return Bitmap{
		low:  value.low - u64(1)
		high: value.high - if value.low == 0 {
			u64(1)
		} else {
			u64(0)
		}
	}
}

pub fn (value Bitmap) count_ones() u32 {
	return u32(bits.ones_count_64(value.low) + bits.ones_count_64(value.high))
}

pub fn (value Bitmap) leading_zeros() u32 {
	return if value.high != 0 {
		u32(bits.leading_zeros_64(value.high))
	} else {
		u32(64 + bits.leading_zeros_64(value.low))
	}
}

pub fn (value Bitmap) trailing_zeros() u32 {
	return if value.low != 0 {
		u32(bits.trailing_zeros_64(value.low))
	} else {
		u32(64 + bits.trailing_zeros_64(value.high))
	}
}

pub fn (value Bitmap) bit(index int) bool {
	return index >= 0 && Bitmap{ low: 1 }.shl(u32(index)).and_bits(value) != Bitmap{}
}

fn bitmap_from_bytes(bytes [16]u8) Bitmap {
	mut low := u64(0)
	mut high := u64(0)
	for i in 0 .. 8 {
		low |= u64(bytes[i]) << (i * 8)
		high |= u64(bytes[i + 8]) << (i * 8)
	}
	return Bitmap{ low: low, high: high }
}

fn saturating_shl_mask(offset u32) Bitmap { return Bitmap{ low: 1 }.shl(offset).subtract_one() }

fn saturating_shr_mask(offset u32) Bitmap {
	return Bitmap{ low: ~u64(0), high: ~u64(0) }.shr(offset).invert()
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointUtf16 implements Copy {
pub:
	row    u32
	column u32
}

pub struct OffsetUtf16 implements Copy {
pub:
	value int
}

pub struct Unclipped[T] {
pub:
	value T
}

pub enum Bias {
	left
	right
}

pub struct ByteRange implements Copy {
pub mut:
	start int
	end   int
}

pub struct TextSummary implements Copy {
pub:
	len                 int
	chars               int
	len_utf16           OffsetUtf16
	lines               Point
	first_line_chars    u32
	last_line_chars     u32
	last_line_len_utf16 u32
	longest_row         u32
	longest_row_chars   u32
}

pub struct CharacterCount {
pub mut:
	value int
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub struct Chunk implements Owned, IClone, Drop {
mut:
	char_bits    Bitmap
	utf16_bits   Bitmap
	newline_bits Bitmap
	tab_bits     Bitmap
	text         string
}

// The reference borrows chunk storage. Slicing preserves the source lifetime.
pub struct ChunkSlice['a] implements Copy {
	owner        &'a Chunk
	char_bits    Bitmap
	utf16_bits   Bitmap
	newline_bits Bitmap
	tab_bits     Bitmap
	text         &'a string
}

// A named pair preserves the root loan across both returned view projections.
pub struct SplitResult['a] implements Copy {
	owner      &'a Chunk
	left_part  ChunkSlice['a]
	right_part ChunkSlice['a]
}

pub struct Tabs implements Owned {
mut:
	tab_bits  Bitmap
	char_bits Bitmap
}

pub struct TabPosition implements Copy {
pub:
	byte_offset int
	char_offset int
}
