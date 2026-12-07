// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete local-document operations for the search controller's native
// searchable-item boundary.
module editorapp

import encoding.utf8
import textbuffer as tb
import unicode as unicode_props

@[params]
pub struct SearchOptions implements Copy {
pub:
	whole_word bool
}

fn literal_matches(text &string, query &string, options SearchOptions) []SelectionRange {
	mut matches := []SelectionRange{}
	if query.len == 0 || query.len > text.len { return matches }
	mut offset := 0
	for {
		found := next_literal_match(text, query, offset) or { break }
		if options.whole_word && !is_whole_word_match(text, found) {
			// A rejected substring can overlap a valid match.
			offset = next_scalar(text, found.start)
			continue
		}
		matches << found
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

fn next_literal_match(text &string, query &string, offset int) ?SelectionRange {
	start := text.index_after(*query, offset) or { return none }
	return SelectionRange{ start: start, end: start + query.len }
}

pub fn (d &Document) matches(query &string, options SearchOptions) []SelectionRange {
	validate_document_text(query) or { return []SelectionRange{} }
	return literal_matches(&d.buffer.snapshot_value.visible_text, query, options)
}

pub fn (mut d Document) find_next(query &string, backwards bool, options SearchOptions) bool {
	matches := d.matches(query, options)
	defer { drop_owned(matches) }
	if matches.len == 0 { return false }
	range := d.selection_range()
	if backwards {
		for i := matches.len - 1; i >= 0; i-- {
			if matches[i].end <= range.start {
				d.select_range(matches[i].start, matches[i].end)
				return true
			}
		}
		last := matches[matches.len - 1]
		d.select_range(last.start, last.end)
	} else {
		for found in matches {
			if found.start >= range.end {
				d.select_range(found.start, found.end)
				return true
			}
		}
		d.select_range(matches[0].start, matches[0].end)
	}
	return true
}

pub fn (mut d Document) replace_next(query &string, replacement &string, options SearchOptions) !bool {
	validate_document_text(query)!
	validate_document_text(replacement)!
	if query.len == 0 { return false }
	selection := d.selection_range()
	selected := d.selected_text()
	defer { drop_owned(selected) }
	if selected != *query || (options.whole_word && !is_whole_word_match(&d.buffer.snapshot_value.visible_text, selection)) {
		if !d.find_next(query, false, options) { return false }
	}
	d.break_undo_group()
	d.insert(replacement.clone())!
	d.break_undo_group()
	d.find_next(query, false, options)
	return true
}

pub fn (mut d Document) replace_all(query &string, replacement &string, options SearchOptions) !int {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(query)!
	validate_document_text(replacement)!
	found := d.matches(query, options)
	defer { drop_owned(found) }
	if found.len == 0 { return 0 }
	normalized := tb.normalize_text(replacement)
	if *query == normalized { return found.len }
	mut edits := []tb.TextEdit{cap: found.len}
	for range in found {
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized.clone() }
	}
	cursor := found[0].start + normalized.len
	d.apply_separate_edits(edits, SelectionState{ cursor: cursor, anchor: cursor })
	return found.len
}
