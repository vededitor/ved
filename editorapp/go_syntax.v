// SPDX-License-Identifier: GPL-3.0-or-later
// Go highlighting that follows Zed's Go highlight query. Types are found by
// parsing type expressions where Go's grammar expects them.
module editorapp

const go_keywords = ['break', 'case', 'chan', 'const', 'continue', 'default', 'defer', 'else', 'fallthrough', 'for',
	'func', 'go', 'goto', 'if', 'import', 'interface', 'map', 'package', 'range', 'return', 'select', 'struct',
	'switch', 'type', 'var']

const go_operators = ['<<=', '>>=', '&^=', '...', '&&', '||', '<-', '++', '--', '==', '!=', '<=', '>=', ':=', '+=',
	'-=', '*=', '/=', '%=', '&=', '|=', '^=', '<<', '>>', '&^', '+', '-', '*', '/', '%', '&', '|', '^', '<', '>', '=',
	'!', '~']

const go_max_frames = 32

const go_directive = '//go:'
const go_build_directive = '// +build'

// Bracket frames on the Go stack.
const go_block = u8(`b`)
const go_params = u8(`p`)
const go_struct = u8(`s`)
const go_interface = u8(`i`)
const go_composite = u8(`c`)
const go_group = u8(`g`)
const go_type_group = u8(`y`)
const go_var_group = u8(`v`)
const go_const_group = u8(`k`)
const go_import_group = u8(`m`)

fn (state &LineSyntaxState) go_frame() u8 {
	return if state.go_depth > 0 && state.go_depth <= go_max_frames { state.go_frames[state.go_depth - 1] } else { u8(0) }
}

fn (mut state LineSyntaxState) go_push(frame u8) {
	if state.go_depth < go_max_frames { state.go_frames[state.go_depth] = frame }
	state.go_depth++
}

fn (mut state LineSyntaxState) go_pop() u8 {
	frame := state.go_frame()
	if state.go_depth > 0 { state.go_depth-- }
	return frame
}

// GoLine carries a line's scanning state between the parsing functions.
struct GoLine {
	line_start int
	end        int
mut:
	spans  []SyntaxSpan
	tokens []SyntaxSpan
}

