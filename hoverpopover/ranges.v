// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

import encoding.utf8

// The range for a hover result whose language server supplied no usable range.
pub fn fallback_hover_range(snapshot &BufferSnapshot, anchor Anchor) AnchorRange {
	offset := int_min(int_max(anchor.offset, 0), snapshot.text.len)
	mut syntax_offset := offset
	current := character_at(&snapshot.text, offset)
	if offset == snapshot.text.len || option_whitespace(current) {
		if previous := character_before(&snapshot.text, offset) {
			if !utf8.is_space(previous) {
				syntax_offset = offset - previous.str().len
			} else if offset == snapshot.text.len {
				return AnchorRange{ start: anchor, end: anchor }
			}
		} else if offset == snapshot.text.len {
			return AnchorRange{ start: anchor, end: anchor }
		}
	}
	if character := character_at(&snapshot.text, syntax_offset) {
		if !utf8.is_space(character) {
			mut best := ?OffsetRange(none)
			for range in snapshot.syntax_ranges {
				if range.start <= syntax_offset && syntax_offset <= range.end && range.start != range.end {
					if previous := best {
						if previous.end - previous.start <= range.end - range.start { continue }
					}
					best = range
				}
			}
			if range := best {
				if syntax_offset == offset || range.end == offset {
					return range_anchors(anchor, range)
				}
			}
		}
	}
	for range in snapshot.punctuation_ranges {
		if range.start <= offset && offset < range.end {
			return AnchorRange{ start: anchor, end: anchor }
		}
	}
	// surrounding_word and CharClassifier are external MultiBuffer APIs.
	// Exact language-specific word spans are supplied with the snapshot.
	for range in snapshot.word_ranges {
		if range.start <= offset && offset <= range.end { return range_anchors(anchor, range) }
	}
	return AnchorRange{ start: anchor, end: anchor }
}

fn range_anchors(anchor Anchor, range OffsetRange) AnchorRange {
	return AnchorRange{ start: Anchor{ ...anchor, offset: range.start }, end: Anchor{ ...anchor, offset: range.end } }
}

fn character_at(text &string, offset int) ?rune {
	if offset < 0 || offset >= text.len { return none }
	mut end := offset + 1
	for end < text.len && ((*text)[end] & u8(0xc0)) == u8(0x80) { end++ }
	characters := (*text)[offset..end].runes()
	if characters.len == 0 { return none }
	return characters[0]
}

fn character_before(text &string, offset int) ?rune {
	if offset <= 0 || offset > text.len { return none }
	mut start := offset - 1
	for start > 0 && ((*text)[start] & u8(0xc0)) == u8(0x80) { start-- }
	return character_at(text, start)
}

fn option_whitespace(character ?rune) bool {
	if value := character { return utf8.is_space(value) }
	return false
}

pub fn new_fallback_hover_state(snapshot &BufferSnapshot, range AnchorRange) FallbackHoverState {
	includes_end := range.end.offset == snapshot.text.len || fallback_hover_range(snapshot, range.end) == range
	return FallbackHoverState{ edit_count: snapshot.edit_count, non_text_state_update_count: snapshot.non_text_state_update_count, includes_end: includes_end }
}

pub fn same_info_hover(mut editor Editor, snapshot &BufferSnapshot, anchor Anchor) bool {
	for i in 0 .. editor.hover_state.info_popovers.len {
		if editor.hover_state.info_popovers[i].symbol_range.kind != .text { continue }
		range := editor.hover_state.info_popovers[i].symbol_range.text
		if fallback := editor.hover_state.info_popovers[i].fallback_state {
			if fallback.edit_count != snapshot.edit_count { continue }
			if anchor.offset == range.end.offset {
				mut current := fallback
				if fallback.non_text_state_update_count != snapshot.non_text_state_update_count {
					current = new_fallback_hover_state(snapshot, range)
					editor.hover_state.info_popovers[i].fallback_state = current
				}
				if current.includes_end { return true }
				continue
			}
		}
		// Language servers return hover at a range's end, so it is inclusive.
		if range.start.offset <= anchor.offset && anchor.offset <= range.end.offset { return true }
	}
	return false
}

pub fn same_diagnostic_hover(editor &Editor, anchor Anchor) bool {
	if editor.hover_state.diagnostic_popover.len == 0 { return false }
	range := editor.hover_state.diagnostic_popover[0].local_diagnostic.range
	return range.start.offset <= anchor.offset && anchor.offset <= range.end.offset
}

pub fn find_hovered_hint_part(label_parts []InlayHintLabelPart, offset_in_label int) ?HoveredHintPart {
	mut part_start := 0
	for i in 0 .. label_parts.len {
		part_end := part_start + label_parts[i].value.len
		if part_start <= offset_in_label && offset_in_label < part_end {
			return HoveredHintPart{ part: label_parts[i].clone(), range: OffsetRange{ start: part_start, end: part_end } }
		}
		part_start = part_end
	}
	return none
}

fn valid_anchor(snapshot &BufferSnapshot, anchor Anchor) bool {
	return anchor.valid && anchor.offset >= 0 && anchor.offset <= snapshot.text.len && anchor.buffer_id in snapshot.buffers
}

fn mapped_range(host &Host, snapshot &BufferSnapshot, input AnchorRange) ?AnchorRange {
	range := host.to_multibuffer_range(snapshot, input) or { return none }
	if !valid_anchor(snapshot, range.start) || !valid_anchor(snapshot, range.end) { return none }
	return range
}
