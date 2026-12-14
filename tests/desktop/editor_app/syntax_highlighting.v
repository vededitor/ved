// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

// Markdown headings use Zed's `title` color, except in fenced and indented code.
fn check_markdown_headings(root &string) ! {
	path := os.join_path(*root, 'headings.md')
	os.write_file(path, '# Title\n  ## Sub heading\n#hashtag\n    # indented code\n```\n# in fence\n````\nplain # text\n####### seven\n###\n~~~ md\n# tilde fence\n~~~\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	title := editorapp.SyntaxKind.title
	assert highlights.line(0) == [editorapp.SyntaxSpan{ start: 0, end: 7, kind: title }]
	assert highlights.line(1) == [editorapp.SyntaxSpan{ start: 2, end: 16, kind: title }]
	for row in [2, 3, 4, 5, 6, 7, 8, 10, 11, 12] {
		assert highlights.line(row).len == 0, 'row ${row}'
	}
	assert highlights.line(9) == [editorapp.SyntaxSpan{ start: 0, end: 3, kind: title }]
	println('editor integration: Markdown headings are highlighted outside code blocks')
}

// Markdown follows Zed's Markdown and Markdown-inline captures: emphasis,
// strong text, code spans, links, list and quote markers, thematic breaks,
// reference definitions, and fenced code in its own language.
fn check_markdown_inline(root &string) ! {
	path := os.join_path(*root, 'inline.md')
	os.write_file(path, 'Some *em*, **strong** and `code`.\nA [link](https://x.y) <https://z.dev> ***both***\n- [ ] task with 2*3*4 and snake_case\n> quote\n\n---\n[ref]: https://r.s\n```rust\nfn main() {}\n```\nText\n===\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	expected := [
		[span(5, 9, .emphasis), span(11, 21, .strong), span(26, 32, .text_literal)],
		[span(2, 8, .link_text), span(8, 21, .link_uri), span(22, 37, .link_uri), span(38, 39, .emphasis),
			span(39, 47, .strong), span(47, 48, .emphasis)],
		[span(0, 1, .markup_punctuation), span(17, 20, .emphasis)],
		[span(0, 1, .markup_punctuation)],
		[]editorapp.SyntaxSpan{},
		[span(0, 3, .title)],
		[span(0, 7, .link_text), span(7, 18, .link_uri)],
		[]editorapp.SyntaxSpan{},
	]
	for row, spans in expected {
		assert highlights.display_line(row) == spans, 'row ${row}: ${highlights.display_line(row)}'
	}
	// Fenced Rust is highlighted as Rust, and a setext underline makes the
	// paragraph above it a heading.
	rust_path := os.join_path(*root, 'fenced.rs')
	os.write_file(rust_path, 'fn main() {}\n')!
	rust := editorapp.open_document(rust_path.clone())!
	mut rust_highlights := editorapp.SyntaxHighlights{}
	rust_highlights.prepare(&rust, 1)
	assert highlights.display_line(8) == rust_highlights.display_line(0)
	assert highlights.display_line(9).len == 0
	assert highlights.line(10) == [span(0, 4, .title)] && highlights.line(11) == [span(0, 3, .title)]
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	// Drawing highlights the visible rows.
	editor.frame()!
	for row in 0 .. document.line_count() {
		assert editor.runnable_row(row) == (row == 8), 'row ${row}'
	}
	println('editor integration: Markdown inline captures, fenced code and run markers follow Zed')
}

// Python follows Zed's highlight query: definitions, calls, builtin types,
// parameters, `self`, annotations, keyword arguments, f-strings and strings
// across lines.
fn check_python_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.py')
	os.write_file(path, '@property\ndef area(self, x: int = 0.5, *args) -> "Shape":\n    """Doc."""\n    return self.x ** 2 + len(f"{x!r}\\n") + MAX_SIZE and True\nprint(isinstance(p, Point), Point(1, y=2), os.path.exists(p), None, ...)\nitems: list[str] = []  # note\ns = \'\'\'multi\nline\'\'\'\nx = 1\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	expected := [
		[0, 0, int(editorapp.SyntaxKind.function), 1, int(editorapp.SyntaxKind.attribute)],
		[1, 0, int(editorapp.SyntaxKind.keyword), 4, int(editorapp.SyntaxKind.function), 8, int(editorapp.SyntaxKind.punctuation), 9,
			int(editorapp.SyntaxKind.number), 15, int(editorapp.SyntaxKind.property), 18, int(editorapp.SyntaxKind.type_name), 22,
			int(editorapp.SyntaxKind.operator), 24, int(editorapp.SyntaxKind.number), 29, int(editorapp.SyntaxKind.operator), 30,
			int(editorapp.SyntaxKind.property), 36, int(editorapp.SyntaxKind.operator), 39, int(editorapp.SyntaxKind.type_name)],
		[2, 4, int(editorapp.SyntaxKind.string_literal)],
		[3, 4, int(editorapp.SyntaxKind.keyword), 11, int(editorapp.SyntaxKind.number), 16, int(editorapp.SyntaxKind.property), 18,
			int(editorapp.SyntaxKind.operator), 25, int(editorapp.SyntaxKind.function), 29, int(editorapp.SyntaxKind.string_literal), 31,
			int(editorapp.SyntaxKind.punctuation_special), 32, int(editorapp.SyntaxKind.plain), 35, int(editorapp.SyntaxKind.punctuation_special),
			36, int(editorapp.SyntaxKind.string_escape), 38, int(editorapp.SyntaxKind.string_literal), 43, int(editorapp.SyntaxKind.constant),
			52, int(editorapp.SyntaxKind.keyword), 56, int(editorapp.SyntaxKind.number)],
		[4, 0, int(editorapp.SyntaxKind.function), 6, int(editorapp.SyntaxKind.function), 17, int(editorapp.SyntaxKind.plain), 20,
			int(editorapp.SyntaxKind.type_name), 28, int(editorapp.SyntaxKind.type_name), 37, int(editorapp.SyntaxKind.function), 38,
			int(editorapp.SyntaxKind.operator), 43, int(editorapp.SyntaxKind.plain), 46, int(editorapp.SyntaxKind.property), 51,
			int(editorapp.SyntaxKind.function), 62, int(editorapp.SyntaxKind.constant), 68, int(editorapp.SyntaxKind.constant)],
		[5, 0, int(editorapp.SyntaxKind.plain), 7, int(editorapp.SyntaxKind.type_name), 12, int(editorapp.SyntaxKind.type_name), 17,
			int(editorapp.SyntaxKind.operator), 23, int(editorapp.SyntaxKind.comment)],
		[6, 4, int(editorapp.SyntaxKind.string_literal)],
		[7, 0, int(editorapp.SyntaxKind.string_literal)],
		[8, 0, int(editorapp.SyntaxKind.plain), 4, int(editorapp.SyntaxKind.number)],
	]
	for checks in expected {
		row := checks[0]
		spans := highlights.display_line(row)
		for index := 1; index < checks.len; index += 2 {
			column := checks[index]
			mut kind := editorapp.SyntaxKind.plain
			for item in spans {
				if column >= item.start && column < item.end {
					kind = item.kind
					break
				}
			}
			assert int(kind) == checks[index + 1], 'row ${row} column ${column}: ${kind} in ${spans}'
		}
	}
	println('editor integration: Python highlights follow Zed captures for definitions, calls, types, parameters and strings')
}

