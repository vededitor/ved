// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import os

// Zed marks Rust runnables in the gutter: `main`, functions with a test
// attribute, and `#[cfg(test)]` modules, following its runnables query.
const runnable_icon_left = 10.0
// The run button is a square IconButton: an XSmall icon with two points of
// padding. Its layout size is a whole number of points, and it is centered on
// its row.
const runnable_icon_rems = 12.0 / 16.0
const runnable_icon_padding = 2.0
// Attributes and comments between a test attribute and its item.
const runnable_attribute_rows = 20

const rust_item_qualifiers = ['pub', 'pub(crate)', 'pub(super)', 'async', 'const', 'unsafe', 'extern', '"C"',
	'default']

const rust_fn_keyword = 'fn'
const rust_mod_keyword = 'mod'
const rust_main_name = 'main'
const rust_cfg_attribute = 'cfg'

enum RustItem {
	other
	function
	main_function
	module
}

fn rust_word_is(line &string, start int, end int, word &string) bool {
	if end - start != word.len { return false }
	for index in 0 .. word.len {
		if (*line)[start + index] != (*word)[index] { return false }
	}
	return true
}

fn rust_blank(ch u8) bool {
	return ch == ` ` || ch == `\t` || ch == `\r` || ch == `\n`
}

// rust_item classifies a line that declares a function or module, skipping
// visibility and qualifiers.
fn rust_item(line &string) RustItem {
	mut at := 0
	for {
		for at < line.len && rust_blank((*line)[at]) { at++ }
		start := at
		for at < line.len && !rust_blank((*line)[at]) { at++ }
		if start == at { return .other }
		mut qualifier := false
		for word in rust_item_qualifiers {
			if rust_word_is(line, start, at, &word) {
				qualifier = true
				break
			}
		}
		if qualifier { continue }
		is_function := rust_word_is(line, start, at, &rust_fn_keyword)
		if !is_function && !rust_word_is(line, start, at, &rust_mod_keyword) { return .other }
		for at < line.len && rust_blank((*line)[at]) { at++ }
		name := at
		for at < line.len && ((*line)[at] == `_` || (*line)[at].is_alnum()) { at++ }
		if at == name { return .other }
		if !is_function { return .module }
		return if rust_word_is(line, name, at, &rust_main_name) { .main_function } else { .function }
	}
	return .other
}

// rust_attribute classifies an attribute line: 1 for a test attribute, 2 for
// `#[cfg(test)]`, 0 for another attribute and -1 for any other line.
fn rust_attribute(line &string) int {
	mut at := 0
	for at < line.len && rust_blank((*line)[at]) { at++ }
	if at + 1 >= line.len || (*line)[at] != `#` || (*line)[at + 1] != `[` { return -1 }
	start := at + 2
	mut end := start
	for end < line.len && (*line)[end] !in [`(`, `]`, ` `, `=`] { end++ }
	if rust_word_is(line, start, end, &rust_cfg_attribute) {
		return if line.contains('(test)') { 2 } else { 0 }
	}
	for index in start .. end {
		if index + 4 <= end && (*line)[index] == `t` && (*line)[index + 1] == `e` && (*line)[index + 2] == `s`
			&& (*line)[index + 3] == `t` {
			return 1
		}
	}
	return 0
}

fn rust_comment_line(line &string) bool {
	mut at := 0
	for at < line.len && rust_blank((*line)[at]) { at++ }
	ch := syntax_char(line, at)
	return (ch == `/` && syntax_char(line, at + 1) in [`/`, `*`]) || ch == `*`
}

fn syntax_char(line &string, position int) u8 {
	return if position < line.len { (*line)[position] } else { 0 }
}

const markdown_extensions = ['.md', '.markdown', '.mdx']
const shell_extensions = ['.sh', '.bash', '.zsh']

// runnable_row reports whether a row shows Zed's run marker. Zed also runs
// Rust injected into Markdown code fences.
pub fn (editor &Editor) runnable_row(row int) bool {
	active := editor.active_tab
	return document_runnable_row(&editor.tabs[active].document, &editor.tabs[active].highlights, row)
}

