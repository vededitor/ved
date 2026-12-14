// SPDX-License-Identifier: MPL-2.0
// Modified V translation of nucleo-matcher 0.3.1 src/matrix.rs.
//
// The crate carves one zeroed heap slab into typed slices with
// `std::alloc::Layout`. The V version keeps separate reusable arrays in
// `MatrixSlab` and addresses them with offsets, but computes the crate's
// layout size so that it rejects (and falls back to greedy matching for)
// exactly the same haystack/needle sizes.
module nucleomatcher

const max_matrix_size = 100 * 1024 // 100*1024 = 100KB

// these two aren't hard maxima, instead we simply allow whatever will fit into memory
const max_haystack_len = 2048 // 64KB
const max_needle_len = 2048 // 64KB

// size_of::<ScoreCell>(), asserted to be 8 by the crate (`repr(align(8))`)
const score_cell_size = 8

// size_of::<MatcherData>(): [char; 2048] + [u8; 2048] + [u16; 2048] +
// [ScoreCell; 2048] + [u8; 100KB]. Every field is a multiple of 8 bytes, so
// there is no padding regardless of field order.
const matcher_data_size = 4 * max_haystack_len + max_haystack_len + 2 * max_needle_len +
	score_cell_size * max_haystack_len + max_matrix_size

@[inline]
fn align_up(offset i64, align i64) i64 {
	return (offset + align - 1) / align * align
}

// matrix_layout_size returns `MatrixLayout::<C>::new(haystack_len, needle_len).layout.size()`.
// `char_size` is `size_of::<C>()`: 1 for AsciiChar and 4 for char (whose
// alignment equals its size). `Layout::extend` adds no trailing padding.
fn matrix_layout_size(haystack_len int, needle_len int, char_size int) i64 {
	h := i64(haystack_len)
	n := i64(needle_len)
	mut size := h * char_size // haystack
	size += h // bonus
	size = align_up(size, 2) + 2 * n // row offsets
	size = align_up(size, score_cell_size) + score_cell_size * (h + 1 - n) // score cells
	size += (h + 1 - n) * n // matrix cells
	return size
}

// make this act like a u64
struct ScoreCell {
	score             u16
	consecutive_bonus u8
	matched           bool
}

// MatrixCell (a `u8` in the crate) stores two bits: bit 0 is set when the
// optimal path through the p matrix came from a match, bit 1 likewise for the
// m matrix.
@[inline]
fn matrix_cell_value(p_match bool, m_match bool) u8 {
	return u8(p_match) | (u8(m_match) << 1)
}

@[inline]
fn matrix_cell_get(cell u8, m_matrix bool) bool {
	mask := u8(m_matrix) + 1
	return (cell & mask) != 0
}

// MatrixSlab is the reusable scratch memory of a `Matcher` together with the
// crate's `MatcherDataView` (the slices handed out by `alloc`).
struct MatrixSlab {
mut:
	// the (normalized) copy of the matched haystack range
	haystack []rune
	// whether the copied haystack holds AsciiChar (true) or char values
	ascii bool
	// stored as a separate array instead of struct
	// to avoid padding since char is too large and u8 too small :/
	bonus        []u8
	row_offs     []u16
	current_row  []ScoreCell
	matrix_cells []u8
	// logical lengths of the view returned by the last `alloc`
	haystack_len int
	needle_len   int
	// current_row.len() in the crate
	width int
}

fn MatrixSlab.new() MatrixSlab {
	return MatrixSlab{
		haystack:     []rune{len: max_haystack_len}
		bonus:        []u8{len: max_haystack_len}
		row_offs:     []u16{len: max_needle_len}
		current_row:  []ScoreCell{len: max_haystack_len}
		matrix_cells: []u8{len: max_matrix_size}
	}
}

// alloc prepares a view for matching `haystack[start..end]` against a needle
// of `needle_len` characters. It returns false where the crate returns `None`.
fn (mut slab MatrixSlab) alloc(haystack &Utf32Str, start int, end int, needle_len int) bool {
	h := end - start
	cells := i64(h) * i64(needle_len)
	if cells > max_matrix_size || h > 0xffff || needle_len > max_needle_len {
		// ensures that scores never overflow
		return false
	}
	assert h >= needle_len
	char_size := if haystack.kind == .ascii { 1 } else { 4 }
	if matrix_layout_size(h, needle_len, char_size) > matcher_data_size {
		return false
	}
	width := h + 1 - needle_len
	if slab.haystack.len < h {
		slab.haystack = []rune{len: h}
	}
	if slab.bonus.len < h {
		slab.bonus = []u8{len: h}
	}
	if slab.row_offs.len < needle_len {
		slab.row_offs = []u16{len: needle_len}
	}
	if slab.current_row.len < width {
		slab.current_row = []ScoreCell{len: width}
	}
	if slab.matrix_cells.len < width * needle_len {
		slab.matrix_cells = []u8{len: width * needle_len}
	}
	slab.ascii = haystack.kind == .ascii
	slab.haystack_len = h
	slab.needle_len = needle_len
	slab.width = width
	for i in 0 .. h {
		slab.haystack[i] = haystack.at(start + i)
	}
	return true
}

@[inline]
fn (slab &MatrixSlab) char_class_and_normalize(i int, config &Config) (rune, CharClass) {
	if slab.ascii {
		c, class := ascii_char_class_and_normalize(u8(slab.haystack[i]), config)
		return rune(c), class
	}
	return char_class_and_normalize(slab.haystack[i], config)
}
