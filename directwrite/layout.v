module directwrite

import math
import sync.arc

fn (mut state State) layout_line(components &Components, text &string, font_size f32, font_runs &[]FontRun) !LineLayout {
	mut separators := []int{}
	mut offset := 0
	for character in text.runes() {
		offset += utf8_length(character)
		if is_line_separator(character) { separators << offset }
	}
	if separators.len == 0 {
		return state.layout_line_without_separators(components, text, font_size, font_runs)
	}
	if separators[separators.len - 1] != text.len { separators << text.len }
	mut layout := LineLayout{ font_size: font_size, len: text.len }
	mut run_index := 0
	mut run_offset := 0
	mut text_offset := 0
	for end in separators {
		mut segment_runs := []FontRun{}
		mut remaining := end - text_offset
		for remaining > 0 {
			if run_index >= font_runs.len { break }
			run := (*font_runs)[run_index]
			available := run.len - run_offset
			len := if remaining < available { remaining } else { available }
			if len > 0 { segment_runs << FontRun{ len: len, font_id: run.font_id } }
			remaining -= len
			run_offset += len
			if run_offset == run.len {
				run_index++
				run_offset = 0
			}
		}
		segment := text[text_offset..end]
		part := state.layout_line_without_separators(components, &segment, font_size, &segment_runs)!
		append_segment(mut layout, part, text_offset)
		text_offset = end
	}
	return layout
}

fn append_segment(mut layout LineLayout, part LineLayout, offset int) {
	defer { drop_owned(part) }
	for run_index in 0 .. part.runs.len {
		font_id := part.runs[run_index].font_id
		mut glyphs := part.runs[run_index].glyphs.clone()
		for mut glyph in glyphs {
			glyph.index += offset
			glyph.position.x += layout.width
		}
		last := layout.runs.len - 1
		if last >= 0 && layout.runs[last].font_id == font_id {
			layout.runs[last].glyphs << glyphs
		} else {
			layout.runs << ShapedRun{ font_id: font_id, glyphs: glyphs }
		}
	}
	layout.width += part.width
	if part.ascent > layout.ascent { layout.ascent = part.ascent }
	if part.descent > layout.descent { layout.descent = part.descent }
}

fn create_layout(components &Components, state &State, size f32, first FontRun) !arc.Arc[directwrite.NativeHandle] {
	font := &state.fonts[first.font_id.value]
	weight := (components.call(NativeCall{ op: .font_weight, target: font.face.get().id() })!).integer
	style := (components.call(NativeCall{ op: .font_style, target: font.face.get().id() })!).integer
	format := components.handle(NativeCall{ op: .create_text_format, target: components.factory.get().id(), format: NativeTextFormat{ family: font.family.clone(), collection: font.collection.get().id(), weight: weight, style: style, size: size, locale: components.locale.clone() } })!
	defer { drop_owned(format) }
	if fallback := font.fallback_id() {
		_ := components.call(NativeCall{ op: .set_font_fallback, target: format.get().id(), other: fallback })!
	}
	return components.handle(NativeCall{ op: .create_text_layout, target: components.factory.get().id(), other: format.get().id(), wide: state.scratch.clone(), max_width: f32(math.inf(1)), max_height: f32(math.inf(1)) })
}

fn apply_layout_font(components &Components, font &FontInfo, layout &NativeHandle, range TextRange, size f32, first bool) ! {
	if !first {
		_ := components.call(NativeCall{ op: .set_font_collection, target: layout.id(), other: font.collection.get().id(), text_range: range })!
		_ := components.call(NativeCall{ op: .set_font_family, target: layout.id(), text: font.family.clone(), text_range: range })!
		_ := components.call(NativeCall{ op: .set_font_size, target: layout.id(), number: size, text_range: range })!
		style := (components.call(NativeCall{ op: .font_style, target: font.face.get().id() })!).integer
		weight := (components.call(NativeCall{ op: .font_weight, target: font.face.get().id() })!).integer
		_ := components.call(NativeCall{ op: .set_font_style, target: layout.id(), integer: style, text_range: range })!
		_ := components.call(NativeCall{ op: .set_font_weight, target: layout.id(), integer: weight, text_range: range })!
	}
	_ := components.call(NativeCall{ op: .set_typography, target: layout.id(), other: font.features.get().id(), text_range: range })!
}

fn (mut state State) layout_line_without_separators(components &Components, text &string, size f32, font_runs &[]FontRun) !LineLayout {
	if font_runs.len == 0 { return LineLayout{ font_size: size } }
	state.scratch.clear()
	state.scratch << encode_utf16(text)
	native_layout := create_layout(components, state, size, (*font_runs)[0])!
	defer { drop_owned(native_layout) }
	first := (*font_runs)[0]
	first_text := text[..first.len]
	mut utf16_offset := u32(utf16_length(&first_text))
	mut utf8_offset := first.len
	apply_layout_font(components, &state.fonts[first.font_id.value], native_layout.get(), TextRange{ length: utf16_offset }, size, true)!
	metrics_reply := components.call(NativeCall{ op: .line_metrics, target: native_layout.get().id(), count: 4 })!
	defer { drop_owned(metrics_reply) }
	metrics := if metrics_reply.line_metrics.len > 0 {
		metrics_reply.line_metrics[0]
	} else {
		NativeLineMetrics{}
	}
	mut break_ligatures := true
	for index in 1 .. font_runs.len {
		run := (*font_runs)[index]
		current := text[utf8_offset..utf8_offset + run.len]
		utf8_offset += run.len
		length := u32(utf16_length(&current))
		range := TextRange{ start: utf16_offset, length: length }
		utf16_offset += length
		run_size := if break_ligatures { math.nextafter32(size, f32(math.inf(1))) } else { size }
		apply_layout_font(components, &state.fonts[run.font_id.value], native_layout.get(), range, run_size, false)!
		break_ligatures = !break_ligatures
	}
	mut output := LineLayout{ font_size: size, len: text.len, ascent: metrics.baseline, descent: metrics.height - metrics.baseline }
	mut converter := new_string_index_converter(text)
	draw := components.call(NativeCall{ op: .draw_layout, target: native_layout.get().id() })!
	defer { drop_owned(draw) }
	for index in 0 .. draw.glyph_runs.len {
		state.draw_glyph_run(components, &components.renderer.renderer, native_layout.get().id(), &draw.glyph_runs[index], mut converter, mut output)!
	}
	return output
}

