// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete local-document operations for the search controller's native
// searchable-item boundary.
module editorapp

import encoding.utf8
import textbuffer as tb
import unicode as unicode_props

@[params]
pub struct SearchOptions implements Copy {
pub mut:
	whole_word  bool
	ignore_case bool
	regex       bool
	// Project search only: whether to search the files Git ignores.
	include_ignored bool
}

fn matching_ranges(original &string, text &string, query &string, spans &[]FoldedSpan, whole_word bool, limit int) []SelectionRange {
	mut matches := []SelectionRange{}
	if query.len == 0 || query.len > text.len { return matches }
	mut offset := 0
	for matches.len < limit {
		found := next_literal_match(text, query, offset) or { break }
		// A rejected substring can overlap a valid match.
		offset = next_scalar(text, found.start)
		start := unfolded_search_offset(found.start, spans) or { continue }
		end := unfolded_search_offset(found.end, spans) or { continue }
		range := SelectionRange{ start: start, end: end }
		if whole_word && !is_whole_word_match(original, range) { continue }
		matches << range
		offset = found.end
	}
	return matches
}

fn search_word_character(text &string, offset int) bool {
	ch, _ := utf8.decode_rune_at(*text, offset)
	return is_word_character(ch) || unicode_props.is_mark(ch)
}

fn is_whole_word_match(text &string, range SelectionRange) bool {
	return !(range.start > 0 && search_word_character(text, previous_scalar(text, range.start)))
		&& !(range.end < text.len && search_word_character(text, range.end))
}

fn range_matches_query(text &string, range SelectionRange, query &string, options SearchOptions) bool {
	if options.regex { return regex_range_matches(text, range, query, options) }
	if options.whole_word && !is_whole_word_match(text, range) { return false }
	selected := (*text)[range.start..range.end]
	return search_text_equal(&selected, query, options.ignore_case)
}

fn next_literal_match(text &string, query &string, offset int) ?SelectionRange {
	start := text.index_after(*query, offset) or { return none }
	return SelectionRange{ start: start, end: start + query.len }
}

fn search_ranges(text &string, query &string, options SearchOptions, limit int) []SelectionRange {
	if query.len == 0 || limit <= 0 { return []SelectionRange{} }
	if options.regex { return regex_search_ranges(text, query, options, limit) }
	if !options.ignore_case {
		return matching_ranges(text, text, query, &[]FoldedSpan{}, options.whole_word, limit)
	}
	folded_text := fold_search_text(text, true)
	folded_query := fold_case(query)
	defer { drop_owned(folded_query) }
	return matching_ranges(text, &folded_text.text, &folded_query, &folded_text.spans, options.whole_word, limit)
}

pub fn (d &Document) matches(query &string, options SearchOptions) []SelectionRange {
	validate_document_text(query) or { return []SelectionRange{} }
	return search_ranges(&d.buffer.snapshot_value.visible_text, query, options, d.len())
}

pub fn (mut d Document) find_next(query &string, backwards bool, options SearchOptions) bool {
	found := d.adjacent_match_range(query, backwards, options) or { return false }
	d.select_range(found.start, found.end)
	return true
}

pub fn (mut d Document) find_selection_occurrence(backwards bool, options SearchOptions) bool {
	if !d.has_selection() { return false }
	query := d.selected_text()
	defer { drop_owned(query) }
	found := d.adjacent_match_range(&query, backwards, options) or { return false }
	if found == d.selection_range() { return false }
	if d.cursor < d.anchor {
		d.select_range(found.end, found.start)
	} else {
		d.select_range(found.start, found.end)
	}
	return true
}

fn (d &Document) adjacent_match_range(query &string, backwards bool, options SearchOptions) ?SelectionRange {
	matches := d.matches(query, options)
	defer { drop_owned(matches) }
	if matches.len == 0 { return none }
	range := d.selection_range()
	if backwards {
		for i := matches.len - 1; i >= 0; i-- {
			if matches[i].end <= range.start { return matches[i] }
		}
		return matches[matches.len - 1]
	}
	for found in matches {
		if found.start >= range.end { return found }
	}
	return matches[0]
}

pub fn (mut d Document) replace_next(query &string, replacement &string, options SearchOptions) !bool {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(query)!
	validate_document_text(replacement)!
	if query.len == 0 { return false }
	mut target := d.selection_range()
	if !range_matches_query(&d.buffer.snapshot_value.visible_text, target, query, options) {
		target = d.adjacent_match_range(query, false, options) or { return false }
	}
	mut highlights := SearchHighlights{}
	d.replace_match(target, query, replacement, options, mut highlights)!
	return true
}

