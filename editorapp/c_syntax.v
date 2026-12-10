// SPDX-License-Identifier: GPL-3.0-or-later
// C and C++ highlighting that follows Zed's C and C++ highlight queries.
// Type names are recognized from the shapes of declarations, casts and
// qualified names, since C's grammar needs to know them.
module editorapp

const c_keywords = ['const', 'constexpr', 'enum', 'extern', 'inline', 'sizeof', 'static', 'struct', 'typedef',
	'union', 'volatile', 'break', 'case', 'continue', 'default', 'do', 'else', 'for', 'goto', 'if', 'return',
	'switch', 'while', 'register', 'restrict', '_Atomic', '_Noreturn', 'auto']

const cpp_keywords = ['alignas', 'alignof', 'class', 'concept', 'consteval', 'constexpr', 'constinit', 'decltype',
	'delete', 'enum', 'explicit', 'export', 'extern', 'final', 'friend', 'import', 'inline', 'module', 'namespace',
	'new', 'noexcept', 'operator', 'override', 'private', 'protected', 'public', 'requires', 'sizeof', 'struct',
	'template', 'thread_local', 'typedef', 'typename', 'union', 'using', 'virtual', 'const', 'static', 'volatile',
	'mutable', 'register', 'break', 'case', 'catch', 'co_await', 'co_return', 'co_yield', 'continue', 'default', 'do',
	'else', 'for', 'goto', 'if', 'return', 'switch', 'throw', 'try', 'while']

const c_primitive_types = ['bool', '_Bool', 'char', 'int', 'float', 'double', 'void', 'short', 'long', 'signed',
	'unsigned', 'size_t', 'ssize_t', 'ptrdiff_t', 'intptr_t', 'uintptr_t', 'charptr_t', 'nullptr_t', 'max_align_t',
	'int8_t', 'int16_t', 'int32_t', 'int64_t', 'uint8_t', 'uint16_t', 'uint32_t', 'uint64_t', 'char8_t',
	'char16_t', 'char32_t', 'wchar_t']

const c_operators = ['<<=', '>>=', '<=>', '->*', '...', '->', '++', '--', '<<', '>>', '<=', '>=', '==', '!=', '&&', '||',
	'+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '.*', '+', '-', '*', '/', '%', '~', '&', '|', '^', '!', '=', '<',
	'>', '?']

const c_max_frames = 32

// Bracket frames on the C stack.
const c_block = u8(`b`)
const c_record = u8(`s`)
const c_enum = u8(`e`)
const c_params = u8(`p`)
const c_group = u8(`g`)
const c_init = u8(`i`)
const c_template = u8(`t`)

fn (state &LineSyntaxState) c_frame() u8 {
	return if state.c_depth > 0 && state.c_depth <= c_max_frames { state.c_frames[state.c_depth - 1] } else { u8(0) }
}

fn (mut state LineSyntaxState) c_push(frame u8) {
	if state.c_depth < c_max_frames { state.c_frames[state.c_depth] = frame }
	state.c_depth++
}

fn (mut state LineSyntaxState) c_pop() u8 {
	frame := state.c_frame()
	if state.c_depth > 0 { state.c_depth-- }
	return frame
}

// CLine collects a line's spans and tokens in order.
struct CLine {
mut:
	spans  []SyntaxSpan
	tokens []SyntaxSpan
}

