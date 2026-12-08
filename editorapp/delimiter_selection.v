// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub fn (mut highlights SyntaxHighlights) inside_delimiters(document &Document) ?SelectionRange {
	return highlights.delimiter_selection(document, .inside)
}

pub fn (mut highlights SyntaxHighlights) around_delimiters(document &Document) ?SelectionRange {
	return highlights.delimiter_selection(document, .around)
}

fn (mut highlights SyntaxHighlights) delimiter_selection(document &Document, mode EnclosingBracketMode) ?SelectionRange {
	selection := document.selection_range()
	end_row := document.position(selection.end).row + 1
	highlights.prepare(document, end_row)
	if highlights.language == .plain {
		highlights.extend_plain_quotes(document, end_row)
	} else {
		// The lexer may have reached the caret before closing its string.
		for highlights.state.quote != 0 && highlights.state.quoted_start <= selection.start
			&& highlights.lines.len < document.line_count() {
			highlights.extend_lines(document, highlights.lines.len + 1)
		}
	}
	if quote := highlights.quoted_range_at(selection.start) {
		if quote.end >= selection.end {
			range := if mode == .inside {
				quote.content
			} else {
				SelectionRange{ start: quote.start, end: quote.end }
			}
			if !selection_contains(selection, range) { return range }
		}
	}
	return highlights.find_enclosing_brackets(document, mode)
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
		line_start := document.line_start(row)
		mut offset := 0
		for offset < line.len {
			quote := line[offset]
			if quote == `\\` && offset + 1 < line.len {
				offset += 2
				continue
			}
			if quote in [`"`, `'`, `\``] && (quote != `'` || offset == 0 || !identifier_continue(line[offset - 1])) {
				mut state := LineSyntaxState{
					quote: quote
					quoted_start: line_start + offset
					content_start: line_start + offset + 1
				}
				offset = string_end(&line, line_start, offset + 1, .plain, mut state, mut highlights.quoted_ranges)
			} else {
				offset++
			}
		}
		highlights.plain_quote_rows = row + 1
	}
}
