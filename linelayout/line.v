// SPDX-License-Identifier: Apache-2.0
module linelayout

import math

pub fn (layout &LineLayout) index_for_x(x f32) ?int {
	if pixel_cmp(x, layout.width) >= 0 { return none }
	for ri := layout.runs.len - 1; ri >= 0; ri-- {
		for gi := layout.runs[ri].glyphs.len - 1; gi >= 0; gi-- {
			glyph := &layout.runs[ri].glyphs[gi]
			if pixel_cmp(glyph.position.x, x) <= 0 { return glyph.index }
		}
	}
	return 0
}

pub fn (layout &LineLayout) closest_index_for_x(x f32) int {
	mut previous_index := 0
	mut previous_x := f32(0)
	for run in &layout.runs {
		for glyph in &run.glyphs {
			if pixel_cmp(glyph.position.x, x) >= 0 {
				return if pixel_cmp(glyph.position.x - x, x - previous_x) < 0 {
					glyph.index
				} else {
					previous_index
				}
			}
			previous_index = glyph.index
			previous_x = glyph.position.x
		}
	}
	if layout.len == 1 { return if pixel_cmp(x, layout.width / f32(2)) > 0 { 1 } else { 0 } }
	return layout.len
}

pub fn (layout &LineLayout) x_for_index(index int) f32 {
	assert index >= 0
	for run in &layout.runs {
		for glyph in &run.glyphs {
			if glyph.index >= index { return glyph.position.x }
		}
	}
	return layout.width
}

pub fn (layout &LineLayout) font_id_for_index(index int) ?u64 {
	assert index >= 0
	for run in &layout.runs {
		for glyph in &run.glyphs {
			if glyph.index >= index { return run.font_id }
		}
	}
	return none
}

pub fn (layout &LineLayout) split_at(byte_index int) (LineLayout, LineLayout) {
	assert byte_index >= 0 && byte_index <= layout.len
	offset := layout.x_for_index(byte_index)
	mut left_runs := []ShapedRun{}
	mut right_runs := []ShapedRun{}
	// Partition glyph runs. A single run may contribute glyphs to both halves.
	for run in &layout.runs {
		mut low := 0
		mut high := run.glyphs.len
		for low < high {
			mid := low + (high - low) / 2
			if run.glyphs[mid].index < byte_index { low = mid + 1 } else { high = mid }
		}
		split := low
		if split > 0 {
			left_runs << ShapedRun{ font_id: run.font_id, glyphs: run.glyphs[..split].clone() }
		}
		if split < run.glyphs.len {
			mut right := []ShapedGlyph{cap: run.glyphs.len - split}
			for i in split .. run.glyphs.len {
				glyph := &run.glyphs[i]
				right << ShapedGlyph{ id: glyph.id, position: Point{ x: glyph.position.x - offset, y: glyph.position.y }, index: glyph.index - byte_index, is_emoji: glyph.is_emoji }
			}
			right_runs << ShapedRun{ font_id: run.font_id, glyphs: right }
		}
	}
	left := LineLayout{ font_size: layout.font_size, width: offset, ascent: layout.ascent, descent: layout.descent, runs: left_runs, len: byte_index }
	right := LineLayout{ font_size: layout.font_size, width: layout.width - offset, ascent: layout.ascent, descent: layout.descent, runs: right_runs, len: layout.len - byte_index }
	return left, right
}

pub fn apply_force_width_to_layout(mut layout LineLayout, force_width f32) {
	mut glyph_position := 0
	// NEG_INFINITY ensures the first glyph is always classified as a base.
	mut last_base_shaped_x := f32(math.inf(-1))
	mut last_base_actual_x := f32(0)
	for mut run in layout.runs {
		for mut glyph in run.glyphs {
			shaped_x := glyph.position.x
			if pixel_cmp(shaped_x, last_base_shaped_x + force_width * f32(0.5)) > 0 {
				forced_x := f32(glyph_position) * force_width
				if pixel_cmp(math.abs(shaped_x - forced_x), f32(1)) > 0 {
					glyph.position.x = forced_x
				}
				last_base_shaped_x = shaped_x
				last_base_actual_x = glyph.position.x
				glyph_position++
			} else {
				glyph.position.x = last_base_actual_x + (shaped_x - last_base_shaped_x)
			}
		}
	}
}
