// SPDX-License-Identifier: GPL-3.0-or-later
// JavaScript and TypeScript highlighting that follows Zed's highlight
// queries. A later pattern overrides an earlier one for the same node; the
// lexer approximates the tree with a stack of bracket frames.
module editorapp

const js_keywords = ['abstract', 'as', 'async', 'await', 'break', 'case', 'catch', 'class', 'const', 'continue',
	'debugger', 'declare', 'default', 'delete', 'do', 'else', 'enum', 'export', 'extends', 'finally', 'for', 'from',
	'function', 'get', 'if', 'implements', 'import', 'in', 'infer', 'instanceof', 'interface', 'is', 'keyof', 'let',
	'module', 'namespace', 'new', 'of', 'override', 'private', 'protected', 'public', 'readonly', 'return',
	'satisfies', 'set', 'static', 'switch', 'target', 'throw', 'try', 'type', 'typeof', 'using', 'var', 'void',
	'while', 'with', 'yield']

// Keywords that are also ordinary names outside their constructs.
const js_contextual_keywords = ['as', 'async', 'declare', 'from', 'get', 'infer', 'is', 'keyof', 'module',
	'namespace', 'of', 'override', 'readonly', 'satisfies', 'set', 'static', 'target', 'type', 'abstract', 'private',
	'protected', 'public', 'using']

// Keywords after which an expression, and so a regex, can start.
const js_expression_keywords = ['return', 'typeof', 'case', 'do', 'else', 'in', 'of', 'new', 'delete', 'void',
	'throw', 'yield', 'await', 'instanceof']

const js_member_modifiers = ['static', 'private', 'public', 'protected', 'readonly', 'async', 'get', 'set',
	'abstract', 'override', 'declare', 'accessor']

const js_predefined_types = ['any', 'number', 'boolean', 'string', 'symbol', 'void', 'unknown', 'never', 'object',
	'bigint']

const js_builtin_objects = ['Promise', 'Array', 'Object', 'Map', 'Set', 'WeakMap', 'WeakSet', 'Date', 'Error',
	'TypeError', 'RangeError', 'SyntaxError', 'ReferenceError', 'EvalError', 'URIError', 'RegExp', 'Function',
	'Number', 'String', 'Boolean', 'Symbol', 'BigInt', 'Proxy', 'ArrayBuffer', 'DataView']

const js_operators = ['>>>=', '...', '===', '!==', '**=', '<<=', '>>=', '>>>', '&&=', '||=', '??=', '=>', '==', '!=',
	'<=', '>=', '&&', '||', '??', '++', '--', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '**', '<<', '>>', '-',
	'+', '*', '/', '%', '<', '=', '!', '>', '~', '^', '&', '|']

const js_max_frames = 32

// Bracket frames on the JavaScript stack.
const js_params = u8(`p`)
const js_object = u8(`o`)
const js_pattern = u8(`q`)
const js_class_body = u8(`c`)
const js_type_body = u8(`i`)
const js_block = u8(`b`)
const js_group = u8(`g`)
const js_type_args = u8(`a`)
const js_substitution = u8(`s`)
// JSX: an element's children, and expressions in children and attributes.
const js_children = u8(`j`)
const js_child_expression = u8(`x`)
const js_attribute_expression = u8(`y`)

// What the previous significant token was.
enum JsPrevious {
	start
	value
	operator
	dot
	keyword
	open
	function_keyword
	function_name
	class_keyword
	type_keyword
	interface_keyword
	new_keyword
	declaration
	arrow
	catch_keyword
	member_name
	type_name
	extends_keyword
}

fn (state &LineSyntaxState) js_frame() u8 {
	return if state.js_depth > 0 && state.js_depth <= js_max_frames { state.js_frames[state.js_depth - 1] } else { u8(0) }
}

fn (mut state LineSyntaxState) js_push(frame u8) {
	if state.js_depth < js_max_frames {
		state.js_frames[state.js_depth] = frame
		state.js_members[state.js_depth] = 1
		state.js_values[state.js_depth] = 0
	}
	state.js_depth++
}

fn (mut state LineSyntaxState) js_pop() u8 {
	frame := state.js_frame()
	if state.js_depth > 0 { state.js_depth-- }
	if state.js_type && state.js_depth < state.js_type_depth { state.js_type = false }
	return frame
}

// A member frame starts each member with its name: objects, patterns,
// classes and interfaces.
fn js_member_frame(frame u8) bool {
	return frame in [js_object, js_pattern, js_class_body, js_type_body]
}

fn (state &LineSyntaxState) js_member_start() bool {
	return state.js_depth > 0 && state.js_depth <= js_max_frames && state.js_members[state.js_depth - 1] == 1
}

fn (mut state LineSyntaxState) js_set_member(value u8) {
	if state.js_depth > 0 && state.js_depth <= js_max_frames { state.js_members[state.js_depth - 1] = value }
}

