// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

pub struct BracketMatch implements Copy {
pub:
	source int
	target int
}

struct BracketOpening implements Copy {
	offset int
	closer u8
}

enum EnclosingBracketMode {
	expand_selection
	inside
	around
	remove
	remove_delimiters
	jump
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

pub fn (mut highlights SyntaxHighlights) enclosing_brackets(document &Document) ?SelectionRange {
	return highlights.find_enclosing_brackets(document, .expand_selection)
}

pub fn (mut highlights SyntaxHighlights) enclosing_bracket_at_caret(document &Document) ?int {
	pair := highlights.find_enclosing_brackets(document, .jump)?
	return pair.start
}

fn (mut highlights SyntaxHighlights) find_enclosing_brackets(document &Document, mode EnclosingBracketMode) ?SelectionRange {
	selection := if mode == .jump {
		SelectionRange{ start: document.cursor, end: document.cursor }
	} else {
		document.selection_range()
	}
	latest_opening := if mode == .jump { selection.start - 1 } else { selection.start }
	text := &document.buffer.snapshot_value.visible_text
	highlights.prepare(document, 0)
	plain_quotes := mode in [.inside, .around, .remove_delimiters] && highlights.language.is_prose()
	mut openings := []BracketOpening{}
	defer { drop_owned(openings) }
	for row in 0 .. document.line_count() {
		start := document.line_start(row)
		if start > latest_opening && openings.len == 0 { return none }
		if plain_quotes {
			highlights.extend_plain_quotes(document, row + 1)
		} else {
			highlights.extend_lines(document, row + 1)
		}
		for offset in start .. document.line_end(row) {
			if offset > latest_opening && openings.len == 0 { return none }
			if !is_bracket(text, offset) || !highlights.is_code(row, offset - start) { continue }
			if plain_quotes && highlights.quoted_range_at(offset) != none { continue }
			token := (*text)[offset]
			closer := closing_bracket(token)
			if closer != 0 {
				openings << BracketOpening{ offset: offset, closer: closer }
				continue
			}
			if openings.len == 0 { continue }
			opening := openings.pop()
			if opening.closer != token {
				openings.clear()
				continue
			}
			// Inner pairs close first. Expansion skips a pair already selected.
			end := offset + 1
			if opening.offset > latest_opening || end < selection.end || end <= selection.start { continue }
			range := if mode == .inside {
				SelectionRange{ start: opening.offset + 1, end: offset }
			} else {
				SelectionRange{ start: opening.offset, end: end }
			}
			if mode in [.inside, .around, .expand_selection] && selection_contains(selection, range) { continue }
			return range
		}
	}
	return none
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

// enclosing_bracket_highlight is Zed's matching bracket highlight
// (refresh_matching_bracket_highlights): with an empty selection, the
// innermost pair from the language's brackets query whose opening starts
// at or before the caret and whose closing ends at or after it. The pairs
// are parentheses, square brackets and braces in code, and the quotes
// around a string on the caret's line. Plain Text has no brackets query.
pub fn (mut highlights SyntaxHighlights) enclosing_bracket_highlight(document &Document) ?BracketMatch {
	if document.has_selection() { return none }
	cursor := document.cursor
	row := document.position(cursor).row
	highlights.prepare(document, row + 1)
	if highlights.language == .plain { return none }
	if highlights.enclosing_cursor == cursor { return highlights.enclosing_match }
	highlights.enclosing_cursor = cursor
	text := &document.buffer.snapshot_value.visible_text
	mut best := ?BracketMatch(none)
	// The pairs that start or end at the caret.
	for source in [cursor, cursor - 1] {
		if !is_bracket(text, source) { continue }
		ch := (*text)[source]
		if (source == cursor) != (closing_bracket(ch) != 0) { continue }
		if pair := highlights.bracket_pair(document, source) {
			best = smaller_pair(best, pair)
		}
	}
	// The pair around the caret: the first unmatched opening before it.
	if opening := highlights.unmatched_opening(document, cursor) {
		if pair := highlights.bracket_pair(document, opening) {
			best = smaller_pair(best, pair)
		}
	}
	if quotes := highlights.quotes_around(document, row, cursor) {
		best = smaller_pair(best, quotes)
	}
	if angles := highlights.angles_around(document, row, cursor) {
		best = smaller_pair(best, angles)
	}
	highlights.enclosing_match = best
	return best
}

fn pair_length(pair BracketMatch) int {
	return imax(pair.source, pair.target) - imin(pair.source, pair.target) + 1
}

fn smaller_pair(current ?BracketMatch, candidate BracketMatch) ?BracketMatch {
	if existing := current {
		if pair_length(existing) < pair_length(candidate) { return existing }
	}
	return candidate
}

fn (mut highlights SyntaxHighlights) unmatched_opening(document &Document, cursor int) ?int {
	text := &document.buffer.snapshot_value.visible_text
	mut closers := []u8{}
	defer { drop_owned(closers) }
	mut row := document.position(cursor).row
	mut offset := cursor - 1
	for row >= 0 {
		start := document.line_start(row)
		for offset >= start {
			if is_bracket(text, offset) && highlights.is_code(row, offset - start) {
				token := (*text)[offset]
				closer := closing_bracket(token)
				if closer == 0 {
					closers << token
				} else if closers.len == 0 {
					return offset
				} else {
					closers.pop()
				}
			}
			offset--
		}
		row--
		offset = start - 2
	}
	return none
}

// quotes_around finds the string quotes on the caret's line that enclose
// it or end at it, as the brackets queries pair a string's quotes.
fn (mut highlights SyntaxHighlights) quotes_around(document &Document, row int, cursor int) ?BracketMatch {
	quotes := match highlights.language {
		.rust, .c, .cpp { '"\'' }
		.javascript, .typescript, .tsx, .shell { '"\'`' }
		.golang { '"`' }
		.python, .json, .jsonc, .yaml, .css, .env { '"\'' }
		else { '' }
	}
	if quotes.len == 0 { return none }
	text := &document.buffer.snapshot_value.visible_text
	start := document.line_start(row)
	end := document.line_end(row)
	mut open := -1
	mut quote := u8(0)
	for offset in start .. end {
		ch := (*text)[offset]
		if ch !in quotes.bytes() || !highlights.is_string(row, offset - start) { continue }
		mut backslashes := 0
		for before := offset - 1; before >= start && (*text)[before] == `\\`; before-- { backslashes++ }
		if backslashes % 2 == 1 { continue }
		if open < 0 {
			open = offset
			quote = ch
		} else if ch == quote {
			if open <= cursor && offset + 1 >= cursor { return BracketMatch{ source: open, target: offset } }
			open = -1
		}
	}
	return none
}

// angles_around finds the type arguments' angle brackets on the caret's
// line that enclose it, which Rust's and TypeScript's brackets queries
// pair: a `<` right after a name or `::`, closed on the same line.
fn (mut highlights SyntaxHighlights) angles_around(document &Document, row int, cursor int) ?BracketMatch {
	if highlights.language !in [.rust, .typescript, .tsx] { return none }
	text := &document.buffer.snapshot_value.visible_text
	start := document.line_start(row)
	end := document.line_end(row)
	mut best := ?BracketMatch(none)
	for open in start .. end {
		if (*text)[open] != `<` || open == start || !highlights.is_code(row, open - start) { continue }
		before := (*text)[open - 1]
		if !(before.is_letter() || before.is_digit() || before == `_` || before == `:`) { continue }
		if open + 1 < end && (*text)[open + 1] in [`=`, `<`] { continue }
		mut depth := 0
		for close in open + 1 .. end {
			ch := (*text)[close]
			if ch in [`;`, `{`, `}`, `=`] && !(ch == `=` && close + 1 < end && (*text)[close + 1] == `>`) { break }
			if ch == `<` { depth++ }
			if ch == `>` && (*text)[close - 1] !in [`-`, `=`] {
				if depth > 0 {
					depth--
					continue
				}
				if open <= cursor && close + 1 >= cursor {
					best = smaller_pair(best, BracketMatch{ source: open, target: close })
				}
				break
			}
		}
	}
	return best
}
