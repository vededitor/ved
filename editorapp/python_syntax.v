// SPDX-License-Identifier: GPL-3.0-or-later
// Python highlighting that follows Zed's Python highlight query. A later
// pattern in the query overrides an earlier one for the same node, so each
// identifier takes the last rule that applies.
module editorapp

const python_keywords = ['and', 'as', 'assert', 'async', 'await', 'break', 'class', 'continue', 'def', 'del',
	'elif', 'else', 'except', 'finally', 'for', 'from', 'global', 'if', 'import', 'in', 'is', 'lambda', 'nonlocal',
	'not', 'or', 'pass', 'raise', 'return', 'try', 'while', 'with', 'yield']

// Builtin types that Zed colors as types when called or used as types.
const python_builtin_types = ['bool', 'bytearray', 'bytes', 'complex', 'dict', 'float', 'frozenset', 'frozendict',
	'int', 'list', 'memoryview', 'object', 'range', 'set', 'slice', 'str', 'tuple']

const python_builtin_decorators = ['classmethod', 'staticmethod', 'property']

const python_special_attributes = ['__all__', '__annotations__', '__bases__', '__builtins__', '__class__',
	'__closure__', '__code__', '__debug__', '__defaults__', '__dict__', '__doc__', '__file__', '__func__',
	'__globals__', '__kwdefaults__', '__match_args__', '__members__', '__metaclass__', '__methods__', '__module__',
	'__mro__', '__mro_entries__', '__name__', '__qualname__', '__post_init__', '__self__', '__signature__',
	'__slots__', '__subclasses__', '__version__', '__weakref__', '__wrapped__', '__classcell__', '__spec__',
	'__path__', '__package__', '__future__', '__traceback__']

// Operators, longest first.
const python_operators = ['**=', '//=', '>>=', '<<=', '->', '**', '//', '-=', '!=', '*=', '/=', '%=', '+=', '<=',
	'<>', ':=', '==', '>=', '>>', '<<', '&=', '@=', '^=', '|=', '-', '*', '/', '&', '%', '^', '+', '<', '=', '>',
	'|', '~']

// Bracket frames on the Python stack.
const py_max_frames = 16
const py_call = u8(`c`)
const py_def = u8(`d`)
const py_class = u8(`k`)
const py_isinstance = u8(`i`)
const py_issubclass = u8(`s`)
const py_type = u8(`t`)
const py_group = u8(`g`)

// The previous significant token, which decides what an identifier or a
// bracket means.
enum PythonPrevious {
	other
	dot
	def_keyword
	class_keyword
	def_name
	class_name
	callable
	at_sign
}

fn word_is(line &string, start int, end int, word string) bool {
	if end - start != word.len { return false }
	for index in 0 .. word.len {
		if (*line)[start + index] != word[index] { return false }
	}
	return true
}

// bytes_at reports whether word appears in line at.
fn bytes_at(line &string, at int, word &string) bool {
	if at + word.len > line.len { return false }
	for index in 0 .. word.len {
		if (*line)[at + index] != (*word)[index] { return false }
	}
	return true
}

fn word_in(line &string, start int, end int, words []string) bool {
	for word in words {
		if word_is(line, start, end, word) { return true }
	}
	return false
}

// Zed's CamelCase class and ALL_CAPS constant conventions.
fn python_camel_case(line &string, start int, end int) bool {
	mut at := start
	for at < end && (*line)[at] == `_` { at++ }
	return at < end && (*line)[at] >= `A` && (*line)[at] <= `Z`
}

fn python_all_caps(line &string, start int, end int) bool {
	if !python_camel_case(line, start, end) { return false }
	for at in start .. end {
		ch := (*line)[at]
		if ch >= `a` && ch <= `z` { return false }
	}
	return true
}

fn python_next_byte(line &string, at int, end int) (u8, int) {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	if next < end { return (*line)[next], next }
	return u8(0), next
}

fn (state &LineSyntaxState) python_frame() u8 {
	return if state.py_depth > 0 { state.py_frames[imin(state.py_depth, py_max_frames) - 1] } else { u8(0) }
}