// js_value_position reports whether a parameter or pattern frame is past a
// `=` default, where names are values.
fn (state &LineSyntaxState) js_value_position() bool {
	return state.js_depth > 0 && state.js_depth <= js_max_frames && state.js_values[state.js_depth - 1] == 1
}

fn (mut state LineSyntaxState) js_set_value(value u8) {
	if state.js_depth > 0 && state.js_depth <= js_max_frames { state.js_values[state.js_depth - 1] = value }
}

// js_in_params reports whether a name declares a parameter: directly in a
// parameter list or in a pattern inside one.
fn (state &LineSyntaxState) js_in_params() bool {
	limit := imin(state.js_depth, js_max_frames)
	for index := limit - 1; index >= 0; index-- {
		frame := state.js_frames[index]
		if frame == js_params { return true }
		if frame != js_pattern { return false }
	}
	return false
}

fn js_skip_space(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

fn js_byte(line &string, at int, end int) u8 {
	return if at < end { (*line)[at] } else { u8(0) }
}

// js_function_follows reports whether a function or an arrow function starts
// at `at`: `function`, `async`, `(...) =>` or `name =>`.
fn js_function_follows(line &string, at int, end int) bool {
	mut start := js_skip_space(line, at, end)
	if start >= end { return false }
	if identifier_start((*line)[start]) {
		word_end := identifier_end(line, start)
		if word_is(line, start, word_end, 'function') { return true }
		if word_is(line, start, word_end, 'async') {
			start = js_skip_space(line, word_end, end)
			if start < end && identifier_start((*line)[start]) {
				next := identifier_end(line, start)
				if word_is(line, start, next, 'function') { return true }
				return js_arrow_after(line, next, end)
			}
		} else {
			return js_arrow_after(line, word_end, end)
		}
	}
	if start < end && (*line)[start] == `(` {
		close := js_matching_paren(line, start, end)
		if close < 0 { return false }
		return js_arrow_after(line, close + 1, end)
	}
	return false
}

// js_arrow_after reports whether `=>` follows at, after an optional return
// type annotation.
fn js_arrow_after(line &string, at int, end int) bool {
	mut next := js_skip_space(line, at, end)
	if next < end && (*line)[next] == `:` {
		// A return type: skip to the arrow on this line.
		for next + 1 < end {
			if (*line)[next] == `=` && (*line)[next + 1] == `>` { return true }
			if (*line)[next] in [`;`, `{`] { return false }
			next++
		}
		return false
	}
	return next + 1 < end && (*line)[next] == `=` && (*line)[next + 1] == `>`
}

fn js_matching_paren(line &string, open int, end int) int {
	mut depth := 0
	mut at := open
	for at < end {
		ch := (*line)[at]
		if ch in [`"`, `'`, `\``] {
			quote := ch
			at++
			for at < end && (*line)[at] != quote {
				if (*line)[at] == `\\` { at++ }
				at++
			}
		} else if ch == `(` {
			depth++
		} else if ch == `)` {
			depth--
			if depth == 0 { return at }
		}
		at++
	}
	return -1
}

// js_line returns a JavaScript or TypeScript line's lexical spans and appends
// its color tokens.
fn js_line(line &string, line_start int, typescript bool, jsx bool, mut state LineSyntaxState, mut block_comments []SelectionRange,
	mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut spans := []SyntaxSpan{}
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut at := 0
	mut previous := JsPrevious.start
	// A class, interface or type alias header waits for its body.
	if state.js_depth == 0 || js_member_frame(state.js_frame()) {
		// Members of classes and interfaces start on new lines.
		if state.js_frame() in [js_class_body, js_type_body] { state.js_set_member(1) }
	}
	if state.js_comment {
		at = js_block_comment(line, line_start, 0, end, mut state, mut spans, mut tokens, mut block_comments)
	}
	if state.js_template && at < end {
		at = js_template(line, line_start, at, end, mut state, mut spans, mut tokens, mut quoted_ranges)
	}
	for at < end {
		ch := (*line)[at]
		if jsx && state.js_jsx_tag {
			at = js_jsx_tag(line, line_start, at, end, mut state, mut spans, mut tokens, mut quoted_ranges)
			if !state.js_jsx_tag && state.js_frame() !in [js_children, js_attribute_expression] { previous = .value }
			continue
		}
		if jsx && state.js_frame() == js_children {
			at = js_jsx_children(line, at, end, mut state, mut tokens)
			if state.js_frame() !in [js_children, js_child_expression] && !state.js_jsx_tag { previous = .value }
			continue
		}
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		next_byte := js_byte(line, at + 1, end)
		if jsx && ch == `<` && previous !in [.value, .dot, .member_name, .type_name, .function_name]
			&& (identifier_start(next_byte) || next_byte == `>`) && !(typescript && state.js_type) {
			at = js_jsx_open(line, at, end, mut state, mut tokens)
			continue
		}
		if ch == `/` && next_byte == `/` {
			spans << SyntaxSpan{ start: at, end: end, kind: .comment }
			break
		}
		if ch == `#` && next_byte == `!` && line_start == 0 && at == 0 {
			spans << SyntaxSpan{ start: at, end: end, kind: .comment }
			break
		}
		if ch == `/` && next_byte == `*` {
			state.js_comment = true
			state.js_comment_start = line_start + at
			// `/**` opens a JSDoc comment, which Zed injects with its tags.
			state.js_doc = js_byte(line, at + 2, end) == `*` && js_byte(line, at + 3, end) != `/`
			at = js_block_comment(line, line_start, at + 2, end, mut state, mut spans, mut tokens, mut block_comments)
			if spans.len > 0 && spans.last().end > start {
				// The comment span starts at its opening.
				last := spans.pop()
				spans << SyntaxSpan{ start: start, end: last.end, kind: .comment }
			}
			continue
		}
		if ch == `"` || ch == `'` {
			at = js_string(line, line_start, at, end, mut spans, mut tokens, mut quoted_ranges)
			previous = .value
			state.js_set_member(0)
			continue
		}
		if ch == `\`` {
			state.js_template = true
			state.js_string_start = line_start + at
			state.js_content_start = line_start + at + 1
			at = js_template(line, line_start, at + 1, end, mut state, mut spans, mut tokens, mut quoted_ranges)
			previous = .value
			continue
		}
		if ch == `/` && previous !in [.value, .dot, .member_name, .function_name, .type_name] {
			if regex_end := js_regex_end(line, at, end) {
				mut flags := regex_end
				for flags < end && (*line)[flags].is_letter() { flags++ }
				js_regex_tokens(line, start, regex_end, mut tokens)
				if flags > regex_end { tokens << SyntaxSpan{ start: regex_end, end: flags, kind: .keyword } }
				at = flags
				previous = .value
				continue
			}
		}
		if decimal_digit(ch) || (ch == `.` && decimal_digit(next_byte)) {
			at = js_number_end(line, at, end)
			spans << SyntaxSpan{ start: start, end: at, kind: .number }
			previous = .value
			state.js_set_member(0)
			continue
		}
		if identifier_start(ch) || ch == `$` || (ch == `#` && identifier_start(next_byte)) {
			at = js_identifier_end(line, at + 1, end)
			previous = js_identifier(line, start, at, end, typescript, previous, mut state, mut spans, mut tokens)
			continue
		}
		if ch == `@` {
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation_special }
			previous = .operator
			continue
		}
		if ch in [`(`, `[`, `{`] {
			previous = js_open(line, at, end, typescript, previous, mut state)
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			continue
		}
		if ch in [`)`, `]`, `}`] {
			frame := state.js_pop()
			if frame in [js_child_expression, js_attribute_expression] {
				tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
				at++
				// An attribute's expression returns to its tag.
				if frame == js_attribute_expression { state.js_jsx_tag = true }
				continue
			}
			if frame == js_substitution {
				tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation_special }
				at = js_template(line, line_start, at + 1, end, mut state, mut spans, mut tokens, mut quoted_ranges)
				previous = .value
				continue
			}
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			if frame == js_params {
				state.js_after_params = true
				previous = .value
			} else if frame in [js_block, js_class_body] {
				previous = .start
			} else {
				previous = .value
			}
			if frame in [js_object, js_pattern, js_type_body] { state.js_set_member(0) }
			continue
		}
		if ch == `?` && next_byte == `.` && !decimal_digit(js_byte(line, at + 2, end)) {
			at += 2
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			previous = .dot
			continue
		}
		if ch == `?` && next_byte != `?` && next_byte != `=` {
			at++
			frame := state.js_frame()
			// An optional parameter or member, or a conditional.
			optional := typescript && (previous == .member_name
				|| (frame == js_params && previous == .value && js_byte(line, js_skip_space(line, at, end), end) in [`:`, `,`, `)`]))
			if optional {
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation_special }
			} else {
				tokens << SyntaxSpan{ start: start, end: at, kind: .operator }
				state.js_ternary++
				previous = .operator
			}
			continue
		}
		if ch == `:` {
			at++
			frame := state.js_frame()
			key := js_member_frame(frame) && state.js_depth <= js_max_frames && state.js_members[state.js_depth - 1] == 2
			if state.js_ternary > 0 && !key {
				state.js_ternary--
				tokens << SyntaxSpan{ start: start, end: at, kind: .operator }
				previous = .operator
				continue
			}
			annotation := typescript && (frame in [js_params, js_class_body, js_type_body]
				|| state.js_after_params || state.js_declaring || previous == .member_name
				|| (frame == js_pattern && !state.js_member_start()))
			if annotation && !(frame == js_object) && !(frame == js_pattern && state.js_member_start()) {
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation_special }
				state.js_type = true
				state.js_type_depth = state.js_depth
				state.js_type_started = false
				state.js_return_type = state.js_after_params && frame != js_params
			} else {
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			}
			state.js_after_params = false
			state.js_set_member(0)
			previous = .operator
			continue
		}
		if ch in [`,`, `;`, `.`] {
			at++
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
			if ch == `.` {
				previous = .dot
				continue
			}
			if state.js_type && state.js_depth == state.js_type_depth { state.js_type = false }
			if ch == `;` {
				state.js_declaring = false
				state.js_ternary = 0
			}
			state.js_after_params = false
			if js_member_frame(state.js_frame()) || state.js_frame() == js_params { state.js_set_member(1) }
			state.js_set_value(0)
			previous = if ch == `;` { JsPrevious.start } else { JsPrevious.operator }
			continue
		}
		mut operator := 0
		for candidate in js_operators {
			if candidate.len <= end - at && bytes_at(line, at, &candidate) {
				operator = candidate.len
				break
			}
		}
		if operator > 0 {
			if typescript && ch == `<` && operator == 1 && (state.js_type || state.js_frame() == js_type_args
				|| previous in [.type_name, .function_name] || (previous == .value && js_generic_call(line, at, end))) {
				state.js_push(js_type_args)
				at++
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
				previous = .open
				continue
			}
			at += operator
			if typescript && state.js_type && operator == 1 && ch in [`|`, `&`] {
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation_special }
				previous = .operator
				continue
			}
			if typescript && ch == `>` && operator == 1 && state.js_frame() == js_type_args {
				state.js_pop()
				tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
				previous = .type_name
				continue
			}
			tokens << SyntaxSpan{ start: start, end: at, kind: .operator }
			if operator == 1 && ch == `=` {
				if state.js_alias {
					// `type Name = ...` continues as a type.
					state.js_alias = false
					state.js_type = true
					state.js_type_depth = state.js_depth
					state.js_type_started = false
				} else if state.js_type && state.js_depth == state.js_type_depth {
					state.js_type = false
				}
				state.js_declaring = false
				state.js_after_params = false
				state.js_set_value(1)
			} else if operator == 2 && ch == `=` && (*line)[start + 1] == `>` {
				if state.js_type && state.js_return_type && state.js_depth == state.js_type_depth { state.js_type = false }
				state.js_after_params = false
				previous = .arrow
				continue
			}
			previous = .operator
			continue
		}
		at++
		previous = .operator
	}
	return spans
}

