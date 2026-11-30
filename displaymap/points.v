// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

import sync.stdatomic

__global displaymap_snapshot_sequence u64

fn next_snapshot_id() u64 {
	id := stdatomic.add_u64(&displaymap_snapshot_sequence, 1)
	assert id > 0, 'snapshot identity counter exhausted'
	return id
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }

fn point_cmp(a Point, b Point) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

fn point_in(p Point, r PointRange) bool {
	return point_cmp(p, r.start) >= 0 && point_cmp(p, r.end) < 0
}

fn point_add(a Point, b Point) Point {
	return Point{
		row:    a.row + b.row
		column: if b.row == 0 {
			a.column + b.column
		} else {
			b.column
		}
	}
}

fn point_sub(a Point, b Point) Point {
	return Point{
		row:    a.row - b.row
		column: if a.row == b.row {
			a.column - b.column
		} else {
			a.column
		}
	}
}

fn text_max(text &string) Point { return offset_to_point(text, text.len) }

fn offset_to_point(text &string, off int) Point {
	mut p := Point{}
	for b in (*text)[..min(max(off, 0), text.len)] {
		if b == `\n` {
			p.row++
			p.column = 0
		} else {
			p.column++
		}
	}
	return p
}

fn point_to_offset(text &string, p Point) int {
	mut row := 0
	mut start := 0
	for i, b in *text {
		if row == p.row { break }
		if b == `\n` {
			row++
			start = i + 1
		}
	}
	if row < p.row { return text.len }
	mut end := start
	for end < text.len && (*text)[end] != `\n` { end++ }
	return min(end, start + max(p.column, 0))
}

fn clip_offset(text &string, off int, bias Bias) int {
	mut i := min(max(off, 0), text.len)
	if bias == .left {
		for i > 0 && i < text.len && (*text)[i] & 0xc0 == 0x80 { i-- }
	} else {
		for i < text.len && (*text)[i] & 0xc0 == 0x80 { i++ }
	}
	return i
}

fn text_line_len(text &string, row int) int {
	start := point_to_offset(text, Point{ row: row })
	mut end := start
	for end < text.len && (*text)[end] != `\n` { end++ }
	return end - start
}

fn text_line(text &string, row int) string {
	start := point_to_offset(text, Point{ row: row })
	return (*text)[start..start + text_line_len(text, row)].clone()
}

fn text_clip(text &string, p Point, bias Bias) Point {
	return offset_to_point(text, clip_offset(text, point_to_offset(text, p), bias))
}

fn indent(text &string, row int) LineIndent {
	t := text_line(text, row)
	mut n := 0
	for b in t { if b == ` ` || b == `\t` { n++ } else { break } }
	return LineIndent{ raw_len: n, blank: n == t.len }
}

pub fn display_point_new(row DisplayRow, column int) DisplayPoint {
	return DisplayPoint{ row_value: row.value, column_value: column }
}

pub fn display_point_zero() DisplayPoint { return DisplayPoint{} }

pub fn (p DisplayPoint) is_zero() bool { return p.row_value == 0 && p.column_value == 0 }

pub fn (p DisplayPoint) row() DisplayRow { return DisplayRow{p.row_value} }

pub fn (p DisplayPoint) column() int { return p.column_value }

pub fn (mut p DisplayPoint) row_mut() &int { return &p.row_value }

pub fn (mut p DisplayPoint) column_mut() &int { return &p.column_value }

pub fn (p DisplayPoint) str() string { return 'DisplayPoint(${p.row_value}, ${p.column_value})' }

pub fn (p DisplayPoint) add(other DisplayPoint) DisplayPoint {
	v := point_add(Point{p.row_value, p.column_value}, Point{other.row_value, other.column_value})
	return DisplayPoint{v.row, v.column}
}

pub fn (p DisplayPoint) sub(other DisplayPoint) DisplayPoint {
	v := point_sub(Point{p.row_value, p.column_value}, Point{other.row_value, other.column_value})
	return DisplayPoint{v.row, v.column}
}

pub fn (r DisplayRow) as_display_point() DisplayPoint { return DisplayPoint{ row_value: r.value } }

pub fn (r DisplayRow) add(other DisplayRow) DisplayRow { return DisplayRow{r.value + other.value} }

