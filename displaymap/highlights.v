// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

import sync.arc

pub fn intern(mut interner HighlightStyleInterner, style HighlightStyle) HighlightStyleId {
	for i, s in interner.styles { if s == style { return HighlightStyleId{i} } }
	interner.styles << style
	return HighlightStyleId{interner.styles.len - 1}
}

pub fn style_index(interner &HighlightStyleInterner, id HighlightStyleId) HighlightStyle {
	return interner.styles[id.value]
}

fn overlay(base HighlightStyle, top HighlightStyle) HighlightStyle {
	return HighlightStyle{
		color:            if top.color != none { top.color } else { base.color }
		background_color: if top.background_color != none {
			top.background_color
		} else {
			base.background_color
		}
		underline:        if top.underline != none { top.underline } else { base.underline }
		fade_out:         if top.fade_out != none {
			top.fade_out
		} else {
			base.fade_out
		}
		font_weight:      if top.font_weight != none { top.font_weight } else { base.font_weight }
		font_style:       if top.font_style != none {
			top.font_style
		} else {
			base.font_style
		}
		strikethrough:    if top.strikethrough != none {
			top.strikethrough
		} else {
			base.strikethrough
		}
	}
}

fn blend(base Color, top Color) Color {
	alpha := top.a + base.a * (1 - top.a)
	if alpha == 0 { return Color{ a: 0 } }
	return Color{ r: (top.r * top.a + base.r * base.a * (1 - top.a)) / alpha, g: (top.g * top.a + base.g * base.a * (1 - top.a)) / alpha, b: (top.b * top.a + base.b * base.a * (1 - top.a)) / alpha, a: alpha }
}

pub fn highlight_text(mut dm DisplayMap, key HighlightKey, ranges []AnchorRange, style HighlightStyle, merge bool) {
	mut next_ranges := ranges.clone()
	mut actual_style := style
	mut entries := []HighlightEntry{}
	// Arc::make_mut preserves old snapshots. A uniquely held inner slot retains
	// its old style on merge; a shared slot receives the supplied style.
	for i in 0 .. dm.text_highlights.value.get().entries.len {
		// Inspect the stored owner directly: cloning the iteration value would
		// turn a unique Arc into a shared Arc before the source's get_mut test.
		old := &dm.text_highlights.value.get().entries[i]
		if old.key == key {
			if merge {
				if dm.text_highlights.value.strong_count() == 1 && old.value.strong_count() == 1 {
					actual_style = old.value.get().style
				}
				next_ranges << old.value.get().ranges
			}
		} else {
			entries << HighlightEntry{ key: old.key, value: old.value.clone() }
		}
	}
	next_ranges.sort(a.start.offset < b.start.offset)
	entries << HighlightEntry{ key: key, value: arc.new(HighlightSet{ style: actual_style, ranges: next_ranges }) }
	dm.text_highlights = SharedHighlights{ value: arc.new(HighlightData{ entries: entries }) }
}

pub fn highlight_inlays(mut dm DisplayMap, key HighlightKey, highlights []InlayHighlight, style HighlightStyle) {
	for highlight in highlights {
		mut found := false
		for i, old in dm.inlay_highlights {
			if old.key == key && old.highlight.inlay == highlight.inlay {
				dm.inlay_highlights[i] = InlayHighlightEntry{key, style, highlight}
				found = true
				break
			}
		}
		if !found { dm.inlay_highlights << InlayHighlightEntry{key, style, highlight} }
	}
	dm.inlay_highlights.sort_with_compare(fn (a &InlayHighlightEntry, b &InlayHighlightEntry) int {
		if a.key.kind != b.key.kind { return int(a.key.kind) - int(b.key.kind) }
		if a.key.index != b.key.index { return if a.key.index < b.key.index { -1 } else { 1 } }
		return if a.highlight.inlay < b.highlight.inlay {
			-1
		} else if a.highlight.inlay > b.highlight.inlay {
			1
		} else {
			0
		}
	})
}

pub fn text_highlights(dm &DisplayMap, key HighlightKey) []HighlightSet {
	for h in dm.text_highlights.value.get().entries {
		if h.key == key { return [h.value.get().clone()] }
	}
	return []HighlightSet{}
}