fn (state &LineSyntaxState) python_annotation(statement_annotation bool) bool {
	frame := state.python_frame()
	return state.py_return_annotation || statement_annotation || frame == py_type
		|| (frame == py_def && state.py_param_mode == 1)
}

fn (mut state LineSyntaxState) python_push(frame u8) {
	if state.py_depth < py_max_frames {
		state.py_frames[state.py_depth] = frame
		state.py_args[state.py_depth] = 0
	}
	state.py_depth++
	if frame == py_def { state.py_param_mode = 0 }
}

// python_line returns a Python line's lexical spans and appends its color
// tokens.
fn python_line(line &string, line_start int, mut state LineSyntaxState, mut quoted_ranges []QuotedRange,
	mut tokens []SyntaxSpan) []SyntaxSpan {
	mut spans := []SyntaxSpan{}
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut at := 0
	if state.py_quote != 0 {
		at = python_string_body(line, line_start, 0, end, mut state, mut spans, mut tokens, mut quoted_ranges)
	}
	// A new logical line starts outside brackets and line continuations.
	mut statement_start := state.py_depth == 0 && !state.py_continued
	state.py_continued = false
	mut previous := PythonPrevious.other
	mut statement_annotation := false
	// The statement so far is a name or attribute, which a colon annotates.
	mut simple_target := statement_start
	mut lambda := false
	mut decorator := false
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		first := statement_start
		statement_start = false
		if ch == `#` {
			spans << SyntaxSpan{ start: at, end: end, kind: .comment }
			break
		}
		if ch == `\\` && at + 1 == end {
			state.py_continued = true
			break
		}
		quote := python_string_quote(line, at, end)
		if quote > at || ch == `"` || ch == `'` {
			annotation := state.python_annotation(statement_annotation)
			token_count := tokens.len
			at = python_string(line, line_start, at, end, mut state, mut spans, mut tokens, mut quoted_ranges)
			if annotation {
				// Zed colors forward references in annotations as types.
				tokens.trim(token_count)
				tokens << SyntaxSpan{ start: start, end: at, kind: .type_name }
			}
			previous = .callable
			simple_target = false
			continue
		}
		if decimal_digit(ch) || (ch == `.` && decimal_digit(syntax_byte(line, at + 1))) {
			at = python_number_end(line, at, end)
			spans << SyntaxSpan{ start: start, end: at, kind: .number }
			previous = .other
			simple_target = false
			continue
		}
		if identifier_start(ch) {
			at = identifier_end(line, at)
			after_dot := previous == .dot
			next, next_at := python_next_byte(line, at, end)
			if !after_dot && word_in(line, start, at, python_keywords) {
				spans << SyntaxSpan{ start: start, end: at, kind: .keyword }
				previous = if word_is(line, start, at, 'def') {
					PythonPrevious.def_keyword
				} else if word_is(line, start, at, 'class') {
					PythonPrevious.class_keyword
				} else {
					PythonPrevious.other
				}
				if word_is(line, start, at, 'lambda') { lambda = true }
				simple_target = false
				continue
			}
			if !after_dot && first && next != `=` && next != `(` && next != `.` && next != `:` && next != 0
				&& word_in(line, start, at, ['match', 'case', 'type']) {
				spans << SyntaxSpan{ start: start, end: at, kind: .keyword }
				simple_target = false
				continue
			}
			kind := python_identifier_kind(line, start, at, next, next_at, after_dot, previous, decorator,
				lambda, state, statement_annotation)
			if kind != .plain { tokens << SyntaxSpan{ start: start, end: at, kind: kind } }
			previous = match previous {
				.def_keyword { PythonPrevious.def_name }
				.class_keyword { PythonPrevious.class_name }
				else { PythonPrevious.callable }
			}
			continue
		}
		if ch == `.` && syntax_byte(line, at + 1) == `.` && syntax_byte(line, at + 2) == `.` {
			at += 3
			tokens << SyntaxSpan{ start: start, end: at, kind: .constant }
			previous = .callable
			simple_target = false
			continue
		}
		if ch in [`(`, `[`, `{`] {
			frame := if ch == `(` {
				match previous {
					.def_name { py_def }
					.class_name { py_class }
					.callable { python_call_frame(line, start) }
					else { py_group }
				}
			} else if ch == `[` && state.python_annotation(statement_annotation) {
				py_type
			} else {
				py_group
			}
			state.python_push(frame)
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			previous = .other
			simple_target = false
			continue
		}
		if ch in [`)`, `]`, `}`] {
			if state.py_depth > 0 { state.py_depth-- }
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			previous = .callable
			simple_target = false
			continue
		}
		if ch == `,` || ch == `;` || ch == `.` || (ch == `:` && syntax_byte(line, at + 1) != `=`) {
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			frame := state.python_frame()
			if ch == `.` {
				previous = .dot
				continue
			}
			if ch == `,` {
				if state.py_depth > 0 && state.py_depth <= py_max_frames { state.py_args[state.py_depth - 1]++ }
				if frame == py_def { state.py_param_mode = 0 }
			} else if ch == `:` {
				if frame == py_def {
					state.py_param_mode = 1
				} else if state.py_depth == 0 {
					state.py_return_annotation = false
					rest, _ := python_next_byte(line, at, end)
					if simple_target && !lambda && rest != 0 && rest != `#` { statement_annotation = true }
					lambda = false
				}
			} else if ch == `;` {
				statement_annotation = false
				statement_start = true
				simple_target = true
			}
			previous = .other
			simple_target = false
			continue
		}
		if ch == `@` && first {
			// A decorator colors its `@` and names like functions.
			decorator = true
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .function }
			previous = .at_sign
			continue
		}
		mut operator := 0
		for candidate in python_operators {
			if candidate.len <= end - at && bytes_at(line, at, &candidate) {
				operator = candidate.len
				break
			}
		}
		if operator == 0 && ch == `@` { operator = 1 }
		if operator > 0 {
			at += operator
			tokens << SyntaxSpan{ start: start, end: at, kind: .operator }
			frame := state.python_frame()
			if operator == 2 && ch == `-` && (*line)[start + 1] == `>` && state.py_depth == 0 {
				state.py_return_annotation = true
			} else if operator == 1 && ch == `=` {
				if frame == py_def {
					state.py_param_mode = 2
				} else if state.py_depth == 0 {
					statement_annotation = false
				}
			}
			previous = .other
			simple_target = false
			continue
		}
		at++
		previous = .other
		simple_target = false
	}
	if state.py_quote != 0 && !state.py_triple { state.py_quote = 0 }
	return spans
}

