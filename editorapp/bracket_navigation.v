// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub struct BracketMatch implements Copy {
pub:
	source int
	target int
}

fn opening_bracket(close u8) u8 {
	return match close {
		`)` { `(` }
		`]` { `[` }
		`}` { `{` }
		else { 0 }
	}
}

fn is_bracket(text &string, offset int) bool {
	return offset >= 0 && offset < text.len && (*text)[offset] in [`(`, `)`, `[`, `]`, `{`, `}`]
}

pub fn (mut highlights SyntaxHighlights) matching_brackets(document &Document) ?BracketMatch {
	if document.has_selection() { return none }
	cursor := document.cursor
	text := &document.buffer.snapshot_value.visible_text
	if !is_bracket(text, cursor) && !is_bracket(text, cursor - 1) { return none }
	highlights.prepare(document, document.position(cursor).row + 1)
	if highlights.bracket_cursor == cursor { return highlights.bracket_match }
	highlights.bracket_cursor = cursor
	highlights.bracket_match = if pair := highlights.bracket_pair(document, cursor) {
		?BracketMatch(pair)
	} else {
		highlights.bracket_pair(document, cursor - 1)
	}
	return highlights.bracket_match
}

fn (mut highlights SyntaxHighlights) bracket_pair(document &Document, source int) ?BracketMatch {
	text := &document.buffer.snapshot_value.visible_text
	if !is_bracket(text, source) { return none }
	mut row := document.position(source).row
	if !highlights.is_code(row, source - document.line_start(row)) { return none }
	ch := (*text)[source]
	closing := closing_bracket(ch)
	forward := closing != 0
	direction := if forward { 1 } else { -1 }
	mut expected := [if forward { closing } else { opening_bracket(ch) }]
	defer { drop_owned(expected) }
	mut offset := source + direction
	for row >= 0 && row < document.line_count() {
		highlights.extend_lines(document, row + 1)
		start := document.line_start(row)
		end := document.line_end(row)
		for offset >= start && offset < end {
			if is_bracket(text, offset) && highlights.is_code(row, offset - start) {
				token := (*text)[offset]
				partner := if forward { closing_bracket(token) } else { opening_bracket(token) }
				if partner != 0 {
					expected << partner
				} else {
					if expected.pop() != token { return none }
					if expected.len == 0 { return BracketMatch{ source: source, target: offset } }
				}
			}
			offset += direction
		}
		row += direction
		offset = if forward { document.line_start(row) } else { document.line_end(row) - 1 }
	}
	return none
}