pub fn all_text_highlights(dm &DisplayMap) []HighlightEntry {
	return dm.text_highlights.value.get().entries.clone()
}

pub fn all_semantic_token_highlights(dm &DisplayMap) []SemanticHighlightSet {
	return dm.semantic_token_highlights.value.get().entries.clone()
}

pub fn clear_highlights(mut dm DisplayMap, key HighlightKey) bool {
	mut cleared := false
	mut entries := []HighlightEntry{}
	for h in dm.text_highlights.value.get().entries {
		if h.key == key {
			cleared = true
		} else {
			entries << HighlightEntry{ key: h.key, value: h.value.clone() }
		}
	}
	dm.text_highlights = SharedHighlights{ value: arc.new(HighlightData{ entries: entries }) }
	mut inlays := []InlayHighlightEntry{}
	for h in dm.inlay_highlights { if h.key == key { cleared = true } else { inlays << h } }
	dm.inlay_highlights = inlays
	return cleared
}

pub fn clear_highlights_with(mut dm DisplayMap, predicate fn (HighlightKey) bool) bool {
	mut cleared := false
	mut entries := []HighlightEntry{}
	for h in dm.text_highlights.value.get().entries {
		keep := !predicate(h.key)
		// Preserve the source's returned flag: it ORs retained entries, despite
		// the variable being named `cleared`.
		cleared = cleared || keep
		if keep { entries << HighlightEntry{ key: h.key, value: h.value.clone() } }
	}
	dm.text_highlights = SharedHighlights{ value: arc.new(HighlightData{ entries: entries }) }
	mut inlays := []InlayHighlightEntry{}
	for h in dm.inlay_highlights {
		keep := !predicate(h.key)
		cleared = cleared || keep
		if keep { inlays << h }
	}
	dm.inlay_highlights = inlays
	return cleared
}

pub fn invalidate_semantic_highlights(mut dm DisplayMap, buffer_id u64) {
	mut entries := []SemanticHighlightSet{}
	for h in dm.semantic_token_highlights.value.get().entries {
		if h.buffer_id != buffer_id { entries << h.clone() }
	}
	dm.semantic_token_highlights = SharedSemantic{ value: arc.new(SemanticData{ entries: entries }) }
}

pub fn replace_semantic_highlights(mut dm DisplayMap, entries []SemanticHighlightSet) {
	dm.semantic_token_highlights = SharedSemantic{ value: arc.new(SemanticData{ entries: entries }) }
}

pub fn chunks(s &DisplaySnapshot, rows RowRange, tree_sitter bool, diagnostics bool, styles HighlightStyles) ![]Chunk {
	request := ChunkRequest{ snapshot: s.pipeline.clone(), rows: rows, tree_sitter: tree_sitter, diagnostics: diagnostics, masked: s.masked, styles: styles, text_highlights: s.text_highlights.clone(), semantic: s.semantic_token_highlights.clone(), inlay_highlights: s.inlay_highlights.clone() }
	return s.host.chunks(&request)
}

pub fn text_chunks(s &DisplaySnapshot, row DisplayRow) ![]string {
	values := chunks(s, RowRange{row.value, max_point(s).row_value + 1}, false, false, HighlightStyles{})!
	mut result := []string{}
	for c in values { result << c.text.clone() }
	return result
}

pub fn reverse_text_chunks(s &DisplaySnapshot, row DisplayRow) ![]string {
	mut result := []string{}
	for r := row.value; r >= 0; r-- {
		values := chunks(s, RowRange{r, r + 1}, false, false, HighlightStyles{})!
		for i := values.len - 1; i >= 0; i-- { result << values[i].text.clone() }
	}
	return result
}

pub fn text(s &DisplaySnapshot) !string {
	values := text_chunks(s, DisplayRow{})!
	return values.join('')
}

pub fn line(s &DisplaySnapshot, row DisplayRow) !string {
	values := text_chunks(s, row)!
	mut result := ''
	for c in values {
		if ix := c.index('\n') {
			result += c[..ix]
			break
		} else {
			result += c
		}
	}
	return result
}

