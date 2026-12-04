// SPDX-License-Identifier: Apache-2.0
module linelayout

import math
import sync.arc

pub fn default_wrapped_layout() WrappedLineLayout {
	return WrappedLineLayout{ unwrapped_layout: arc.new(LineLayout{}) }
}

pub fn (layout &WrappedLineLayout) len() int { return layout.unwrapped_layout.get().len }

pub fn (layout &WrappedLineLayout) width() f32 {
	width := layout.wrap_width or { f32(math.max_f32) }
	unwrapped := layout.unwrapped_layout.get().width
	return if pixel_cmp(width, unwrapped) <= 0 { width } else { unwrapped }
}

pub fn (layout &WrappedLineLayout) size(line_height f32) Size {
	return Size{ width: layout.width(), height: line_height * f32(layout.boundaries.len + 1) }
}

pub fn (layout &WrappedLineLayout) ascent() f32 { return layout.unwrapped_layout.get().ascent }

pub fn (layout &WrappedLineLayout) descent() f32 { return layout.unwrapped_layout.get().descent }

pub fn (layout &WrappedLineLayout) font_size() f32 {
	return layout.unwrapped_layout.get().font_size
}

pub fn (layout &'a WrappedLineLayout) wrap_boundaries['a]() &'a []WrapBoundary {
	return &layout.boundaries
}

pub fn (layout &'a WrappedLineLayout) runs['a]() &'a []ShapedRun {
	return &layout.unwrapped_layout.get().runs
}

pub fn (layout &WrappedLineLayout) index_for_position(position Point, line_height f32) IndexResult {
	return layout.index_for_position_internal(position, line_height, false)
}

pub fn (layout &WrappedLineLayout) closest_index_for_position(position Point, line_height f32) IndexResult {
	return layout.index_for_position_internal(position, line_height, true)
}

fn (layout &WrappedLineLayout) index_for_position_internal(position Point, line_height f32, closest bool) IndexResult {
	// Rust's float-to-usize cast saturates negatives/NaN to zero. Any row past
	// the available boundaries returns Err(0), so no out-of-range cast is needed.
	ratio := position.y / line_height
	mut row := 0
	if ratio > f32(0) {
		if ratio >= f32(9223372036854775807) { return IndexResult{} }
		row = int(ratio)
	}
	unwrapped := layout.unwrapped_layout.get()
	mut start_index := 0
	mut start_x := f32(0)
	if row > 0 {
		if row - 1 >= layout.boundaries.len { return IndexResult{} }
		boundary := layout.boundaries[row - 1]
		glyph := &unwrapped.runs[boundary.run_ix].glyphs[boundary.glyph_ix]
		start_index = glyph.index
		start_x = glyph.position.x
	}
	mut end_index := unwrapped.len
	mut end_x := unwrapped.width
	if row < layout.boundaries.len {
		boundary := layout.boundaries[row]
		glyph := &unwrapped.runs[boundary.run_ix].glyphs[boundary.glyph_ix]
		end_index = glyph.index
		end_x = glyph.position.x
	}
	x := position.x + start_x
	if pixel_cmp(x, start_x) < 0 { return IndexResult{ index: start_index } }
	if pixel_cmp(x, end_x) >= 0 { return IndexResult{ index: end_index } }
	if closest { return IndexResult{ inside: true, index: unwrapped.closest_index_for_x(x) } }
	// The shaper can place a trailing zero-width wrap boundary glyph slightly past
	// the line's width, so the row can extend past where `index_for_x` has glyphs.
	if index := unwrapped.index_for_x(x) { return IndexResult{ inside: true, index: index } }
	return IndexResult{ index: end_index }
}

pub fn (layout &WrappedLineLayout) position_for_index(index int, line_height f32) ?Point {
	assert index >= 0
	unwrapped := layout.unwrapped_layout.get()
	mut start := 0
	for row in 0 .. layout.boundaries.len + 1 {
		mut end := layout.len()
		if row < layout.boundaries.len {
			boundary := layout.boundaries[row]
			end = unwrapped.runs[boundary.run_ix].glyphs[boundary.glyph_ix].index
		}
		y := f32(row) * line_height
		if index < start { break }
		if index > end {
			start = end
			continue
		}
		start_x := unwrapped.x_for_index(start)
		return Point{ x: unwrapped.x_for_index(index) - start_x, y: y }
	}
	return none
}