fn js_identifier_end(line &string, from int, end int) int {
	mut at := from
	for at < end && (identifier_continue((*line)[at]) || (*line)[at] == `$` || (*line)[at] >= 0x80) { at++ }
	return at
}

// js_open opens a bracket frame and returns the new previous token.
fn js_open(line &string, at int, end int, typescript bool, previous JsPrevious, mut state LineSyntaxState) JsPrevious {
	ch := (*line)[at]
	frame := state.js_frame()
	if ch == `(` {
		params := previous in [.function_name, .function_keyword, .member_name, .catch_keyword]
			|| (previous != .value && js_function_follows(line, at, end))
			|| (typescript && state.js_type)
		state.js_push(if params { js_params } else { js_group })
		state.js_after_params = false
		return .open
	}
	if ch == `[` {
		state.js_push(js_group)
		return .open
	}
	// A brace.
	mut kind := js_block
	if state.js_header == 1 {
		kind = js_class_body
	} else if state.js_header == 2 || (typescript && state.js_type && !state.js_type_started) {
		kind = js_type_body
	} else if state.js_declaring && previous == .declaration {
		kind = js_pattern
	} else if state.js_in_params() && !state.js_value_position() {
		kind = js_pattern
	} else if typescript && state.js_type && state.js_return_type {
		state.js_type = false
		kind = js_block
	} else if typescript && state.js_type {
		kind = js_type_body
	} else if previous in [.operator, .open] {
		kind = js_object
	}
	if state.js_header == 1 { state.js_type = false }
	state.js_header = 0
	state.js_return_type = false
	state.js_after_params = false
	state.js_push(kind)
	return .open
}

