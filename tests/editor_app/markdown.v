// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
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