fn (mut g GoLine) token(start int, end int, kind SyntaxKind) {
	if end > start { g.tokens << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn (mut g GoLine) span(start int, end int, kind SyntaxKind) {
	if end > start { g.spans << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn go_space(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

fn go_word_end(line &string, at int, end int) int {
	mut next := at
	for next < end && (identifier_continue((*line)[next]) || (*line)[next] >= 0x80) { next++ }
	return next
}

fn go_is_word(line &string, at int, end int, word string) bool {
	word_end := go_word_end(line, at, end)
	return word_is(line, at, word_end, word)
}

// go_type parses a type expression at `at` and returns its end. Struct and
// interface bodies that continue on later lines open frames.
fn go_type(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := go_space(line, at, end)
	if pos >= end { return pos }
	ch := (*line)[pos]
	if ch == `*` || ch == `~` {
		g.token(pos, pos + 1, .operator)
		return go_type(line, pos + 1, end, mut g, mut state)
	}
	if ch == `.` && pos + 2 < end && (*line)[pos + 1] == `.` && (*line)[pos + 2] == `.` {
		g.token(pos, pos + 3, .operator)
		return go_type(line, pos + 3, end, mut g, mut state)
	}
	if ch == `<` && pos + 1 < end && (*line)[pos + 1] == `-` {
		g.token(pos, pos + 2, .operator)
		return go_type(line, pos + 2, end, mut g, mut state)
	}
	if ch == `[` {
		g.token(pos, pos + 1, .punctuation)
		mut close := pos + 1
		mut depth := 1
		for close < end {
			if (*line)[close] == `[` { depth++ }
			if (*line)[close] == `]` {
				depth--
				if depth == 0 { break }
			}
			close++
		}
		if close >= end { return end }
		// An array length.
		go_expression(line, pos + 1, close, mut g, mut state)
		g.token(close, close + 1, .punctuation)
		return go_type(line, close + 1, end, mut g, mut state)
	}
	if ch == `(` {
		g.token(pos, pos + 1, .punctuation)
		inner := go_type(line, pos + 1, end, mut g, mut state)
		close := go_space(line, inner, end)
		if close < end && (*line)[close] == `)` {
			g.token(close, close + 1, .punctuation)
			return close + 1
		}
		return close
	}
	if !identifier_start(ch) { return pos }
	word_end := go_word_end(line, pos, end)
	if word_is(line, pos, word_end, 'map') {
		g.span(pos, word_end, .keyword)
		open := go_space(line, word_end, end)
		if open < end && (*line)[open] == `[` {
			g.token(open, open + 1, .punctuation)
			key_end := go_type(line, open + 1, end, mut g, mut state)
			close := go_space(line, key_end, end)
			if close < end && (*line)[close] == `]` {
				g.token(close, close + 1, .punctuation)
				return go_type(line, close + 1, end, mut g, mut state)
			}
			return close
		}
		return word_end
	}
	if word_is(line, pos, word_end, 'chan') {
		g.span(pos, word_end, .keyword)
		mut next := go_space(line, word_end, end)
		if next + 1 < end && (*line)[next] == `<` && (*line)[next + 1] == `-` {
			g.token(next, next + 2, .operator)
			next += 2
		}
		return go_type(line, next, end, mut g, mut state)
	}
	if word_is(line, pos, word_end, 'func') {
		g.span(pos, word_end, .keyword)
		return go_signature(line, word_end, end, mut g, mut state)
	}
	if word_is(line, pos, word_end, 'struct') || word_is(line, pos, word_end, 'interface') {
		g.span(pos, word_end, .keyword)
		frame := if word_is(line, pos, word_end, 'struct') { go_struct } else { go_interface }
		open := go_space(line, word_end, end)
		if open < end && (*line)[open] == `{` {
			g.token(open, open + 1, .punctuation)
			state.go_push(frame)
			return go_body(line, open + 1, end, mut g, mut state)
		}
		return word_end
	}
	// A named type, perhaps qualified by its package and given type arguments.
	mut name_end := word_end
	if word_end + 1 < end && (*line)[word_end] == `.` && identifier_start((*line)[word_end + 1]) {
		g.token(pos, word_end, .namespace)
		g.token(word_end, word_end + 1, .punctuation)
		name_start := word_end + 1
		name_end = go_word_end(line, name_start, end)
		g.token(name_start, name_end, .type_name)
	} else {
		g.token(pos, word_end, .type_name)
	}
	if name_end < end && (*line)[name_end] == `[` {
		g.token(name_end, name_end + 1, .punctuation)
		return go_type_list(line, name_end + 1, `]`, end, mut g, mut state)
	}
	return name_end
}

// go_type_list parses types separated by commas or `|` up to a closing
// bracket, which it consumes.
fn go_type_list(line &string, at int, close u8, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := at
	for pos < end {
		pos = go_space(line, go_type(line, pos, end, mut g, mut state), end)
		if pos >= end { return end }
		ch := (*line)[pos]
		if ch == close {
			g.token(pos, pos + 1, .punctuation)
			return pos + 1
		}
		if ch == `,` {
			g.token(pos, pos + 1, .punctuation)
		} else if ch == `|` {
			g.token(pos, pos + 1, .operator)
		} else {
			return pos
		}
		pos++
	}
	return pos
}

// go_signature parses `(params) results` after `func` or a method name.
fn go_signature(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := go_space(line, at, end)
	if pos < end && (*line)[pos] == `(` {
		pos = go_params(line, pos, end, mut g, mut state)
	}
	if state.go_frame() == go_params && pos >= end { return end }
	return go_results(line, pos, end, mut g, mut state)
}

fn go_results(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	pos := go_space(line, at, end)
	if pos >= end { return pos }
	ch := (*line)[pos]
	if ch == `(` { return go_params(line, pos, end, mut g, mut state) }
	if ch == `{` || ch == `=` || ch == `,` || ch == `)` || ch == `/` || ch == `;` { return pos }
	return go_type(line, pos, end, mut g, mut state)
}

// go_params parses a parameter or result list from its `(`. A list that
// continues past the line opens a frame.
fn go_params(line &string, open int, end int, mut g GoLine, mut state LineSyntaxState) int {
	g.token(open, open + 1, .punctuation)
	close := go_matching(line, open, `(`, `)`, end)
	limit := if close < 0 { end } else { close }
	named := close < 0 || go_list_named(line, open + 1, limit)
	mut pos := go_param_groups(line, open + 1, limit, named, mut g, mut state)
	if close < 0 {
		state.go_push(go_params)
		return end
	}
	pos = close
	g.token(pos, pos + 1, .punctuation)
	return pos + 1
}

// go_param_groups parses `name Type` or `Type` groups between commas.
fn go_param_groups(line &string, from int, limit int, named bool, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := from
	for pos < limit {
		pos = go_space(line, pos, limit)
		if pos >= limit { break }
		ch := (*line)[pos]
		if ch == `,` {
			g.token(pos, pos + 1, .punctuation)
			pos++
			continue
		}
		if ch == `/` && pos + 1 < limit && (*line)[pos + 1] == `/` {
			g.span(pos, limit, .comment)
			return limit
		}
		if named && identifier_start(ch) {
			name_end := go_word_end(line, pos, limit)
			after := go_space(line, name_end, limit)
			if after >= limit || (*line)[after] == `,` {
				// A name sharing the next group's type.
				pos = name_end
				continue
			}
			pos = go_type(line, name_end, limit, mut g, mut state)
		} else {
			pos = go_type(line, pos, limit, mut g, mut state)
		}
		next := go_space(line, pos, limit)
		if next < limit && (*line)[next] != `,` {
			// Skip what the parser did not understand up to the next group.
			mut skip := next
			for skip < limit && (*line)[skip] != `,` { skip++ }
			pos = skip
		} else {
			pos = next
		}
	}
	return limit
}

// go_list_named reports whether a parameter list names its parameters: some
// group holds a name followed by a type.
fn go_list_named(line &string, from int, limit int) bool {
	mut pos := from
	mut depth := 0
	mut group_start := from
	for pos <= limit {
		ch := if pos < limit { (*line)[pos] } else { `,` }
		if ch in [`(`, `[`, `{`] { depth++ }
		if ch in [`)`, `]`, `}`] { depth-- }
		if depth == 0 && ch == `,` {
			start := go_space(line, group_start, pos)
			if start < pos && identifier_start((*line)[start]) {
				word_end := go_word_end(line, start, pos)
				after := go_space(line, word_end, pos)
				if after < pos && (*line)[after] != `.` && !(word_is(line, start, word_end, 'func')
					|| word_is(line, start, word_end, 'map') || word_is(line, start, word_end, 'chan')) {
					return true
				}
			}
			group_start = pos + 1
		}
		pos++
	}
	return false
}

fn go_matching(line &string, open int, opener u8, closer u8, end int) int {
	mut depth := 0
	mut at := open
	for at < end {
		ch := (*line)[at]
		if ch in [`"`, `'`, `\``] {
			quote := ch
			at++
			for at < end && (*line)[at] != quote {
				if (*line)[at] == `\\` && quote != `\`` { at++ }
				at++
			}
		} else if ch == opener {
			depth++
		} else if ch == closer {
			depth--
			if depth == 0 { return at }
		}
		at++
	}
	return -1
}

// go_body parses struct fields or interface elements after `{` on the same
// line, up to the closing brace.
fn go_body(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := go_space(line, at, end)
	for pos < end {
		if (*line)[pos] == `}` {
			state.go_pop()
			g.token(pos, pos + 1, .punctuation)
			return pos + 1
		}
		if (*line)[pos] == `;` {
			g.token(pos, pos + 1, .punctuation)
			pos = go_space(line, pos + 1, end)
			continue
		}
		next := go_member(line, pos, end, mut g, mut state)
		if next <= pos { return pos }
		pos = go_space(line, next, end)
	}
	return pos
}

// go_member parses a struct field or an interface element.
fn go_member(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	pos := go_space(line, at, end)
	if pos >= end || !identifier_start((*line)[pos]) {
		if state.go_frame() == go_interface { return go_type_list_until(line, pos, end, mut g, mut state) }
		return go_type(line, pos, end, mut g, mut state)
	}
	word_end := go_word_end(line, pos, end)
	after := go_space(line, word_end, end)
	next := if after < end { (*line)[after] } else { u8(0) }
	if state.go_frame() == go_interface {
		if next == `(` {
			g.token(pos, word_end, .function)
			return go_signature(line, word_end, end, mut g, mut state)
		}
		// An embedded interface or a type constraint such as `~int | string`.
		return go_type_list_until(line, pos, end, mut g, mut state)
	}
	// Field names, then their type, or an embedded type.
	if next == `,` || (next != 0 && next != `.` && next != `"` && next != `\`` && next != `}` && next != `;`) {
		mut name := pos
		for {
			name_end := go_word_end(line, name, end)
			g.token(name, name_end, .property)
			comma := go_space(line, name_end, end)
			if comma < end && (*line)[comma] == `,` {
				g.token(comma, comma + 1, .punctuation)
				name = go_space(line, comma + 1, end)
				if name < end && identifier_start((*line)[name]) { continue }
				return name
			}
			return go_type(line, name_end, end, mut g, mut state)
		}
	}
	return go_type(line, pos, end, mut g, mut state)
}

// go_expression highlights an expression between at and limit without
// opening frames.
fn go_expression(line &string, at int, limit int, mut g GoLine, mut state LineSyntaxState) {
	mut pos := at
	for pos < limit {
		ch := (*line)[pos]
		if decimal_digit(ch) {
			digits_end := go_number_end(line, pos, limit)
			g.span(pos, digits_end, .number)
			pos = digits_end
		} else if identifier_start(ch) {
			word_end := go_word_end(line, pos, limit)
			go_identifier_token(line, pos, word_end, limit, false, mut g)
			pos = word_end
		} else {
			pos++
		}
	}
}

fn go_identifier_token(line &string, start int, end int, limit int, after_dot bool, mut g GoLine) {
	if !after_dot && (word_is(line, start, end, 'true') || word_is(line, start, end, 'false')) {
		g.token(start, end, .number)
		return
	}
	if !after_dot && (word_is(line, start, end, 'nil') || word_is(line, start, end, 'iota')) {
		g.token(start, end, .constant)
		return
	}
	next := go_space(line, end, limit)
	if next < limit && (*line)[next] == `(` {
		g.token(start, end, .function)
	} else if after_dot {
		g.token(start, end, .property)
	}
}

fn go_number_end(line &string, start int, end int) int {
	mut at := start
	if (*line)[at] == `0` && at + 1 < end && (*line)[at + 1] in [`x`, `X`, `o`, `O`, `b`, `B`] {
		at += 2
		for at < end && ((*line)[at].is_hex_digit() || (*line)[at] == `_` || (*line)[at] == `.`) { at++ }
	} else {
		for at < end && (decimal_digit((*line)[at]) || (*line)[at] == `_`) { at++ }
		if at < end && (*line)[at] == `.` {
			at++
			for at < end && (decimal_digit((*line)[at]) || (*line)[at] == `_`) { at++ }
		}
		if at < end && (*line)[at] in [`e`, `E`] {
			mut exponent := at + 1
			if exponent < end && (*line)[exponent] in [`+`, `-`] { exponent++ }
			if exponent < end && decimal_digit((*line)[exponent]) {
				at = exponent
				for at < end && decimal_digit((*line)[at]) { at++ }
			}
		}
	}
	if at < end && (*line)[at] == `i` { at++ }
	return at
}

fn go_escape_end(line &string, at int, end int) int {
	next := (*line)[at + 1]
	length := match next {
		`x` { 4 }
		`u` { 6 }
		`U` { 10 }
		else { if next >= `0` && next <= `7` { 4 } else { 2 } }
	}
	return imin(at + length, end)
}

// go_line returns a Go line's lexical spans and appends its color tokens.
fn go_line(line &string, line_start int, mut state LineSyntaxState, mut block_comments []SelectionRange,
	mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut g := GoLine{ line_start: line_start, end: end }
	mut at := 0
	if state.go_comment {
		at = go_block_comment(line, 0, end, mut g, mut state, mut block_comments)
	} else if state.go_raw {
		at = go_raw_string(line, 0, end, mut g, mut state, mut quoted_ranges)
	}
	at = go_space(line, at, end)
	// Lines inside grouped declarations and type bodies start with a spec.
	frame := state.go_frame()
	if at < end && !state.go_comment && !state.go_raw && (*line)[at] != `)` && (*line)[at] != `}`
		&& !((*line)[at] == `/` && at + 1 < end && (*line)[at + 1] in [`/`, `*`]) {
		if frame in [go_struct, go_interface] {
			at = go_member(line, at, end, mut g, mut state)
		} else if frame == go_params {
			at = go_param_groups(line, at, go_line_params_end(line, at, end), true, mut g, mut state)
		} else if frame == go_type_group {
			at = go_type_spec(line, at, end, mut g, mut state)
		} else if frame in [go_var_group, go_const_group] {
			at = go_value_spec(line, at, end, frame == go_const_group, mut g, mut state)
		} else if frame == go_import_group {
			at = go_import_spec(line, at, end, mut g)
		}
	}
	go_statement(line, at, end, mut g, mut state, mut block_comments, mut quoted_ranges)
	tokens << g.tokens
	return g.spans
}

// go_line_params_end returns where a continued parameter list ends on a line.
fn go_line_params_end(line &string, at int, end int) int {
	mut depth := 0
	for index in at .. end {
		ch := (*line)[index]
		if ch in [`(`, `[`, `{`] { depth++ }
		if ch in [`)`, `]`, `}`] {
			if depth == 0 { return index }
			depth--
		}
	}
	return end
}

fn go_type_spec(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	pos := go_space(line, at, end)
	if pos >= end || !identifier_start((*line)[pos]) { return pos }
	name_end := go_word_end(line, pos, end)
	g.token(pos, name_end, .type_name)
	mut next := go_space(line, name_end, end)
	if next < end && (*line)[next] == `[` {
		// Type parameters: names are types, then their constraints.
		g.token(next, next + 1, .punctuation)
		next = go_type_params(line, next + 1, end, mut g, mut state)
	}
	next = go_space(line, next, end)
	if next < end && (*line)[next] == `=` {
		g.token(next, next + 1, .operator)
		next++
	}
	return go_type(line, next, end, mut g, mut state)
}

fn go_type_params(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := go_space(line, at, end)
	for pos < end {
		if (*line)[pos] == `]` {
			g.token(pos, pos + 1, .punctuation)
			return pos + 1
		}
		if (*line)[pos] == `,` {
			g.token(pos, pos + 1, .punctuation)
			pos = go_space(line, pos + 1, end)
			continue
		}
		if !identifier_start((*line)[pos]) { return pos }
		name_end := go_word_end(line, pos, end)
		g.token(pos, name_end, .type_name)
		after := go_space(line, name_end, end)
		if after < end && (*line)[after] !in [`,`, `]`] {
			pos = go_space(line, go_type_list_until(line, after, end, mut g, mut state), end)
		} else {
			pos = after
		}
	}
	return pos
}

// go_type_list_until parses a constraint such as `~int | string`, stopping
// before `,` or `]`.
fn go_type_list_until(line &string, at int, end int, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := at
	for pos < end {
		pos = go_space(line, go_type(line, pos, end, mut g, mut state), end)
		if pos < end && (*line)[pos] == `|` {
			g.token(pos, pos + 1, .operator)
			pos++
			continue
		}
		return pos
	}
	return pos
}

// go_value_spec parses `names [Type] [= values]` in var and const
// declarations. Constant names use the constant color.
fn go_value_spec(line &string, at int, end int, constant bool, mut g GoLine, mut state LineSyntaxState) int {
	mut pos := go_space(line, at, end)
	for pos < end && identifier_start((*line)[pos]) {
		name_end := go_word_end(line, pos, end)
		if constant { g.token(pos, name_end, .constant) }
		pos = go_space(line, name_end, end)
		if pos < end && (*line)[pos] == `,` {
			g.token(pos, pos + 1, .punctuation)
			pos = go_space(line, pos + 1, end)
			continue
		}
		break
	}
	if pos < end && (*line)[pos] != `=` && !((*line)[pos] == `/` && pos + 1 < end && (*line)[pos + 1] in [`/`, `*`]) {
		pos = go_type(line, pos, end, mut g, mut state)
	}
	return pos
}

fn go_import_spec(line &string, at int, end int, mut g GoLine) int {
	pos := go_space(line, at, end)
	if pos < end && identifier_start((*line)[pos]) {
		name_end := go_word_end(line, pos, end)
		g.token(pos, name_end, .namespace)
		return name_end
	}
	return pos
}

fn go_block_comment(line &string, from int, end int, mut g GoLine, mut state LineSyntaxState,
	mut block_comments []SelectionRange) int {
	mut at := from
	for at + 1 < end {
		if (*line)[at] == `*` && (*line)[at + 1] == `/` {
			at += 2
			state.go_comment = false
			block_comments << SelectionRange{ start: state.go_comment_start, end: g.line_start + at }
			g.span(from, at, .comment)
			return at
		}
		at++
	}
	g.span(from, end, .comment)
	return end
}

fn go_raw_string(line &string, from int, end int, mut g GoLine, mut state LineSyntaxState, mut quoted_ranges []QuotedRange) int {
	mut at := from
	for at < end {
		if (*line)[at] == `\`` {
			at++
			state.go_raw = false
			quoted_ranges << QuotedRange{
				start: state.go_string_start
				end: g.line_start + at
				content: SelectionRange{ start: state.go_string_start + 1, end: g.line_start + at - 1 }
			}
			g.span(from, at, .string_literal)
			return at
		}
		at++
	}
	g.span(from, end, .string_literal)
	return end
}

fn go_string(line &string, start int, end int, mut g GoLine, mut quoted_ranges []QuotedRange) int {
	quote := (*line)[start]
	mut at := start + 1
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			escape_end := go_escape_end(line, at, end)
			g.token(at, escape_end, .string_escape)
			at = escape_end
			continue
		}
		at++
		if ch == quote {
			quoted_ranges << QuotedRange{
				start: g.line_start + start
				end: g.line_start + at
				content: SelectionRange{ start: g.line_start + start + 1, end: g.line_start + at - 1 }
			}
			break
		}
	}
	g.span(start, at, .string_literal)
	return at
}

// go_statement scans code: keywords that introduce declarations, calls,
// selectors, composite literals, labels, literals and operators.
fn go_statement(line &string, from int, end int, mut g GoLine, mut state LineSyntaxState, mut block_comments []SelectionRange,
	mut quoted_ranges []QuotedRange) {
	mut at := from
	mut after_dot := false
	// Whether an expression could start here: an identifier followed by `{`
	// then names a composite literal's type.
	mut expression_start := true
	mut header := false
	// A function signature or `else` is followed by a block, not a literal.
	mut block_next := false
	mut first := true
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		is_first := first
		first = false
		next_byte := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
		if ch == `/` && next_byte == `/` {
			// Directives such as //go:build use Zed's preproc color.
			directive := bytes_at(line, at, &go_directive) || bytes_at(line, at, &go_build_directive)
			g.span(at, end, .comment)
			if directive { g.token(at, end, .keyword) }
			return
		}
		if ch == `/` && next_byte == `*` {
			state.go_comment = true
			state.go_comment_start = g.line_start + at
			at = go_block_comment(line, at + 2, end, mut g, mut state, mut block_comments)
			if g.spans.len > 0 {
				last := g.spans.pop()
				g.span(start, last.end, .comment)
			}
			continue
		}
		if ch == `"` || ch == `'` {
			at = go_string(line, at, end, mut g, mut quoted_ranges)
			after_dot = false
			expression_start = false
			continue
		}
		if ch == `\`` {
			state.go_raw = true
			state.go_string_start = g.line_start + at
			at = go_raw_string(line, at + 1, end, mut g, mut state, mut quoted_ranges)
			if g.spans.len > 0 {
				last := g.spans.pop()
				g.span(start, last.end, .string_literal)
			}
			expression_start = false
			continue
		}
		if decimal_digit(ch) || (ch == `.` && decimal_digit(next_byte)) {
			at = go_number_end(line, at, end)
			g.span(start, at, .number)
			expression_start = false
			after_dot = false
			continue
		}
		if identifier_start(ch) || ch >= 0x80 {
			word_end := go_word_end(line, at, end)
			if !after_dot && word_in(line, at, word_end, ['map', 'chan', 'struct', 'interface']) {
				at = go_type(line, at, end, mut g, mut state)
				expression_start = false
				continue
			}
			if !after_dot && word_in(line, at, word_end, go_keywords) {
				g.span(at, word_end, .keyword)
				if word_is(line, at, word_end, 'func') || word_is(line, at, word_end, 'else') { block_next = true }
				at = go_keyword(line, at, word_end, end, mut g, mut state)
				if word_in(line, start, word_end, ['if', 'for', 'switch', 'select']) { header = true }
				expression_start = true
				continue
			}
			next := go_space(line, word_end, end)
			next_ch := if next < end { (*line)[next] } else { u8(0) }
			// A label.
			if is_first && next_ch == `:` && !(next + 1 < end && (*line)[next + 1] == `=`)
				&& state.go_frame() !in [go_composite, go_struct] {
				g.token(at, word_end, .attribute)
				at = word_end
				continue
			}
			if !after_dot && next_ch == `.` && next + 1 < end && identifier_start((*line)[next + 1]) && expression_start
				&& go_composite_after(line, next + 1, end) && !header {
				// `pkg.Type{...}` composite literal.
				at = go_type(line, at, end, mut g, mut state)
				expression_start = false
				continue
			}
			if !after_dot && next_ch == `{` && expression_start && !header && !word_in(line, at, word_end, ['true', 'false', 'nil']) {
				g.token(at, word_end, .type_name)
				at = word_end
				expression_start = false
				continue
			}
			if state.go_frame() == go_composite && next_ch == `:` && !after_dot && expression_start {
				g.token(at, word_end, .property)
				at = word_end
				expression_start = false
				continue
			}
			go_identifier_token(line, at, word_end, end, after_dot, mut g)
			if !after_dot && next_ch == `(` && word_in(line, at, word_end, ['make', 'new']) {
				// The first argument of make and new is a type.
				g.token(next, next + 1, .punctuation)
				state.go_push(go_group)
				at = go_type(line, next + 1, end, mut g, mut state)
				after_dot = false
				expression_start = false
				continue
			}
			at = word_end
			after_dot = false
			expression_start = false
			continue
		}
		if ch == `[` && expression_start {
			// A slice, array or map type that starts a composite literal.
			close := go_matching(line, at, `[`, `]`, end)
			if close >= 0 {
				type_end := go_type(line, at, end, mut g, mut state)
				if type_end > at {
					at = type_end
					expression_start = false
					continue
				}
			}
		}
		if ch in [`(`, `[`, `{`] {
			g.token(at, at + 1, .punctuation)
			kind := if ch == `{` {
				if header || block_next || !go_composite_brace(line, at) {
					go_block
				} else {
					go_composite
				}
			} else {
				go_group
			}
			if ch == `{` {
				header = false
				block_next = false
			}
			state.go_push(kind)
			at++
			after_dot = false
			expression_start = true
			continue
		}
		if ch in [`)`, `]`, `}`] {
			frame := state.go_pop()
			g.token(at, at + 1, .punctuation)
			at++
			if frame == go_params {
				// A parameter list that closes on a later line, then results.
				at = go_results(line, at, end, mut g, mut state)
				block_next = true
			}
			after_dot = false
			expression_start = false
			continue
		}
		if ch == `.` && !(next_byte == `.`) {
			g.token(at, at + 1, .punctuation)
			at++
			after_dot = true
			continue
		}
		if ch in [`,`, `;`, `:`] && !(ch == `:` && next_byte == `=`) {
			g.token(at, at + 1, .punctuation)
			at++
			after_dot = false
			expression_start = true
			if ch == `;` { header = header && state.go_depth > 0 }
			continue
		}
		mut operator := 0
		for candidate in go_operators {
			if candidate.len <= end - at && bytes_at(line, at, &candidate) {
				operator = candidate.len
				break
			}
		}
		if operator > 0 {
			g.token(at, at + operator, .operator)
			at += operator
			after_dot = false
			expression_start = true
			continue
		}
		at++
	}
}

// go_composite_after reports whether `Name{` follows a package selector.
fn go_composite_after(line &string, at int, end int) bool {
	word_end := go_word_end(line, at, end)
	next := go_space(line, word_end, end)
	return next < end && (*line)[next] == `{`
}

// go_composite_brace reports whether a `{` opens a composite literal: it
// follows a type such as a name, `]` or a closing type argument list.
fn go_composite_brace(line &string, open int) bool {
	mut before := open - 1
	for before >= 0 && (*line)[before] in [` `, `\t`] { before-- }
	if before < 0 { return false }
	ch := (*line)[before]
	return identifier_continue(ch) || ch == `]` || ch == `}`
}

// go_keyword handles the declarations a keyword introduces and returns where
// scanning continues.
fn go_keyword(line &string, start int, word_end int, end int, mut g GoLine, mut state LineSyntaxState) int {
	next := go_space(line, word_end, end)
	opens_group := next < end && (*line)[next] == `(`
	if word_is(line, start, word_end, 'func') {
		mut pos := next
		if pos < end && (*line)[pos] == `(` {
			// A receiver, or a function literal's parameters.
			close := go_matching(line, pos, `(`, `)`, end)
			after := if close >= 0 { go_space(line, close + 1, end) } else { end }
			if after < end && identifier_start((*line)[after]) {
				pos = go_params(line, pos, end, mut g, mut state)
				pos = go_space(line, pos, end)
			} else {
				return go_signature(line, pos, end, mut g, mut state)
			}
		}
		if pos < end && identifier_start((*line)[pos]) {
			name_end := go_word_end(line, pos, end)
			g.token(pos, name_end, .function)
			pos = name_end
			if pos < end && (*line)[pos] == `[` {
				g.token(pos, pos + 1, .punctuation)
				pos = go_type_params(line, pos + 1, end, mut g, mut state)
			}
		}
		return go_signature(line, pos, end, mut g, mut state)
	}
	if word_is(line, start, word_end, 'type') {
		if opens_group {
			g.token(next, next + 1, .punctuation)
			state.go_push(go_type_group)
			return next + 1
		}
		return go_type_spec(line, next, end, mut g, mut state)
	}
	if word_is(line, start, word_end, 'var') || word_is(line, start, word_end, 'const') {
		constant := word_is(line, start, word_end, 'const')
		if opens_group {
			g.token(next, next + 1, .punctuation)
			state.go_push(if constant { go_const_group } else { go_var_group })
			return next + 1
		}
		return go_value_spec(line, next, end, constant, mut g, mut state)
	}
	if word_is(line, start, word_end, 'import') {
		if opens_group {
			g.token(next, next + 1, .punctuation)
			state.go_push(go_import_group)
			return next + 1
		}
		return go_import_spec(line, next, end, mut g)
	}
	if word_is(line, start, word_end, 'package') {
		if next < end && identifier_start((*line)[next]) {
			name_end := go_word_end(line, next, end)
			g.token(next, name_end, .namespace)
			return name_end
		}
	}
	if word_in(line, start, word_end, ['break', 'continue', 'goto']) && next < end && identifier_start((*line)[next]) {
		name_end := go_word_end(line, next, end)
		g.token(next, name_end, .attribute)
		return name_end
	}
	return word_end
}