fn js_identifier(line &string, start int, end int, line_end int, typescript bool, previous JsPrevious,
	mut state LineSyntaxState, mut spans []SyntaxSpan, mut tokens []SyntaxSpan) JsPrevious {
	after_dot := previous == .dot
	next_at := js_skip_space(line, end, line_end)
	next := js_byte(line, next_at, line_end)
	frame := state.js_frame()
	member_start := js_member_frame(frame) && state.js_member_start()
	if state.js_type && typescript { state.js_type_started = true }
	// Keywords.
	in_type := typescript && (state.js_type || frame == js_type_args)
	if !after_dot && word_in(line, start, end, js_keywords) && !(in_type && word_in(line, start, end, js_predefined_types)) {
		contextual := word_in(line, start, end, js_contextual_keywords)
		as_name := contextual && (next in [`(`, `:`, `,`, `)`, `=`, `;`, `.`, `}`, `]`, 0]
			&& !(word_is(line, start, end, 'async') && js_function_follows(line, start, line_end))
			&& !(word_is(line, start, end, 'type') && next == 0))
		modifier := member_start && word_in(line, start, end, js_member_modifiers) && next !in [`(`, `:`, `=`, `;`, `?`, `,`, `}`]
		if !as_name || modifier {
			if !(member_start && contextual && !modifier && next == `(`) {
				spans << SyntaxSpan{ start: start, end: end, kind: .keyword }
				return js_keyword(line, start, end, typescript, previous, mut state)
			}
		}
	}
	mut kind := SyntaxKind.plain
	all_caps := js_all_caps(line, start, end)
	if typescript && all_caps { kind = .constant }
	if word_is(line, start, end, 'this') || word_is(line, start, end, 'super') {
		tokens << SyntaxSpan{ start: start, end: end, kind: .number }
		state.js_set_member(0)
		return .value
	}
	if !after_dot && (word_is(line, start, end, 'true') || word_is(line, start, end, 'false')) {
		tokens << SyntaxSpan{ start: start, end: end, kind: if typescript && state.js_type { SyntaxKind.type_name } else { SyntaxKind.number } }
		return .value
	}
	if !after_dot && (word_is(line, start, end, 'null') || word_is(line, start, end, 'undefined')) {
		tokens << SyntaxSpan{ start: start, end: end, kind: if typescript && state.js_type { SyntaxKind.type_name } else { SyntaxKind.constant } }
		return .value
	}
	if after_dot || (*line)[start] == `#` { kind = .property }
	if member_start && frame in [js_object, js_pattern, js_class_body, js_type_body] && !(frame == js_pattern && state.js_value_position()) {
		kind = .property
	}
	called := next == `(` || (typescript && next == `<` && js_generic_call(line, next_at, line_end))
	if called { kind = .function }
	if !after_dot && next == `.` && word_in(line, start, end, js_builtin_objects) {
		// `Promise.all(...)` and other builtin objects called through.
		member := js_skip_space(line, next_at + 1, line_end)
		member_end := identifier_end(line, member)
		if member_end > member && js_byte(line, js_skip_space(line, member_end, line_end), line_end) == `(` { kind = .type_name }
	}
	if previous == .new_keyword { kind = .type_name }
	if previous in [.function_keyword] { kind = .function }
	// Methods in classes and objects, and keys or members holding functions.
	if member_start && frame in [js_object, js_class_body] && next == `(` { kind = .function }
	if member_start && frame == js_class_body && word_is(line, start, end, 'constructor') && next == `(` {
		kind = .attribute
	}
	if member_start && frame == js_object && next == `:` && js_function_follows(line, next_at + 1, line_end) {
		kind = .function
	}
	if after_dot && next == `=` && js_byte(line, next_at + 1, line_end) !in [`=`, `>`]
		&& js_function_follows(line, next_at + 1, line_end) {
		kind = .function
	}
	if !after_dot && next == `=` && js_byte(line, next_at + 1, line_end) !in [`=`, `>`]
		&& (state.js_declaring || previous in [.start, .declaration]) && js_function_follows(line, next_at + 1, line_end) {
		kind = .function
	}
	// Parameters, including names destructured from them.
	in_params := state.js_in_params()
	if !after_dot && in_params && !state.js_value_position() && !state.js_type
		&& (frame == js_params || member_start || frame == js_pattern) && next != `(` {
		if !(frame == js_pattern && next == `:`) { kind = .property }
	}
	if !after_dot && next == `=` && js_byte(line, next_at + 1, line_end) == `>` && previous != .value {
		kind = .property
	}
	if frame == js_params && previous == .catch_keyword { kind = .property }
	// Types.
	// Member names in object types are properties.
	if previous in [.class_keyword, .type_keyword, .interface_keyword]
		|| (in_type && !after_dot && !(member_start && frame == js_type_body)) {
		kind = .type_name
	}
	if state.js_header == 1 && previous == .extends_keyword { kind = .type_name }
	if typescript && state.js_type_import && !after_dot { kind = .type_name }
	if !typescript && all_caps && !after_dot && (*line)[start] != `#` { kind = .constant }
	if all_caps && !after_dot && frame in [js_object, js_pattern] && member_start && next in [`,`, `}`] {
		kind = .constant
	}
	if kind != .plain { tokens << SyntaxSpan{ start: start, end: end, kind: kind } }
	if member_start { state.js_set_member(if frame in [js_class_body, js_type_body] { 2 } else { 2 }) }
	if previous in [.class_keyword, .interface_keyword, .type_keyword] { return .type_name }
	if previous == .function_keyword { return .function_name }
	if member_start && frame in [js_class_body, js_type_body, js_object] { return .member_name }
	if previous == .declaration && state.js_declaring { return .value }
	return .value
}

