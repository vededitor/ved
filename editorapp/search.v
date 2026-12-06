// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete local-document operations for the search controller's native
// searchable-item boundary. Regex, project-wide search and remote items retain
// their existing explicit adapters; this host implements literal UTF-8 search.
module editorapp

import textbuffer as tb

fn literal_matches(text &string, query &string) []SelectionRange {
	mut matches := []SelectionRange{}
	if query.len == 0 || query.len > text.len { return matches }
	mut offset := 0
	for offset + query.len <= text.len {
		if (*text)[offset..offset + query.len] == *query {
			matches << SelectionRange{ start: offset, end: offset + query.len }
			offset += query.len
		} else {
			offset = next_scalar(text, offset)
		}
	}
	return matches
}

pub fn (d &Document) matches(query &string) []SelectionRange {
	validate_document_text(query) or { return []SelectionRange{} }
	return literal_matches(&d.buffer.snapshot_value.visible_text, query)
}

pub fn (mut d Document) find_next(query &string, backwards bool) bool {
	matches := d.matches(query)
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

pub fn (mut d Document) replace_next(query &string, replacement &string) !bool {
	validate_document_text(query)!
	validate_document_text(replacement)!
	if query.len == 0 { return false }
	if d.selected_text() != *query {
		if !d.find_next(query, false) { return false }
	}
	d.break_undo_group()
	d.insert(replacement.clone())!
	d.break_undo_group()
	d.find_next(query, false)
	return true
}

pub fn (mut d Document) replace_all(query &string, replacement &string) !int {
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(query)!
	validate_document_text(replacement)!
	found := d.matches(query)
	if found.len == 0 { return 0 }
	normalized := tb.normalize_text(replacement)
	if *query == normalized { return found.len }
	mut edits := []tb.TextEdit{cap: found.len}
	for range in found {
		edits << tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: normalized.clone() }
	}
	before := SelectionState{ cursor: d.cursor, anchor: d.anchor }
	d.break_undo_group()
	d.buffer.start_transaction()
	d.buffer.edit(edits)
	d.cursor = found[0].start + normalized.len
	d.anchor = d.cursor
	completed := d.buffer.end_transaction() or { panic('Replacement transaction was not recorded.') }
	d.record_selection(completed.id, before)
	d.refresh_index()
	d.break_undo_group()
	return found.len
}
