// SPDX-License-Identifier: Apache-2.0
module appletext

import encoding.utf8
import math

/// Index in UTF-8 bytes
/// Index in UTF-16 code units
pub fn new_string_index_converter['a](text &'a string) StringIndexConverter['a] {
	assert utf8.validate_str(*text), 'text must be valid UTF-8'
	return StringIndexConverter['a]{ text: text }
}

pub fn (converter &StringIndexConverter['a]) clone['a]() StringIndexConverter['a] {
	return StringIndexConverter['a]{ text: converter.text, utf8_ix: converter.utf8_ix, utf16_ix: converter.utf16_ix }
}

pub fn (mut converter StringIndexConverter['a]) advance_to_utf16_ix['a](target int) {
	mut offset := converter.utf8_ix
	for offset < converter.text.len {
		if converter.utf16_ix >= target {
			converter.utf8_ix = offset
			return
		}
		character, length := utf8.decode_rune_at(*converter.text, offset)
		converter.utf16_ix += if character > 0xffff { 2 } else { 1 }
		offset += length
	}
	converter.utf8_ix = converter.text.len
}

// Construct the attributed string, converting UTF8 ranges to UTF16 ranges.
// CoreText merges adjacent runs that end up in equal fonts, including runs of
// different fonts that fall back to the same one, so every other run that inserts
// text is set a hair larger to keep ligatures from forming across them. The first
// run keeps its exact size: SF tracks by its exact point size, and a nudged size
// draws wider or narrower than AppKit sets the same text.
// insert at end of string
// note: replace_str may silently ignore codepoints it dislikes (e.g., BOM at start of string)
// Retrieve the glyphs from the shaped line, converting UTF16 offsets to UTF8 offsets.
// We cannot reuse current index converter, as it can only seek forward. Restart the search.
fn (mut state AppleTextSystemState) layout_line(text &string, font_size f32, font_runs &[]FontRun) LineLayout {
	assert utf8.validate_str(*text), 'text must be valid UTF-8'
	mut attributed := state.backends[0].new_attributed_string()
	defer { attributed.release() }
	mut ascent := f32(0)
	mut descent := f32(0)
	mut offset := 0
	mut break_ligature := false
	for run in *font_runs {
		assert run.len >= 0 && offset + run.len <= text.len
		text_run := (*text)[offset..offset + run.len]
		assert utf8.validate_str(text_run), 'font run must end at a UTF-8 boundary'
		offset += run.len
		start := state.backends[0].attribute_length(&attributed)
		state.backends[0].append_text(&attributed, &text_run, Utf16Range{ start: start })
		end := state.backends[0].attribute_length(&attributed)
		length := end - start
		font := &state.fonts[run.font_id.value]
		scale := font_size / f32(font.metrics.units_per_em)
		ascent = math.max(ascent, font.metrics.ascent * scale)
		descent = math.max(descent, -font.metrics.descent * scale)
		size := if break_ligature {
			math.nextafter32(font_size, f32(math.inf(1)))
		} else {
			font_size
		}
		state.backends[0].set_font_attribute(&attributed, Utf16Range{ start: start, len: length }, font, size)
		if length > 0 { break_ligature = !break_ligature }
	}
	mut lines := [state.backends[0].shape_line(&attributed)]
	defer { lines = []NativeLine{} }
	return state.collect_shaped_line(&lines, text, font_size, ascent, descent)
}

fn (mut state AppleTextSystemState) collect_shaped_line(lines &[]NativeLine, text &string, font_size f32, ascent f32, descent f32) LineLayout {
	line := &(*lines)[0]
	mut runs := []ShapedRun{cap: line.runs.len}
	mut converter := new_string_index_converter(text)
	for i in 0 .. line.runs.len {
		assert line.runs[i].font.len == 1, 'CoreText run must contain a font attribute'
		font_id := state.id_for_native_font(line.runs[i].font[0].clone())
		if runs.len == 0 || runs[runs.len - 1].font_id != font_id {
			capacity := if line.runs[i].glyph_count >= 0 && line.runs[i].glyph_count <= i64(max_int) {
				int(line.runs[i].glyph_count)
			} else {
				0
			}
			runs << ShapedRun{ font_id: font_id, glyphs: []ShapedGlyph{cap: capacity} }
		}
		length := int_min(line.runs[i].glyphs.len, int_min(line.runs[i].positions.len, line.runs[i].string_indices.len))
		for j in 0 .. length {
			index := line.runs[i].string_indices[j]
			assert index >= 0 && index <= i64(max_int), 'negative or oversized CoreText string index'
			if converter.utf16_ix > int(index) { converter = new_string_index_converter(text) }
			converter.advance_to_utf16_ix(int(index))
			runs[runs.len - 1].glyphs << ShapedGlyph{ id: GlyphId{ value: line.runs[i].glyphs[j] }, position: line.runs[i].positions[j], index: converter.utf8_ix, is_emoji: state.is_emoji(font_id) }
		}
	}
	return LineLayout{ runs: runs, font_size: font_size, width: f32(line.width), ascent: ascent, descent: descent, len: text.len }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }
