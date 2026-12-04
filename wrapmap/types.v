// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/display_map/wrap_map.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module wrapmap

import sync.arc

pub const wrap_yield_row_interval = 100
pub const max_indent = u32(256)

pub enum Bias {
	left
	right
}

pub enum SoftWrapIndent {
	none
	same
	extra_one
	extra_two
}

pub enum IndentKind {
	no_indent
	same_indent
	extra_columns
}

pub struct IndentAdjustment implements Copy {
pub:
	kind    IndentKind
	columns u32
}

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub fn (p Point) add(q Point) Point {
	return Point{ row: p.row + q.row, column: if q.row == 0 {
		p.column + q.column
	} else {
		q.column
	} }
}

pub fn (p Point) sub(q Point) Point {
	assert !point_before(p, q)
	return Point{ row: p.row - q.row, column: if p.row == q.row {
		p.column - q.column
	} else {
		p.column
	} }
}

pub fn point_before(p Point, q Point) bool {
	return p.row < q.row || (p.row == q.row && p.column < q.column)
}

fn point_min(p Point, q Point) Point { return if point_before(p, q) { p } else { q } }

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct TabEdit implements Copy {
pub:
	old PointRange
	new PointRange
}

pub struct RowRange implements Copy {
pub mut:
	start u32
	end   u32
}

pub struct WrapEdit implements Copy {
pub mut:
	old RowRange
	new RowRange
}

pub struct WrapPoint implements Copy {
pub mut:
	point Point
}

pub fn WrapPoint.new(row u32, column u32) WrapPoint {
	return WrapPoint{ point: Point{ row: row, column: column } }
}

pub fn (p WrapPoint) row() u32 { return p.point.row }

pub fn (p WrapPoint) column() u32 { return p.point.column }

pub fn (mut p WrapPoint) row_mut() &u32 { return &p.point.row }

pub fn (mut p WrapPoint) column_mut() &u32 { return &p.point.column }

pub fn WrapPoint.zero() WrapPoint { return WrapPoint{} }

pub fn (mut p WrapPoint) add_summary(s &TransformSummary) { p.point = p.point.add(s.output.lines) }

pub fn tab_point_zero() Point { return Point{} }

pub fn tab_point_add_summary(mut p Point, s &TransformSummary) { p = p.add(s.input.lines) }

pub fn tab_point_compare(p Point, s &TransformSummary) int {
	return if p == s.input.lines {
		0
	} else if point_before(p, s.input.lines) {
		-1
	} else {
		1
	}
}

pub struct TextSummary implements Copy {
pub mut:
	lines             Point
	first_line_chars  u32
	last_line_chars   u32
	longest_row       u32
	longest_row_chars u32
}

pub fn summary_from(text &string) TextSummary {
	mut s := TextSummary{}
	mut row := u32(0)
	mut chars := u32(0)
	mut bytes := u32(0)
	for ch in text.runes() {
		if ch == `\n` {
			if row == 0 { s.first_line_chars = chars }
			if chars > s.longest_row_chars {
				s.longest_row = row
				s.longest_row_chars = chars
			}
			row++
			chars = 0
			bytes = 0
		} else {
			chars++
			bytes += rune_width(ch)
		}
	}
	if row == 0 { s.first_line_chars = chars }
	if chars > s.longest_row_chars {
		s.longest_row = row
		s.longest_row_chars = chars
	}
	s.last_line_chars = chars
	s.lines = Point{ row: row, column: bytes }
	return s
}

pub fn (mut s TextSummary) add(other TextSummary) {
	joined := s.last_line_chars + other.first_line_chars
	if joined > s.longest_row_chars {
		s.longest_row = s.lines.row
		s.longest_row_chars = joined
	}
	if other.longest_row_chars > s.longest_row_chars {
		s.longest_row = s.lines.row + other.longest_row
		s.longest_row_chars = other.longest_row_chars
	}
	if s.lines.row == 0 { s.first_line_chars += other.first_line_chars }
	s.last_line_chars = if other.lines.row == 0 {
		s.last_line_chars + other.first_line_chars
	} else {
		other.last_line_chars
	}
	s.lines = s.lines.add(other.lines)
}

fn rune_width(ch rune) u32 {
	return if ch < 0x80 {
		1
	} else if ch < 0x800 {
		2
	} else if ch < 0x10000 {
		3
	} else {
		4
	}
}

fn min_u32(a u32, b u32) u32 { return if a < b { a } else { b } }

fn max_u32(a u32, b u32) u32 { return if a > b { a } else { b } }

fn saturating_sub(a u32, b u32) u32 { return if a > b { a - b } else { 0 } }

pub struct Bitmap implements Copy {
pub mut:
	lo u64
	hi u64
}

fn (b Bitmap) has(i int) bool {
	if i < 0 || i >= 128 { return false }
	return if i < 64 { b.lo & (u64(1) << i) != 0 } else { b.hi & (u64(1) << (i - 64)) != 0 }
}

fn (mut b Bitmap) set(i int) {
	if i >= 0 && i < 64 {
		b.lo |= u64(1) << i
	} else if i < 128 {
		b.hi |= u64(1) << (i - 64)
	}
}

fn (b Bitmap) prefix(n int) Bitmap {
	mut result := Bitmap{}
	for i in 0 .. 128 { if i < n && b.has(i) { result.set(i) } }
	return result
}

fn (b Bitmap) shift(n int) Bitmap {
	mut result := Bitmap{}
	for i in 0 .. 128 { if b.has(i + n) { result.set(i) } }
	return result
}

pub struct NativeResource implements Owned, Drop {
pub:
	handle  u64
	label   string
	release fn (&NativeResource) = no_release
}

