// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

pub fn (mut highlights SyntaxHighlights) inside_delimiters(document &Document) ?SelectionRange {
	return highlights.delimiter_selection(document, .inside)
}

pub fn (mut highlights SyntaxHighlights) around_delimiters(document &Document) ?SelectionRange {
	return highlights.delimiter_selection(document, .around)
}

fn (mut highlights SyntaxHighlights) delimiter_selection(document &Document, mode EnclosingBracketMode) ?SelectionRange {
	selection := document.selection_range()
	if quote := highlights.enclosing_quote(document, selection) {
		range := if mode == .inside {
			quote.content
		} else {
			SelectionRange{ start: quote.start, end: quote.end }
		}
		if !selection_contains(selection, range) { return range }
	}
	return highlights.find_enclosing_brackets(document, mode)
}

pub fn (mut d Document) remove_enclosing_brackets(mut highlights SyntaxHighlights) ! {
	d.remove_enclosing_pair(mut highlights, .remove)!
}

pub fn (mut d Document) remove_enclosing_delimiters(mut highlights SyntaxHighlights) ! {
	d.remove_enclosing_pair(mut highlights, .remove_delimiters)!
}

fn (mut d Document) remove_enclosing_pair(mut highlights SyntaxHighlights, mode EnclosingBracketMode) ! {
	if d.read_only { return error('The document is read-only.') }
	if mode == .remove_delimiters {
		if quote := highlights.enclosing_quote(&d, d.selection_range()) {
			d.remove_pair(quote.start, quote.content, quote.end)
			return
		}
	}
	pair := highlights.find_enclosing_brackets(&d, mode) or {
		return error(if mode == .remove_delimiters { 'No enclosing delimiter pair.' } else { 'No enclosing bracket pair.' })
	}
	d.remove_pair(pair.start, SelectionRange{ start: pair.start + 1, end: pair.end - 1 }, pair.end)
}

fn (mut d Document) remove_pair(start int, content SelectionRange, end int) {
	d.apply_edits_preserving_selection([
		tb.TextEdit{ range: tb.Range[int]{ start: start, end: content.start } },
		tb.TextEdit{ range: tb.Range[int]{ start: content.end, end: end } },
	])
}

fn (mut highlights SyntaxHighlights) enclosing_quote(document &Document, selection SelectionRange) ?QuotedRange {
	end_row := document.position(selection.end).row + 1
	highlights.prepare(document, end_row)
	if highlights.language.is_prose() {
		highlights.extend_plain_quotes(document, end_row)
	} else {
		// The lexer may have reached the caret before closing its string.
		for highlights.state.quote != 0 && highlights.state.quoted_start <= selection.start
			&& highlights.lines.len < document.line_count() {
			highlights.extend_lines(document, highlights.lines.len + 1)
		}
	}
	quote := highlights.quoted_range_at(selection.start)?
	if quote.end < selection.end { return none }
	return quote
}

fn selection_contains(outer SelectionRange, inner SelectionRange) bool {
	return outer.start <= inner.start && outer.end >= inner.end
}

fn (highlights &SyntaxHighlights) quoted_range_at(offset int) ?QuotedRange {
	mut first := 0
	mut last := highlights.quoted_ranges.len
	for first < last {
		middle := (first + last) / 2
		if highlights.quoted_ranges[middle].end <= offset {
			first = middle + 1
		} else {
			last = middle
		}
	}
	if first == highlights.quoted_ranges.len || highlights.quoted_ranges[first].start > offset { return none }
	return highlights.quoted_ranges[first]
}

fn (mut highlights SyntaxHighlights) extend_plain_quotes(document &Document, end_row int) {
	for row in highlights.plain_quote_rows .. imin(end_row, document.line_count()) {
		line := document.line(row)
		defer { drop_owned(line) }
		scan_plain_quotes(&line, document.line_start(row), mut highlights.quoted_ranges)
		highlights.plain_quote_rows = row + 1
	}
}

fn scan_plain_quotes(line &string, line_start int, mut ranges []QuotedRange) {
	mut offset := 0
	for offset < line.len {
		quote := (*line)[offset]
		if quote == `\\` && offset + 1 < line.len {
			offset += 2
			continue
		}
		if is_quote_delimiter(quote) && (quote != `'` || offset == 0 || !identifier_continue((*line)[offset - 1])) {
			mut state := LineSyntaxState{
				quote: quote
				quoted_start: line_start + offset
				content_start: line_start + offset + 1
			}
			offset = string_end(line, line_start, offset + 1, .plain, mut state, mut ranges)
		} else {
			offset++
		}
	}
}
