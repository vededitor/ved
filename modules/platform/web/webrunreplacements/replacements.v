module webrunreplacements

import modules.platform.web.webcanvasfallback

pub fn collect_candidates(text &string, font_runs &[]FontRun, layout &LineLayout) []Candidate {
	mut font_index := 0
	mut next_font_index := 1
	mut run_end := if font_runs.len == 0 { 0 } else { (*font_runs)[0].len }
	mut candidates := []Candidate{}
	boundaries := webcanvasfallback.grapheme_boundaries(text)
	for cluster_index in 0 .. boundaries.len - 1 {
		start := boundaries[cluster_index]
		for start >= run_end {
			font_index = next_font_index
			next_font_index++
			if font_index >= font_runs.len { break }
			run_end += (*font_runs)[font_index].len
		}
		if font_index >= font_runs.len { break }
		font_id := (*font_runs)[font_index].font_id
		// Paint-only run boundaries must not split a fallback grapheme.
		for next_font_index < font_runs.len && (*font_runs)[next_font_index].font_id == font_id {
			run_end += (*font_runs)[next_font_index].len
			next_font_index++
		}
		end := boundaries[cluster_index + 1]
		if end > run_end { continue }
		grapheme := (*text)[start..end]
		fallback := webcanvasfallback.classify_canvas_fallback(&grapheme) or { continue }
		candidates << Candidate{source: Range{start: start, end: end}, font_id: font_id, is_emoji: fallback.is_emoji, color: fallback.emoji_presentation}
	}
	if candidates.len == 0 { return candidates }
	mut cursor := GlyphCursor{}
	mut index := 0
	for {
		glyph := next_glyph(layout, mut cursor) or { break }
		mut left := 0
		mut right := candidates.len
		for left < right {
			middle := left + (right - left) / 2
			if candidates[middle].source.end <= glyph.index { left = middle + 1 } else { right = middle }
		}
		if left < candidates.len && candidates[left].source.start <= glyph.index && glyph.index < candidates[left].source.end {
			mut span := candidates[left].glyphs or { GlyphSpan{range: Range{start:index,end:index}, position:glyph.position, end_x:glyph.position.x, contiguous:true, native_color:true} }
			span.contiguous = span.contiguous && span.range.end == index
			span.range.end = index + 1
			mut peek := cursor
			span.end_x = if next := next_glyph(layout, mut peek) { next.position.x } else { layout.width }
			span.missing = span.missing || glyph.id == 0
			span.native_color = span.native_color && glyph.is_emoji
			candidates[left].glyphs = span
		}
		index++
	}
	return candidates
}

struct GlyphCursor implements Copy { mut: run int; glyph int }
fn next_glyph(layout &LineLayout, mut cursor GlyphCursor) ?ShapedGlyph {
	for cursor.run < layout.runs.len {
		if cursor.glyph < layout.runs[cursor.run].glyph_count() {
			glyph := layout.runs[cursor.run].glyph(cursor.glyph)
			cursor.glyph++
			return glyph
		}
		cursor.run++
		cursor.glyph = 0
	}
	return none
}

// Ranges refer to the original flattened glyph stream and must be sorted,
// non-overlapping, nonempty, and in bounds.
pub fn apply_replacements(mut layout LineLayout, replacements []Replacement) {
	if replacements.len == 0 { return }
	mut replacement_index := 0
	mut original_index := 0
	mut consumed_end := 0
	mut shift := f32(0)
	mut segments_by_run := [][]Segment{}
	mut spare_buffers := [][]ShapedGlyph{}
	mut final_run_count := 0
	mut retained_runs := 0
	for source_index in 0 .. layout.runs.len {
		mut segments := []Segment{}
		mut retained_glyphs := 0
		for glyph_index in 0 .. layout.runs[source_index].glyph_count() {
			index := original_index
			original_index++
			if index < consumed_end { continue }
			mut glyph := layout.runs[source_index].glyph(glyph_index)
			mut font_id := layout.runs[source_index].font_id
			if replacement_index < replacements.len && replacements[replacement_index].glyph_range.start == index {
				consumed_end = replacements[replacement_index].glyph_range.end
				font_id = replacements[replacement_index].font_id
				delta := replacements[replacement_index].width_delta
				glyph = replacements[replacement_index].glyph
				glyph.position.x += shift
				shift += delta
				replacement_index++
			} else {
				glyph.position.x += shift
			}
			layout.runs[source_index].buffers[0][retained_glyphs] = glyph
			retained_glyphs++
			if segments.len > 0 && segments[segments.len - 1].font_id == font_id {
				segments[segments.len - 1].length++
			} else { segments << Segment{font_id: font_id, length: 1} }
		}
		if layout.runs[source_index].buffers.len != 0 { layout.runs[source_index].buffers[0].trim(retained_glyphs) }
		if segments.len == 0 {
			spare_buffers << take_glyphs(mut layout.runs[source_index])
		} else {
			final_run_count += segments.len
			segments_by_run << segments
			if source_index != retained_runs { swap_runs(mut layout, source_index, retained_runs) }
			retained_runs++
		}
	}
	layout.runs.trim(retained_runs)
	layout.width += shift
	for layout.runs.len < final_run_count { layout.runs << shaped_run(0, []ShapedGlyph{}) }

	// Every destination is at or after its source. Expanding from the right
	// therefore cannot overwrite an original run that still needs processing.
	mut destination_end := final_run_count
	for source_index := retained_runs - 1; source_index >= 0; source_index-- {
		segment_count := segments_by_run[source_index].len
		destination_start := destination_end - segment_count
		mut glyph_end := layout.runs[source_index].glyph_count()
		for segment_index := segment_count - 1; segment_index >= 0; segment_index-- {
			segment := segments_by_run[source_index][segment_index]
			destination_index := destination_start + segment_index
			if segment_index == 0 {
				layout.runs[source_index].font_id = segment.font_id
				if source_index != destination_index { swap_runs(mut layout, source_index, destination_index) }
			} else {
				glyph_start := glyph_end - segment.length
				mut glyphs := if spare_buffers.len > 0 { spare_buffers.pop() } else { []ShapedGlyph{} }
				for index in glyph_start .. glyph_end { glyphs << layout.runs[source_index].glyph(index) }
				layout.runs[source_index].buffers[0].trim(glyph_start)
				layout.runs[destination_index].font_id = segment.font_id
				layout.runs[destination_index].replace_glyphs(glyphs)
				glyph_end = glyph_start
			}
		}
		destination_end = destination_start
	}
}

fn swap_runs(mut layout LineLayout, first int, second int) {
	first_font := layout.runs[first].font_id
	second_font := layout.runs[second].font_id
	first_glyphs := take_glyphs(mut layout.runs[first])
	second_glyphs := take_glyphs(mut layout.runs[second])
	layout.runs[first].font_id = second_font
	layout.runs[second].font_id = first_font
	layout.runs[first].buffers << second_glyphs
	layout.runs[second].buffers << first_glyphs
}