// Replace the highlighted match without selecting it first. Undo restores the
// original selections and redo restores the match found in the updated text.
pub fn (mut d Document) replace_match(target SelectionRange, query &string, replacement &string, options SearchOptions, mut highlights SearchHighlights) ! {
	if d.read_only { return error('The document is read-only.') }
	d.validate_edit_range(target.start, target.end)!
	validate_document_text(replacement)!
	expanded := d.replacement_for(target, query, replacement, options)
	text := tb.normalize_text(&expanded)
	length := text.len
	cursor := target.start + length
	mut transaction := ?tb.Lamport(none)
	if d.buffer.snapshot_value.visible_text[target.start..target.end] == text {
		drop_owned(text)
		d.select_range(cursor, cursor)
	} else {
		edits := [tb.TextEdit{ range: tb.Range[int]{ start: target.start, end: target.end }, text: text }]
		caret := SelectionState{ cursor: cursor, anchor: cursor, id: d.newest_id }
		d.break_undo_group()
		if d.has_other_selections() {
			transaction = d.apply_multi_edits(edits, &[caret], true)
		} else {
			transaction = d.apply_edits(edits, caret, true)
		}
		d.break_undo_group()
	}
	if highlights.within.len > 0 {
		highlights.shift_within(&[target], &[length])
		highlights.prepare(&d, query, options)
		index := highlights.active_index(cursor)
		if index >= 0 {
			next := highlights.range(index)
			d.select_range(next.start, next.end)
		}
	} else {
		d.find_next(query, false, options)
	}
	if id := transaction {
		d.transaction_history[id.key()].after = SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	}
}

// replacement_for is what replaces a match: the replacement as it is, or
// for a regex Zed's expansion of its escapes and capture groups.
pub fn (d &Document) replacement_for(range SelectionRange, query &string, replacement &string, options SearchOptions) string {
	if !options.regex || range.end <= range.start { return replacement.clone() }
	return regex_replacement(&d.buffer.snapshot_value.visible_text, range, query, options, replacement)
}

pub fn (mut d Document) replace_all(query &string, replacement &string, options SearchOptions) !int {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(query)!
	validate_document_text(replacement)!
	found := d.matches(query, options)
	defer { drop_owned(found) }
	if found.len == 0 { return 0 }
	if !options.ignore_case && !options.regex && *query == *replacement { return found.len }
	mut edits := []tb.TextEdit{}
	for range in found {
		expanded := d.replacement_for(range, query, replacement, options)
		normalized := tb.normalize_text(&expanded)
		if (options.ignore_case || options.regex) && range.end - range.start == normalized.len {
			original := d.buffer.snapshot_value.visible_text[range.start..range.end]
			if original == normalized { continue }
		}
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized }
	}
	if edits.len == 0 { return found.len }
	if d.has_other_selections() {
		d.apply_replacements(edits)
	} else {
		cursor := edits[0].range.start + edits[0].text.len
		d.apply_separate_edits(edits, SelectionState{ cursor: cursor, anchor: cursor })
	}
	return found.len
}

// replace_ranges replaces each range, sorted and apart, with its text as
// one undo step, as Zed's project search replaces matches in a buffer. The
// selections follow the text they covered.
pub fn (mut d Document) replace_ranges(ranges &[]SelectionRange, texts &[]string) ! {
	if d.read_only { return error('The document is read-only.') }
	if ranges.len == 0 || texts.len != ranges.len { return }
	mut edits := []tb.TextEdit{}
	for index in 0 .. ranges.len {
		text := texts[index].clone()
		validate_document_text(&text)!
		range := ranges[index]
		d.validate_edit_range(range.start, range.end)!
		normalized := tb.normalize_text(&text)
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized }
	}
	d.apply_replacements(edits)
}

// Selection endpoints and edits are both ordered, so walk the edits once.
// An endpoint inside a replacement follows its end, while one at its start
// stays before the new text.
struct ReplacementOffsets {
mut:
	index int
	shift int
}

fn (mut offsets ReplacementOffsets) map_offset(offset int, edits &[]tb.TextEdit) int {
	for offsets.index < edits.len {
		edit := &(*edits)[offsets.index]
		if edit.range.start >= offset { break }
		if edit.range.end > offset { return edit.range.start + offsets.shift + edit.text.len }
		offsets.shift += edit.text.len - (edit.range.end - edit.range.start)
		offsets.index++
	}
	return offset + offsets.shift
}

fn (mut d Document) apply_replacements(edits []tb.TextEdit) {
	mut selections := d.selections()
	mut offsets := ReplacementOffsets{}
	for mut selection in selections {
		range := selection.range()
		start := offsets.map_offset(range.start, &edits)
		end := offsets.map_offset(range.end, &edits)
		backward := selection.cursor < selection.anchor
		selection = SelectionState{
			id: selection.id
			cursor: if backward { start } else { end }
			anchor: if backward { end } else { start }
		}
	}
	if selections.len == 1 {
		d.apply_separate_edits(edits, selections[0])
	} else {
		d.break_undo_group()
		d.apply_multi_edits(edits, &selections, true)
		d.break_undo_group()
	}
}

// shift_past_ranges moves an offset by the replacements before it; one
// inside a replaced range moves to its replacement's end.
fn shift_past_ranges(offset int, ranges &[]SelectionRange, lengths &[]int) int {
	mut shift := 0
	for index in 0 .. ranges.len {
		range := ranges[index]
		length := lengths[index]
		if range.start >= offset { break }
		if range.end > offset { return range.start + shift + length }
		shift += length - (range.end - range.start)
	}
	return offset + shift
}