fn document_runnable_row(document &editorapp.Document, highlights &editorapp.SyntaxHighlights, row int) bool {
	extension := os.file_ext(document.path).to_lower()
	if extension in shell_extensions {
		// Zed runs a script from its first node, the first line with text.
		for first in 0 .. document.line_count() {
			if document.line_end(first) > document.line_start(first)
				&& document.text_range(document.line_start(first), document.line_end(first)).trim_space().len > 0 {
				return row == first
			}
			if first >= row { return false }
		}
		return false
	}
	if extension == '.go' { return go_runnable(document, row) }
	if extension in markdown_extensions {
		if !highlights.fenced_rust(row) { return false }
	} else if extension != '.rs' {
		return false
	}
	return rust_runnable(document, row)
}

// go_runnable follows the line-level rules of Zed's Go runnables query: the
// package clause, which runs the package's tests; `main`; functions named
// Test (but not TestMain), Example, Benchmark or Fuzz; a testify suite's
// Test methods; and `//go:generate` comments. Subtests and table tests need
// the syntax tree and aren't marked.
// V frees the lines in these functions itself: they come from a parameter.
fn go_runnable(document &editorapp.Document, row int) bool {
	line := document.line(row)
	text := line.trim_left(' \t')
	if text.starts_with('//go:generate') { return true }
	if text.starts_with('package ') { return text[8..].trim_space().len > 0 }
	if !text.starts_with('func ') { return false }
	mut rest := text[5..].trim_left(' \t')
	mut suite := false
	if rest.starts_with('(') {
		close := rest.index(')') or { return false }
		receiver := rest[1..close].trim_space()
		receiver_type := receiver.all_after_last(' ').trim_left('*')
		suite = receiver_type.ends_with('Suite')
		if !suite { return false }
		rest = rest[close + 1..].trim_left(' \t')
	}
	mut end := 0
	for end < rest.len && (rest[end].is_letter() || rest[end].is_digit() || rest[end] == `_`) { end++ }
	name := rest[..end]
	if suite { return name.starts_with('Test') }
	if name == 'main' { return true }
	if name.starts_with('Test') { return name != 'TestMain' }
	return name.starts_with('Example') || name.starts_with('Benchmark') || name.starts_with('Fuzz')
}

fn rust_runnable(document &editorapp.Document, row int) bool {
	line := document.line(row)
	item := rust_item(&line)
	if item == .main_function { return true }
	if item == .other { return false }
	for above := row - 1; above >= 0 && above >= row - runnable_attribute_rows; above-- {
		previous := document.line(above)
		if rust_comment_line(&previous) { continue }
		attribute := rust_attribute(&previous)
		if attribute < 0 { return false }
		if (attribute == 1 && item == .function) || (attribute == 2 && item == .module) { return true }
	}
	return false
}

fn (mut editor Editor) draw_runnables(lines &[]DisplayLine, viewport editorplatform.Rect) ! {
	// The icon is macOS-only.
	$if macos {
		extension := os.file_ext(editor.document().path).to_lower()
		if extension !in ['.rs', '.go'] && extension !in markdown_extensions && extension !in shell_extensions { return }
		left := f64(editor.editor_left())
		for index, line in *lines {
			if line.start > 0 || !editor.runnable_row(line.row) { continue }
			y := viewport.y + f64(index) * editor.line_height
			size := runnable_icon_rems * editor.gutter_rem()
			button := math.round(size + 2 * runnable_icon_padding)
			top := (editor.line_height - button) / 2 + runnable_icon_padding
			editor.window.draw_ui_icon(.play_outlined, left + runnable_icon_left, y + top, size, editor.theme.muted)!
		}
	}
}

// gutter_rem is the rem size of Zed's editor gutter, which scales its icons
// with the buffer font: Zed's default 14-point UI font is 0.875 rem, so a rem
// is the buffer font size times 1.125.
fn (editor &Editor) gutter_rem() f64 {
	return editor.font_size * (2.0 - 14.0 / 16.0)
}
