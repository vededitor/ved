// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/editor/src/display_map/tab_map.rs at Zed 1ee5d079.
module tabmap

import sync.arc

pub const max_expansion_column = u32(256)
pub const max_row_scan_chunks = 8
// Handles a tab width <= 128.
const spaces = '                                                                                                                                '
pub const max_tabs = u32(128)

pub enum Bias {
	left
	right
}

pub struct Point {
pub mut:
	row    u32
	column u32
}

pub fn (point Point) add(other Point) Point {
	return Point{ row: point.row + other.row, column: if other.row == 0 {
		point.column + other.column
	} else {
		other.column
	} }
}

pub fn (point Point) subtract(other Point) Point {
	assert point.row >= other.row
	return Point{ row: point.row - other.row, column: if point.row == other.row {
		point.column - other.column
	} else {
		point.column
	} }
}

pub fn before(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

pub fn minimum(a Point, b Point) Point { return if before(a, b) { a } else { b } }

pub struct TabPoint {
pub:
	point Point
}

pub fn TabPoint.new(row u32, column u32) TabPoint {
	return TabPoint{ point: Point{ row: row, column: column } }
}

pub fn TabPoint.zero() TabPoint { return TabPoint{} }

pub fn TabPoint.from(point Point) TabPoint { return TabPoint{ point: point } }

pub fn (point TabPoint) row() u32 { return point.point.row }

pub fn (point TabPoint) column() u32 { return point.point.column }

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct TabRange {
pub:
	start TabPoint
	end   TabPoint
}

pub struct OffsetRange {
pub mut:
	start int
	end   int
}

pub struct FoldEdit {
pub mut:
	old OffsetRange
	new OffsetRange
}

pub struct TabEdit {
pub:
	old TabRange
	new TabRange
}

pub struct TextSummary {
pub mut:
	lines             Point
	first_line_chars  u32
	last_line_chars   u32
	longest_row       u32
	longest_row_chars u32
}

// A portable representation of the source's u128 byte masks. The two u64
// halves preserve 128-byte chunk boundaries and inclusive character ranges.
pub struct Bitmap {
pub mut:
	lo u64
	hi u64
}

fn (mask Bitmap) has(index int) bool {
	if index < 0 || index >= 128 { return false }
	return if index < 64 {
		mask.lo & (u64(1) << index) != 0
	} else {
		mask.hi & (u64(1) << (index - 64)) != 0
	}
}

fn (mut mask Bitmap) set(index int) {
	if index < 64 { mask.lo |= u64(1) << index } else { mask.hi |= u64(1) << (index - 64) }
}

fn (mask Bitmap) any() bool { return mask.lo != 0 || mask.hi != 0 }

fn (mask Bitmap) trailing() int {
	for i in 0 .. 128 { if mask.has(i) { return i } }
	return 128
}

fn (mask Bitmap) last() int {
	for i := 127; i >= 0; i-- { if mask.has(i) { return i } }
	return -1
}

fn (mask Bitmap) count() u32 {
	mut count := u32(0)
	for i in 0 .. 128 { if mask.has(i) { count++ } }
	return count
}

fn (mask Bitmap) range_mask(start int, end int) Bitmap {
	mut out := Bitmap{}
	for i in start .. int_min(end, 128) { if mask.has(i) { out.set(i) } }
	return out
}

fn (mask Bitmap) shift_right(shift int) Bitmap {
	mut out := Bitmap{}
	for i in 0 .. 128 { if mask.has(i + shift) { out.set(i) } }
	return out
}

fn (mask Bitmap) clear_first() Bitmap {
	first := mask.trailing()
	mut out := mask
	if first < 64 {
		out.lo &= ~(u64(1) << first)
	} else if first < 128 {
		out.hi &= ~(u64(1) << (first - 64))
	}
	return out
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn min_u32(a u32, b u32) u32 { return if a < b { a } else { b } }

fn saturating_sub(a u32, b u32) u32 { return if a >= b { a - b } else { 0 } }

pub struct Chunk implements Owned, IClone, Drop {
pub mut:
	text     string
	is_tab   bool
	chars    Bitmap
	tabs     Bitmap
	newlines Bitmap
	style    u64
}

fn make_chunk(text &string, style u64) Chunk {
	mut chars := Bitmap{}
	mut tabs := Bitmap{}
	mut newlines := Bitmap{}
	for i, b in *text {
		if b & 0xc0 != 0x80 { chars.set(i) }
		if b == `\t` { tabs.set(i) }
		if b == `\n` { newlines.set(i) }
	}
	return Chunk{ text: text.clone(), chars: chars, tabs: tabs, newlines: newlines, style: style }
}

pub enum StyleKind {
	syntax
	diagnostic
	highlight
}

pub struct StyleRun {
pub:
	start int
	end   int
	style u64
	kind  StyleKind
}

pub struct LanguageAwareStyling {
pub:
	tree_sitter bool
	diagnostics bool
}

pub struct Highlights implements IClone {
pub:
	ranges []StyleRun
}

@[params]
pub struct ChunkOptions implements IClone {
pub:
	language_aware LanguageAwareStyling = LanguageAwareStyling{ tree_sitter: true, diagnostics: true }
	highlights     Highlights
}

pub struct MultiBufferSnapshot implements IClone {
pub:
	text    string
	version u64
}

pub enum Conversion {
	buffer_to_fold
	fold_to_buffer
}

pub struct FoldStorage implements Owned {
pub:
	text    string
	styles  []StyleRun
	buffer  MultiBufferSnapshot
	state   string
	convert fn (&string, Conversion, Point, Bias) !Point = missing_conversion
}

pub struct FoldSnapshot implements IClone {
pub:
	storage arc.Arc[FoldStorage]
	version u64
}

fn missing_conversion(_ &string, _ Conversion, _ Point, _ Bias) !Point {
	return error('tabmap fold/inlay coordinate adapter is not connected')
}

// The caller supplies the already folded text and the missing fold/inlay
// coordinate service. The immutable storage has real shared Arc ownership.
pub fn new_fold_snapshot(text string, version u64, styles []StyleRun, buffer MultiBufferSnapshot, state string, convert fn (&string, Conversion, Point, Bias) !Point) FoldSnapshot {
	return FoldSnapshot{ storage: arc.new(FoldStorage{ text: text, styles: styles, buffer: buffer, state: state, convert: convert }), version: version }
}

pub fn plain_text_snapshot(text string, version u64) FoldSnapshot {
	buffer := MultiBufferSnapshot{ text: text.clone(), version: version }
	return new_fold_snapshot(text, version, []StyleRun{}, buffer, '', fn (_ &string, _ Conversion, point Point, _ Bias) !Point {
		return point
	})
}

pub fn (snapshot &FoldSnapshot) len() int { return snapshot.storage.get().text.len }

pub fn (snapshot &FoldSnapshot) max_point() Point {
	text := &snapshot.storage.get().text
	mut point := Point{}
	for b in *text {
		if b == `\n` {
			point.row++
			point.column = 0
		} else {
			point.column++
		}
	}
	return point
}

pub fn (snapshot &FoldSnapshot) to_offset(point Point) int {
	text := &snapshot.storage.get().text
	mut row := u32(0)
	mut start := 0
	for i, b in *text {
		if row == point.row { break }
		if b == `\n` {
			row++
			start = i + 1
		}
	}
	if row < point.row { return text.len }
	return int_min(start + int(point.column), text.len)
}

pub fn (snapshot &FoldSnapshot) to_point(offset int) Point {
	text := &snapshot.storage.get().text
	mut point := Point{}
	for b in text[..int_min(offset, text.len)] {
		if b == `\n` {
			point.row++
			point.column = 0
		} else {
			point.column++
		}
	}
	return point
}

pub fn (snapshot &FoldSnapshot) line_len(row u32) u32 {
	text := &snapshot.storage.get().text
	start := snapshot.to_offset(Point{ row: row })
	mut len := u32(0)
	for b in text[start..] {
		if b == `\n` { break }
		len++
	}
	return len
}

pub fn (snapshot &FoldSnapshot) clip_point(point Point, bias Bias) Point {
	max := snapshot.max_point()
	row := min_u32(point.row, max.row)
	mut column := min_u32(point.column, snapshot.line_len(row))
	text := &snapshot.storage.get().text
	start := snapshot.to_offset(Point{ row: row })
	for start + int(column) < text.len && (*text)[start + int(column)] & 0xc0 == 0x80 {
		if bias == .left { column-- } else { column++ }
	}
	return Point{ row: row, column: column }
}

pub fn (snapshot &FoldSnapshot) convert(kind Conversion, point Point, bias Bias) Point {
	storage := snapshot.storage.get()
	return storage.convert(&storage.state, kind, point, bias) or { panic(err) }
}

pub struct FoldChunks implements IClone {
	snapshot FoldSnapshot
	options  ChunkOptions
mut:
	position int
	end      int
}

pub fn (snapshot &FoldSnapshot) chunks(range OffsetRange, options ChunkOptions) FoldChunks {
	return FoldChunks{ snapshot: snapshot.clone(), options: options, position: range.start, end: int_min(range.end, snapshot.len()) }
}

pub fn (snapshot &FoldSnapshot) chunks_at(point Point) FoldChunks {
	return snapshot.chunks(OffsetRange{ start: snapshot.to_offset(point), end: snapshot.len() })
}

pub fn (mut chunks FoldChunks) seek(range OffsetRange) {
	chunks.position = range.start
	chunks.end = int_min(range.end, chunks.snapshot.len())
}

pub fn (mut chunks FoldChunks) next() ?Chunk {
	if chunks.position >= chunks.end { return none }
	storage := chunks.snapshot.storage.get()
	start := chunks.position
	mut end := int_min(start + 128, chunks.end)
	mut style := u64(0)
	for run in storage.styles {
		if run.kind == .syntax && !chunks.options.language_aware.tree_sitter { continue }
		if run.kind == .diagnostic && !chunks.options.language_aware.diagnostics { continue }
		if start >= run.start && start < run.end {
			style = run.style
			end = int_min(end, run.end)
			break
		}
		if run.start > start {
			end = int_min(end, run.start)
			break
		}
	}
	for run in chunks.options.highlights.ranges {
		if start >= run.start && start < run.end {
			style = run.style
			end = int_min(end, run.end)
		} else if run.start > start {
			end = int_min(end, run.start)
		}
	}
	for end < storage.text.len && end > start && storage.text[end] & 0xc0 == 0x80 { end-- }
	if end == start { end = int_min(start + 128, chunks.end) }
	chunks.position = end
	return make_chunk(&storage.text[start..end], style)
}

pub struct TabSnapshot implements IClone {
pub:
	fold_snapshot        FoldSnapshot
	tab_size             u32
	max_expansion_column u32 = max_expansion_column
	version              u64
}

// Keeps track of hard tabs in a text buffer; see display_map documentation.
pub struct TabMap {
pub mut:
	snapshot TabSnapshot
}

pub struct SyncResult {
pub:
	snapshot TabSnapshot
	edits    []TabEdit
}

// Returned chunks own their text because the current compiler does not yet
// reject every borrowed aggregate escaping its source. Text views still borrow.
pub fn (chunk &'a Chunk) text_view['a]() &'a string { return &chunk.text }

pub fn (mut chunk Chunk) drop() {
	unsafe { chunk.text.free() }
}