fn js_keyword(line &string, start int, end int, typescript bool, previous JsPrevious, mut state LineSyntaxState) JsPrevious {
	if word_in(line, start, end, ['const', 'let', 'var']) {
		state.js_declaring = true
		return .declaration
	}
	if word_is(line, start, end, 'function') { return .function_keyword }
	if word_is(line, start, end, 'class') {
		state.js_header = 1
		return .class_keyword
	}
	if word_is(line, start, end, 'interface') || word_is(line, start, end, 'enum') {
		state.js_header = if word_is(line, start, end, 'interface') { u8(2) } else { u8(0) }
		return .interface_keyword
	}
	if word_is(line, start, end, 'type') {
		if state.js_importing {
			// `import type { ... }` and `import { type Name }` import types.
			state.js_type_import = true
			return .start
		}
		state.js_type = typescript
		state.js_type_depth = state.js_depth
		state.js_type_started = true
		state.js_alias = typescript
		return .type_keyword
	}
	if word_is(line, start, end, 'import') || word_is(line, start, end, 'export') {
		state.js_importing = word_is(line, start, end, 'import')
		state.js_type_import = false
	}
	if word_is(line, start, end, 'from') {
		state.js_importing = false
		state.js_type_import = false
	}
	if word_is(line, start, end, 'new') { return .new_keyword }
	if word_is(line, start, end, 'catch') { return .catch_keyword }
	if typescript && word_in(line, start, end, ['as', 'satisfies', 'implements', 'is']) {
		state.js_type = true
		state.js_type_depth = state.js_depth
		state.js_type_started = false
		if word_is(line, start, end, 'implements') { state.js_type_started = true }
		return .operator
	}
	if word_is(line, start, end, 'extends') {
		if state.js_header == 2 || state.js_type {
			state.js_type = typescript
			state.js_type_depth = state.js_depth
		}
		return .extends_keyword
	}
	if word_in(line, start, end, js_expression_keywords) || word_is(line, start, end, 'default') { return .operator }
	return .start
}