pub fn highlight_invisibles(chunk HighlightedChunk, style &EditorStyle, host &Host) []HighlightedChunk {
	return split_invisible_chunks(&chunk, style, host)
}

fn split_invisible_chunks(chunk &HighlightedChunk, style &EditorStyle, host &Host) []HighlightedChunk {
	mut result := []HighlightedChunk{}
	mut cursor := 0
	mut segment := 0
	for r in chunk.text.runes() {
		end := cursor + r.str().len
		if !host.invisible(r) || !host.standalone_grapheme(&chunk.text, cursor, end) {
			cursor = end
			continue
		}
		if cursor > segment {
			result << HighlightedChunk{ text: chunk.text[segment..cursor].clone(), style: chunk.style, diagnostic_underline_severity: chunk.diagnostic_underline_severity, is_tab: chunk.is_tab, is_inlay: chunk.is_inlay, replacement: chunk.replacement.clone() }
		}
		invisible := HighlightStyle{ background_color: style.status.hint_background, underline: UnderlineStyle{ color: style.status.hint, thickness: 1, wavy: false } }
		combined := if previous := chunk.style { overlay(previous, invisible) } else { invisible }
		mut replacement := chunk.replacement.clone()
		if value := host.replacement(r) {
			replacement = ChunkReplacement{ text: value, has_text: true }
		}
		result << HighlightedChunk{ text: chunk.text[cursor..end].clone(), style: combined, diagnostic_underline_severity: none, is_tab: false, is_inlay: chunk.is_inlay, replacement: replacement }
		cursor = end
		segment = end
	}
	if segment < chunk.text.len {
		result << HighlightedChunk{ text: chunk.text[segment..].clone(), style: chunk.style, diagnostic_underline_severity: chunk.diagnostic_underline_severity, is_tab: chunk.is_tab, is_inlay: chunk.is_inlay, replacement: chunk.replacement.clone() }
	}
	return result
}

pub fn highlighted_chunks(s &DisplaySnapshot, rows RowRange, tree_sitter bool, diagnostics bool, editor &EditorStyle) ![]HighlightedChunk {
	values := chunks(s, rows, tree_sitter, diagnostics, HighlightStyles{ inlay_hint: editor.inlay_hints_style, edit_prediction: editor.edit_prediction_styles })!
	mut result := []HighlightedChunk{}
	mut current_underline := ?UnderlineStyle(none)
	mut current_severity := ?Severity(none)
	for chunk in values {
		mut style := ?HighlightStyle(none)
		if id := chunk.syntax_highlight_id {
			if id in editor.syntax { style = editor.syntax[id] }
		}
		if h := chunk.highlight_style {
			mut color := h.color
			if c := h.color {
				if chunk.is_inlay && c.a < 1 { color = blend(editor.background, c) }
			}
			adjusted := HighlightStyle{
				...h
				color:     color
				underline: if editor.show_underlines {
					h.underline
				} else {
					none
				}
			}
			style = if prev := style { overlay(prev, adjusted) } else { adjusted }
		}
		mut diagnostic := ?HighlightStyle(none)
		mut severity := ?Severity(none)
		if chunk.is_inlay {
			if u := current_underline { diagnostic = HighlightStyle{ underline: u } }
			severity = current_severity
		} else {
			if sev := chunk.diagnostic_severity {
				if diagnostic_severity_is_visible(s, copy_severity(&sev)) {
					severity = copy_severity(&sev)
					diagnostic = HighlightStyle{
						fade_out:  if chunk.is_unnecessary {
							?f32(editor.unnecessary_code_fade)
						} else {
							none
						}
						underline: diagnostic_underline_style(s, copy_severity(&sev), chunk.underline, chunk.is_unnecessary, editor)
					}
				}
			}
			current_underline = if d := diagnostic { d.underline } else { none }
			current_severity = if current_underline != none { severity } else { none }
			severity = current_severity
		}
		if d := diagnostic { style = if previous := style { overlay(previous, d) } else { d } }
		out := HighlightedChunk{ text: chunk.text.clone(), style: style, diagnostic_underline_severity: severity, is_tab: chunk.is_tab, is_inlay: chunk.is_inlay, replacement: ChunkReplacement{ renderer: chunk.renderer.clone() } }
		split_chunks := highlight_invisibles(out, editor, &s.host)
		for split_chunk in split_chunks { result << split_chunk.clone() }
	}
	return result
}

