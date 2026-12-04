module cosmictext

import sync.arc

struct SinkLease implements Drop { mut: value ?arc.Arc[cosmictext.MissingGlyphSink] }
@[markused]
fn (mut lease SinkLease) drop() { if mut owner := lease.value { owner.drop() } }
fn (lease &SinkLease) report(reports []MissingGlyph) { if owner := lease.value { owner.get().report(&owner.get().native, reports) } }
fn (state &State) sink_owner() SinkLease { if sink := state.missing_glyph_sink { return SinkLease{value: sink.clone()} }; return SinkLease{} }

fn (mut state State) layout_line(text &string, font_size f32, runs &[]FontRun, mut host Host) !LineLayout {
	if contains_paragraph_separator(text, mut host)! { return state.layout_line_with_separators(text, font_size, runs, mut host) }
	return state.layout_line_no_separators(text, font_size, runs, mut host)
}

fn (mut state State) layout_line_with_separators(text &string, font_size f32, runs &[]FontRun, mut host Host) !LineLayout {
	mut layout := LineLayout{font_size: font_size, len: text.len}
	mut paragraph_start := 0
	mut offset := 0
	for character in text.runes() {
		end := offset + character.str().len
		if is_paragraph_separator(character, mut host)! {
			state.shape_segment(text, ByteRange{start: paragraph_start, end: offset}, font_size, runs, mut layout, mut host)!
			state.shape_segment(text, ByteRange{start: offset, end: end}, font_size, runs, mut layout, mut host)!
			paragraph_start = end
		}
		offset = end
	}
	state.shape_segment(text, ByteRange{start: paragraph_start, end: text.len}, font_size, runs, mut layout, mut host)!
	return layout
}

fn (mut state State) shape_segment(text &string, range ByteRange, font_size f32, runs &[]FontRun, mut layout LineLayout, mut host Host) ! {
	if range.start >= range.end { return }
	clipped := clip_font_runs(runs, range)
	segment_text := text[range.start..range.end].clone()
	segment := state.layout_line_no_separators(&segment_text, font_size, &clipped, mut host)!
	mut segment_runs := segment.runs.clone()
	for mut run in segment_runs { for mut glyph in run.glyphs { glyph.index += range.start; glyph.position.x += layout.width } }
	for run in segment_runs {
		if layout.runs.len > 0 && layout.runs.last().font_id == run.font_id { layout.runs[layout.runs.len - 1].glyphs << run.glyphs.clone() }
		else { layout.runs << run.clone() }
	}
	layout.width += segment.width
	if segment.ascent > layout.ascent { layout.ascent = segment.ascent }
	if segment.descent > layout.descent { layout.descent = segment.descent }
}

fn (mut state State) layout_line_no_separators(text &string, font_size f32, font_runs &[]FontRun, mut host Host) !LineLayout {
	mut attributes := []AttributeSpan{}
	mut offset := 0
	for run in font_runs {
		end := offset + run.len
		result := state.font_match_properties(run.font_id, mut host)!
		properties := result.value or { offset = end; continue }
		primary := properties.attributes(run.font_id, &properties.primary_family_name)
		mut fallback_attributes := []Attributes{}
		for entry in properties.fallback_chain.get().entries { fallback_attributes << properties.attributes(entry.font_id, &entry.family) }
		spans := compute_run_spans(text, offset, run.len, run.font_id, &properties.fallback_chain.get().entries, &state.loaded_fonts, mut host)!
		for span in spans {
			selected := if index := span.slot { fallback_attributes[index].clone() } else { primary.clone() }
			attributes << AttributeSpan{range: ByteRange{start: span.start, end: span.end}, attributes: selected}
		}
		offset = end
	}
	lines := host.shape_line(&state.context, text, &attributes, ShapeRequest{font_size: font_size})!
	if lines.len == 0 { return LineLayout{font_size: font_size, len: text.len} }
	layout := lines[0].clone()
	sink := state.sink_owner()
	defer { drop_owned(sink) }
	mut missing := []MissingGlyph{}
	if sink.value != none {
		mut indices := []int{}
		for glyph in layout.glyphs { if glyph.glyph_id == 0 { indices << glyph.start } }
		missing = state.missing_glyphs(text, font_runs, indices, mut host)!
	}
	mut runs := []ShapedRun{}
	for glyph in layout.glyphs {
		mut font_id := FontId{value: glyph.metadata}
		if state.loaded_fonts[font_id.value].font.get().database_id != glyph.font_id {
			font_id = state.font_id_for_cosmic_id(glyph.font_id, mut host) or { host.log_event(.warn, 'failed to resolve cosmic font id ${glyph.font_id}: ${err}'); continue }
		}
		is_emoji := state.loaded_fonts[font_id.value].is_known_emoji_font
		if glyph.glyph_id == 3 && is_emoji { continue }
		shaped := ShapedGlyph{id: GlyphId{value: u32(glyph.glyph_id)}, position: Point{x: glyph.x + glyph.x_offset * font_size, y: glyph.y - glyph.y_offset * font_size}, index: glyph.start, is_emoji: is_emoji}
		if runs.len > 0 && runs.last().font_id == font_id { runs[runs.len - 1].glyphs << shaped }
		else { runs << ShapedRun{font_id: font_id, glyphs: [shaped]} }
	}
	sink.report(missing)
	return LineLayout{font_size: font_size, width: layout.width, ascent: layout.max_ascent, descent: layout.max_descent, runs: runs, len: text.len}
}

fn (state &State) missing_glyphs(text &string, runs &[]FontRun, missing_indices []int, mut host Host) ![]MissingGlyph {
	if missing_indices.len == 0 { return []MissingGlyph{} }
	mut indices := missing_indices.clone()
	indices.sort()
	mut unique := []int{}
	for index in indices { if unique.len == 0 || unique.last() != index { unique << index } }
	mut run_index := 0
	mut run_end := if runs.len > 0 { runs[0].len } else { 0 }
	mut missing := []MissingGlyph{}
	mut missing_index := 0
	graphemes := host.grapheme_ranges(text)!
	for grapheme in graphemes {
		for missing_index < unique.len && unique[missing_index] < grapheme.start { missing_index++ }
		if missing_index >= unique.len { break }
		index := unique[missing_index]
		if index >= grapheme.end { continue }
		for run_end <= index && run_index + 1 < runs.len { run_index++; run_end += runs[run_index].len }
		font_id := if runs.len == 0 { ?FontId(none) } else if run_index < runs.len { ?FontId(runs[run_index].font_id) } else { ?FontId(runs.last().font_id) }
		class := state.fallback_font_class(font_id, mut host)!
		missing << MissingGlyph{grapheme: text[grapheme.start..grapheme.end].clone(), font_class: class}
		for missing_index < unique.len && unique[missing_index] < grapheme.end { missing_index++ }
	}
	return missing
}

fn (state &State) fallback_font_class(id ?FontId, mut host Host) !FallbackFontClass {
	font_id := id or { return .proportional }
	result := host.face(&state.context, state.loaded_font(font_id).font.get().database_id)!
	if face := result.value { if face.monospaced { return .monospace } }
	return .proportional
}