// python_call_frame picks the frame for a call's arguments from the callee.
fn python_call_frame(line &string, open int) u8 {
	mut start := open
	for start > 0 && identifier_continue((*line)[start - 1]) { start-- }
	if word_is(line, start, open, 'isinstance') { return py_isinstance }
	if word_is(line, start, open, 'issubclass') { return py_issubclass }
	return py_call
}

fn python_identifier_kind(line &string, start int, end int, next u8, next_at int, after_dot bool,
	previous PythonPrevious, decorator bool, lambda bool, state &LineSyntaxState, statement_annotation bool) SyntaxKind {
	mut kind := SyntaxKind.plain
	if after_dot { kind = .property }
	if python_camel_case(line, start, end) { kind = .type_name }
	if python_all_caps(line, start, end) { kind = .constant }
	frame := state.python_frame()
	argument := if state.py_depth > 0 && state.py_depth <= py_max_frames { state.py_args[state.py_depth - 1] } else { u8(0) }
	if !after_dot && state.python_annotation(statement_annotation) { kind = .type_name }
	if word_is(line, start, end, 'True') || word_is(line, start, end, 'False') { return .number }
	if word_is(line, start, end, 'None') { return .constant }
	called := next == `(`
	if called {
		kind = .function
		if !after_dot && python_camel_case(line, start, end) { kind = .type_name }
	}
	if decorator {
		kind = .function
		if word_in(line, start, end, python_builtin_decorators) { kind = .attribute }
	}
	if previous == .def_keyword { kind = .function }
	if previous == .class_keyword { kind = .type_name }
	if !after_dot && frame == py_def && state.py_param_mode == 0 && !lambda { kind = .property }
	if !after_dot && frame == py_class && next != `=` { kind = .type_name }
	keyword_argument := next == `=` && syntax_byte(line, next_at + 1) != `=`
	if frame in [py_call, py_isinstance, py_issubclass] && keyword_argument && !after_dot { kind = .function }
	if !after_dot && !keyword_argument && next in [`,`, `)`] {
		if (frame == py_isinstance && argument == 1) || (frame == py_issubclass && argument <= 1) {
			kind = .type_name
		}
	}
	if !after_dot && called && word_in(line, start, end, python_builtin_types) { kind = .type_name }
	if !after_dot && !called && state.python_annotation(statement_annotation)
		&& word_in(line, start, end, python_builtin_types) {
		kind = .type_name
	}
	if word_is(line, start, end, 'self') || word_is(line, start, end, 'cls') {
		if after_dot || next == `.` || (frame == py_def && state.py_param_mode == 0) { kind = .number }
	}
	if after_dot && word_in(line, start, end, python_special_attributes) { kind = .attribute }
	return kind
}

