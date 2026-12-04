// SPDX-License-Identifier: GPL-3.0-or-later
module documentsymbols

/// Finds where the symbol name appears in the buffer and returns combined
/// (tree-sitter + semantic token) highlights for those positions.
///
/// First tries to find the name verbatim near the selection range so that
/// complex names (`impl Trait for Type`) get full highlighting. Falls back
/// to word-by-word matching for cases like `impl<T> Trait<T> for Type`
/// where the LSP name doesn't appear verbatim in the buffer.
pub fn highlights_from_buffer(display &DisplaySnapshot, item &SymbolItem[TextAnchor], syntax &SyntaxTheme, words &WordSegmenter) ?[]Highlight {
	outline_text := &item.text
	if outline_text.len == 0 { return none }
	snapshot := display.buffer()
	visible := snapshot.text_anchors_to_visible_anchors(item.source_range_for_text)
	anchor_range := visible_range(&visible)
	buffer := snapshot.buffer_for_id(item.source_range_for_text.start.buffer_id) or { return none }
	source_text := buffer.text_for_range(item.source_range_for_text)
	if source_text == *outline_text {
		mut highlights := []Highlight{}
		if range := reusable_visible_range(snapshot, anchor_range, item.source_range_for_text, outline_text.len) {
			highlights = display.combined_highlights(range, syntax)
		} else {
			mut offset := 0
			chunks := buffer.chunks(item.source_range_for_text, LanguageAwareStyling{ tree_sitter: true, diagnostics: false })
			for index in 0 .. chunks.len {
				chunk := &chunks[index]
				start := offset
				offset += chunk.text.len
				if id := chunk.syntax_highlight_id {
					if style := syntax.styles[id] { highlights << Highlight{ range: Range[int]{ start: start, end: offset }, style: style } }
				}
			}
		}
		if highlights.len == 0 { return none }
		return highlights
	}

	range := anchor_range or { return none }
	mut search_start := snapshot.anchor_to_point(range.start)
	search_start.column = 0
	search_start_offset := snapshot.point_to_offset(search_start)
	mut search_end := snapshot.anchor_to_point(range.end)
	search_end.column = snapshot.line_len(search_end.row)
	search_text := snapshot.text_for_points(Range[Point]{ start: search_start, end: search_end })
	mut result := []Highlight{}
	if start_index := search_text.index(*outline_text) {
		start := search_start_offset + start_index
		result << display.combined_highlights(Range[int]{ start: start, end: start + outline_text.len }, syntax)
	} else {
		boundaries := words.word_boundaries(outline_text)
		for boundary in boundaries {
			word := &(*outline_text)[boundary.start..boundary.end]
			if start_index := search_text.index(*word) {
				start := search_start_offset + start_index
				highlights := display.combined_highlights(Range[int]{ start: start, end: start + word.len }, syntax)
				for highlight in highlights {
					result << Highlight{
						range: Range[int]{ start: boundary.start + highlight.range.start, end: boundary.start + highlight.range.end }
						style: highlight.style
					}
				}
			}
		}
	}
	if result.len == 0 { return none }
	return result
}

fn visible_range(visible &[]?Anchor) ?Range[Anchor] {
	if visible.len < 2 { return none }
	start := visible[0] or { return none }
	end := visible[1] or { return none }
	return Range[Anchor]{ start: start, end: end }
}

fn reusable_visible_range(snapshot &MultiBufferSnapshot, visible ?Range[Anchor], text_range Range[TextAnchor], length int) ?Range[int] {
	_ = visible or { return none }
	range := snapshot.buffer_anchor_range_to_anchor_range(text_range) or { return none }
	start := snapshot.anchor_to_offset(range.start)
	end := snapshot.anchor_to_offset(range.end)
	// checked_sub rejects reversed source ranges before comparing byte length.
	if end < start || end - start != length { return none }
	return Range[int]{ start: start, end: end }
}