fn js_all_caps(line &string, start int, end int) bool {
	mut at := start
	for at < end && (*line)[at] == `_` { at++ }
	if at >= end || !((*line)[at] >= `A` && (*line)[at] <= `Z`) { return false }
	for index in start .. end {
		ch := (*line)[index]
		if !((ch >= `A` && ch <= `Z`) || decimal_digit(ch) || ch == `_`) { return false }
	}
	return true
}

// js_generic_call reports whether `<...>(` follows, a call with type arguments.
fn js_generic_call(line &string, open int, end int) bool {
	mut depth := 0
	for at in open .. end {
		ch := (*line)[at]
		if ch == `<` {
			depth++
		} else if ch == `>` {
			depth--
			if depth == 0 { return js_byte(line, at + 1, end) == `(` }
		} else if !(identifier_continue(ch) || ch in [` `, `,`, `[`, `]`, `.`, `|`, `&`, `$`]) {
			return false
		}
	}
	return false
}

fn js_number_end(line &string, start int, end int) int {
	mut at := start
	if (*line)[at] == `0` && at + 1 < end && (*line)[at + 1] in [`x`, `X`, `o`, `O`, `b`, `B`] {
		at += 2
		for at < end && ((*line)[at].is_hex_digit() || (*line)[at] == `_`) { at++ }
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
				for at < end && (decimal_digit((*line)[at]) || (*line)[at] == `_`) { at++ }
			}
		}
	}
	if at < end && (*line)[at] == `n` { at++ }
	return at
}

// js_regex_end returns the end of a regex literal's closing slash.
fn js_regex_end(line &string, open int, end int) ?int {
	mut at := open + 1
	mut class := false
	for at < end {
		ch := (*line)[at]
		if ch == `\\` {
			at += 2
			continue
		}
		if ch == `[` { class = true }
		if ch == `]` { class = false }
		if ch == `/` && !class { return if at > open + 1 { at + 1 } else { none } }
		at++
	}
	return none
}

fn js_block_comment(line &string, line_start int, from int, end int, mut state LineSyntaxState, mut spans []SyntaxSpan,
	mut tokens []SyntaxSpan, mut block_comments []SelectionRange) int {
	mut at := from
	for at + 1 < end {
		if state.js_doc && (*line)[at] == `@` && (at == from || (*line)[at - 1] in [` `, `\t`, `*`])
			&& identifier_start((*line)[at + 1]) {
			at = js_doc_tag(line, at, end, mut tokens)
			continue
		}
		if (*line)[at] == `*` && (*line)[at + 1] == `/` {
			at += 2
			state.js_comment = false
			block_comments << SelectionRange{ start: state.js_comment_start, end: line_start + at }
			spans << SyntaxSpan{ start: from, end: at, kind: .comment }
			return at
		}
		at++
	}
	spans << SyntaxSpan{ start: from, end: end, kind: .comment }
	return end
}

fn js_string(line &string, line_start int, start int, end int, mut spans []SyntaxSpan, mut tokens []SyntaxSpan,
	mut quoted_ranges []QuotedRange) int {
	quote := (*line)[start]
	mut at := start + 1
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			escape_end := js_escape_end(line, at, end)
			tokens << SyntaxSpan{ start: at, end: escape_end, kind: .string_escape }
			at = escape_end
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
	spans << SyntaxSpan{ start: start, end: at, kind: .string_literal }
	return at
}

