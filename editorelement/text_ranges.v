// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

struct TextRgba {
	r f32
	g f32
	b f32
	a f32
}

// GPUI color.rs support formulas, verified at the same pinned Zed revision.
fn text_rgba(color Color) TextRgba {
	c := (1 - f32(math.abs(2 * color.l - 1))) * color.s
	h6 := color.h * 6
	mod2 := h6 - f32(math.floor(h6 / 2)) * 2
	x := c * (1 - f32(math.abs(mod2 - 1)))
	m := color.l - c / 2
	mut r := c + m
	mut g := m
	mut b := x + m
	match int(math.floor(h6)) {
		0, 6 {
			g = x + m
			b = m
		}
		1 {
			r = x + m
			g = c + m
			b = m
		}
		2 {
			r = m
			g = c + m
			b = x + m
		}
		3 {
			r = m
			g = x + m
			b = c + m
		}
		4 {
			r = x + m
			g = m
			b = c + m
		}
		else {}
	}
	return TextRgba{f32(math.max(0, math.min(1, r))), f32(math.max(0, math.min(1, g))), f32(math.max(0, math.min(1, b))), color.a}
}

fn text_hsla(c TextRgba) Color {
	maximum := f32(math.max(c.r, math.max(c.g, c.b)))
	minimum := f32(math.min(c.r, math.min(c.g, c.b)))
	delta := maximum - minimum
	l := (maximum + minimum) / 2
	s := if l == 0 || l == 1 {
		f32(0)
	} else if l < 0.5 {
		delta / (2 * l)
	} else {
		delta / (2 - 2 * l)
	}
	mut h := f32(0)
	if delta != 0 {
		if maximum == c.r {
			v := (c.g - c.b) / delta
			h = (v - f32(math.floor(v / 6)) * 6) / 6
		} else if maximum == c.g {
			h = ((c.b - c.r) / delta + 2) / 6
		} else {
			h = ((c.r - c.g) / delta + 4) / 6
		}
	}
	return Color{ h: h, s: s, l: l, a: c.a }
}

pub fn blend_text_background(base Color, overlay Color) Color {
	if overlay.a >= 1 { return overlay }
	if overlay.a <= 0 { return base }
	a := text_rgba(base)
	b := text_rgba(overlay)
	alpha := overlay.a
	return text_hsla(TextRgba{a.r * (1 - alpha) + b.r * alpha, a.g * (1 - alpha) + b.g * alpha, a.b * (1 - alpha) + b.b * alpha, a.a})
}

struct TextRangeBoundary {
	pos      DisplayPoint
	is_start bool
	index    int
	color    Color
}

// Rust L3121: split all boundaries, blend in input order, then coalesce equal
// adjacent spans. Input ranges are required to stay on a single display row.
pub fn EditorElement.merge_overlapping_ranges(ranges []ColoredPointRange, base_background Color) []ColoredPointRange {
	mut boundaries := []TextRangeBoundary{}
	for index, entry in ranges {
		assert entry.range.start.row == entry.range.end.row
		if entry.range.start.before(entry.range.end) {
			boundaries << TextRangeBoundary{entry.range.start, true, index, entry.color}
			boundaries << TextRangeBoundary{entry.range.end, false, index, entry.color}
		}
	}
	boundaries.sort_with_compare(fn (a &TextRangeBoundary, b &TextRangeBoundary) int {
		if a.pos.before(b.pos) { return -1 }
		if b.pos.before(a.pos) { return 1 }
		if a.is_start == b.is_start { return 0 }
		return if a.is_start { 1 } else { -1 }
	})
	if boundaries.len == 0 { return []ColoredPointRange{} }
	mut output := []ColoredPointRange{}
	mut active := []int{}
	mut previous := boundaries[0].pos
	mut i := 0
	for i < boundaries.len {
		position := boundaries[i].pos
		if previous.before(position) && active.len > 0 {
			mut color := base_background
			for index in active { color = blend_text_background(color, ranges[index].color) }
			if output.len > 0 && output.last().color == color && output.last().range.end == previous {
				output[output.len - 1].range.end = position
			} else {
				output << ColoredPointRange{PointRange{previous, position}, color}
			}
		}
		for i < boundaries.len && boundaries[i].pos == position {
			boundary := boundaries[i]
			if boundary.is_start {
				active << boundary.index
				active.sort()
			} else {
				active = active.filter(it != boundary.index)
			}
			i++
		}
		previous = position
	}
	return output
}

// Rust L3061: highlights precede selections in blend order. Transparent editor
// backgrounds cannot be contrast-corrected because the actual backing color is
// unknown; an end at column zero excludes the final row.
pub fn EditorElement.bg_segments_per_row(rows RowRange, selections []TextPaintSelection, highlights []ColoredPointRange, base_background Color) [][]ColoredPointRange {
	if rows.is_empty() || base_background.a != 1 { return [][]ColoredPointRange{} }
	mut ranges := highlights.clone()
	for selection in selections {
		if !selection.range.is_empty() {
			ranges << ColoredPointRange{selection.range, selection.color}
		}
	}
	mut per_row := [][]ColoredPointRange{len: rows.len()}
	for entry in ranges {
		range := entry.range
		start := if range.start.row > rows.start { range.start.row } else { rows.start }
		last := if range.end.column == 0 { range.end.row } else { range.end.row + 1 }
		end := if last < rows.end { last } else { rows.end }
		for row in start .. end {
			segment_start := if row == range.start.row { range.start } else { DisplayPoint{row, 0} }
			// V display columns use signed array indices; the maximum index is the
			// end-of-line sentinel corresponding to Rust's u32::MAX.
			segment_end := if row == range.end.row && range.end.column != 0 {
				range.end
			} else {
				DisplayPoint{row, int(0x7fffffff)}
			}
			per_row[row - rows.start] << ColoredPointRange{PointRange{segment_start, segment_end}, entry.color}
		}
	}
	for i in 0 .. per_row.len {
		if per_row[i].len > 0 {
			per_row[i] = EditorElement.merge_overlapping_ranges(per_row[i].clone(), base_background)
		}
	}
	return per_row
}

// Rust L7748: preserve font, background and decorations while cutting runs at
// background boundaries. start_col_offset accounts for earlier inlay fragments.
pub fn LineWithInvisibles.split_runs_by_bg_segments(runs []TextRun, segments []ColoredPointRange, minimum_contrast f32, start_col_offset int, mut cx ElementContext) []TextRun {
	mut output := []TextRun{}
	mut line_col := start_col_offset
	mut segment_ix := 0
	for run in runs {
		end := line_col + run.len
		for segment_ix < segments.len && segments[segment_ix].range.end.column <= line_col {
			segment_ix++
		}
		mut cursor := line_col
		mut local_ix := segment_ix
		for local_ix < segments.len {
			segment := segments[local_ix]
			if segment.range.start.column >= end { break }
			if segment.range.start.column > cursor {
				mut gap := run.clone()
				gap.len = segment.range.start.column - cursor
				output << gap
				cursor = segment.range.start.column
			}
			slice_end := if segment.range.end.column < end { segment.range.end.column } else { end }
			if slice_end > cursor {
				mut part := run.clone()
				part.len = slice_end - cursor
				part.color = text_minimum_contrast(run.color, segment.color, minimum_contrast, mut cx)
				output << part
				cursor = slice_end
			}
			if segment.range.end.column >= end { break }
			local_ix++
		}
		if cursor < end {
			mut tail := run.clone()
			tail.len = end - cursor
			output << tail
		}
		line_col = end
		segment_ix = local_ix
	}
	return output
}