// JavaScript and TypeScript follow Zed's highlight queries: declarations,
// classes, members, parameters, types, template strings, regex literals and
// comments across lines.
fn check_typescript_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.ts')
	os.write_file(path, 'import type { Config } from "./config";\nlet total: number = 0;\nclass Circle extends Base {\n  private radius = 1;\n  constructor(r: number, { color }: Options) {\n    this.radius = r ?? MAX_COUNT;\n  }\n}\nconst handler = async (event: Event) => event.x ? /a+b/g.test("s") : -1;\nconst { name, count } = obj;\nconst text = `r=\${this.radius}\\n`;\nitems.map(item => item.id);\ntype Shape = Point | null;\n/* multi\nline */ x = 1;\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[0, 7, int(editorapp.SyntaxKind.keyword)],
		[0, 14, int(editorapp.SyntaxKind.type_name)],
		[0, 23, int(editorapp.SyntaxKind.keyword)],
		[0, 28, int(editorapp.SyntaxKind.string_literal)],
		[1, 4, int(editorapp.SyntaxKind.plain)],
		[1, 9, int(editorapp.SyntaxKind.punctuation_special)],
		[1, 11, int(editorapp.SyntaxKind.type_name)],
		[1, 18, int(editorapp.SyntaxKind.operator)],
		[1, 20, int(editorapp.SyntaxKind.number)],
		[2, 6, int(editorapp.SyntaxKind.type_name)],
		[2, 13, int(editorapp.SyntaxKind.keyword)],
		[2, 21, int(editorapp.SyntaxKind.type_name)],
		[3, 2, int(editorapp.SyntaxKind.keyword)],
		[3, 10, int(editorapp.SyntaxKind.property)],
		[4, 2, int(editorapp.SyntaxKind.attribute)],
		[4, 14, int(editorapp.SyntaxKind.property)],
		[4, 17, int(editorapp.SyntaxKind.type_name)],
		[4, 27, int(editorapp.SyntaxKind.property)],
		[4, 36, int(editorapp.SyntaxKind.type_name)],
		[5, 4, int(editorapp.SyntaxKind.number)],
		[5, 9, int(editorapp.SyntaxKind.property)],
		[5, 18, int(editorapp.SyntaxKind.plain)],
		[5, 20, int(editorapp.SyntaxKind.operator)],
		[5, 23, int(editorapp.SyntaxKind.constant)],
		[8, 6, int(editorapp.SyntaxKind.function)],
		[8, 16, int(editorapp.SyntaxKind.keyword)],
		[8, 23, int(editorapp.SyntaxKind.property)],
		[8, 30, int(editorapp.SyntaxKind.type_name)],
		[8, 37, int(editorapp.SyntaxKind.operator)],
		[8, 40, int(editorapp.SyntaxKind.plain)],
		[8, 46, int(editorapp.SyntaxKind.property)],
		[8, 48, int(editorapp.SyntaxKind.operator)],
		[8, 50, int(editorapp.SyntaxKind.number)],
		[8, 52, int(editorapp.SyntaxKind.operator)],
		[8, 55, int(editorapp.SyntaxKind.keyword)],
		[8, 57, int(editorapp.SyntaxKind.function)],
		[8, 62, int(editorapp.SyntaxKind.string_literal)],
		[8, 67, int(editorapp.SyntaxKind.operator)],
		[9, 8, int(editorapp.SyntaxKind.property)],
		[9, 14, int(editorapp.SyntaxKind.property)],
		[9, 24, int(editorapp.SyntaxKind.plain)],
		[10, 13, int(editorapp.SyntaxKind.string_literal)],
		[10, 16, int(editorapp.SyntaxKind.punctuation_special)],
		[10, 18, int(editorapp.SyntaxKind.number)],
		[10, 23, int(editorapp.SyntaxKind.property)],
		[10, 29, int(editorapp.SyntaxKind.punctuation_special)],
		[10, 30, int(editorapp.SyntaxKind.string_escape)],
		[11, 6, int(editorapp.SyntaxKind.function)],
		[11, 10, int(editorapp.SyntaxKind.property)],
		[11, 18, int(editorapp.SyntaxKind.plain)],
		[11, 23, int(editorapp.SyntaxKind.property)],
		[12, 0, int(editorapp.SyntaxKind.keyword)],
		[12, 5, int(editorapp.SyntaxKind.type_name)],
		[12, 13, int(editorapp.SyntaxKind.type_name)],
		[12, 19, int(editorapp.SyntaxKind.punctuation_special)],
		[12, 21, int(editorapp.SyntaxKind.type_name)],
		[13, 0, int(editorapp.SyntaxKind.comment)],
		[14, 0, int(editorapp.SyntaxKind.comment)],
		[14, 8, int(editorapp.SyntaxKind.plain)],
		[14, 12, int(editorapp.SyntaxKind.number)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	// In JavaScript the ALL_CAPS rule follows the call rule, so calls of
	// constants keep the constant color; TypeScript colors them as calls.
	js_path := os.join_path(*root, 'highlights.js')
	os.write_file(js_path, 'MAX(); run(a);\n')!
	js := editorapp.open_document(js_path.clone())!
	mut js_highlights := editorapp.SyntaxHighlights{}
	js_highlights.prepare(&js, js.line_count())
	assert kind_at(&js_highlights, 0, 0) == .constant && kind_at(&js_highlights, 0, 7) == .function
	println('editor integration: JavaScript and TypeScript highlights follow Zed captures')
}

fn kind_at(highlights &editorapp.SyntaxHighlights, row int, column int) editorapp.SyntaxKind {
	for item in highlights.display_line(row) {
		if column >= item.start && column < item.end { return item.kind }
	}
	return .plain
}

// Go follows Zed's highlight query: package names, constants, types in
// declarations, parameters, results and literals, fields, calls, builtins,
// literals, comments and directives.
fn check_go_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.go')
	os.write_file(path, 'package main\nimport str "strings"\nconst MaxSize = 10\ntype Point struct {\n\tX, Y int\n\tsync.Mutex\n}\nfunc (p *Point) Scale(f float64) (int, error) {\n\tq := Point{X: 1}\n\tm := map[string]int{"x": 1}\n\tfmt.Println(len(m), true, nil, "a\\n")\n\treturn int(f), nil\n}\nfunc Map[T any](in []T) []T {\n/* multi\nline */\n//go:build linux\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[0, 8, int(editorapp.SyntaxKind.namespace)],
		[1, 7, int(editorapp.SyntaxKind.namespace)],
		[1, 11, int(editorapp.SyntaxKind.string_literal)],
		[2, 6, int(editorapp.SyntaxKind.constant)],
		[2, 16, int(editorapp.SyntaxKind.number)],
		[3, 5, int(editorapp.SyntaxKind.type_name)],
		[3, 11, int(editorapp.SyntaxKind.keyword)],
		[4, 1, int(editorapp.SyntaxKind.property)],
		[4, 4, int(editorapp.SyntaxKind.property)],
		[4, 6, int(editorapp.SyntaxKind.type_name)],
		[5, 1, int(editorapp.SyntaxKind.namespace)],
		[5, 6, int(editorapp.SyntaxKind.type_name)],
		[7, 0, int(editorapp.SyntaxKind.keyword)],
		[7, 6, int(editorapp.SyntaxKind.plain)],
		[7, 8, int(editorapp.SyntaxKind.operator)],
		[7, 9, int(editorapp.SyntaxKind.type_name)],
		[7, 16, int(editorapp.SyntaxKind.function)],
		[7, 22, int(editorapp.SyntaxKind.plain)],
		[7, 24, int(editorapp.SyntaxKind.type_name)],
		[7, 11, int(editorapp.SyntaxKind.type_name)],
		[7, 39, int(editorapp.SyntaxKind.type_name)],
		[8, 3, int(editorapp.SyntaxKind.operator)],
		[8, 6, int(editorapp.SyntaxKind.type_name)],
		[8, 12, int(editorapp.SyntaxKind.property)],
		[9, 6, int(editorapp.SyntaxKind.keyword)],
		[9, 10, int(editorapp.SyntaxKind.type_name)],
		[9, 17, int(editorapp.SyntaxKind.type_name)],
		[10, 1, int(editorapp.SyntaxKind.plain)],
		[10, 5, int(editorapp.SyntaxKind.function)],
		[10, 13, int(editorapp.SyntaxKind.function)],
		[10, 21, int(editorapp.SyntaxKind.number)],
		[10, 27, int(editorapp.SyntaxKind.constant)],
		[10, 34, int(editorapp.SyntaxKind.string_escape)],
		[11, 1, int(editorapp.SyntaxKind.keyword)],
		[11, 16, int(editorapp.SyntaxKind.constant)],
		[13, 5, int(editorapp.SyntaxKind.function)],
		[13, 9, int(editorapp.SyntaxKind.type_name)],
		[13, 11, int(editorapp.SyntaxKind.type_name)],
		[13, 16, int(editorapp.SyntaxKind.plain)],
		[13, 21, int(editorapp.SyntaxKind.type_name)],
		[14, 3, int(editorapp.SyntaxKind.comment)],
		[15, 0, int(editorapp.SyntaxKind.comment)],
		[16, 0, int(editorapp.SyntaxKind.keyword)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	println('editor integration: Go highlights follow Zed captures')
}

// YAML follows Zed's highlight query: keys, scalars by type, anchors,
// aliases and tags, document markers, escapes and block scalars.
fn check_yaml_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.yaml')
	os.write_file(path, '# comment\n---\nname: zed-v\nenabled: true\nretries: 3\ntimeout: ~\ntags: [fast, "safe", 42]\nsingle: \'it\'\'s\'\npath: "a\\n"\ndefaults: &base\n  <<: *base\n  kind: !!str prod\nscript: |\n  echo: one\n- item # note\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 0, int(editorapp.SyntaxKind.comment)],
		[1, 0, int(editorapp.SyntaxKind.punctuation_special)],
		[2, 0, int(editorapp.SyntaxKind.property)],
		[2, 4, int(editorapp.SyntaxKind.punctuation)],
		[2, 6, int(editorapp.SyntaxKind.string_literal)],
		[3, 9, int(editorapp.SyntaxKind.number)],
		[4, 9, int(editorapp.SyntaxKind.number)],
		[5, 9, int(editorapp.SyntaxKind.constant)],
		[6, 6, int(editorapp.SyntaxKind.punctuation)],
		[6, 7, int(editorapp.SyntaxKind.string_literal)],
		[6, 13, int(editorapp.SyntaxKind.string_literal)],
		[6, 21, int(editorapp.SyntaxKind.number)],
		[7, 11, int(editorapp.SyntaxKind.string_escape)],
		[8, 8, int(editorapp.SyntaxKind.string_escape)],
		[9, 10, int(editorapp.SyntaxKind.punctuation_special)],
		[9, 11, int(editorapp.SyntaxKind.type_name)],
		[10, 2, int(editorapp.SyntaxKind.property)],
		[10, 6, int(editorapp.SyntaxKind.punctuation_special)],
		[11, 8, int(editorapp.SyntaxKind.type_name)],
		[11, 14, int(editorapp.SyntaxKind.string_literal)],
		[12, 8, int(editorapp.SyntaxKind.punctuation)],
		[13, 2, int(editorapp.SyntaxKind.string_literal)],
		[14, 0, int(editorapp.SyntaxKind.punctuation)],
		[14, 2, int(editorapp.SyntaxKind.string_literal)],
		[14, 7, int(editorapp.SyntaxKind.comment)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	println('editor integration: YAML highlights follow Zed captures')
}

// CSS follows Zed's highlight query: selectors, at-rules and media
// queries, properties, custom properties, values, units, colors, functions,
// strings and comments.
fn check_css_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.css')
	os.write_file(path, '/* note */\n@import url("reset.css");\nbody, .page > main #id:hover::before {\n  --main: #1e90ff;\n  font: 14px/1.5 "Inter", sans-serif;\n  width: calc(100% - 2rem) !important;\n  color: var(--main);\n}\na[href^="https"] { margin: 0 auto; }\n@media screen and (max-width: 600px) {\n  .card { padding: 4px; }\n}\n@keyframes fade {\n  from { opacity: 0; }\n}\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 3, int(editorapp.SyntaxKind.comment)],
		[1, 0, int(editorapp.SyntaxKind.keyword)],
		[1, 8, int(editorapp.SyntaxKind.function)],
		[1, 12, int(editorapp.SyntaxKind.string_literal)],
		[2, 0, int(editorapp.SyntaxKind.attribute)],
		[2, 4, int(editorapp.SyntaxKind.punctuation)],
		[2, 6, int(editorapp.SyntaxKind.punctuation)],
		[2, 7, int(editorapp.SyntaxKind.selector)],
		[2, 12, int(editorapp.SyntaxKind.operator)],
		[2, 14, int(editorapp.SyntaxKind.attribute)],
		[2, 19, int(editorapp.SyntaxKind.punctuation)],
		[2, 20, int(editorapp.SyntaxKind.selector)],
		[2, 23, int(editorapp.SyntaxKind.attribute)],
		[2, 30, int(editorapp.SyntaxKind.attribute)],
		[3, 2, int(editorapp.SyntaxKind.plain)],
		[3, 10, int(editorapp.SyntaxKind.number)],
		[4, 2, int(editorapp.SyntaxKind.property)],
		[4, 8, int(editorapp.SyntaxKind.number)],
		[4, 10, int(editorapp.SyntaxKind.constant)],
		[4, 17, int(editorapp.SyntaxKind.string_literal)],
		[4, 26, int(editorapp.SyntaxKind.constant)],
		[5, 9, int(editorapp.SyntaxKind.function)],
		[5, 14, int(editorapp.SyntaxKind.number)],
		[5, 17, int(editorapp.SyntaxKind.type_name)],
		[5, 18, int(editorapp.SyntaxKind.plain)],
		[5, 19, int(editorapp.SyntaxKind.operator)],
		[5, 22, int(editorapp.SyntaxKind.type_name)],
		[5, 27, int(editorapp.SyntaxKind.keyword)],
		[6, 9, int(editorapp.SyntaxKind.function)],
		[6, 13, int(editorapp.SyntaxKind.plain)],
		[8, 0, int(editorapp.SyntaxKind.attribute)],
		[8, 2, int(editorapp.SyntaxKind.attribute)],
		[8, 6, int(editorapp.SyntaxKind.operator)],
		[8, 8, int(editorapp.SyntaxKind.string_literal)],
		[8, 19, int(editorapp.SyntaxKind.property)],
		[8, 29, int(editorapp.SyntaxKind.constant)],
		[9, 0, int(editorapp.SyntaxKind.keyword)],
		[9, 7, int(editorapp.SyntaxKind.constant)],
		[9, 14, int(editorapp.SyntaxKind.keyword)],
		[9, 19, int(editorapp.SyntaxKind.property)],
		[9, 30, int(editorapp.SyntaxKind.number)],
		[9, 33, int(editorapp.SyntaxKind.type_name)],
		[10, 3, int(editorapp.SyntaxKind.selector)],
		[10, 10, int(editorapp.SyntaxKind.property)],
		[12, 11, int(editorapp.SyntaxKind.constant)],
		[13, 2, int(editorapp.SyntaxKind.keyword)],
		[13, 9, int(editorapp.SyntaxKind.property)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	println('editor integration: CSS highlights follow Zed captures')
}

// Diffs follow Zed's highlight query: file headers, hunks, added and
// removed lines, and extended header lines.
fn check_diff_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.diff')
	os.write_file(path, 'diff --git a/x b/x\nindex 3f2a1b4..9c8d7e6 100644\n--- a/x\n+++ b/x\n@@ -1,2 +1,2 @@ fn main() {\n context\n-old\n+new\nsimilarity index 90%\nrename from a.txt\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 0, int(editorapp.SyntaxKind.function)],
		[0, 5, int(editorapp.SyntaxKind.property)],
		[0, 11, int(editorapp.SyntaxKind.plain)],
		[1, 0, int(editorapp.SyntaxKind.keyword)],
		[1, 6, int(editorapp.SyntaxKind.constant)],
		[1, 13, int(editorapp.SyntaxKind.punctuation_special)],
		[1, 23, int(editorapp.SyntaxKind.number)],
		[2, 0, int(editorapp.SyntaxKind.punctuation_special)],
		[2, 4, int(editorapp.SyntaxKind.diff_minus)],
		[3, 0, int(editorapp.SyntaxKind.punctuation_special)],
		[3, 4, int(editorapp.SyntaxKind.diff_plus)],
		[4, 0, int(editorapp.SyntaxKind.attribute)],
		[4, 16, int(editorapp.SyntaxKind.attribute)],
		[5, 1, int(editorapp.SyntaxKind.plain)],
		[6, 0, int(editorapp.SyntaxKind.punctuation_special)],
		[6, 1, int(editorapp.SyntaxKind.diff_minus)],
		[7, 0, int(editorapp.SyntaxKind.punctuation_special)],
		[7, 1, int(editorapp.SyntaxKind.diff_plus)],
		[8, 0, int(editorapp.SyntaxKind.attribute)],
		[8, 17, int(editorapp.SyntaxKind.number)],
		[9, 0, int(editorapp.SyntaxKind.attribute)],
		[9, 12, int(editorapp.SyntaxKind.attribute)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	println('editor integration: diff highlights follow Zed captures')
}

// Shell scripts follow Zed's Bash highlight query: commands, arguments,
// options, keywords, expansions, arithmetic, test operators, case
// patterns, heredocs and the shebang, with a run marker on the first line.
fn check_shell_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.sh')
	os.write_file(path, '#!/usr/bin/env bash\nset -euo pipefail\nNAME="zed-v"\nbuild() {\n  local target=$1\n  echo "In \${target:-all} \$(pwd)" > /tmp/log\n  if [[ $count -gt 2 ]]; then\n    make -j 4 || exit 1\n  fi\n}\nfor file in src/*.v; do\n  case "$file" in\n    *_test.v|*.c) echo skip ;;\n  esac\n  count=\$((count + 1))\ndone\ncat <<EOF2\nDone: $NAME\nEOF2\necho $? \'single\'\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[1, 0, int(editorapp.SyntaxKind.function)],
		[1, 4, int(editorapp.SyntaxKind.constant)],
		[1, 9, int(editorapp.SyntaxKind.string_literal)],
		[2, 0, int(editorapp.SyntaxKind.plain)],
		[2, 4, int(editorapp.SyntaxKind.operator)],
		[2, 5, int(editorapp.SyntaxKind.string_literal)],
		[3, 0, int(editorapp.SyntaxKind.function)],
		[4, 2, int(editorapp.SyntaxKind.keyword)],
		[4, 8, int(editorapp.SyntaxKind.plain)],
		[4, 15, int(editorapp.SyntaxKind.punctuation_special)],
		[4, 16, int(editorapp.SyntaxKind.plain)],
		[5, 2, int(editorapp.SyntaxKind.function)],
		[5, 7, int(editorapp.SyntaxKind.string_literal)],
		[5, 11, int(editorapp.SyntaxKind.punctuation_special)],
		[5, 13, int(editorapp.SyntaxKind.plain)],
		[5, 19, int(editorapp.SyntaxKind.embedded)],
		[5, 21, int(editorapp.SyntaxKind.string_literal)],
		[5, 26, int(editorapp.SyntaxKind.punctuation_special)],
		[5, 28, int(editorapp.SyntaxKind.function)],
		[5, 34, int(editorapp.SyntaxKind.operator)],
		[5, 36, int(editorapp.SyntaxKind.string_literal)],
		[6, 2, int(editorapp.SyntaxKind.keyword)],
		[6, 5, int(editorapp.SyntaxKind.punctuation)],
		[6, 9, int(editorapp.SyntaxKind.plain)],
		[6, 15, int(editorapp.SyntaxKind.keyword)],
		[6, 19, int(editorapp.SyntaxKind.number)],
		[6, 25, int(editorapp.SyntaxKind.keyword)],
		[7, 4, int(editorapp.SyntaxKind.function)],
		[7, 9, int(editorapp.SyntaxKind.constant)],
		[7, 12, int(editorapp.SyntaxKind.number)],
		[7, 14, int(editorapp.SyntaxKind.operator)],
		[7, 17, int(editorapp.SyntaxKind.function)],
		[10, 0, int(editorapp.SyntaxKind.keyword)],
		[10, 4, int(editorapp.SyntaxKind.plain)],
		[10, 9, int(editorapp.SyntaxKind.keyword)],
		[10, 12, int(editorapp.SyntaxKind.string_literal)],
		[10, 21, int(editorapp.SyntaxKind.keyword)],
		[12, 4, int(editorapp.SyntaxKind.number)],
		[12, 12, int(editorapp.SyntaxKind.operator)],
		[12, 18, int(editorapp.SyntaxKind.function)],
		[12, 28, int(editorapp.SyntaxKind.plain)],
		[13, 2, int(editorapp.SyntaxKind.keyword)],
		[14, 8, int(editorapp.SyntaxKind.punctuation_special)],
		[14, 11, int(editorapp.SyntaxKind.plain)],
		[14, 17, int(editorapp.SyntaxKind.operator)],
		[14, 19, int(editorapp.SyntaxKind.number)],
		[16, 4, int(editorapp.SyntaxKind.operator)],
		[16, 6, int(editorapp.SyntaxKind.string_literal)],
		[17, 0, int(editorapp.SyntaxKind.string_literal)],
		[18, 0, int(editorapp.SyntaxKind.string_literal)],
		[19, 6, int(editorapp.SyntaxKind.number)],
		[19, 8, int(editorapp.SyntaxKind.string_literal)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.frame()!
	for row in 0 .. 4 {
		assert editor.runnable_row(row) == (row == 0), 'row ${row}'
	}
	println('editor integration: shell highlights and the script run marker follow Zed')
}

// C and C++ follow Zed's highlight queries: directives and macros, types
// in declarations, casts and qualified names, fields, functions, labels,
// constants and literals.
fn check_c_highlights(root &string) ! {
	for source in [CSource{ name: 'highlights.c', text: '#include <stdio.h>\n#define MAX_SIZE 10\n#define SQUARE(x) ((x) * (x))\n#pragma once\ntypedef struct Point {\n    int x, y;\n    const char *name;\n} Point;\nenum Color { RED, GREEN = 2 };\nstatic size_t count = 0;\nint scale(Point *p, double factor) {\n    p->x = (int)(p->x * factor);\n    return SQUARE(p->y) + -1;\ndone:\n    goto done;\n}\n', checks: [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[0, 9, int(editorapp.SyntaxKind.string_literal)],
		[1, 8, int(editorapp.SyntaxKind.constant)],
		[1, 17, int(editorapp.SyntaxKind.number)],
		[2, 8, int(editorapp.SyntaxKind.function)],
		[2, 23, int(editorapp.SyntaxKind.operator)],
		[3, 8, int(editorapp.SyntaxKind.keyword)],
		[4, 0, int(editorapp.SyntaxKind.keyword)],
		[4, 15, int(editorapp.SyntaxKind.type_name)],
		[5, 4, int(editorapp.SyntaxKind.type_name)],
		[5, 8, int(editorapp.SyntaxKind.property)],
		[5, 11, int(editorapp.SyntaxKind.property)],
		[6, 10, int(editorapp.SyntaxKind.type_name)],
		[6, 16, int(editorapp.SyntaxKind.property)],
		[7, 2, int(editorapp.SyntaxKind.type_name)],
		[8, 5, int(editorapp.SyntaxKind.type_name)],
		[8, 13, int(editorapp.SyntaxKind.constant)],
		[9, 7, int(editorapp.SyntaxKind.type_name)],
		[9, 14, int(editorapp.SyntaxKind.plain)],
		[10, 4, int(editorapp.SyntaxKind.function)],
		[10, 10, int(editorapp.SyntaxKind.type_name)],
		[10, 17, int(editorapp.SyntaxKind.plain)],
		[10, 20, int(editorapp.SyntaxKind.type_name)],
		[10, 27, int(editorapp.SyntaxKind.plain)],
		[11, 5, int(editorapp.SyntaxKind.operator)],
		[11, 7, int(editorapp.SyntaxKind.property)],
		[11, 12, int(editorapp.SyntaxKind.type_name)],
		[12, 11, int(editorapp.SyntaxKind.function)],
		[12, 21, int(editorapp.SyntaxKind.property)],
		[12, 26, int(editorapp.SyntaxKind.number)],
		[13, 0, int(editorapp.SyntaxKind.attribute)],
		[14, 9, int(editorapp.SyntaxKind.attribute)],
	] }, CSource{ name: 'highlights.cpp', text: 'namespace geo {\ntemplate <typename T>\nclass Shape : public Base {\npublic:\n    explicit Shape(T size) : size_(size) {}\n    T size_;\n    static constexpr int MAX = 8;\n};\n}\nstd::vector<std::string> names;\nauto s = new geo::Shape<int>(3);\nbool ok = s != nullptr && true;\n', checks: [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[0, 10, int(editorapp.SyntaxKind.namespace)],
		[1, 9, int(editorapp.SyntaxKind.operator)],
		[1, 19, int(editorapp.SyntaxKind.type_name)],
		[2, 6, int(editorapp.SyntaxKind.type_name)],
		[2, 14, int(editorapp.SyntaxKind.keyword)],
		[2, 21, int(editorapp.SyntaxKind.type_name)],
		[4, 13, int(editorapp.SyntaxKind.function)],
		[4, 19, int(editorapp.SyntaxKind.type_name)],
		[4, 21, int(editorapp.SyntaxKind.plain)],
		[4, 29, int(editorapp.SyntaxKind.property)],
		[5, 4, int(editorapp.SyntaxKind.type_name)],
		[5, 6, int(editorapp.SyntaxKind.property)],
		[6, 25, int(editorapp.SyntaxKind.property)],
		[9, 0, int(editorapp.SyntaxKind.namespace)],
		[9, 3, int(editorapp.SyntaxKind.punctuation)],
		[9, 5, int(editorapp.SyntaxKind.type_name)],
		[9, 17, int(editorapp.SyntaxKind.type_name)],
		[9, 25, int(editorapp.SyntaxKind.plain)],
		[10, 0, int(editorapp.SyntaxKind.type_name)],
		[10, 9, int(editorapp.SyntaxKind.keyword)],
		[10, 13, int(editorapp.SyntaxKind.namespace)],
		[10, 18, int(editorapp.SyntaxKind.type_name)],
		[10, 24, int(editorapp.SyntaxKind.type_name)],
		[11, 15, int(editorapp.SyntaxKind.constant)],
		[11, 26, int(editorapp.SyntaxKind.number)],
	] }, CSource{ name: 'declarations.cpp', text: 'int outer::Box::area() const {\n    return width * local;\n}\nenum class Mode : int { Fast, Slow };\nconst char *greet(const std::string &who);\ntypedef int (*callback)(int);\n', checks: [
		// Zed's function_declarator names only one scope deep.
		[0, 11, int(editorapp.SyntaxKind.type_name)],
		[0, 16, int(editorapp.SyntaxKind.plain)],
		// An expression after `return` declares nothing.
		[1, 11, int(editorapp.SyntaxKind.plain)],
		// tree-sitter-cpp rejects a primitive enum base, and enumerators are plain.
		[3, 18, int(editorapp.SyntaxKind.plain)],
		[3, 24, int(editorapp.SyntaxKind.plain)],
		[3, 30, int(editorapp.SyntaxKind.plain)],
		[4, 29, int(editorapp.SyntaxKind.type_name)],
		[5, 14, int(editorapp.SyntaxKind.type_name)],
	] }] {
		path := os.join_path(*root, source.name)
		os.write_file(path, source.text)!
		document := editorapp.open_document(path.clone())!
		mut highlights := editorapp.SyntaxHighlights{}
		highlights.prepare(&document, document.line_count())
		for check in source.checks {
			kind := kind_at(&highlights, check[0], check[1])
			assert int(kind) == check[2], '${source.name} row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
		}
	}
	println('editor integration: C and C++ highlights follow Zed captures')
}

struct CSource {
	name   string
	text   string
	checks [][]int
}

// JSX in TSX and JavaScript files follows Zed's queries: tags and
// attributes in the tag color, plain text, character references and
// expressions in braces.
fn check_jsx_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.tsx')
	os.write_file(path, 'type Props = { title: string };\nexport function App({ title }: Props) {\n  return (\n    <div className="app" data-id={count}>\n      <Header title={title} onClick={() => alert("hi")} />\n      <UI.Button disabled>Save &amp; go</UI.Button>\n      <>{count > 0 && <p>Total</p>}</>\n    </div>\n  );\n}\nconst less = a < b;\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	checks := [
		[0, 15, int(editorapp.SyntaxKind.property)],
		[0, 22, int(editorapp.SyntaxKind.type_name)],
		[3, 4, int(editorapp.SyntaxKind.punctuation)],
		[3, 5, int(editorapp.SyntaxKind.attribute)],
		[3, 9, int(editorapp.SyntaxKind.attribute)],
		[3, 18, int(editorapp.SyntaxKind.punctuation)],
		[3, 19, int(editorapp.SyntaxKind.string_literal)],
		[3, 25, int(editorapp.SyntaxKind.attribute)],
		[3, 33, int(editorapp.SyntaxKind.punctuation)],
		[3, 34, int(editorapp.SyntaxKind.plain)],
		[3, 40, int(editorapp.SyntaxKind.punctuation)],
		[4, 7, int(editorapp.SyntaxKind.attribute)],
		[4, 28, int(editorapp.SyntaxKind.attribute)],
		[4, 40, int(editorapp.SyntaxKind.operator)],
		[4, 43, int(editorapp.SyntaxKind.function)],
		[4, 56, int(editorapp.SyntaxKind.punctuation)],
		[5, 7, int(editorapp.SyntaxKind.attribute)],
		[5, 9, int(editorapp.SyntaxKind.punctuation)],
		[5, 10, int(editorapp.SyntaxKind.attribute)],
		[5, 17, int(editorapp.SyntaxKind.attribute)],
		[5, 26, int(editorapp.SyntaxKind.plain)],
		[5, 31, int(editorapp.SyntaxKind.number)],
		[5, 39, int(editorapp.SyntaxKind.punctuation)],
		[6, 6, int(editorapp.SyntaxKind.punctuation)],
		[6, 17, int(editorapp.SyntaxKind.number)],
		[6, 19, int(editorapp.SyntaxKind.operator)],
		[6, 23, int(editorapp.SyntaxKind.attribute)],
		[6, 25, int(editorapp.SyntaxKind.plain)],
		[6, 35, int(editorapp.SyntaxKind.punctuation)],
		[7, 6, int(editorapp.SyntaxKind.attribute)],
		[8, 2, int(editorapp.SyntaxKind.punctuation)],
		[10, 15, int(editorapp.SyntaxKind.operator)],
	]
	for check in checks {
		kind := kind_at(&highlights, check[0], check[1])
		assert int(kind) == check[2], 'row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
	}
	println('editor integration: JSX highlights follow Zed captures')
}

// JSONC, go.mod, env files and JSDoc comments follow Zed's queries.
fn check_small_language_highlights(root &string) ! {
	for source in [
		CSource{ name: 'tsconfig.json', text: '{\n  // options\n  "strict": true, /* block */\n  "x": null\n}\n', checks: [
		[1, 2, int(editorapp.SyntaxKind.comment)],
		[2, 2, int(editorapp.SyntaxKind.property)],
		[2, 12, int(editorapp.SyntaxKind.number)],
		[2, 18, int(editorapp.SyntaxKind.comment)],
		[3, 7, int(editorapp.SyntaxKind.constant)],
		] },
		CSource{ name: 'go.mod', text: 'module example.com/zed\ngo 1.22\nrequire (\n\tgithub.com/x/y v1.9.0 // indirect\n)\nreplace a => ../a\n', checks: [
		[0, 0, int(editorapp.SyntaxKind.keyword)],
		[0, 7, int(editorapp.SyntaxKind.plain)],
		[1, 0, int(editorapp.SyntaxKind.keyword)],
		[1, 3, int(editorapp.SyntaxKind.string_literal)],
		[2, 0, int(editorapp.SyntaxKind.keyword)],
		[3, 16, int(editorapp.SyntaxKind.string_literal)],
		[3, 23, int(editorapp.SyntaxKind.comment)],
		[5, 10, int(editorapp.SyntaxKind.operator)],
		] },
		CSource{ name: '.env', text: '# Settings\nexport API_KEY="abc$HOME"\nPORT=8080\nNAME=\'zed v\'\n', checks: [
		[0, 0, int(editorapp.SyntaxKind.comment)],
		[1, 0, int(editorapp.SyntaxKind.keyword)],
		[1, 7, int(editorapp.SyntaxKind.plain)],
		[1, 14, int(editorapp.SyntaxKind.operator)],
		[1, 15, int(editorapp.SyntaxKind.string_literal)],
		[1, 19, int(editorapp.SyntaxKind.punctuation_special)],
		[2, 5, int(editorapp.SyntaxKind.number)],
		[3, 5, int(editorapp.SyntaxKind.string_literal)],
		] },
		CSource{ name: 'doc.js', text: '/**\n * Adds.\n * @param {number} a The first.\n * @returns {number} The sum.\n */\nfunction add(a) {}\n', checks: [
		[1, 3, int(editorapp.SyntaxKind.comment)],
		[2, 3, int(editorapp.SyntaxKind.keyword)],
		[2, 10, int(editorapp.SyntaxKind.comment)],
		[2, 11, int(editorapp.SyntaxKind.type_name)],
		[2, 19, int(editorapp.SyntaxKind.plain)],
		[2, 21, int(editorapp.SyntaxKind.comment)],
		[3, 3, int(editorapp.SyntaxKind.keyword)],
		[3, 13, int(editorapp.SyntaxKind.type_name)],
		[3, 21, int(editorapp.SyntaxKind.comment)],
		[5, 9, int(editorapp.SyntaxKind.function)],
		] },
		CSource{ name: 'fences.md', text: '```c\nint x;\n```\n```jsonc\n// note\n```\n', checks: [
		[1, 0, int(editorapp.SyntaxKind.type_name)],
		[4, 0, int(editorapp.SyntaxKind.comment)],
		] },
	] {
		path := os.join_path(*root, source.name)
		os.write_file(path, source.text)!
		document := editorapp.open_document(path.clone())!
		mut highlights := editorapp.SyntaxHighlights{}
		highlights.prepare(&document, document.line_count())
		for check in source.checks {
			kind := kind_at(&highlights, check[0], check[1])
			assert int(kind) == check[2], '${source.name} row ${check[0]} column ${check[1]}: ${kind} in ${highlights.display_line(check[0])}'
		}
	}
	println('editor integration: JSONC, go.mod, env, JSDoc and fenced C highlights follow Zed captures')
}

// Rust follows Zed's highlight captures: functions, types, constants,
// operators, punctuation, fields, parameters and attributes.
fn check_rust_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.rs')
	os.write_file(path, '#[derive(Debug)]\nconst LIMIT: usize = 42;\nfn area(width: u32, self) -> u32 {\n    let v: Vec<u8> = Vec::new();\n    println!("{}", point.x != width.max(1));\n}\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	expected := [
		[span(0, 1, .punctuation_special), span(1, 2, .punctuation), span(2, 8, .attribute), span(8, 9, .punctuation),
			span(9, 14, .type_name), span(14, 15, .punctuation), span(15, 16, .punctuation)],
		[span(0, 5, .keyword), span(6, 11, .constant), span(11, 12, .operator), span(13, 18, .type_name),
			span(19, 20, .operator), span(21, 23, .number), span(23, 24, .punctuation)],
		[span(0, 2, .keyword), span(3, 7, .function), span(7, 8, .punctuation), span(8, 13, .property),
			span(13, 14, .operator), span(15, 18, .type_name), span(18, 19, .punctuation), span(20, 24, .number),
			span(24, 25, .punctuation), span(26, 28, .operator), span(29, 32, .type_name), span(33, 34, .punctuation)],
		[span(4, 7, .keyword), span(9, 10, .operator), span(11, 14, .type_name), span(14, 15, .operator),
			span(15, 17, .type_name), span(17, 18, .operator), span(19, 20, .operator), span(21, 24, .type_name),
			span(24, 26, .punctuation), span(26, 29, .function), span(29, 30, .punctuation), span(30, 31, .punctuation),
			span(31, 32, .punctuation)],
		[span(4, 12, .function), span(12, 13, .punctuation), span(13, 17, .string_literal), span(17, 18, .punctuation),
			span(24, 25, .punctuation), span(25, 26, .property), span(27, 29, .operator), span(35, 36, .punctuation),
			span(36, 39, .function), span(39, 40, .punctuation), span(40, 41, .number), span(41, 42, .punctuation),
			span(42, 43, .punctuation), span(43, 44, .punctuation)],
	]
	for row, spans in expected {
		assert highlights.display_line(row) == spans, 'row ${row}: ${highlights.display_line(row)}'
	}
	// Symbols and brackets still read only the lexical spans.
	assert highlights.line(2) == [span(0, 2, .keyword), span(20, 24, .keyword)]
	println('editor integration: Rust highlights follow Zed captures for calls, types, constants and punctuation')
}

const rust_outline_source = '/// A point.
pub struct Point<T> {
    pub x: T,
    y: T,
}

pub(crate) enum Shape {
    Circle { radius: f64 },
}

impl<T: fmt::Display> fmt::Display for Point<T> {
    fn fmt(&self) -> u8 {
        let p = Point { x: MAX, y: 1 };
        let double = |x: f64| x * 2.0;
    }
}

mod geometry {
    pub const unsafe fn area(width: f64) -> f64 {
        width
    }
}

trait Draw {
    type Output;
}

macro_rules! square {
    (\$x:expr) => { \$x * \$x };
}

static mut COUNTER: u32 = 0;
'

// Zed's Rust highlights for declarations.
fn check_rust_declarations(root &string) ! {
	path := os.join_path(*root, 'declarations.rs')
	os.write_file(path, rust_outline_source)!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	assert kind_at(&highlights, 0, 0) == .comment_doc
	// Fields are properties, and T in a type position is a type.
	assert kind_at(&highlights, 2, 8) == .property && kind_at(&highlights, 2, 11) == .type_name
	assert kind_at(&highlights, 3, 4) == .property && kind_at(&highlights, 3, 7) == .type_name
	assert kind_at(&highlights, 7, 13) == .property
	assert kind_at(&highlights, 10, 5) == .type_name && kind_at(&highlights, 10, 45) == .type_name
	// A struct expression's value is not a type, so MAX stays a constant.
	assert kind_at(&highlights, 12, 24) == .property && kind_at(&highlights, 12, 27) == .constant
	assert kind_at(&highlights, 13, 22) == .property
	assert kind_at(&highlights, 27, 0) == .keyword && kind_at(&highlights, 27, 11) == .keyword
	assert kind_at(&highlights, 27, 13) == .function
	println('editor integration: Rust fields, type parameters, doc comments and macro_rules follow Zed captures')
}

// Zed's outline items around the cursor, which the breadcrumbs show.
fn check_rust_outline(root &string) ! {
	path := os.join_path(*root, 'outline.rs')
	os.write_file(path, rust_outline_source)!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	assert outline_texts(mut highlights, &document, 12, 8) == ['impl fmt::Display for Point<T>', 'fn fmt']
	assert outline_texts(mut highlights, &document, 7, 15) == ['pub(crate) enum Shape', 'Circle', 'radius']
	assert outline_texts(mut highlights, &document, 3, 4) == ['pub struct Point', 'y']
	assert outline_texts(mut highlights, &document, 19, 8) == ['mod geometry', 'pub const unsafe fn area']
	assert outline_texts(mut highlights, &document, 24, 9) == ['trait Draw', 'type Output']
	assert outline_texts(mut highlights, &document, 27, 8) == ['macro_rules! square']
	assert outline_texts(mut highlights, &document, 31, 11) == ['static COUNTER']
	// Like Zed, an item that ends just before the position does not count,
	// but one that ends at it does.
	assert outline_texts(mut highlights, &document, 5, 0) == []string{}
	assert outline_texts(mut highlights, &document, 26, 0) == []string{}
	assert outline_texts(mut highlights, &document, 4, 1) == ['pub struct Point']
	// The text keeps the names' colors; uncaptured names are variables.
	symbols := highlights.symbols_containing(&document, document.line_start(12) + 8)
	assert symbols[0].highlights[0] == span(0, 4, .keyword)
	assert symbols[0].highlights[1] == span(5, 8, .plain)
	assert symbols[1].highlights == [span(0, 2, .keyword), span(3, 6, .function)]
	println('editor integration: Rust outline items around the cursor match Zed breadcrumbs')
}

struct OutlineCase {
	name     string
	source   string
	row      int
	column   int
	expected []string
}

const js_outline_source = 'export class Circle {\n  radius = 1;\n  async draw(ctx) {\n    const text = 1;\n  }\n}\nlet total = 0;\nconst obj = { name: "x", run() {} };\n'

const c_outline_source = 'struct Pair {\n    int a, b;\n    char *label;\n};\nstatic int helper(int value);\nchar *name_of(struct Pair *pair) {\n    return 0;\n}\n#define SQUARE(x) ((x) * (x))\ntypedef int (*callback)(int);\n'

const cpp_outline_source = 'namespace outer {\nstruct Box {\n    int width = 0;\n    const std::string &label() const;\n};\n}\nint outer::Box::area() const {\n    int local = 2;\n}\nstatic int counter = 0, other;\n'

const ts_outline_source = 'interface Point {\n  x: number;\n}\ntype Shape = Point;\nfunction sum(a, b) {\n  return a;\n}\ndescribe("adds", () => {\n  it("works", () => {});\n});\n'

// Zed's outline queries for the other languages: Python definitions,
// Markdown sections, JSON pairs, YAML block pairs, CSS rules, media and
// imports, Go declarations, and JavaScript and TypeScript declarations,
// class members, object members and test calls.
fn check_language_outlines(root &string) ! {
	cases := [
		OutlineCase{'a.py', 'class Point:\n    def norm(self):\n        return 1\n\nasync def main():\n    pass\n', 2, 8, ['class Point', 'def norm']},
		OutlineCase{'a.py', 'class Point:\n    def norm(self):\n        return 1\n\nasync def main():\n    pass\n', 5, 4, ['async def main']},
		OutlineCase{'a.md', '# A\n\ntext\n\n## B #\n\nmore\n', 6, 0, ['# A', '## B']},
		OutlineCase{'a.json', '{\n  "a": {\n    "b": 1\n  }\n}\n', 2, 6, ['a', 'b']},
		OutlineCase{'a.yaml', 'defaults: &d\n  adapter: postgres\nsteps:\n  - run: make # c\nversion: 1.2\n', 1, 4, ['defaults', 'adapter postgres']},
		OutlineCase{'a.yaml', 'defaults: &d\n  adapter: postgres\nsteps:\n  - run: make # c\nversion: 1.2\n', 3, 6, ['steps', 'run make']},
		OutlineCase{'a.yaml', 'defaults: &d\n  adapter: postgres\nsteps:\n  - run: make # c\nversion: 1.2\n', 4, 2, ['version']},
		OutlineCase{'a.css', '@import "a.css";\n@media screen {\n  .card, p { color: red; }\n}\n', 2, 4, ['@media screen', '.card, p']},
		OutlineCase{'a.css', '@import "a.css";\n@media screen {\n  .card, p { color: red; }\n}\n', 0, 3, ['@import "a.css"']},
		OutlineCase{'a.css', '@import "a.css";\n@media screen {\n  .card, p { color: red; }\n}\n', 4, 0, []string{}},
		OutlineCase{'a.go', 'package main\n\ntype Point struct {\n\tX, Y int\n}\n\nfunc (p *Point) Scale() {\n\tx := 1\n}\n\nvar a, b int\n', 3, 1, ['type Point', 'X']},
		OutlineCase{'a.go', 'package main\n\ntype Point struct {\n\tX, Y int\n}\n\nfunc (p *Point) Scale() {\n\tx := 1\n}\n\nvar a, b int\n', 7, 1, ['func (p *Point) Scale']},
		OutlineCase{'a.go', 'package main\n\ntype Point struct {\n\tX, Y int\n}\n\nfunc (p *Point) Scale() {\n\tx := 1\n}\n\nvar a, b int\n', 10, 7, ['var b']},
		OutlineCase{'a.js', js_outline_source, 1, 3, ['class Circle', 'radius']},
		OutlineCase{'a.js', js_outline_source, 3, 11, ['class Circle', 'async draw( )', 'const text']},
		OutlineCase{'a.js', js_outline_source, 6, 3, ['let total']},
		OutlineCase{'a.js', js_outline_source, 7, 15, ['const obj', 'name']},
		OutlineCase{'a.js', js_outline_source, 7, 26, ['const obj', 'run()']},
		OutlineCase{'a.ts', ts_outline_source, 1, 3, ['interface Point']},
		OutlineCase{'a.ts', ts_outline_source, 3, 6, ['type Shape']},
		OutlineCase{'a.ts', ts_outline_source, 5, 3, ['function sum( )']},
		OutlineCase{'a.ts', ts_outline_source, 8, 5, ['describe adds', 'it works']},
		OutlineCase{'a.c', c_outline_source, 1, 9, ['struct Pair', 'int a', 'int b']},
		OutlineCase{'a.c', c_outline_source, 2, 12, ['struct Pair']},
		OutlineCase{'a.c', c_outline_source, 4, 13, ['int helper( )']},
		OutlineCase{'a.c', c_outline_source, 5, 22, ['char *name_of( )', 'struct Pair']},
		OutlineCase{'a.c', c_outline_source, 8, 9, ['#define SQUARE( )']},
		OutlineCase{'a.c', c_outline_source, 9, 16, ['typedef (*callback)(int)']},
		OutlineCase{'a.cpp', cpp_outline_source, 2, 9, ['namespace outer', 'struct Box', 'int width']},
		OutlineCase{'a.cpp', cpp_outline_source, 3, 25, ['namespace outer', 'struct Box', 'const std::string &label()']},
		OutlineCase{'a.cpp', cpp_outline_source, 7, 9, ['int outer::Box::area()', 'int local']},
		OutlineCase{'a.cpp', cpp_outline_source, 9, 25, ['static int other']},
		OutlineCase{'b.go', 'package main\n\ntype Shape interface {\n\tArea(x int) float64\n}\n', 3, 2, ['type Shape', 'Area( )']},
	]
	for case in cases {
		path := os.join_path(*root, case.name)
		os.write_file(path, case.source)!
		document := editorapp.open_document(path.clone())!
		mut highlights := editorapp.SyntaxHighlights{}
		texts := outline_texts(mut highlights, &document, case.row, case.column)
		assert texts == case.expected, '${case.name} ${case.row}:${case.column}: ${texts}'
	}
	println('editor integration: Python, Markdown, JSON, YAML, CSS, Go, JavaScript, TypeScript, C and C++ outline items match Zed breadcrumbs')
}

fn outline_texts(mut highlights editorapp.SyntaxHighlights, document &editorapp.Document, row int, column int) []string {
	symbols := highlights.symbols_containing(document, document.line_start(row) + column)
	return symbols.map(it.text)
}

fn span(start int, end int, kind editorapp.SyntaxKind) editorapp.SyntaxSpan {
	return editorapp.SyntaxSpan{ start: start, end: end, kind: kind }
}

// Zed's indent guides and Rust run markers.
fn check_indent_guides_and_runnables(root &string) ! {
	path := os.join_path(*root, 'runnables.rs')
	os.write_file(path, 'fn main() {\n    if true {\n\n        work();\n    }\n}\n\n#[cfg(test)]\nmod tests {\n    // A test.\n    #[tokio::test]\n    async fn works() {}\n    fn helper() {}\n}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	// The blank row takes the next row's depth.
	assert [0, 1, 2, 3, 4, 5].map(editor.indent_guides_at(it)) == [0, 1, 2, 2, 1, 0]
	runnable := [0, 8, 11]
	for row in 0 .. editor.document().line_count() {
		assert editor.runnable_row(row) == (row in runnable), 'row ${row}'
	}
	println('editor integration: indent guides follow indentation and Rust run markers follow Zed runnables')
	check_go_runnables(root)!
	check_enclosing_bracket_highlight(root)!
}

// check_enclosing_bracket_highlight follows Zed's matching bracket
// highlight: the innermost pair from the brackets query around the caret,
// including a string's quotes and type arguments' angle brackets.
fn check_enclosing_bracket_highlight(root &string) ! {
	path := os.join_path(*root, 'brackets.rs')
	text := 'fn main() {\n    let v: Vec<String> = f(a, "te(x)t");\n    g()\n}\n'
	os.write_file(path, text)!
	mut document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	line := document.line_start(1)
	cases := {
		// Inside the braces only.
		line + 2: [10, document.line_start(3)]
		// Inside the type arguments.
		line + 15: [line + 14, line + 21]
		// Inside the call's parentheses, then inside the string, whose
		// parentheses are not code.
		line + 27: [line + 26, line + 38]
		line + 33: [line + 30, line + 37]
		// Right after a pair, which ends at the caret.
		document.line_start(2) + 7: [document.line_start(2) + 5, document.line_start(2) + 6]
	}
	for caret, expected in cases {
		document.select_range(caret, caret)
		pair := highlights.enclosing_bracket_highlight(&document) or { panic('no pair at ${caret}') }
		ordered := if pair.source < pair.target { [pair.source, pair.target] } else { [pair.target, pair.source] }
		assert ordered == expected, 'caret ${caret}'
	}
	// A selection has no highlight.
	document.select_range(line + 4, line + 6)
	assert highlights.enclosing_bracket_highlight(&document) == none
	println('editor integration: the bracket highlight is the innermost pair around the caret, as in Zed')
}

// check_go_runnables follows the line-level rules of Zed's Go runnables.
fn check_go_runnables(root &string) ! {
	path := os.join_path(*root, 'runnables_test.go')
	os.write_file(path, '//go:build linux\npackage main\n\n//go:generate stringer\nfunc main() {}\nfunc TestMain(m *testing.M) {}\nfunc TestAdd(t *testing.T) {}\nfunc helper() {}\nfunc BenchmarkAdd(b *testing.B) {}\nfunc ExampleAdd() {}\nfunc FuzzAdd(f *testing.F) {}\nfunc (s *MathSuite) TestSum() {}\nfunc (p *Point) TestLike() {}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	runnable := [1, 3, 4, 6, 8, 9, 10, 11]
	for row in 0 .. editor.document().line_count() {
		assert editor.runnable_row(row) == (row in runnable), 'row ${row}'
	}
	println('editor integration: Go run markers follow Zed runnables')
}

// JSON follows Zed's captures: keys, booleans, null, punctuation and escapes.
fn check_json_highlights(root &string) ! {
	path := os.join_path(*root, 'highlights.json')
	os.write_file(path, '{"a\\nb": true, "n": null, "s": "x\\"y"}\n')!
	document := editorapp.open_document(path.clone())!
	mut highlights := editorapp.SyntaxHighlights{}
	highlights.prepare(&document, document.line_count())
	assert highlights.display_line(0) == [span(0, 1, .punctuation), span(1, 3, .property), span(3, 5, .string_escape),
		span(5, 7, .property), span(7, 8, .punctuation), span(9, 13, .number), span(13, 14, .punctuation),
		span(15, 18, .property), span(18, 19, .punctuation), span(20, 24, .constant), span(24, 25, .punctuation),
		span(26, 29, .property), span(29, 30, .punctuation), span(31, 33, .string_literal), span(33, 35, .string_escape),
		span(35, 37, .string_literal), span(37, 38, .punctuation)], '${highlights.display_line(0)}'
	// Quote pairing and brackets still read the whole strings.
	assert highlights.line(0).len == 6
	println('editor integration: JSON highlights follow Zed captures for keys, literals, punctuation and escapes')
}

// Zed's two-column languages and the fold chevron on the caret's line.
fn check_json_guides_and_fold_toggles(root &string) ! {
	path := os.join_path(*root, 'guides.json')
	os.write_file(path, '{\n  "a": {\n    "b": 1\n  }\n}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	assert [0, 1, 2, 3, 4].map(editor.indent_guides_at(it)) == [0, 1, 2, 1, 0]
	assert editor.fold_toggle_row(0) && !editor.fold_toggle_row(1)
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 1 })
	assert editor.fold_toggle_row(1) && !editor.fold_toggle_row(0) && !editor.fold_toggle_row(2)
	// Every row of a selection is active, as for the caret's row.
	$if macos {
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
		send(mut editor, platform.key_down, platform.mod_shift, '')
		assert editor.fold_toggle_row(0) && editor.fold_toggle_row(1)
	}
	println('editor integration: JSON guides use two columns and the caret line shows a fold chevron')
}

// Editing indents by Zed's tab size for the language: two columns in JSON.
fn check_language_indent_width(root &string) ! {
	path := os.join_path(*root, 'indent.json')
	os.write_file(path, '{\n  "a": {}\n}')!
	mut document := editorapp.open_document(path.clone())!
	assert document.indent_width() == 2
	// Enter between brackets adds one indentation step to the line's own.
	document.set_cursor(document.line_start(1) + '  "a": {'.len, false)
	document.insert_newline()!
	assert document.line(2) == '    ' && document.line(3) == '  }'
	document.select_range(document.line_start(0), document.line_end(0))
	document.indent()!
	assert document.line(0) == '  {'
	plain := editorapp.new_untitled()
	assert plain.indent_width() == 4
	println('editor integration: JSON indents by two columns like Zed')
}

// Folding an indented block hides its rows; the caret steps over the fold,
// and moving into it unfolds it, as in Zed.
fn check_code_folding(root &string) ! {
	path := os.join_path(*root, 'folding.rs')
	os.write_file(path, 'fn main() {\n    a();\n    if x {\n        b();\n    }\n}\nfn other() {}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.frame()!
	unfolded := editor.window.pixel_checksum()!
	open_command_palette(mut editor, 'Toggle Fold')
	send(mut editor, platform.key_enter, 0, '')
	// As in Zed, the fold covers the braces' contents, so the closing line
	// joins the first.
	assert editor.is_folded(0) && editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 5 }]
	editor.frame()!
	assert editor.window.pixel_checksum()! != unfolded
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().position(editor.document().cursor).row == 6
	send(mut editor, platform.key_up, 0, '')
	assert editor.document().position(editor.document().cursor).row == 0 && editor.is_folded(0)

	// Go to Line into the fold reveals the row.
	editor.go_to_location(editorapp.FileLocation{ line: 4, column: 1 })
	editor.frame()!
	assert !editor.is_folded(0)

	// Fold folds the innermost block around the caret.
	open_command_palette(mut editor, 'Fold')
	send(mut editor, platform.key_enter, 0, '')
	// The caret the fold hides becomes a selection of the folded text,
	// ending before the closing brace.
	assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 2, last: 4 }]
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 4, column: 4 }
	assert editor.document().selected_text() == '\n        b();\n    '
	// Edits above a fold move it with its text.
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 3, last: 5 }]
	open_command_palette(mut editor, 'Unfold All')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().fold_ranges().len == 0
	println('editor integration: folding hides indented blocks, skips them with the caret, and follows edits')
	check_block_opening_indentation(root)!
}