fn js_escape_end(line &string, at int, end int) int {
	next := (*line)[at + 1]
	if next == `u` && at + 2 < end && (*line)[at + 2] == `{` {
		mut close := at + 3
		for close < end && (*line)[close] != `}` { close++ }
		return imin(close + 1, end)
	}
	length := match next {
		`x` { 4 }
		`u` { 6 }
		else { 2 }
	}
	return imin(at + length, end)
}

// js_template scans template text from at until its closing backtick or a
// `${` substitution, which opens a frame.
fn js_template(line &string, line_start int, from int, end int, mut state LineSyntaxState, mut spans []SyntaxSpan,
	mut tokens []SyntaxSpan, mut quoted_ranges []QuotedRange) int {
	state.js_template = true
	mut piece := if from == 0 { 0 } else { from - 1 }
	if from > 0 && (*line)[from - 1] == `}` { piece = from }
	mut at := from
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			escape_end := js_escape_end(line, at, end)
			tokens << SyntaxSpan{ start: at, end: escape_end, kind: .string_escape }
			at = escape_end
			continue
		}
		if ch == `$` && at + 1 < end && (*line)[at + 1] == `{` {
			if at > piece { spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal } }
			tokens << SyntaxSpan{ start: at, end: at + 2, kind: .punctuation_special }
			state.js_template = false
			state.js_push(js_substitution)
			return at + 2
		}
		at++
		if ch == `\`` {
			state.js_template = false
			spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal }
			quoted_ranges << QuotedRange{
				start: state.js_string_start
				end: line_start + at
				content: SelectionRange{ start: state.js_content_start, end: line_start + at - 1 }
			}
			return at
		}
	}
	if at > piece { spans << SyntaxSpan{ start: piece, end: at, kind: .string_literal } }
	return at
}

// js_regex_tokens colors a regex literal like Zed, which injects its regex
// grammar: the literal uses `string.regex`, and inside it operators, escapes,
// assertions, quantifier counts and brackets take their own colors.
fn js_regex_tokens(line &string, start int, end int, mut tokens []SyntaxSpan) {
	mut kinds := []SyntaxKind{len: end - start, init: SyntaxKind.number}
	mut class := false
	mut at := start + 1
	for at < end - 1 {
		ch := (*line)[at]
		index := at - start
		if ch == `\\` && at + 1 < end - 1 {
			next := (*line)[at + 1]
			kind := if next in [`b`, `B`] || decimal_digit(next) { SyntaxKind.keyword } else { SyntaxKind.string_escape }
			kinds[index] = kind
			kinds[index + 1] = kind
			at += 2
			continue
		}
		if class {
			if ch == `]` {
				class = false
				kinds[index] = .punctuation
			} else if (ch == `^` && (*line)[at - 1] == `[`) || (ch == `-` && (*line)[at - 1] != `[` && js_byte(line, at + 1, end - 1) != `]`) {
				kinds[index] = .operator
			}
			at++
			continue
		}
		if ch == `[` {
			class = true
			kinds[index] = .punctuation
		} else if ch == `{` && at + 1 < end - 1 && decimal_digit((*line)[at + 1]) {
			// A count quantifier: braces, digits and the comma.
			kinds[index] = .punctuation
			at++
			for at < end - 1 && (*line)[at] != `}` {
				kinds[at - start] = if (*line)[at] == `,` { SyntaxKind.punctuation } else { SyntaxKind.number }
				at++
			}
			if at < end - 1 { kinds[at - start] = .punctuation }
		} else if ch in [`(`, `)`, `{`, `}`] {
			kinds[index] = .punctuation
			if ch == `(` && at + 1 < end - 1 && (*line)[at + 1] == `?` {
				kinds[index + 1] = .punctuation
				at++
				if at + 1 < end - 1 && (*line)[at + 1] in [`:`, `<`] {
					kinds[at + 1 - start] = .punctuation
					at++
				}
			}
		} else if ch in [`*`, `+`, `?`, `|`, `=`, `!`, `^`, `$`, `.`] {
			kinds[index] = .operator
		}
		at++
	}
	mut run := 0
	for run < kinds.len {
		kind := kinds[run]
		mut next := run + 1
		for next < kinds.len && kinds[next] == kind { next++ }
		tokens << SyntaxSpan{ start: start + run, end: start + next, kind: kind }
		run = next
	}
}

// js_jsx_open highlights `<Name` or a fragment's `<>` and enters the tag.
fn js_jsx_open(line &string, open int, end int, mut state LineSyntaxState, mut tokens []SyntaxSpan) int {
	if js_byte(line, open + 1, end) == `>` {
		tokens << SyntaxSpan{ start: open, end: open + 2, kind: .punctuation }
		state.js_push(js_children)
		return open + 2
	}
	tokens << SyntaxSpan{ start: open, end: open + 1, kind: .punctuation }
	state.js_jsx_tag = true
	return js_jsx_name(line, open + 1, end, mut tokens)
}

