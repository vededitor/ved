// SPDX-License-Identifier: Apache-2.0
module linelayout

struct Segment {
	start int
	end   int
}

struct Cluster {
	boundary WrapBoundary
	index    int
	x        f32
}

// The supplied break offsets are the typed LineWrapper/ICU integration result.
pub fn (layout &LineLayout) compute_wrap_boundaries(text &string, wrap_width f32,
	max_lines ?int, mut scratch WrapScratch, breaks &[]int) WrapBoundaries {
	mut boundaries := []WrapBoundary{}
	mut current_segment := ?Segment(none)
	mut last_candidate := ?WrapBoundary(none)
	mut last_candidate_x := f32(0)
	mut last_boundary := WrapBoundary{}
	mut last_boundary_x := f32(0)
	// Shaping can combine characters across a line break opportunity, so we ignore those
	// break opportunities that would separate them.
	scratch.glyph_indices.clear()
	for run in &layout.runs {
		for glyph in &run.glyphs { scratch.glyph_indices[glyph.index] = true }
	}
	scratch.break_indices.clear()
	for index in breaks {
		if *index in scratch.glyph_indices { scratch.break_indices << *index }
	}
	mut glyphs := []Cluster{}
	for ri, run in &layout.runs {
		for gi, glyph in &run.glyphs {
			if glyphs.len > 0 && glyphs.last().index == glyph.index { continue }
			glyphs << Cluster{ boundary: WrapBoundary{ run_ix: ri, glyph_ix: gi }, index: glyph.index, x: glyph.position.x }
		}
	}
	for i, glyph in glyphs {
		boundary := glyph.boundary
		index := glyph.index
		x := glyph.x
		assert index >= 0 && index < text.len
		byte := (*text)[index]
		if byte == `\n` { continue }
		mut in_segment := false
		if segment := current_segment { in_segment = segment.start <= index && index < segment.end }
		if byte != ` ` && !in_segment {
			// Detect transitions between line-break segments rather than matching glyph
			// indices directly, to accommodate RTL text. Workaround for the lack of complete
			// UAX #9 support.
			mut low := 0
			mut high := scratch.break_indices.len
			for low < high {
				mid := low + (high - low) / 2
				if scratch.break_indices[mid] <= index { low = mid + 1 } else { high = mid }
			}
			segment := low
			if current_segment != none {
				last_candidate = boundary
				last_candidate_x = x
			}
			start := if segment > 0 { scratch.break_indices[segment - 1] } else { 0 }
			end := if segment < scratch.break_indices.len {
				scratch.break_indices[segment]
			} else {
				text.len
			}
			current_segment = Segment{ start: start, end: end }
		}
		next_x := if i + 1 < glyphs.len { glyphs[i + 1].x } else { layout.width }
		width := next_x - last_boundary_x
		if pixel_cmp(width, wrap_width) > 0 && boundary.after(last_boundary) {
			// When used line_clamp, we should limit the number of lines.
			if limit := max_lines {
				assert limit >= 0
				if boundaries.len >= if limit > 0 { limit - 1 } else { 0 } { break }
			}
			if candidate := last_candidate {
				last_boundary = candidate
				last_boundary_x = last_candidate_x
				last_candidate = none
			} else {
				last_boundary = boundary
				last_boundary_x = x
			}
			boundaries << last_boundary
		}
	}
	drop_owned(glyphs)
	return WrapBoundaries{ values: boundaries }
}
