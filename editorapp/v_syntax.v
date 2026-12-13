// SPDX-License-Identifier: GPL-3.0-or-later
// V token coloring on top of the shared lexer. The capture classes follow
// Zed's V highlights (languages/v/highlights.scm) and vscode-vlang's TextMate
// scopes, approximated with the line-local state the lexer keeps.
module editorapp

// V's builtin type names, from `types.is_builtin_type_name` in the V
// compiler, so a declaration like `x int` colors `int` as a type.
const v_builtin_types = ['any', 'array', 'bool', 'byteptr', 'char', 'charptr', 'f32', 'f64', 'i8',
	'i16', 'i32', 'i64', 'i128', 'int', 'isize', 'map', 'mapnode', 'rune', 'string', 'u8', 'u16',
	'u32', 'u64', 'u128', 'uint', 'usize', 'voidptr', '_option', '_result']

// Longest first, so `...` does not split into `..` and `.`.
const v_operators = ['<<=', '>>=', '...', ':=', '==', '!=', '<=', '>=', '&&', '||', '<<', '>>',
	'+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '++', '--', '->', '<-', '=>', '..']

// v_type_follows reports whether a type expression starts after `at`, which is
// what distinguishes a field or parameter name from an ordinary identifier.
fn v_type_follows(line &string, at int) bool {
	mut index := at
	for index < line.len && (*line)[index] in [` `, `\t`] {
		index++
	}
	if index >= line.len {
		return false
	}
	ch := (*line)[index]
	return identifier_start(ch) || ch in [`[`, `?`, `&`, `!`, `.`]
}

// v_module_directive is `m` on a `module` line and `i` on an `import` line,
// once `start` is past the directive keyword itself.
fn v_module_directive(line &string, start int) u8 {
	mut index := 0
	for index < line.len && (*line)[index] in [` `, `\t`] {
		index++
	}
	if start <= index {
		return 0
	}
	end := identifier_end(line, index)
	word := (*line)[index..end]
	if word == 'module' {
		return `m`
	}
	if word == 'import' {
		return `i`
	}
	return 0
}

// v_shebang matches zed-vlang's first-line pattern
// `^#!.*/(?:v|env(?: .*)? v)(?: |$)` without a regex engine: a direct `.../v`
// interpreter or `env` followed by v (including `env -S v run`).
pub fn v_shebang(line &string) bool {
	if !line.starts_with('#!') {
		return false
	}
	words := line[2..].fields()
	if words.len == 0 {
		return false
	}
	if words[0].ends_with('/v') {
		return true
	}
	if words[0].ends_with('/env') {
		// `env` runs the command after its options and NAME=VALUE
		// assignments, so a later `v` may just be an argument of another
		// interpreter (`env -S python3 v`).
		mut at := 1
		for at < words.len {
			word := words[at].clone()
			if word == '--' {
				at++
				break
			}
			if word == '-' {
				at++
				continue
			}
			if word == '-S' || word == '--split-string' {
				at++
				if at >= words.len {
					return false
				}
				// -S splits the rest into words; the first one is the command.
				return words[at].trim_left('"\'') == 'v'
			}
			if word.starts_with('--split-string=') {
				return word.all_after('--split-string=').trim_left('"\'') == 'v'
			}
			if word in ['-u', '--unset', '-C', '--chdir'] {
				at += 2
				continue
			}
			if (word.starts_with('-') && word.len > 1) || word.contains('=') {
				at++
				continue
			}
			break
		}
		return at < words.len && words[at] == 'v'
	}
	return false
}

pub enum VRunnable {
	other
	function
	main_function
	test_function
}

const v_fn_keyword = 'fn'
const v_pub_keyword = 'pub'
const v_unsafe_keyword = 'unsafe'
const v_main_name = 'main'
const v_test_prefix = 'test_'

fn v_word_is(line &string, start int, end int, word &string) bool {
	if end - start != word.len {
		return false
	}
	for index in 0 .. word.len {
		if (*line)[start + index] != (*word)[index] {
			return false
		}
	}
	return true
}

// v_runnable_line classifies a V function declaration, skipping visibility,
// qualifiers and a method receiver. It mirrors zed-vlang's runnables query:
// `fn main` and `fn test_*` get inline Run buttons.
pub fn v_runnable_line(line &string) VRunnable {
	mut at := 0
	for {
		for at < line.len && (*line)[at] in [` `, `\t`, `\r`, `\n`] {
			at++
		}
		if at >= line.len {
			return .other
		}
		start := at
		for at < line.len && (*line)[at] !in [` `, `\t`, `\r`, `\n`] {
			at++
		}
		if v_word_is(line, start, at, &v_pub_keyword) || v_word_is(line, start, at, &v_unsafe_keyword) {
			continue
		}
		if !v_word_is(line, start, at, &v_fn_keyword) {
			return .other
		}
		break
	}
	for at < line.len && (*line)[at] in [` `, `\t`] {
		at++
	}
	// A method's receiver: `fn (mut r Type) name`.
	if at < line.len && (*line)[at] == `(` {
		mut depth := 0
		for at < line.len {
			ch := (*line)[at]
			if ch == `(` {
				depth++
			}
			if ch == `)` {
				depth--
				if depth == 0 {
					at++
					break
				}
			}
			at++
		}
		for at < line.len && (*line)[at] in [` `, `\t`] {
			at++
		}
	}
	name := at
	for at < line.len && ((*line)[at] == `_` || (*line)[at].is_alnum()) {
		at++
	}
	if at == name {
		return .other
	}
	if v_word_is(line, name, at, &v_main_name) {
		return .main_function
	}
	if at - name > v_test_prefix.len && v_word_is(line, name, name + v_test_prefix.len, &v_test_prefix) {
		return .test_function
	}
	return .function
}

fn v_previous_code(line &string, start int) u8 {
	mut at := start - 1
	for at >= 0 && (*line)[at] in [` `, `\t`] {
		at--
	}
	return if at >= 0 { (*line)[at] } else { u8(0) }
}

fn v_identifier_kind(line &string, start int, end int, word &string, mut state LineSyntaxState) SyntaxKind {
	previous := if start > 0 { (*line)[start - 1] } else { u8(0) }
	directive := v_module_directive(line, start)
	if directive != 0 && *word != 'as' {
		return .namespace
	}
	if state.v_attribute > 0 {
		return .attribute
	}
	if previous == `$` {
		if *word in ['if', 'else', 'for'] {
			return .keyword
		}
		return .attribute
	}
	if previous == `@` {
		return .constant
	}
	if previous == `#` {
		return .attribute
	}
	if *word in ['true', 'false'] {
		return .number
	}
	if *word in ['none', 'nil'] {
		return .constant
	}
	if *word == 'fn' {
		state.v_signature = 1
		return .keyword
	}
	if *word in ['struct', 'interface', 'union'] {
		state.v_declaration = `s`
		return .keyword
	}
	if *word == 'enum' {
		state.v_declaration = `e`
		return .keyword
	}
	if *word == 'type' {
		state.v_declaration = `t`
		return .keyword
	}
	if is_keyword(word, .vlang) {
		return .keyword
	}
	// The name a declaration introduces.
	if state.v_declaration != 0 && state.v_body == 0 {
		return .type_name
	}
	if state.v_body > 0 {
		if state.v_declaration == `e` {
			return .constant
		}
		if syntax_byte(line, end) != `(` && (v_type_follows(line, end) || syntax_byte(line, end) == `:`) {
			return .property
		}
	}
	// A parameter name in an open function signature.
	if state.v_signature == 2 && v_type_follows(line, end) {
		return .property
	}
	// A field in a struct literal or map literal.
	if syntax_byte(line, end) == `:` && syntax_byte(line, end + 1) != `=` {
		if v_previous_code(line, start) in [`{`, `,`] {
			return .property
		}
	}
	if syntax_byte(line, end) == `(` {
		return .function
	}
	if previous == `.` && !(start >= 2 && (*line)[start - 2] == `.`) {
		return .property
	}
	if *word in v_builtin_types {
		return .type_name
	}
	first := (*word)[0]
	if first >= `A` && first <= `Z` {
		return .type_name
	}
	if rust_all_caps(word) {
		return .constant
	}
	return .plain
}

fn v_punctuation_end(line &string, start int) int {
	for operator in v_operators {
		if start + operator.len <= line.len && (*line)[start..start + operator.len] == operator {
			return start + operator.len
		}
	}
	return start + 1
}

fn v_punctuation_kind(line &string, start int, end int, mut state LineSyntaxState) SyntaxKind {
	token := (*line)[start..end]
	ch := (*line)[start]
	match ch {
		`{` {
			state.v_depth++
			// Only the brace that opens the declaration body starts it. A
			// nested initializer's brace must not take over: its closing brace
			// would end the enclosing declaration.
			if state.v_declaration != 0 && state.v_body == 0 {
				state.v_body = state.v_depth
			}
			return .punctuation
		}
		`}` {
			if state.v_body > 0 && state.v_depth == state.v_body {
				state.v_body = 0
				state.v_declaration = 0
			}
			if state.v_depth > 0 {
				state.v_depth--
			}
			return .punctuation
		}
		`(` {
			if state.v_signature == 1 {
				state.v_signature = 2
				state.v_paren = 1
			} else if state.v_signature == 2 {
				state.v_paren++
			}
			return .punctuation
		}
		`)` {
			if state.v_signature == 2 {
				state.v_paren--
				if state.v_paren == 0 {
					state.v_signature = 0
				}
			}
			return .punctuation
		}
		`[` {
			return .punctuation
		}
		`]` {
			if state.v_attribute > 0 {
				state.v_attribute--
			}
			return .punctuation
		}
		`@` {
			if syntax_byte(line, start + 1) == `[` {
				state.v_attribute = 1
			}
			return .punctuation_special
		}
		`$`, `#` {
			return .punctuation_special
		}
		else {}
	}
	if token in v_operators {
		return .operator
	}
	if ch in [`,`, `;`, `:`, `.`] {
		return .punctuation
	}
	if ch in [`+`, `-`, `*`, `/`, `%`, `&`, `|`, `^`, `~`, `!`, `=`, `<`, `>`, `?`] {
		return .operator
	}
	return .plain
}