// js_jsx_name highlights a tag name such as `div` or `UI.Button` in Zed's
// tag color.
fn js_jsx_name(line &string, from int, end int, mut tokens []SyntaxSpan) int {
	mut at := from
	for at < end {
		mut name_end := at
		for name_end < end && (identifier_continue((*line)[name_end]) || (*line)[name_end] in [`-`, `:`, `$`]) { name_end++ }
		if name_end == at { return at }
		tokens << SyntaxSpan{ start: at, end: name_end, kind: .attribute }
		if name_end < end && (*line)[name_end] == `.` {
			tokens << SyntaxSpan{ start: name_end, end: name_end + 1, kind: .punctuation }
			at = name_end + 1
			continue
		}
		return name_end
	}
	return at
}

// js_jsx_tag highlights a tag's attributes up to its `>` or `/>`.
fn js_jsx_tag(line &string, line_start int, from int, end int, mut state LineSyntaxState, mut spans []SyntaxSpan,
	mut tokens []SyntaxSpan, mut quoted_ranges []QuotedRange) int {
	mut at := from
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		if ch == `/` && js_byte(line, at + 1, end) == `>` {
			tokens << SyntaxSpan{ start: at, end: at + 2, kind: .punctuation }
			state.js_jsx_tag = false
			return at + 2
		}
		if ch == `>` {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			state.js_jsx_tag = false
			state.js_push(js_children)
			return at + 1
		}
		if ch == `{` {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			state.js_jsx_tag = false
			state.js_push(js_attribute_expression)
			return at + 1
		}
		if ch == `"` || ch == `'` {
			at = js_string(line, line_start, at, end, mut spans, mut tokens, mut quoted_ranges)
			continue
		}
		if ch == `=` {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if identifier_start(ch) || ch == `$` {
			mut name_end := at
			for name_end < end && (identifier_continue((*line)[name_end]) || (*line)[name_end] in [`-`, `:`, `$`]) { name_end++ }
			tokens << SyntaxSpan{ start: at, end: name_end, kind: .attribute }
			at = name_end
			continue
		}
		at++
	}
	return at
}

// js_jsx_children scans an element's text up to an expression or a tag.
// Text is plain; character references use `string.special`.
fn js_jsx_children(line &string, from int, end int, mut state LineSyntaxState, mut tokens []SyntaxSpan) int {
	mut at := from
	for at < end {
		ch := (*line)[at]
		if ch == `{` {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			state.js_push(js_child_expression)
			return at + 1
		}
		if ch == `<` {
			if js_byte(line, at + 1, end) == `/` {
				// A closing tag ends the element.
				tokens << SyntaxSpan{ start: at, end: at + 2, kind: .punctuation }
				mut pos := js_jsx_name(line, at + 2, end, mut tokens)
				for pos < end && (*line)[pos] in [` `, `\t`] { pos++ }
				if pos < end && (*line)[pos] == `>` {
					tokens << SyntaxSpan{ start: pos, end: pos + 1, kind: .punctuation }
					pos++
				}
				state.js_pop()
				return pos
			}
			return js_jsx_open(line, at, end, mut state, mut tokens)
		}
		if ch == `&` {
			mut close := at + 1
			for close < end && close - at < 10 && ((*line)[close].is_alnum() || (*line)[close] == `#`) { close++ }
			if close < end && (*line)[close] == `;` && close > at + 1 {
				tokens << SyntaxSpan{ start: at, end: close + 1, kind: .number }
				at = close + 1
				continue
			}
		}
		at++
	}
	return at
}

// JSDoc tags whose type is followed by a name.
const js_doc_named_tags = ['param', 'arg', 'argument', 'property', 'prop', 'typedef', 'callback', 'template', 'member',
	'var']

// js_doc_tag highlights a JSDoc tag, its `{type}` and the name it documents.
fn js_doc_tag(line &string, at int, end int, mut tokens []SyntaxSpan) int {
	mut tag_end := at + 1
	for tag_end < end && identifier_continue((*line)[tag_end]) { tag_end++ }
	tokens << SyntaxSpan{ start: at, end: tag_end, kind: .keyword }
	mut pos := js_skip_space(line, tag_end, end)
	if pos < end && (*line)[pos] == `{` {
		mut close := pos + 1
		mut depth := 1
		for close < end {
			if (*line)[close] == `{` { depth++ }
			if (*line)[close] == `}` {
				depth--
				if depth == 0 { break }
			}
			close++
		}
		if close >= end { return end }
		tokens << SyntaxSpan{ start: pos + 1, end: close, kind: .type_name }
		pos = js_skip_space(line, close + 1, end)
	}
	if word_in(line, at + 1, tag_end, js_doc_named_tags) && pos < end
		&& (identifier_start((*line)[pos]) || (*line)[pos] == `[`) {
		mut name := pos
		if (*line)[name] == `[` { name++ }
		mut name_end := name
		for name_end < end && (identifier_continue((*line)[name_end]) || (*line)[name_end] in [`.`, `$`]) { name_end++ }
		tokens << SyntaxSpan{ start: name, end: name_end, kind: .plain }
		return name_end
	}
	return pos
}