// check_block_opening_indentation follows Zed's auto-indent: a new line
// after one that ends with an opening bracket starts a level further in,
// from Enter at the line's end or from Newline Below.
fn check_block_opening_indentation(root &string) ! {
	path := os.join_path(*root, 'block-indentation.rs')
	text := 'fn main() {\n    run();\n}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	send(mut editor, platform.key_enter, platform.mod_control, '')
	assert editor.document().text() == 'fn main() {\n    \n    run();\n}\n'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 4 }
	send(mut editor, `z`, platform.mod_control, '')
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 12 })
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'fn main() {\n    \n    run();\n}\n'
	println('editor integration: lines after an opening bracket indent a level further')
}

// check_fold_levels follows Zed's Fold at Level and Fold All: a level folds
// the blocks nested that deep, except around a selection, and Fold All folds
// every block, moving a hidden caret to the outer fold's first line.
fn check_fold_levels(root &string) ! {
	path := os.join_path(*root, 'fold-levels.rs')
	os.write_file(path, 'fn a() {\n    if x {\n        y();\n    }\n}\nfn b() {\n    z();\n}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut editor, 'Fold at Level 2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 1, last: 3 }]
	open_command_palette(mut editor, 'Fold at Level 1')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 4 }, editorapp.FoldRange{ first: 5, last: 7 }]
	assert editor.document().unfold_all()
	// A selection inside a block keeps it open.
	editor.go_to_location(editorapp.FileLocation{ line: 7, column: 5 })
	open_command_palette(mut editor, 'Fold at Level 1')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 4 }]
	assert editor.document().unfold_all()
	$if macos {
		// Cmd+K Cmd+0 folds everything; the caret leaves the hidden rows.
		send(mut editor, `k`, platform.mod_super, '')
		send(mut editor, `0`, platform.mod_super, '')
		editor.frame()!
		assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 4 }, editorapp.FoldRange{ first: 5, last: 7 }]
		assert editor.document().position(editor.document().cursor).row == 5
		// Unfolding the outer block leaves the nested one folded.
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
		open_command_palette(mut editor, 'Unfold')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 1, last: 3 }, editorapp.FoldRange{ first: 5, last: 7 }]
		assert editor.document().unfold_all()
		editor.frame()!
		assert editor.is_folded(1) == false
		// Cmd+K Cmd+[ folds every block around the caret, and Cmd+K Cmd+]
		// unfolds them all.
		editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
		send(mut editor, `k`, platform.mod_super, '')
		send(mut editor, `[`, platform.mod_super, '')
		assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 4 }]
		assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 8 }
		send(mut editor, `k`, platform.mod_super, '')
		send(mut editor, `]`, platform.mod_super, '')
		assert editor.document().fold_ranges().len == 0
		// The outer fold alone leaves the inner one, which Unfold Recursive
		// removes from the folded line too.
		open_command_palette(mut editor, 'Fold at Level 2')
		send(mut editor, platform.key_enter, 0, '')
		open_command_palette(mut editor, 'Fold at Level 1')
		send(mut editor, platform.key_enter, 0, '')
		open_command_palette(mut editor, 'Unfold Recursive')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 5, last: 7 }]
		assert editor.document().unfold_all()
		// A selection over several rows folds the blocks starting on them.
		editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
		for _ in 0 .. 5 { send(mut editor, platform.key_down, platform.mod_shift, '') }
		open_command_palette(mut editor, 'Fold Recursive')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().fold_ranges() == [editorapp.FoldRange{ first: 0, last: 4 }, editorapp.FoldRange{ first: 5, last: 7 }]
		assert editor.document().unfold_all()
	}
	println('editor integration: Fold at Level and Fold All fold the blocks as Zed does')
}