pub fn (r DisplayRow) add_int(other int) DisplayRow { return DisplayRow{r.value + other} }

pub fn (r DisplayRow) sub(other DisplayRow) DisplayRow { return DisplayRow{r.value - other.value} }

pub fn (r DisplayRow) sub_int(other int) DisplayRow { return DisplayRow{r.value - other} }

pub fn (p DisplayPoint) to_point(s &DisplaySnapshot) Point {
	return display_point_to_point(s, p, .left)
}

pub fn (p DisplayPoint) to_offset(s &DisplaySnapshot, bias Bias) int {
	inlay := display_point_to_inlay_point(s, p, bias)
	buffer := s.pipeline.inlay.backward(&s.pipeline.inlay, inlay, bias)
	return point_to_offset(&s.pipeline.buffer.text, buffer)
}

pub fn (o MultiBufferOffset) to_display_point(s &DisplaySnapshot) DisplayPoint {
	return point_to_display_point(s, offset_to_point(&s.pipeline.buffer.text, o.value), .left)
}

pub fn (o MultiBufferOffsetUtf16) to_display_point(s &DisplaySnapshot) DisplayPoint {
	mut utf16 := 0
	mut bytes := 0
	for r in s.pipeline.buffer.text.runes() {
		if utf16 >= o.value { break }
		utf16 += if r > 0xffff { 2 } else { 1 }
		bytes += r.str().len
	}
	return MultiBufferOffset{bytes}.to_display_point(s)
}

pub fn (p Point) to_display_point(s &DisplaySnapshot) DisplayPoint {
	return point_to_display_point(s, p, .left)
}

pub fn (a Anchor) to_display_point(s &DisplaySnapshot) DisplayPoint {
	return MultiBufferOffset{a.offset}.to_display_point(s)
}

pub fn point_to_display_point(s &DisplaySnapshot, point Point, bias Bias) DisplayPoint {
	inlay := s.pipeline.inlay.forward(&s.pipeline.inlay, point, bias)
	folded := s.pipeline.fold.forward(&s.pipeline.fold, inlay, bias)
	return fold_point_to_display_point(s, folded)
}

pub fn fold_point_to_display_point(s &DisplaySnapshot, point Point) DisplayPoint {
	tab := s.pipeline.tab.forward(&s.pipeline.tab, point, .left)
	wrap := s.pipeline.wrap.forward(&s.pipeline.wrap, tab, .left)
	block := s.pipeline.block.forward(&s.pipeline.block, wrap, .left)
	return DisplayPoint{block.row, block.column}
}

pub fn display_point_to_fold_point(s &DisplaySnapshot, point DisplayPoint, bias Bias) Point {
	wrap := s.pipeline.block.backward(&s.pipeline.block, Point{point.row_value, point.column_value}, bias)
	tab := s.pipeline.wrap.backward(&s.pipeline.wrap, wrap, bias)
	return s.pipeline.tab.backward(&s.pipeline.tab, tab, bias)
}

pub fn display_point_to_inlay_point(s &DisplaySnapshot, point DisplayPoint, bias Bias) Point {
	folded := display_point_to_fold_point(s, point, bias)
	return s.pipeline.fold.backward(&s.pipeline.fold, folded, bias)
}

pub fn display_point_to_point(s &DisplaySnapshot, point DisplayPoint, bias Bias) Point {
	inlay := display_point_to_inlay_point(s, point, bias)
	return s.pipeline.inlay.backward(&s.pipeline.inlay, inlay, bias)
}

pub fn display_point_to_inlay_offset(s &DisplaySnapshot, point DisplayPoint, bias Bias) int {
	return point_to_offset(&s.pipeline.inlay.text, display_point_to_inlay_point(s, point, bias))
}

pub fn display_point_to_anchor(s &DisplaySnapshot, point DisplayPoint, bias Bias) Anchor {
	return Anchor{ offset: point.to_offset(s, bias), bias: bias }
}

pub fn inlay_offset_to_display_point(s &DisplaySnapshot, offset int, bias Bias) DisplayPoint {
	inlay := offset_to_point(&s.pipeline.inlay.text, offset)
	folded := s.pipeline.fold.forward(&s.pipeline.fold, inlay, bias)
	return fold_point_to_display_point(s, folded)
}