pub struct CombinedHighlight {
pub:
	range OffsetRange
	style HighlightStyle
}

pub fn combined_highlights(s &DisplaySnapshot, range OffsetRange, syntax &map[int]HighlightStyle) ![]CombinedHighlight {
	request := ChunkRequest{ snapshot: s.pipeline.clone(), range: range, buffer_range: true, tree_sitter: true, diagnostics: true, text_highlights: empty_highlights(), semantic: s.semantic_token_highlights.clone() }
	values := s.host.chunks(&request)!
	mut offset := 0
	mut result := []CombinedHighlight{}
	for c in values {
		if c.text.len == 0 { continue }
		mut style := ?HighlightStyle(none)
		if id := c.syntax_highlight_id {
			if id in syntax { style = (*syntax)[id] }
		}
		if h := c.highlight_style { style = if old := style { overlay(old, h) } else { h } }
		if h := style {
			result << CombinedHighlight{ range: OffsetRange{offset, offset + c.text.len}, style: h }
		}
		offset += c.text.len
	}
	return result
}

pub fn layout_row(s &DisplaySnapshot, row DisplayRow, details &TextLayoutDetails) !LineLayout {
	values := highlighted_chunks(s, RowRange{row.value, row.value + 1}, false, false, &details.editor_style)!
	mut rendered_line := ''
	mut runs := []TextRun{}
	for c in values {
		rendered_line += c.text
		style := if h := c.style {
			overlay(details.editor_style.text, h)
		} else {
			details.editor_style.text
		}
		runs << TextRun{ len: c.text.len, style: style }
	}
	if rendered_line.ends_with('\n') {
		rendered_line = rendered_line[..rendered_line.len - 1]
		if runs.len > 0 {
			runs[runs.len - 1].len--
			if runs.last().len == 0 { runs.delete_last() }
		}
	}
	return details.layout(&rendered_line, details.editor_style.font_size * details.rem_size, &runs)
}

pub fn x_for_display_point(s &DisplaySnapshot, p DisplayPoint, details &TextLayoutDetails) !f32 {
	layout := layout_row(s, p.row(), details)!
	if layout.x_by_byte.len == 0 { return 0 }
	return layout.x_by_byte[min(p.column_value, layout.x_by_byte.len - 1)]
}

pub fn display_column_for_x(s &DisplaySnapshot, row DisplayRow, x f32, details &TextLayoutDetails) !int {
	layout := layout_row(s, row, details)!
	mut best := 0
	mut distance := f32(3.402823e38)
	for i, value in layout.x_by_byte {
		d := if value > x { value - x } else { x - value }
		if d < distance {
			distance = d
			best = i
		}
	}
	return best
}

pub fn grapheme_at(s &DisplaySnapshot, input DisplayPoint) ![]string {
	p := clip_ignoring_line_ends(s, input, .left)
	values := text_chunks(s, p.row())!
	mut column := 0
	mut previous_ascii := false
	mut collected := ''
	mut stopped := false
	for part in values {
		if stopped { break }
		for r in part.runes() {
			n := r.str().len
			if column < p.column_value {
				column += n
				continue
			}
			ascii := r < 128
			whitespace := r in [` `, `\t`, `\n`, `\r`, `\v`, `\f`]
			end := ascii && (whitespace || previous_ascii)
			previous_ascii = ascii
			if end {
				stopped = true
				break
			}
			collected += r.str()
		}
	}
	if g := s.host.first_grapheme(&collected) {
		runes := g.runes()
		if runes.len > 0 && s.host.invisible(runes[0]) {
			if replacement := s.host.replacement(runes[0]) { return [replacement] }
		}
		return [if g == '\n' { ' ' } else { g.clone() }]
	}
	return []string{}
}

fn copy_severity(value &Severity) Severity {
	return match *value {
		.off { .off }
		.error { .error }
		.warning { .warning }
		.information { .information }
		.hint { .hint }
		.unknown { .unknown }
	}
}
