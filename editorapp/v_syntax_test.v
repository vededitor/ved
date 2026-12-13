// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import time

fn v_lex(source string) ([]SyntaxSpan, []SyntaxSpan) {
	mut state := LineSyntaxState{}
	mut block_comments := []SelectionRange{}
	mut quoted_ranges := []QuotedRange{}
	mut tokens := []SyntaxSpan{}
	spans := highlight_line(&source, 0, .vlang, mut state, mut block_comments, mut quoted_ranges,
		mut tokens)
	return spans, tokens
}

fn v_token(source string, kind SyntaxKind) string {
	_, tokens := v_lex(source)
	for token in tokens {
		if token.kind == kind {
			return source[token.start..token.end]
		}
	}
	return ''
}

fn v_span(source string, kind SyntaxKind) string {
	spans, _ := v_lex(source)
	for span in spans {
		if span.kind == kind {
			return source[span.start..span.end]
		}
	}
	return ''
}

fn v_multiline_kinds(lines []string) []SyntaxKind {
	mut state := LineSyntaxState{}
	mut block_comments := []SelectionRange{}
	mut quoted_ranges := []QuotedRange{}
	mut kinds := []SyntaxKind{}
	mut offset := 0
	for line in lines {
		mut tokens := []SyntaxSpan{}
		_ := highlight_line(&line, offset, .vlang, mut state, mut block_comments, mut quoted_ranges,
			mut tokens)
		for token in tokens {
			kinds << token.kind
		}
		offset += line.len + 1
	}
	return kinds
}

// v_meaningful keeps the token kinds that carry language meaning, dropping
// the punctuation every line produces.
fn v_meaningful(lines []string) []SyntaxKind {
	return v_multiline_kinds(lines).filter(it in [.type_name, .constant, .property, .function,
		.attribute, .namespace])
}

fn test_v_file_names_are_v() {
	for name in ['main.v', 'script.vsh', 'header.vh', 'shared.vv', 'v.mod'] {
		assert source_language(&name) == .vlang, name
	}
	go_manifest := 'go.mod'
	assert source_language(&go_manifest) == .gomod
}

fn test_v_shebangs() {
	for line in ['#!/usr/bin/env v', '#!/usr/bin/v', '#!/usr/bin/env -S v run',
		'#!/usr/bin/env -i NAME=value v', '#!/usr/bin/env -- v'] {
		assert v_shebang(&line), line
	}
	for line in ['#!/usr/bin/env python3', '#!/bin/sh', '#! /usr/bin/env node',
		'#!/usr/bin/env -S python3 v', '#!/usr/bin/env python3 v', '#!/usr/bin/env -i v=1 python3'] {
		assert !v_shebang(&line), line
	}
}

fn test_v_function_definition() {
	assert v_token('fn main() {', .function) == 'main'
	assert v_token('fn (r Foo) bar() {', .function) == 'bar'
	assert v_token('fn (r Foo) bar() {', .type_name) == 'Foo'
	assert v_token('fn (r Foo) bar() {', .property) == 'r'
}

fn test_v_calls_and_selectors() {
	assert v_token('x := foo()', .function) == 'foo'
	assert v_token('x.bar', .property) == 'bar'
	assert v_token('x.baz()', .function) == 'baz'
	assert v_token('println(name)', .function) == 'println'
}

fn test_v_struct_body_fields_and_types() {
	kinds := v_meaningful(['struct Foo {', '	name string', 'mut:', '	count int', '}'])
	assert kinds == [.type_name, .property, .type_name, .property, .type_name]
	// The body must close: `bar int` after `}` is not a field.
	after := v_meaningful(['struct Foo {', '}', 'bar int'])
	assert .property !in after
}

fn test_v_struct_body_survives_a_nested_initializer() {
	// The initializer's closing brace must not end the struct body, or the
	// field after it loses its property color.
	kinds := v_meaningful(['struct Outer {', '	inner Inner = Inner{}', '	name  string', '}'])
	assert kinds == [.type_name, .property, .type_name, .type_name, .property, .type_name]
}

fn test_v_enum_members_are_constants() {
	assert v_meaningful(['enum Color {', '	red', '	green', '}']) == [.type_name, .constant,
		.constant]
}