fn python_number_end(line &string, start int, end int) int {
	mut at := start
	if (*line)[at] == `0` && at + 1 < end && (*line)[at + 1] in [`x`, `X`, `o`, `O`, `b`, `B`] {
		at += 2
		for at < end && ((*line)[at].is_hex_digit() || (*line)[at] == `_`) { at++ }
		return at
	}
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
			for at < end && (decimal_digit((*line)[at]) || (*line)[at] == `_`) { at++ }
		}
	}
	if at < end && (*line)[at] in [`j`, `J`] { at++ }
	return at
}

// python_string_quote returns where a string's quote starts after its
// prefix, or start when there is no string prefix.
fn python_string_quote(line &string, start int, end int) int {
	mut at := start
	for at < end && at - start < 2 && (*line)[at] in [`r`, `R`, `b`, `B`, `u`, `U`, `f`, `F`, `t`, `T`] { at++ }
	if at > start && at < end && (*line)[at] in [`"`, `'`] { return at }
	return start
}

fn python_string(line &string, line_start int, start int, end int, mut state LineSyntaxState, mut spans []SyntaxSpan,
	mut tokens []SyntaxSpan, mut quoted_ranges []QuotedRange) int {
	quote_at := python_string_quote(line, start, end)
	open := if quote_at > start { quote_at } else { start }
	quote := (*line)[open]
	triple := open + 2 < end && (*line)[open + 1] == quote && (*line)[open + 2] == quote
	mut raw := false
	mut format := false
	for index in start .. open {
		lower := (*line)[index] | 0x20
		if lower == `r` { raw = true }
		if lower == `f` || lower == `t` { format = true }
	}
	state.py_quote = quote
	state.py_triple = triple
	state.py_raw = raw
	state.py_format = format
	state.py_string_start = line_start + start
	content := open + if triple { 3 } else { 1 }
	state.py_content_start = line_start + content
	state.py_piece_start = start
	return python_string_body(line, line_start, content, end, mut state, mut spans, mut tokens, mut quoted_ranges)
}