fn no_release(_ &NativeResource) {}

@[markused]
pub fn (mut r NativeResource) drop() {
	r.release(&r)
	unsafe { r.label.free() }
}

pub struct Chunk implements Owned, IClone {
pub mut:
	text     string
	chars    Bitmap
	tabs     Bitmap
	newlines Bitmap
	is_tab   bool
	// The host retains complete styling/renderer metadata behind this real owner.
	metadata           arc.Arc[NativeResource] = arc.new(NativeResource{})
	has_measured_width bool
	measured_width     f32
}

pub fn plain_chunk(text string) Chunk {
	mut chars := Bitmap{}
	mut tabs := Bitmap{}
	mut newlines := Bitmap{}
	for i, b in text {
		if b & 0xc0 != 0x80 { chars.set(i) }
		if b == `\t` { tabs.set(i) }
		if b == `\n` { newlines.set(i) }
	}
	return Chunk{ text: text, chars: chars, tabs: tabs, newlines: newlines }
}

fn (c &Chunk) with_text(text string, start int, end int) Chunk {
	return Chunk{ text: text, chars: c.chars.shift(start).prefix(end - start), tabs: c.tabs.shift(start).prefix(end - start), newlines: c.newlines.shift(start).prefix(end - start), is_tab: c.is_tab, metadata: c.metadata.clone(), has_measured_width: c.has_measured_width, measured_width: c.measured_width }
}

pub struct RowInfo implements Copy {
pub:
	has_buffer_id          bool
	buffer_id              u64
	has_buffer_row         bool
	buffer_row             u32
	has_multibuffer_row    bool
	multibuffer_row        u32
	diff_status            u64
	has_expand_info        bool
	expand_info            u64
	has_wrapped_buffer_row bool
	wrapped_buffer_row     u32
}

pub struct ChunkOptions implements IClone {
pub:
	syntax      bool
	diagnostics bool
	highlights  []u64
}

pub enum CoordinateConversion {
	to_buffer
	from_buffer
}

pub struct TabData implements Owned {
pub:
	text         string
	rows         []RowInfo
	chunks       []Chunk
	resource     arc.Arc[NativeResource] = arc.new(NativeResource{})
	convert      fn (&NativeResource, CoordinateConversion, Point, Bias) !Point = missing_convert
	clip_point   fn (&NativeResource, Point, Bias) !Point                       = missing_clip
	style_chunks fn (&NativeResource, []Chunk, ChunkOptions) ![]Chunk           = missing_styles
}

pub struct TabSnapshot implements Owned, IClone, Drop {
pub:
	version  u64
	tab_size u32 = 4
mut:
	data arc.Arc[TabData]
}

pub fn tab_snapshot(data TabData, version u64, tab_size u32) TabSnapshot {
	assert tab_size > 0
	return TabSnapshot{ data: arc.new(data), version: version, tab_size: tab_size }
}

pub fn (s &TabSnapshot) clone() TabSnapshot {
	return TabSnapshot{ data: s.data.clone(), version: s.version, tab_size: s.tab_size }
}

@[markused]
pub fn (mut s TabSnapshot) drop() { s.data.drop() }

pub fn (s &'a TabSnapshot) text['a]() &'a string { return &s.data.get().text }

pub fn (s &TabSnapshot) max_point() Point { return summary_from(s.text()).lines }

pub fn (s &TabSnapshot) text_summary() TextSummary { return summary_from(s.text()) }

fn (s &TabSnapshot) offset(point Point) int {
	text := s.text()
	mut at := Point{}
	for i, b in *text {
		if !point_before(at, point) { return i }
		if b == `\n` {
			at.row++
			at.column = 0
		} else {
			at.column++
		}
	}
	return text.len
}

fn (s &TabSnapshot) range_summary(range PointRange) TextSummary {
	a := s.offset(range.start)
	b := s.offset(range.end)
	text := s.text()
	return summary_from(&text[a..b])
}

fn (s &TabSnapshot) line_len(row u32) u32 {
	text := s.text()
	start := s.offset(Point{ row: row })
	mut n := u32(0)
	for i in start .. text.len {
		if (*text)[i] == `\n` { break }
		n++
	}
	return n
}

fn (s &TabSnapshot) clip(point Point, bias Bias) !Point {
	d := s.data.get()
	return d.clip_point(d.resource.get(), point, bias)
}

fn (s &TabSnapshot) rows(row u32) []RowInfo {
	data := s.data.get()
	assert int(row) < data.rows.len
	return data.rows[int(row)..].clone()
}

fn (s &TabSnapshot) chunks(range PointRange, options ChunkOptions) ![]Chunk {
	start := s.offset(range.start)
	end := s.offset(range.end)
	mut offset := 0
	mut chunks := []Chunk{}
	data := s.data.get()
	for index in 0 .. data.chunks.len {
		c := &data.chunks[index]
		next := offset + c.text.len
		if next > start && offset < end {
			a := if start > offset { start - offset } else { 0 }
			b := if end < next { end - offset } else { c.text.len }
			chunks << c.with_text(c.text[a..b].clone(), a, b)
		}
		offset = next
	}
	return data.style_chunks(data.resource.get(), chunks, options)
}

fn missing_convert(_ &NativeResource, _ CoordinateConversion, _ Point, _ Bias) !Point {
	return error('wrapmap: connect tab/fold/buffer coordinate conversion')
}

fn missing_styles(_ &NativeResource, _ []Chunk, _ ChunkOptions) ![]Chunk {
	return error('wrapmap: connect TabSnapshot chunk styling')
}

fn missing_clip(_ &NativeResource, _ Point, _ Bias) !Point {
	return error('wrapmap: connect TabSnapshot.clip_point')
}