pub fn max_point(s &DisplaySnapshot) DisplayPoint {
	p := text_max(&s.pipeline.block.text)
	return DisplayPoint{p.row, p.column}
}

pub fn display_point_converter(s &DisplaySnapshot) DisplayPointConverter {
	return DisplayPointConverter{ display_map_id: s.display_map_id, snapshot_id: s.snapshot_id }
}

pub fn converter_map(mut c DisplayPointConverter, s &DisplaySnapshot, range OffsetRange) []DisplayRange {
	if c.snapshot_id != s.snapshot_id {
		c.snapshot_id = s.snapshot_id
		c.display_map_id = s.display_map_id
		c.inlay_cursor = ProjectionCursor{}
		c.fold_cursor = ProjectionCursor{}
		c.tab_cursor = ProjectionCursor{}
		c.wrap_cursor = ProjectionCursor{}
		c.block_cursor = ProjectionCursor{}
		c.prev_end = none
		c.reset_count++
	}
	if previous := c.prev_end {
		if range.start < previous {
			c.reset_count++
			c.inlay_cursor = ProjectionCursor{}
			c.fold_cursor = ProjectionCursor{}
			c.tab_cursor = ProjectionCursor{}
			c.wrap_cursor = ProjectionCursor{}
			c.block_cursor = ProjectionCursor{}
		}
	}
	c.prev_end = range.end
	// Each sibling cursor retains its seek position. Backward or overlapping
	// input resets all five layers before the next lookup.
	ranges := s.pipeline.inlay.cursor_isomorphic(&s.pipeline.inlay, mut c.inlay_cursor, range)
	mut out := []DisplayRange{}
	for r in ranges {
		out << DisplayRange{converter_inlay_point_to_display_point(mut c, s, r.start), converter_inlay_point_to_display_point(mut c, s, r.end)}
	}
	return out
}

pub fn converter_inlay_point_to_display_point(mut c DisplayPointConverter, s &DisplaySnapshot, point Point) DisplayPoint {
	folded := s.pipeline.fold.cursor_forward(&s.pipeline.fold, mut c.fold_cursor, point, .left)
	tab := s.pipeline.tab.cursor_forward(&s.pipeline.tab, mut c.tab_cursor, folded, .left)
	wrap := s.pipeline.wrap.cursor_forward(&s.pipeline.wrap, mut c.wrap_cursor, tab, .left)
	block := s.pipeline.block.cursor_forward(&s.pipeline.block, mut c.block_cursor, wrap, .left)
	return DisplayPoint{block.row, block.column}
}

fn project_cursor(layer &LayerSnapshot, mut cursor ProjectionCursor, point Point, bias Bias) Point {
	result := layer.forward(layer, point, bias)
	cursor.position = point
	return result
}

fn project_isomorphic_cursor(layer &LayerSnapshot, mut cursor ProjectionCursor, range OffsetRange) []PointRange {
	result := layer.isomorphic(layer, range)
	cursor.index = range.end
	return result
}

pub fn isomorphic_display_point_ranges_for_buffer_range(s &DisplaySnapshot, range OffsetRange) []DisplayRange {
	mut c := display_point_converter(s)
	return converter_map(mut c, s, range)
}

pub fn contiguous_display_point_range_for_buffer_range(s &DisplaySnapshot, range OffsetRange) ?DisplayRange {
	if range.start >= range.end { return none }
	first_end := clip_offset(&s.pipeline.buffer.text, min(range.start + 1, range.end), .right)
	last_start := clip_offset(&s.pipeline.buffer.text, max(range.end - 1, range.start), .left)
	mut c := display_point_converter(s)
	first := converter_map(mut c, s, OffsetRange{range.start, first_end})
	if first.len == 0 { return none }
	if first_end == range.end { return DisplayRange{first[0].start, first.last().end} }
	last := converter_map(mut c, s, OffsetRange{last_start, range.end})
	if last.len == 0 { return none }
	return DisplayRange{first[0].start, last.last().end}
}

pub fn prev_line_boundary(s &DisplaySnapshot, input Point) (Point, DisplayPoint) {
	mut point := input
	for {
		inlay := s.pipeline.inlay.forward(&s.pipeline.inlay, point, .left)
		mut folded := s.pipeline.fold.forward(&s.pipeline.fold, inlay, .left)
		folded.column = 0
		unfolded := s.pipeline.fold.backward(&s.pipeline.fold, folded, .left)
		point = s.pipeline.inlay.backward(&s.pipeline.inlay, unfolded, .left)
		mut display := point_to_display_point(s, point, .left)
		display.column_value = 0
		next := display_point_to_point(s, display, .left)
		if next == point { return point, display }
		point = next
	}
	return Point{}, DisplayPoint{}
}