fn test_v_attributes() {
	assert v_token('@[inline]', .attribute) == 'inline'
	assert v_token("@[deprecated: 'old']", .attribute) == 'deprecated'
	assert v_token('@FN', .constant) == 'FN'
}

fn test_v_module_and_import_names() {
	assert v_token('module main', .namespace) == 'main'
	assert v_token('import os', .namespace) == 'os'
	assert v_token('import math as m', .namespace) == 'math'
}

fn test_v_compile_time_keywords() {
	assert v_token('$embed_file("x")', .attribute) == 'embed_file'
	// `if` stays a keyword: the `$` does not turn it into an attribute.
	assert v_span('$if debug {', .keyword) == 'if'
	assert v_token('$if debug {', .attribute) == ''
}

fn test_v_operators_and_punctuation() {
	assert v_token('a := b + c', .operator) == ':='
	assert v_token('a <<= 2', .operator) == '<<='
	assert v_token('x[b..c]', .operator) == '..'
}

fn test_v_literals() {
	assert v_span("s := 'hello'", .string_literal) == "'hello'"
	assert v_span("s := r'raw \\n'", .string_literal) == "r'raw \\n'"
	assert v_span("s := c'cstr'", .string_literal) == "c'cstr'"
	assert v_span('n := 0x1F', .number) == '0x1F'
	assert v_token('b := true', .number) == 'true'
	assert v_token('o := none', .constant) == 'none'
}

fn test_v_comments() {
	assert v_span('// hi', .comment) == '// hi'
	assert v_span('/* hi */', .comment) == '/* hi */'
}

fn test_v_struct_literal_field() {
	assert v_token('Foo{ name: 1 }', .property) == 'name'
}

fn v_runnable(source string) VRunnable {
	return v_runnable_line(&source)
}

fn test_v_lexer_is_linear_on_large_files() {
	mut source := []string{}
	for index in 0 .. 2000 {
		source << 'fn process_${index}(mut input []string) ?int {'
		source << '\tname := input[${index}]'
		source << '\tif name.len > 0 && name[0] == `x` { return none }'
		source << '\treturn Foo{ name: name, count: ${index} }.run()'
		source << '}'
	}
	// The shebang makes the in-memory document V: new_document has no path.
	text := '#!/usr/bin/env v\n' + source.join('\n')
	document := new_document(text) or { panic(err) }
	mut highlights := SyntaxHighlights{}
	start := time.now()
	highlights.prepare(document, document.line_count())
	elapsed := time.since(start)
	println('V lexer: ${document.line_count()} lines in ${elapsed.milliseconds()} ms')
	// 10,000 lines. A generous budget catches accidental quadratic behavior
	// without failing on a slow CI machine.
	assert elapsed < 5 * time.second
	assert highlights.lines.len == document.line_count()
}

fn test_v_runnable_lines() {
	assert v_runnable('fn main() {') == .main_function
	assert v_runnable('pub fn main() {') == .main_function
	assert v_runnable('  fn main() {') == .main_function
	assert v_runnable('fn test_add() {') == .test_function
	assert v_runnable('pub fn test_workspace() {') == .test_function
	assert v_runnable('fn (mut r Repo) open() {') == .function
	assert v_runnable('fn generic[T](x T) T {') == .function
	assert v_runnable('struct Foo {') == .other
	assert v_runnable('// fn main() {') == .other
	assert v_runnable('x := fn () {}') == .other
	assert v_runnable('') == .other
}

// test_v_run_markers_require_code mirrors the editor's run marker check: a
// declaration-shaped line inside a comment or a multiline string is not code.
fn test_v_run_markers_require_code() {
	lines := ['fn main() {', '\tprintln(1)', '}', '', '// fn main() {', '', '/*',
		'fn test_commented() {', '*/', '', "text := '", 'fn main() {', "}'", '', 'fn test_real() {',
		'}']
	text := '#!/usr/bin/env v\n' + lines.clone().join('\n')
	document := new_document(text) or { panic(err) }
	mut highlights := SyntaxHighlights{}
	highlights.prepare(document, document.line_count())
	mut code := []bool{}
	for row, line in lines {
		at := line.index('fn') or { -1 }
		code << if at >= 0 { highlights.is_code(row + 1, at) } else { false }
	}
	assert code == [true, false, false, false, false, false, false, false, false, false, false,
		false, false, false, true, false]
}