// python_string_body scans a string from at until its closing quote or the
// end of the line. Interpolations in f-strings are code.
fn python_string_body(line &string, line_start int, from int, end int, mut state LineSyntaxState,
	mut spans []SyntaxSpan, mut tokens []SyntaxSpan, mut quoted_ranges []QuotedRange) int {
	mut at := from
	mut piece := if from == 0 { 0 } else { state.py_piece_start }
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			if !state.py_raw {
				escape_end := python_escape_end(line, at, end)
				tokens << SyntaxSpan{ start: at, end: escape_end, kind: .string_escape }
				at = escape_end
			} else {
				at += 2
			}
			continue
		}
		if state.py_format && ch == `{` {
			if at + 1 < end && (*line)[at + 1] == `{` {
				at += 2
				continue
			}
			if at > piece { spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal } }
			at = python_interpolation(line, at, end, mut tokens)
			piece = at
			continue
		}
		if ch == state.py_quote {
			if state.py_triple {
				if at + 2 < end && (*line)[at + 1] == ch && (*line)[at + 2] == ch {
					at += 3
					python_close_string(line_start, at, mut state, mut quoted_ranges)
					spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal }
					return at
				}
			} else {
				at++
				python_close_string(line_start, at, mut state, mut quoted_ranges)
				spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal }
				return at
			}
		}
		at++
	}
	if at > piece { spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal } }
	// A single-quoted string ends with its line.
	if !state.py_triple { state.py_quote = 0 }
	return at
}

fn python_close_string(line_start int, at int, mut state LineSyntaxState, mut quoted_ranges []QuotedRange) {
	quote_length := if state.py_triple { 3 } else { 1 }
	quoted_ranges << QuotedRange{
		start: state.py_string_start
		end: line_start + at
		content: SelectionRange{ start: state.py_content_start, end: line_start + at - quote_length }
	}
	state.py_quote = 0
	state.py_triple = false
}

fn python_escape_end(line &string, at int, end int) int {
	next := (*line)[at + 1]
	mut length := match next {
		`x` { 4 }
		`u` { 6 }
		`U` { 10 }
		else { 2 }
	}
	if next >= `0` && next <= `7` {
		length = 2
		for length < 4 && at + length < end && (*line)[at + length] >= `0` && (*line)[at + length] <= `7` { length++ }
	}
	if next == `N` && at + 2 < end && (*line)[at + 2] == `{` {
		mut close := at + 3
		for close < end && (*line)[close] != `}` { close++ }
		if close < end { return close + 1 }
	}
	return imin(at + length, end)
}

// python_interpolation colors an f-string's `{expression}` and returns its end.
fn python_interpolation(line &string, open int, end int, mut tokens []SyntaxSpan) int {
	tokens << SyntaxSpan{ start: open, end: open + 1, kind: .punctuation_special }
	mut at := open + 1
	mut depth := 0
	mut after_dot := false
	for at < end {
		ch := (*line)[at]
		if ch == `}` && depth == 0 {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation_special }
			return at + 1
		}
		if depth == 0 && (ch == `!` || ch == `:`) && !(ch == `!` && at + 1 < end && (*line)[at + 1] == `=`) {
			// A conversion or format spec, uncaptured inside the embedded
			// interpolation.
			mut spec_end := at + 1
			for spec_end < end && (*line)[spec_end] != `}` { spec_end++ }
			tokens << SyntaxSpan{ start: at, end: spec_end, kind: .embedded }
			at = spec_end
			continue
		}
		if ch in [`(`, `[`, `{`] { depth++ }
		if ch in [`)`, `]`, `}`] { depth-- }
		if ch in [`(`, `)`, `[`, `]`, `{`, `}`, `,`, `.`] {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			after_dot = ch == `.`
			at++
			continue
		}
		if identifier_start(ch) {
			start := at
			at = identifier_end(line, at)
			next, _ := python_next_byte(line, at, end)
			mut kind := if after_dot { SyntaxKind.property } else { SyntaxKind.plain }
			if python_camel_case(line, start, at) { kind = .type_name }
			if python_all_caps(line, start, at) { kind = .constant }
			if next == `(` {
				kind = if !after_dot && (python_camel_case(line, start, at) || word_in(line, start, at, python_builtin_types)) {
					SyntaxKind.type_name
				} else {
					SyntaxKind.function
				}
			}
			if kind != .plain { tokens << SyntaxSpan{ start: start, end: at, kind: kind } }
			after_dot = false
			continue
		}
		if decimal_digit(ch) {
			start := at
			at = python_number_end(line, at, end)
			tokens << SyntaxSpan{ start: start, end: at, kind: .number }
			continue
		}
		after_dot = false
		at++
	}
	return at
}