pub fn next_line_boundary(s &DisplaySnapshot, input Point) (Point, DisplayPoint) {
	mut point := input
	for {
		inlay := s.pipeline.inlay.forward(&s.pipeline.inlay, point, .left)
		mut folded := s.pipeline.fold.forward(&s.pipeline.fold, inlay, .right)
		folded.column = text_line_len(&s.pipeline.fold.text, folded.row)
		unfolded := s.pipeline.fold.backward(&s.pipeline.fold, folded, .right)
		point = s.pipeline.inlay.backward(&s.pipeline.inlay, unfolded, .right)
		mut display := point_to_display_point(s, point, .right)
		display.column_value = line_len(s, display.row())
		next := display_point_to_point(s, display, .right)
		if next == point || input == point || input == next { return point, display }
		point = next
	}
	return Point{}, DisplayPoint{}
}

pub fn expand_to_line(s &DisplaySnapshot, r PointRange) PointRange {
	return PointRange{
		start: Point{ row: r.start.row }
		end:   if r.end.column > 0 {
			Point{r.end.row, text_line_len(&s.pipeline.buffer.text, r.end.row)}
		} else {
			r.end
		}
	}
}

pub fn clip_ignoring_line_ends(s &DisplaySnapshot, p DisplayPoint, bias Bias) DisplayPoint {
	q := s.pipeline.block.clip(&s.pipeline.block, Point{p.row_value, p.column_value}, bias)
	return DisplayPoint{q.row, q.column}
}

pub fn clip_point(s &DisplaySnapshot, p DisplayPoint, bias Bias) DisplayPoint {
	q := clip_ignoring_line_ends(s, p, bias)
	return if s.clip_at_line_ends { clip_at_line_end(s, q) } else { q }
}

pub fn clip_at_line_end(s &DisplaySnapshot, p DisplayPoint) DisplayPoint {
	mut q := display_point_to_point(s, p, .left)
	if q.column != text_line_len(&s.pipeline.buffer.text, q.row) { return p }
	q.column = max(0, q.column - 1)
	q = text_clip(&s.pipeline.buffer.text, q, .left)
	return point_to_display_point(s, q, .left)
}

pub fn inlay_bias_at(s &DisplaySnapshot, p DisplayPoint) ?Bias {
	q := display_point_to_inlay_point(s, p, .left)
	off := point_to_offset(&s.pipeline.inlay.text, q)
	return s.pipeline.fold.inlay_biases[off]
}

pub fn start_of_relative_buffer_row(s &DisplaySnapshot, p DisplayPoint, times int) DisplayPoint {
	start := display_point_to_fold_point(s, p, .left)
	row := min(max(0, start.row + times), text_max(&s.pipeline.fold.text).row)
	folded := s.pipeline.fold.clip(&s.pipeline.fold, Point{ row: row }, .right)
	return clip_point(s, fold_point_to_display_point(s, folded), .right)
}

pub fn fully_replaced_tab_rows(s &DisplaySnapshot, row int) ?RowRange {
	if s.pipeline.block.replacement_rows.len == 0 || row > text_max(&s.pipeline.tab.text).row {
		return none
	}
	wrap := s.pipeline.wrap.forward(&s.pipeline.wrap, Point{ row: row }, .left)
	for r in s.pipeline.block.replacement_rows {
		if wrap.row < r.start || wrap.row >= r.end { continue }
		start := s.pipeline.wrap.backward(&s.pipeline.wrap, Point{ row: r.start }, .left)
		first := start.row + if start.column > 0 { 1 } else { 0 }
		mut last := text_max(&s.pipeline.tab.text).row
		if r.end <= text_max(&s.pipeline.wrap.text).row {
			p := s.pipeline.wrap.backward(&s.pipeline.wrap, Point{ row: r.end }, .left)
			if p.row == 0 { return none }
			last = p.row - 1
		}
		if row >= first && row <= last { return RowRange{first, last} }
	}
	return none
}