fn (mut state State) font_for_callback(components &Components, renderer &TextRenderer, face &NativeHandle) !FontId {
	if id := state.face_ids[face.identity] { return id }
	font := font_face_to_font(components, face, &renderer.locale) or { return error_with_code('Failed to create font', int(NativeErrorCode.no_font)) }
	id := if found := state.font_ids[font.identity()] {
		found
	} else {
		state.select_and_cache_font(components, &font) or { return error_with_code('Failed to create font', int(NativeErrorCode.no_font)) }
	}
	state.face_ids[face.identity] = id
	return id
}

fn (mut state State) draw_glyph_run(components &Components, renderer &TextRenderer, layout u64, run &NativeGlyphRun, mut converter StringIndexConverter, mut output LineLayout) ! {
	if run.glyph_count == 0 {
		message := 'DirectWrite returned a null run string'
		_ := slice_from_nullable(run.text_null, run.text_length, run.text.len, &message)!
	}
	input_face := run.face_owner() or { return }
	defer { drop_owned(input_face) }
	face := components.handle(NativeCall{ op: .cast_face3, target: input_face.get().id() }) or { return error_with_code('Failed to cast font face', int(NativeErrorCode.unsupported)) }
	defer { drop_owned(face) }
	font_id := state.font_for_callback(components, renderer, face.get())!
	if run.glyph_count == 0 {
		draw_tabs(components, layout, face.get(), run, font_id, mut converter, mut output)!
		return
	}
	color_font := (components.call(NativeCall{ op: .is_color_font, target: face.get().id() })!).boolean
	indices_message := 'DirectWrite returned a null glyph indices array'
	advances_message := 'DirectWrite returned a null glyph advances array'
	offsets_message := 'DirectWrite returned a null glyph offsets array'
	clusters_message := 'DirectWrite returned a null cluster map'
	_ := slice_from_nullable(run.indices_null, run.glyph_count, run.glyph_ids.len, &indices_message)!
	_ := slice_from_nullable(run.advances_null, run.glyph_count, run.advances.len, &advances_message)!
	_ := slice_from_nullable(run.offsets_null, run.glyph_count, run.offsets.len, &offsets_message)!
	_ := slice_from_nullable(run.clusters_null, run.text_length, run.cluster_map.len, &clusters_message)!
	clusters := run.cluster_map[..run.text_length]
	mut analyzer := new_cluster_analyzer(&clusters, run.glyph_count)
	mut utf16_index := int(run.text_position)
	mut glyph_index := 0
	mut glyphs := []ShapedGlyph{cap: run.glyph_count}
	for {
		cluster := analyzer.next() or { break }
		converter.advance_to_utf16_ix(utf16_index)
		utf16_index += cluster.utf16_len
		if cluster.glyph_count < 0 || glyph_index + cluster.glyph_count > run.glyph_count {
			return error_with_code('DirectWrite returned an invalid cluster map', int(NativeErrorCode.invalid_argument))
		}
		for index in glyph_index .. glyph_index + cluster.glyph_count {
			id := GlyphId{ value: run.glyph_ids[index] }
			emoji := color_font && is_color_glyph(components, face.get(), id)
			glyphs << ShapedGlyph{ id: id, position: Point{ x: output.width + run.offsets[index].advance, y: -run.offsets[index].ascender }, index: converter.utf8_ix, is_emoji: emoji }
			output.width += run.advances[index]
		}
		glyph_index += cluster.glyph_count
	}
	output.runs << ShapedRun{ font_id: font_id, glyphs: glyphs }
}

fn draw_tabs(components &Components, layout u64, face &NativeHandle, run &NativeGlyphRun, font_id FontId, mut converter StringIndexConverter, mut output LineLayout) ! {
	mut glyphs := []ShapedGlyph{}
	for offset in 0 .. run.text_length {
		if run.text[offset] != u16(9) { continue }
		position := run.text_position + u32(offset)
		width := (components.call(NativeCall{ op: .hit_test_text_position, target: layout, index: position, boolean: false })!).number
		space := (components.call(NativeCall{ op: .glyph_indices, target: face.id(), index: 32 })!).count
		converter.advance_to_utf16_ix(int(position))
		glyphs << ShapedGlyph{ id: GlyphId{ value: space }, position: Point{ x: output.width }, index: converter.utf8_ix }
		output.width += width
	}
	if glyphs.len > 0 { output.runs << ShapedRun{ font_id: font_id, glyphs: glyphs } }
}

pub fn (system &DirectWriteTextSystem) layout_line(text &string, font_size f32, runs &[]FontRun) LineLayout {
	mut guard := system.state.get().borrow_mut()
	layout := guard.data.layout_line(&system.components, text, font_size, runs) or {
		drop_owned(guard)
		system.components.log(.error, err.msg())
		return LineLayout{ font_size: font_size }
	}
	drop_owned(guard)
	return layout
}