fn (mut c CLine) token(start int, end int, kind SyntaxKind) {
	if end > start { c.tokens << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn (mut c CLine) span(start int, end int, kind SyntaxKind) {
	if end > start { c.spans << SyntaxSpan{ start: start, end: end, kind: kind } }
}

fn c_skip(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

fn c_word_end(line &string, at int, end int) int {
	mut next := at
	for next < end && identifier_continue((*line)[next]) { next++ }
	return next
}

fn c_all_caps(line &string, start int, end int) bool {
	mut at := start
	for at < end && (*line)[at] == `_` { at++ }
	if at >= end || !((*line)[at] >= `A` && (*line)[at] <= `Z`) { return false }
	for index in start .. end {
		ch := (*line)[index]
		if !((ch >= `A` && ch <= `Z`) || decimal_digit(ch) || ch == `_`) { return false }
	}
	return true
}

// c_line returns a C or C++ line's lexical spans and appends its color tokens.
fn c_line(line &string, line_start int, cpp bool, mut state LineSyntaxState, mut block_comments []SelectionRange,
	mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut c := CLine{}
	mut at := 0
	if state.c_comment {
		at = c_block_comment(line, line_start, 0, end, mut c, mut state, mut block_comments)
	}
	continued := state.c_directive
	state.c_directive = end > 0 && (*line)[end - 1] == `\\`
	first := c_skip(line, at, end)
	if !continued && first < end && (*line)[first] == `#` {
		at = c_directive(line, line_start, first, end, cpp, mut c, mut state, mut quoted_ranges)
		if at >= end {
			tokens << c.tokens
			return c.spans
		}
	} else if continued && state.c_preproc_call {
		c.token(first, end, .keyword)
		tokens << c.tokens
		return c.spans
	}
	c_code(line, line_start, at, end, cpp, mut c, mut state, mut block_comments, mut quoted_ranges)
	tokens << c.tokens
	return c.spans
}

// c_directive highlights a preprocessor directive and returns where code
// continues, as in a `#define` body.
fn c_directive(line &string, line_start int, hash int, end int, cpp bool, mut c CLine, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	name := c_skip(line, hash + 1, end)
	name_end := c_word_end(line, name, end)
	c.span(hash, name_end, .keyword)
	state.c_preproc_call = false
	rest := c_skip(line, name_end, end)
	if word_is(line, name, name_end, 'include') {
		if rest < end && (*line)[rest] == `<` {
			mut close := rest
			for close < end && (*line)[close] != `>` { close++ }
			c.span(rest, imin(close + 1, end), .string_literal)
			return imin(close + 1, end)
		}
		return rest
	}
	if word_is(line, name, name_end, 'define') {
		macro_end := c_word_end(line, rest, end)
		if macro_end < end && (*line)[macro_end] == `(` {
			c.token(rest, macro_end, .function)
		} else if c_all_caps(line, rest, macro_end) {
			c.token(rest, macro_end, .constant)
		}
		return macro_end
	}
	if word_in(line, name, name_end, ['if', 'elif', 'ifdef', 'ifndef', 'else', 'endif', 'undef', 'elifdef', 'elifndef']) {
		return rest
	}
	// Other directives such as #pragma: Zed colors their argument as
	// preprocessor text.
	mut comment := rest
	for comment + 1 < end && !((*line)[comment] == `/` && (*line)[comment + 1] in [`/`, `*`]) { comment++ }
	if comment + 1 >= end { comment = end }
	mut arg_end := comment
	for arg_end > rest && (*line)[arg_end - 1] in [` `, `\t`] { arg_end-- }
	c.token(rest, arg_end, .keyword)
	state.c_preproc_call = state.c_directive
	return comment
}

fn c_block_comment(line &string, line_start int, from int, end int, mut c CLine, mut state LineSyntaxState,
	mut block_comments []SelectionRange) int {
	mut at := from
	for at + 1 < end {
		if (*line)[at] == `*` && (*line)[at + 1] == `/` {
			at += 2
			state.c_comment = false
			block_comments << SelectionRange{ start: state.c_comment_start, end: line_start + at }
			c.span(from, at, .comment)
			return at
		}
		at++
	}
	c.span(from, end, .comment)
	return end
}

fn c_string(line &string, line_start int, start int, end int, mut c CLine, mut quoted_ranges []QuotedRange) int {
	quote := (*line)[start]
	mut at := start + 1
	for at < end {
		ch := (*line)[at]
		if ch == `\\` && at + 1 < end {
			mut escape_end := at + 2
			next := (*line)[at + 1]
			if next == `x` {
				for escape_end < end && (*line)[escape_end].is_hex_digit() { escape_end++ }
			} else if next >= `0` && next <= `7` {
				for escape_end < end && escape_end < at + 4 && (*line)[escape_end] >= `0` && (*line)[escape_end] <= `7` { escape_end++ }
			}
			c.token(at, escape_end, .string_escape)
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
	c.span(start, at, .string_literal)
	return at
}

fn c_number_end(line &string, start int, end int) int {
	mut at := start
	if (*line)[at] == `0` && at + 1 < end && (*line)[at + 1] in [`x`, `X`, `b`, `B`] {
		at += 2
		for at < end && ((*line)[at].is_hex_digit() || (*line)[at] == `'`) { at++ }
	} else {
		for at < end && (decimal_digit((*line)[at]) || (*line)[at] == `'`) { at++ }
		if at < end && (*line)[at] == `.` {
			at++
			for at < end && decimal_digit((*line)[at]) { at++ }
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
	for at < end && (*line)[at] in [`u`, `U`, `l`, `L`, `f`, `F`, `z`, `Z`] { at++ }
	return at
}

// c_declaration_follows reports whether a name at `at` starts a declaration:
// another name follows, perhaps after pointers, references or template
// arguments.
fn c_declaration_follows(line &string, word_end int, end int) bool {
	mut pos := c_skip(line, word_end, end)
	if pos < end && (*line)[pos] == `<` {
		mut depth := 0
		for pos < end {
			if (*line)[pos] == `<` { depth++ }
			if (*line)[pos] == `>` {
				depth--
				if depth == 0 {
					pos++
					break
				}
			}
			if (*line)[pos] in [`;`, `(`, `)`, `{`, `=`] { return false }
			pos++
		}
		pos = c_skip(line, pos, end)
	}
	mut pointer := false
	for pos < end && (*line)[pos] in [`*`, `&`, ` `] {
		if (*line)[pos] != ` ` { pointer = true }
		pos++
	}
	if pos < end && (*line)[pos] == `(` && !pointer { return false }
	if pos >= end || !(identifier_start((*line)[pos]) || (*line)[pos] == `~`) { return false }
	next_end := c_word_end(line, pos, end)
	after := c_skip(line, next_end, end)
	// `a b` is a declaration; `a * b` only where a statement starts.
	return !(pointer && after < end && (*line)[after] in [`+`, `-`, `/`, `%`])
		&& !word_in(line, pos, next_end, ['and', 'or', 'not'])
}

// c_code scans code after any directive name.
fn c_code(line &string, line_start int, from int, end int, cpp bool, mut c CLine, mut state LineSyntaxState,
	mut block_comments []SelectionRange, mut quoted_ranges []QuotedRange) {
	mut at := from
	mut after_member := false
	mut after_scope := false
	// Whether a declaration can start here, where a name followed by another
	// name declares a type.
	mut statement := state.c_frame() in [u8(0), c_block, c_record, c_params]
	mut previous_word := ''
	mut previous_type := false
	// A value precedes: a name, `)` or `]`, so `->` and `.` access members.
	mut previous_value := false
	// `struct`, `class` and the like name a type next.
	mut after_record := false
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
		if ch == `/` && next == `/` {
			c.span(at, end, .comment)
			return
		}
		if ch == `/` && next == `*` {
			state.c_comment = true
			state.c_comment_start = line_start + at
			at = c_block_comment(line, line_start, at + 2, end, mut c, mut state, mut block_comments)
			if c.spans.len > 0 {
				last := c.spans.pop()
				c.span(start, last.end, .comment)
			}
			continue
		}
		if ch == `\\` && at + 1 == end { return }
		if ch == `"` || ch == `'` || (cpp && ch == `R` && next == `"`) || (ch in [`L`, `u`, `U`] && next in [`"`, `'`]) {
			quote := if ch in [`"`, `'`] { at } else { at + 1 }
			at = c_string(line, line_start, quote, end, mut c, mut quoted_ranges)
			if quote > start { c.span(start, quote, .string_literal) }
			statement = false
			previous_type = false
			continue
		}
		if decimal_digit(ch) || (ch == `.` && decimal_digit(next)) || (!cpp && ch == `-` && decimal_digit(next) && !previous_value) {
			at = c_number_end(line, if ch == `-` { at + 1 } else { at }, end)
			c.span(start, at, .number)
			statement = false
			previous_type = false
			continue
		}
		if identifier_start(ch) {
			word_end := c_word_end(line, at, end)
			after := c_skip(line, word_end, end)
			after_ch := if after < end { (*line)[after] } else { u8(0) }
			frame := state.c_frame()
			keywords := if cpp { cpp_keywords } else { c_keywords }
			if !after_member && word_in(line, at, word_end, keywords) {
				c.span(at, word_end, .keyword)
				// `enum class` and `enum struct` stay enums.
				if word_in(line, at, word_end, ['struct', 'union', 'enum', 'class', 'typename', 'namespace'])
					&& !(state.c_record == 2 && previous_word == 'enum') {
					state.c_record = if word_is(line, at, word_end, 'enum') { u8(2) } else if word_is(line, at, word_end, 'namespace') { u8(3) } else { u8(1) }
				}
				// The words before an expression end a declaration's start.
				expression := word_in(line, at, word_end, ['return', 'throw', 'case', 'co_return', 'co_yield', 'delete'])
				if word_is(line, at, word_end, 'typedef') { state.c_typedef = true }
				if cpp && word_in(line, at, word_end, ['public', 'private', 'protected']) && after_ch == `:` {
					c.token(after, after + 1, .punctuation)
					at = after + 1
					statement = true
					continue
				}
				previous_word = line.substr(at, word_end)
				previous_value = word_in(line, at, word_end, ['this'])
				at = word_end
				// Qualifiers keep a declaration going.
				statement = (!expression && statement) || word_in(line, start, word_end, ['const', 'static', 'extern', 'inline', 'volatile',
					'constexpr', 'virtual', 'explicit', 'typedef', 'register', 'friend', 'mutable', 'thread_local'])
				previous_type = false
				after_record = word_in(line, start, word_end, ['struct', 'union', 'enum', 'class', 'typename'])
				continue
			}
			mut kind := SyntaxKind.plain
			is_type_keyword := !after_member && (word_in(line, at, word_end, c_primitive_types)
				|| (cpp && word_is(line, at, word_end, 'auto')))
			if !after_member && (word_is(line, at, word_end, 'true') || word_is(line, at, word_end, 'false')) {
				kind = .number
			} else if !after_member && (word_is(line, at, word_end, 'NULL') || (cpp && word_is(line, at, word_end, 'nullptr'))) {
				kind = .constant
			} else if is_type_keyword {
				// tree-sitter-cpp takes no primitive type as an enum's base, so
				// `enum class Mode : int` leaves `int` plain.
				kind = if cpp && state.c_record == 2 && previous_word == ':' { SyntaxKind.plain } else { SyntaxKind.type_name }
			} else {
				all_caps := c_all_caps(line, at, word_end)
				if !cpp && all_caps && !after_member { kind = .constant }
				if after_member && !cpp { kind = .property }
				if after_member && cpp { kind = .property }
				if after_ch == `(` { kind = if after_member && !cpp { SyntaxKind.property } else { SyntaxKind.function } }
				// Labels and gotos.
				if statement && after_ch == `:` && !(after + 1 < end && (*line)[after + 1] == `:`) && frame in [u8(0), c_block]
					&& !cpp_case(previous_word) {
					kind = .attribute
				}
				if previous_word == 'goto' { kind = .attribute }
				if cpp && previous_word == 'namespace' { kind = .namespace }
				// Types: after struct and friends, in declarations, casts and
				// qualified names.
				is_type := after_record
					|| (statement && !after_member && after_ch != `(` && c_declaration_follows(line, word_end, end))
					|| (frame == c_template) || previous_word == 'new'
					|| (cpp && after_ch == `<` && c_template_follows(line, after, end))
					|| (state.c_typedef && after_ch == `;` && frame !in [c_record, c_enum])
					// A function pointer typedef's name, as in `(*callback)(int)`.
					|| (state.c_typedef && after_ch == `)` && at >= 2 && (*line)[at - 1] == `*` && (*line)[at - 2] == `(`)
					|| (state.c_record == 1 && previous_word in ['public', 'private', 'protected', 'virtual', ':', ','])
				if is_type && !(after_ch == `(` && !(cpp && previous_word == 'new')) {
					kind = .type_name
				}
				if cpp && after_ch == `:` && after + 1 < end && (*line)[after + 1] == `:` {
					kind = if (*line)[at] >= `A` && (*line)[at] <= `Z` { SyntaxKind.type_name } else { SyntaxKind.namespace }
				}
				if c_cast_name(line, at, word_end, end) { kind = .type_name }
				// Record fields and constructor initializers.
				if frame == c_record && (previous_type || previous_word == ',') && after_ch != `(` && kind != .type_name {
					kind = .property
				}
				if cpp && state.c_initializers && after_ch == `(` { kind = .property }
				if cpp && all_caps && !after_member && kind == .plain { kind = .constant }
				if cpp && all_caps && !after_member && kind == .function { kind = .constant }
				if after_scope && after_ch == `(` { kind = .function }
				// Zed's function_declarator names only `Scope::name`; deeper
				// qualified names in a declaration stay variables.
				if cpp && after_scope && after_ch == `(` && c_declared_deep_name(line, at) { kind = .plain }
				if after_scope && kind == .namespace && !((*line)[at] >= `A` && (*line)[at] <= `Z`) { kind = .namespace }
			}
			if kind == .type_name && is_type_keyword {
				c.token(at, word_end, kind)
			} else if kind != .plain {
				c.token(at, word_end, kind)
			}
			// After a type, the declarator follows; a scope keeps a qualified
			// name's place.
			scope := cpp && after_ch == `:` && after + 1 < end && (*line)[after + 1] == `:`
			statement = if scope { statement } else { kind == .type_name && frame != c_template }
			previous_type = kind == .type_name
			previous_word = line.substr(at, word_end)
			previous_value = true
			after_record = false
			after_member = false
			after_scope = false
			at = word_end
			continue
		}
		if ch == `#` {
			at++
			continue
		}
		if ch in [`{`, `(`, `[`] {
			c.token(at, at + 1, .punctuation)
			mut frame := c_group
			if ch == `{` {
				frame = if state.c_record == 2 {
					c_enum
				} else if state.c_record == 1 {
					c_record
				} else if previous_word == '=' || previous_type && !statement {
					c_init
				} else {
					c_block
				}
				state.c_record = 0
				state.c_initializers = false
			} else if ch == `(` {
				// A parameter list follows a declared function's name.
				frame = if previous_word_function(&c.tokens, start) && state.c_frame() in [u8(0), c_block, c_record] {
					c_params
				} else {
					c_group
				}
			}
			state.c_push(frame)
			at++
			statement = frame in [c_block, c_record, c_params]
			previous_type = false
			previous_word = ch.ascii_str()
			continue
		}
		if ch in [`}`, `)`, `]`] {
			frame := state.c_pop()
			c.token(at, at + 1, .punctuation)
			at++
			if ch == `)` && frame == c_params {
				// A constructor's initializer list may follow.
				rest := c_skip(line, at, end)
				if cpp && rest < end && (*line)[rest] == `:` && !(rest + 1 < end && (*line)[rest + 1] == `:`) {
					state.c_initializers = true
				}
			}
			statement = ch == `}` && frame in [c_block, c_record, c_enum]
			previous_type = false
			previous_word = ch.ascii_str()
			previous_value = ch != `}`
			if ch == `}` && frame == c_record && state.c_typedef { previous_type = false }
			continue
		}
		if ch == `;` {
			c.token(at, at + 1, .punctuation)
			at++
			if state.c_frame() !in [c_record, c_enum] { state.c_typedef = false }
			state.c_initializers = false
			statement = true
			previous_type = false
			previous_word = ';'
			continue
		}
		if ch == `,` {
			c.token(at, at + 1, .punctuation)
			at++
			statement = state.c_frame() == c_params
			previous_type = false
			previous_word = ','
			continue
		}
		if ch == `:` && next == `:` {
			c.token(at, at + 2, .punctuation)
			at += 2
			after_scope = true
			continue
		}
		if ch == `.` && !(next == `.` && at + 2 < end && (*line)[at + 2] == `.`) && next != `*` {
			c.token(at, at + 1, if cpp { SyntaxKind.operator } else { SyntaxKind.punctuation })
			at++
			after_member = true
			previous_value = false
			continue
		}
		if ch == `<` && cpp && (previous_type || previous_word in ['template', 'vector']) {
			c.token(at, at + 1, .operator)
			state.c_push(c_template)
			at++
			continue
		}
		if ch == `>` && cpp && state.c_frame() == c_template {
			state.c_pop()
			c.token(at, at + 1, .operator)
			at++
			previous_type = true
			statement = true
			continue
		}
		if ch == `:` {
			c.token(at, at + 1, if cpp && !state.c_ternary { SyntaxKind.punctuation } else { SyntaxKind.operator })
			state.c_ternary = false
			at++
			statement = true
			previous_word = ':'
			continue
		}
		mut operator := 0
		for candidate in c_operators {
			if candidate.len <= end - at && bytes_at(line, at, &candidate) {
				operator = candidate.len
				break
			}
		}
		if operator > 0 {
			c.token(at, at + operator, .operator)
			if ch == `-` && next == `>` && operator == 2 && previous_value { after_member = true }
			previous_value = false
			if ch == `?` { state.c_ternary = true }
			at += operator
			// `*` and `&` keep a declaration's declarator going.
			statement = statement && ch in [`*`, `&`]
			previous_type = previous_type && ch in [`*`, `&`]
			previous_word = if ch == `=` && operator == 1 { '=' } else { 'op' }
			continue
		}
		at++
	}
}


fn cpp_case(word string) bool {
	return word in ['case', 'default', 'public', 'private', 'protected']
}

// previous_word_function reports whether the last token before `at` names a
// function, so `(` opens its parameters.
fn previous_word_function(tokens &[]SyntaxSpan, at int) bool {
	mut index := tokens.len - 1
	for index >= 0 && (*tokens)[index].start >= at { index-- }
	if index < 0 { return false }
	last := (*tokens)[index]
	return last.kind == .function && last.end == at
}

// c_template_follows reports whether `<...>` follows, closing before any
// statement punctuation.
fn c_template_follows(line &string, open int, end int) bool {
	mut depth := 0
	for at in open .. end {
		ch := (*line)[at]
		if ch == `<` { depth++ }
		if ch == `>` {
			depth--
			if depth == 0 { return true }
		}
		if ch in [`;`, `{`, `}`, `=`, `&`, `|`] && !(ch == `&` && depth > 0) { return false }
	}
	return false
}

// c_cast_name reports whether a name is the type of a cast: `(Name)` or
// `(Name *)` followed by an operand.
fn c_cast_name(line &string, start int, word_end int, end int) bool {
	mut before := start - 1
	for before >= 0 && (*line)[before] in [` `, `\t`] { before-- }
	if before < 0 || (*line)[before] != `(` { return false }
	// A cast is not a call's or a control statement's parenthesis.
	mut word := before - 1
	for word >= 0 && (*line)[word] in [` `, `\t`] { word-- }
	if word >= 0 && (identifier_continue((*line)[word]) || (*line)[word] in [`)`, `]`]) { return false }
	mut pos := c_skip(line, word_end, end)
	for pos < end && (*line)[pos] in [`*`, ` `] { pos++ }
	if pos >= end || (*line)[pos] != `)` { return false }
	operand := c_skip(line, pos + 1, end)
	return operand < end && (identifier_start((*line)[operand]) || decimal_digit((*line)[operand])
		|| (*line)[operand] in [`(`, `&`, `"`, `'`])
}

// c_declared_deep_name reports whether the name at `at` ends a qualified
// name with two or more scopes that follows a type, as in
// `int outer::Box::area()`.
fn c_declared_deep_name(line &string, at int) bool {
	mut start := at
	mut scopes := 0
	for start >= 2 && (*line)[start - 1] == `:` && (*line)[start - 2] == `:` {
		mut word := start - 2
		for word > 0 && identifier_continue((*line)[word - 1]) { word-- }
		if word == start - 2 { break }
		start = word
		scopes++
	}
	if scopes < 2 { return false }
	mut before := start - 1
	if before < 0 || (*line)[before] !in [` `, `\t`, `*`, `&`] { return false }
	for before >= 0 && (*line)[before] in [` `, `\t`, `*`, `&`] { before-- }
	return before >= 0 && (identifier_continue((*line)[before]) || (*line)[before] == `>`)
		&& !word_before_is(line, before, ['return', 'new', 'delete', 'throw', 'case', 'else'])
}

// word_before_is reports whether the word ending at `last` is one of words.
fn word_before_is(line &string, last int, words []string) bool {
	mut first := last
	for first > 0 && identifier_continue((*line)[first - 1]) { first-- }
	return word_in(line, first, last + 1, words)
}
