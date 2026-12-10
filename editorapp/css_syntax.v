// SPDX-License-Identifier: GPL-3.0-or-later
// CSS highlighting that follows Zed's CSS highlight query.
module editorapp

const css_at_keyword_queries = ['and', 'or', 'not', 'only']

// CssLine collects a line's spans and tokens in order.
struct CssLine {
mut:
	spans  []SyntaxSpan
	tokens []SyntaxSpan
}

fn (mut c CssLine) token(start int, end int, kind SyntaxKind) {
	if end > start { c.tokens << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn (mut c CssLine) span(start int, end int, kind SyntaxKind) {
	if end > start { c.spans << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn css_name_char(ch u8) bool {
	return identifier_continue(ch) || ch == `-` || ch >= 0x80
}

fn css_name_end(line &string, at int, end int) int {
	mut next := at
	for next < end && (css_name_char((*line)[next]) || ((*line)[next] == `\\` && next + 1 < end)) {
		if (*line)[next] == `\\` { next++ }
		next++
	}
	return next
}

// css_statement_kind decides what a statement at `at` is: a declaration when
// a colon comes before any `{`, `;` or `}` inside a block, else a selector.
fn css_declaration_follows(line &string, at int, end int) bool {
	mut index := at
	mut paren := 0
	for index < end {
		ch := (*line)[index]
		if ch == `(` { paren++ }
		if ch == `)` { paren-- }
		if ch in [`{`, `}`] { return false }
		if ch == `;` { return true }
		if ch == `/` && index + 1 < end && (*line)[index + 1] == `*` { break }
		index++
	}
	// A colon before the end of the line, outside parentheses, followed by a
	// space or a value, makes a declaration such as `color: red`.
	index = at
	paren = 0
	for index < end {
		ch := (*line)[index]
		if ch == `(` { paren++ }
		if ch == `)` { paren-- }
		if ch == `:` && paren == 0 {
			after := if index + 1 < end { (*line)[index + 1] } else { u8(0) }
			// `a:hover` has no space; `color:red` is rare in a line without `{`.
			return after in [` `, `\t`, 0] || !css_name_char(after)
		}
		index++
	}
	return false
}

// css_line returns a CSS line's lexical spans and appends its color tokens.
fn css_line(line &string, line_start int, mut state LineSyntaxState, mut block_comments []SelectionRange,
	mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut c := CssLine{}
	mut at := 0
	if state.css_comment {
		at = css_comment(line, line_start, 0, end, mut c, mut state, mut block_comments)
	}
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		if ch == `/` && at + 1 < end && (*line)[at + 1] == `*` {
			state.css_comment = true
			state.css_comment_start = line_start + at
			start := at
			at = css_comment(line, line_start, at + 2, end, mut c, mut state, mut block_comments)
			if c.spans.len > 0 {
				last := c.spans.pop()
				c.span(start, last.end, .comment)
			}
			continue
		}
		if ch == `}` {
			if state.css_depth > 0 { state.css_depth-- }
			if state.css_depth < state.css_keyframes_depth { state.css_keyframes_depth = 0 }
			state.css_value = false
			c.token(at, at + 1, .punctuation)
			at++
			continue
		}
		if ch == `{` {
			state.css_depth++
			state.css_value = false
			state.css_prelude = 0
			c.token(at, at + 1, .punctuation)
			at++
			continue
		}
		if ch == `;` {
			state.css_value = false
			state.css_prelude = 0
			c.token(at, at + 1, .punctuation)
			at++
			continue
		}
		if state.css_value {
			at = css_value(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
			continue
		}
		if ch == `@` {
			name_end := css_name_end(line, at + 1, end)
			c.span(at, name_end, .keyword)
			state.css_prelude = if word_is(line, at + 1, name_end, 'keyframes') || word_is(line, at + 1, name_end, '-webkit-keyframes') {
				u8(2)
			} else {
				u8(1)
			}
			at = name_end
			continue
		}
		if state.css_prelude > 0 {
			at = css_prelude(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
			continue
		}
		if state.css_depth > 0 && css_name_char(ch) && css_declaration_follows(line, at, end) {
			// A declaration: its property, then its value.
			name_end := css_name_end(line, at, end)
			if !(name_end - at >= 2 && (*line)[at] == `-` && (*line)[at + 1] == `-`) {
				c.token(at, name_end, .property)
			}
			at = name_end
			colon := css_skip(line, at, end)
			if colon < end && (*line)[colon] == `:` {
				c.token(colon, colon + 1, .punctuation)
				at = colon + 1
				state.css_value = true
			}
			continue
		}
		at = css_selector(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
	}
	tokens << c.tokens
	return c.spans
}

fn css_skip(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

fn css_comment(line &string, line_start int, from int, end int, mut c CssLine, mut state LineSyntaxState,
	mut block_comments []SelectionRange) int {
	mut at := from
	for at + 1 < end {
		if (*line)[at] == `*` && (*line)[at + 1] == `/` {
			at += 2
			state.css_comment = false
			block_comments << SelectionRange{ start: state.css_comment_start, end: line_start + at }
			c.span(from, at, .comment)
			return at
		}
		at++
	}
	c.span(from, end, .comment)
	return end
}

fn css_string(line &string, line_start int, start int, end int, mut c CssLine, mut quoted_ranges []QuotedRange) int {
	quote := (*line)[start]
	mut at := start + 1
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			at += 2
			continue
		}
		at++
		if ch == quote {
			quoted_ranges << QuotedRange{
				start: line_start + start
				end: line_start + at
				content: SelectionRange{ start: line_start + start + 1, end: line_start + at - 1 }
			}
			break
		}
	}
	c.span(start, at, .string_literal)
	return at
}

// css_selector highlights one selector token and returns where it ends.
fn css_selector(line &string, line_start int, at int, end int, mut c CssLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	ch := (*line)[at]
	next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
	if ch == `.` && css_name_char(next) {
		c.token(at, at + 1, .punctuation)
		name_end := css_name_end(line, at + 1, end)
		c.token(at + 1, name_end, .selector)
		return name_end
	}
	if ch == `#` && css_name_char(next) {
		c.token(at, at + 1, .punctuation)
		name_end := css_name_end(line, at + 1, end)
		c.token(at + 1, name_end, .selector)
		return name_end
	}
	if ch == `:` {
		colons := if next == `:` { 2 } else { 1 }
		c.token(at, at + colons, .punctuation)
		name_end := css_name_end(line, at + colons, end)
		c.token(at + colons, name_end, .attribute)
		return name_end
	}
	if ch in [`*`, `&`] {
		c.token(at, at + 1, .attribute)
		return at + 1
	}
	if ch in [`>`, `+`, `~`] {
		c.token(at, at + 1, .operator)
		return at + 1
	}
	if ch == `,` {
		c.token(at, at + 1, .punctuation)
		return at + 1
	}
	if ch in [`(`, `)`] {
		c.token(at, at + 1, .punctuation)
		return at + 1
	}
	if ch == `[` {
		// An attribute selector: its name, operator and value.
		c.token(at, at + 1, .punctuation)
		mut pos := css_skip(line, at + 1, end)
		name_end := css_name_end(line, pos, end)
		c.token(pos, name_end, .attribute)
		pos = css_skip(line, name_end, end)
		mut operator := pos
		for operator < end && (*line)[operator] in [`=`, `^`, `$`, `*`, `~`, `|`] { operator++ }
		c.token(pos, operator, .operator)
		pos = css_skip(line, operator, end)
		if pos < end && (*line)[pos] in [`"`, `'`] {
			pos = css_string(line, line_start, pos, end, mut c, mut quoted_ranges)
		} else {
			value_end := css_name_end(line, pos, end)
			c.span(pos, value_end, .string_literal)
			pos = value_end
		}
		pos = css_skip(line, pos, end)
		if pos < end && (*line)[pos] == `]` {
			c.token(pos, pos + 1, .punctuation)
			pos++
		}
		return pos
	}
	if decimal_digit(ch) {
		// Keyframe selectors such as `50%`, and arguments such as `2n+1`.
		return css_number(line, at, end, mut c)
	}
	if css_name_char(ch) {
		name_end := css_name_end(line, at, end)
		if state.css_depth > 0 && state.css_keyframes_depth > 0 && state.css_depth == state.css_keyframes_depth
			&& (word_is(line, at, name_end, 'from') || word_is(line, at, name_end, 'to')) {
			c.span(at, name_end, .keyword)
		} else {
			c.token(at, name_end, .attribute)
		}
		return name_end
	}
	if ch in [`"`, `'`] { return css_string(line, line_start, at, end, mut c, mut quoted_ranges) }
	return at + 1
}

// css_prelude highlights an at-rule's prelude, such as a media query.
fn css_prelude(line &string, line_start int, at int, end int, mut c CssLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	ch := (*line)[at]
	if ch == `(` {
		// A feature such as `(max-width: 600px)`.
		c.token(at, at + 1, .punctuation)
		mut pos := css_skip(line, at + 1, end)
		name_end := css_name_end(line, pos, end)
		colon := css_skip(line, name_end, end)
		if colon < end && (*line)[colon] == `:` {
			c.token(pos, name_end, .property)
			c.token(colon, colon + 1, .punctuation)
			pos = colon + 1
		} else {
			c.token(pos, name_end, .property)
			pos = name_end
		}
		for pos < end && (*line)[pos] != `)` {
			if (*line)[pos] in [` `, `\t`] {
				pos++
				continue
			}
			pos = css_value_token(line, line_start, pos, end, mut c, mut state, mut quoted_ranges)
		}
		if pos < end {
			c.token(pos, pos + 1, .punctuation)
			pos++
		}
		return pos
	}
	if css_name_char(ch) {
		name_end := css_name_end(line, at, end)
		if word_in(line, at, name_end, css_at_keyword_queries) {
			c.span(at, name_end, .keyword)
		} else if name_end < end && (*line)[name_end] == `(` {
			return css_value_token(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
		} else {
			c.token(at, name_end, .constant)
			if state.css_prelude == 2 { state.css_keyframes_depth = state.css_depth + 1 }
		}
		return name_end
	}
	return css_value_token(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
}

// css_value highlights a declaration value up to `;` or `}`.
fn css_value(line &string, line_start int, at int, end int, mut c CssLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	return css_value_token(line, line_start, at, end, mut c, mut state, mut quoted_ranges)
}

fn css_value_token(line &string, line_start int, at int, end int, mut c CssLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	ch := (*line)[at]
	next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
	if ch in [`"`, `'`] { return css_string(line, line_start, at, end, mut c, mut quoted_ranges) }
	if ch == `#` && (css_name_char(next)) {
		name_end := css_name_end(line, at + 1, end)
		c.token(at, name_end, .number)
		return name_end
	}
	if ch == `!` {
		name_end := css_name_end(line, css_skip(line, at + 1, end), end)
		c.span(at, name_end, .keyword)
		return name_end
	}
	if decimal_digit(ch) || (ch == `.` && decimal_digit(next))
		|| (ch in [`-`, `+`] && (decimal_digit(next) || (next == `.` && at + 2 < end && decimal_digit((*line)[at + 2])))
		&& (at == 0 || !css_name_char((*line)[at - 1]))) {
		return css_number(line, at, end, mut c)
	}
	if ch == `-` && next in [` `, `\t`, 0] {
		c.token(at, at + 1, .operator)
		return at + 1
	}
	if css_name_char(ch) {
		mut name_end := css_name_end(line, at, end)
		// A plain value such as `bg.png` continues across dots.
		for name_end + 1 < end && (*line)[name_end] == `.` && css_name_char((*line)[name_end + 1]) {
			name_end = css_name_end(line, name_end + 1, end)
		}
		custom := name_end - at >= 2 && ch == `-` && next == `-`
		if name_end < end && (*line)[name_end] == `(` {
			c.token(at, name_end, .function)
			c.token(name_end, name_end + 1, .punctuation)
			return name_end + 1
		}
		if !custom { c.token(at, name_end, .constant) }
		return name_end
	}
	if ch in [`(`, `)`, `[`, `]`] {
		c.token(at, at + 1, .punctuation)
		return at + 1
	}
	if ch in [`,`, `:`, `.`] {
		c.token(at, at + 1, .punctuation)
		return at + 1
	}
	if ch in [`/`, `*`, `+`, `-`, `=`, `~`, `>`, `|`] {
		c.token(at, at + 1, .operator)
		return at + 1
	}
	return at + 1
}

// css_number highlights a number and its unit.
fn css_number(line &string, at int, end int, mut c CssLine) int {
	mut pos := at
	if pos < end && (*line)[pos] in [`-`, `+`] { pos++ }
	for pos < end && decimal_digit((*line)[pos]) { pos++ }
	if pos < end && (*line)[pos] == `.` && pos + 1 < end && decimal_digit((*line)[pos + 1]) {
		pos++
		for pos < end && decimal_digit((*line)[pos]) { pos++ }
	}
	if pos + 1 < end && (*line)[pos] in [`e`, `E`] && decimal_digit((*line)[pos + 1]) {
		pos++
		for pos < end && decimal_digit((*line)[pos]) { pos++ }
	}
	mut unit := pos
	if unit < end && (*line)[unit] == `%` {
		unit++
	} else {
		for unit < end && ((*line)[unit].is_letter()) { unit++ }
	}
	c.span(at, pos, .number)
	if unit + 1 < end && (*line)[unit] == `/` && decimal_digit((*line)[unit + 1]) {
		// Zed reads the rest of a shorthand such as `14px/1.5` as a plain value.
		mut rest := unit + 1
		for rest < end && (decimal_digit((*line)[rest]) || (*line)[rest] == `.` || (*line)[rest].is_letter()) { rest++ }
		c.token(pos, rest, .constant)
		return rest
	}
	c.token(pos, unit, .type_name)
	return unit
}
