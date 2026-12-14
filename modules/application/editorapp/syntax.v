// SPDX-License-Identifier: GPL-3.0-or-later
// Tolerant lexical highlighting for the native desktop editor.
module editorapp

import os

pub enum SyntaxKind {
	plain
	keyword
	comment
	string_literal
	number
	// Markdown headings, Zed's `title`.
	title
	// Zed's Rust captures that the lexer can recognize.
	function
	type_name
	constant
	operator
	punctuation
	punctuation_special
	// Fields and parameters, which share a color in Zed's One themes.
	property
	attribute
	string_escape
	// Zed's Markdown captures.
	emphasis
	strong
	text_literal
	link_text
	link_uri
	markup_punctuation
	// Go's package names, Zed's `namespace`.
	namespace
	// CSS class and id selectors.
	selector
	// Added and removed lines in diffs.
	diff_plus
	diff_minus
	// Uncaptured text inside an injection, such as an f-string's `!r`.
	embedded
	// Rust's doc comments, which color their comment spans.
	comment_doc
}

pub struct SyntaxSpan implements Copy {
pub:
	start int
	end   int
	kind  SyntaxKind
}

enum SourceLanguage {
	plain
	vlang
	rust
	json
	markdown
	python
	javascript
	typescript
	tsx
	jsonc
	gomod
	env
	golang
	yaml
	css
	diff
	shell
	c
	cpp
}

struct QuotedRange implements Copy {
	start   int
	end     int
	content SelectionRange
}

struct LineSyntaxState implements Copy {
mut:
	comment_depth int
	comment_start int
	quote         u8
	raw_hashes    int = -1
	quoted_start  int
	content_start int
	// The open Markdown code fence's character and length.
	fence         u8
	fence_length  int
	// Rust: 1 after `fn`, then the depth inside its parameter list.
	rust_signature int
	// Rust: 1 after `#`, then one more than the bracket depth inside the attribute.
	rust_attribute int
	// Rust: the open brackets, two bits each with the innermost lowest (see
	// rust_paren), and their count.
	rust_brackets u64
	rust_depth    int
	// Rust: the previous token's class (see rust_token_class).
	rust_last u8
	// Rust: the depth inside generic angle brackets, whether a type is
	// expected, whether a struct, union or enum body comes next, whether a
	// struct expression's field name came last, and whether `macro_rules!`
	// came last.
	rust_angles      int
	rust_type        bool
	rust_declaration bool
	rust_field       bool
	rust_macro_rules bool
	// Markdown: the fenced code's language, the row, the front matter's
	// delimiter, list and blank line context, the paragraph rows above, and
	// how many rows a setext underline turned into a heading.
	fence_language          SourceLanguage
	markdown_row            int
	markdown_metadata       u8
	markdown_list           bool
	markdown_blank          bool
	markdown_paragraph_rows int
	markdown_setext_rows    int
	// Python: the open string's quote, kind and start, the bracket frames and
	// their argument counts, the parameter part inside `def (...)`, return
	// annotations, and line continuations.
	py_quote             u8
	py_triple            bool
	py_raw               bool
	py_format            bool
	py_string_start      int
	py_content_start     int
	py_piece_start       int
	py_continued         bool
	py_depth             int
	py_frames            [16]u8
	py_args              [16]u8
	py_param_mode        u8
	py_return_annotation bool
	// JavaScript and TypeScript: open comments and template strings, the
	// bracket frames with their member and default states, type annotations,
	// declarations, class and interface headers, imports and conditionals.
	js_comment       bool
	js_comment_start int
	js_template      bool
	js_string_start  int
	js_content_start int
	js_depth         int
	js_frames        [32]u8
	js_members       [32]u8
	js_values        [32]u8
	js_type          bool
	js_type_depth    int
	js_type_started  bool
	js_return_type   bool
	js_after_params  bool
	js_declaring     bool
	js_header        u8
	js_alias         bool
	js_importing     bool
	js_type_import   bool
	js_ternary       int
	js_jsx_tag       bool
	js_doc           bool
	// Go: open comments and raw strings, and the bracket frames.
	go_comment       bool
	go_comment_start int
	go_raw           bool
	go_string_start  int
	go_depth         int
	go_frames        [32]u8
	// YAML: an open quoted scalar, the indentation that a block scalar
	// continues past, and the flow collection depth.
	yaml_quote        u8
	yaml_string_start int
	yaml_block        int = -1
	yaml_flow         int
	// CSS: an open comment, the brace depth, whether a declaration value or
	// an at-rule prelude (2 for keyframes) is being read, and the depth of a
	// keyframes block.
	css_comment         bool
	css_comment_start   int
	css_depth           int
	css_value           bool
	css_prelude         u8
	css_keyframes_depth int
	// Shell: an open double-quoted string, a heredoc's delimiter, a line
	// continuation and the case nesting.
	bash_quote        u8
	bash_string_start int
	bash_heredoc      [32]u8
	bash_heredoc_len  int
	bash_heredoc_tabs bool
	bash_continued    bool
	bash_case         int
	// C and C++: an open comment, a directive continued with `\`, a pragma
	// whose argument continues, the bracket frames, and pending typedef,
	// record, initializer and conditional state.
	c_comment        bool
	c_comment_start  int
	c_directive      bool
	c_preproc_call   bool
	c_depth          int
	c_frames         [32]u8
	c_record         u8
	c_typedef        bool
	c_initializers   bool
	c_ternary        bool
}

// Each tab caches syntax rows as drawing and navigation request them.
pub struct SyntaxHighlights {
mut:
	// A language chosen for the buffer, as Zed's language selector sets one.
	forced         ?SourceLanguage
	language       SourceLanguage
	revision       u32
	state          LineSyntaxState
	// The state of the code inside a Markdown fence, and each row's fenced
	// language.
	fence_state    LineSyntaxState
	fence_rows     []SourceLanguage
	lines          [][]SyntaxSpan
	// Rust tokens that only affect color, kept apart from the lexical spans
	// that symbols, brackets and quotes read.
	tokens         [][]SyntaxSpan
	block_comments []SelectionRange
	quoted_ranges  []QuotedRange
	plain_quote_rows int
	file_symbol_cache []FileSymbol
	file_symbols_ready bool
	outline_items  []OutlineItem
	outline_ready  bool
	bracket_cursor int = -1
	bracket_match  ?BracketMatch
	enclosing_cursor int = -1
	enclosing_match  ?BracketMatch
}

// Prose has no strings, so quotes pair by position.
fn (language SourceLanguage) is_prose() bool {
	return language in [.plain, .markdown]
}

// Zed's JSONC file name suffixes, besides `.jsonc`.
const jsonc_suffixes = ['bun.lock', 'devcontainer.json', 'pyrightconfig.json', 'tsconfig.json', 'luaurc', 'swcrc',
	'babelrc', 'eslintrc', 'stylelintrc', 'jshintrc']

fn source_language(path &string) SourceLanguage {
	name := os.base(*path)
	for suffix in jsonc_suffixes {
		if name.ends_with(suffix) { return .jsonc }
	}
	if name == 'go.mod' || name == 'go.work' { return .gomod }
	if name == '.env' || name.starts_with('.env.') || name.ends_with('.env') { return .env }
	return match os.file_ext(*path).to_lower() {
		'.v', '.vsh', '.vv' { .vlang }
		'.rs' { .rust }
		'.json' { .json }
		'.jsonc' { .jsonc }
		'.mod', '.work' { .gomod }
		'.md', '.markdown', '.mdx' { .markdown }
		'.py', '.pyi' { .python }
		'.js', '.jsx', '.mjs', '.cjs' { .javascript }
		'.ts', '.mts', '.cts' { .typescript }
		'.tsx' { .tsx }
		'.go' { .golang }
		'.yaml', '.yml' { .yaml }
		'.css' { .css }
		'.diff', '.patch' { .diff }
		'.sh', '.bash', '.zsh' { .shell }
		'.c', '.h' { .c }
		'.cc', '.cpp', '.cxx', '.hpp', '.hh', '.hxx', '.c++', '.h++' { .cpp }
		else { .plain }
	}
}

pub fn (mut highlights SyntaxHighlights) prepare(document &Document, end_row int) {
	language := highlights.forced or { source_language(&document.path) }
	// The translated buffer advances this clock on edits, undo and redo.
	revision := document.buffer.lamport_clock.value
	if language != highlights.language || revision != highlights.revision {
		highlights.language = language
		highlights.revision = revision
		highlights.state = LineSyntaxState{}
		highlights.fence_state = LineSyntaxState{}
		highlights.fence_rows = []SourceLanguage{}
		highlights.lines = [][]SyntaxSpan{}
		highlights.tokens = [][]SyntaxSpan{}
		highlights.block_comments.clear()
		highlights.quoted_ranges.clear()
		highlights.plain_quote_rows = 0
		highlights.file_symbol_cache.clear()
		highlights.file_symbols_ready = false
		highlights.outline_items.clear()
		highlights.outline_ready = false
		highlights.bracket_cursor = -1
		highlights.bracket_match = none
		highlights.enclosing_cursor = -1
		highlights.enclosing_match = none
	}
	highlights.extend_lines(document, end_row)
}

fn (mut highlights SyntaxHighlights) extend_lines(document &Document, end_row int) {
	if highlights.language == .plain { return }
	for row in highlights.lines.len .. imin(end_row, document.line_count()) {
		line := document.line(row)
		defer { drop_owned(line) }
		mut tokens := []SyntaxSpan{}
		if highlights.language == .markdown {
			fenced := highlights.state.fence != 0
			highlights.lines << markdown_line(&line, document.line_start(row), mut highlights.state,
				mut highlights.fence_state, mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
			// A setext underline makes the paragraph above it a heading.
			for above in 1 .. highlights.state.markdown_setext_rows + 1 {
				if row - above < 0 { break }
				text := document.line(row - above)
				mut end := text.len
				for end > 0 && (text[end - 1] == `\r` || text[end - 1] == `\n`) { end-- }
				drop_owned(text)
				highlights.lines[row - above] = [SyntaxSpan{ start: 0, end: end, kind: .title }]
			}
			highlights.state.markdown_setext_rows = 0
			highlights.fence_rows << if fenced && highlights.state.fence != 0 { highlights.state.fence_language } else { SourceLanguage.plain }
		} else if highlights.language in [.javascript, .typescript, .tsx] {
			highlights.lines << js_line(&line, document.line_start(row), highlights.language != .javascript,
				highlights.language != .typescript,
				mut highlights.state, mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language in [.c, .cpp] {
			highlights.lines << c_line(&line, document.line_start(row), highlights.language == .cpp, mut highlights.state,
				mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .gomod {
			highlights.lines << gomod_line(&line, mut tokens)
		} else if highlights.language == .env {
			// An env file is a list of shell assignments.
			highlights.lines << bash_line(&line, document.line_start(row), 1, mut highlights.state,
				mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .shell {
			highlights.lines << bash_line(&line, document.line_start(row), row, mut highlights.state,
				mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .diff {
			highlights.lines << diff_line(&line, mut tokens)
		} else if highlights.language == .css {
			highlights.lines << css_line(&line, document.line_start(row), mut highlights.state,
				mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .yaml {
			highlights.lines << yaml_line(&line, document.line_start(row), mut highlights.state,
				mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .golang {
			highlights.lines << go_line(&line, document.line_start(row), mut highlights.state,
				mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
		} else if highlights.language == .python {
			highlights.lines << python_line(&line, document.line_start(row), mut highlights.state,
				mut highlights.quoted_ranges, mut tokens)
		} else {
			highlights.lines << highlight_line(&line, document.line_start(row), highlights.language,
				mut highlights.state, mut highlights.block_comments, mut highlights.quoted_ranges, mut tokens)
		}
		highlights.tokens << tokens
	}
}

fn (highlights &SyntaxHighlights) first_block_comment_after(offset int) ?SelectionRange {
	mut first := 0
	mut last := highlights.block_comments.len
	for first < last {
		middle := (first + last) / 2
		if highlights.block_comments[middle].end <= offset {
			first = middle + 1
		} else {
			last = middle
		}
	}
	if first == highlights.block_comments.len { return none }
	return highlights.block_comments[first]
}

// fenced_rust reports whether a Markdown row is Rust inside a code fence.
pub fn (highlights &SyntaxHighlights) fenced_rust(row int) bool {
	return row >= 0 && row < highlights.fence_rows.len && highlights.fence_rows[row] == .rust
}

pub fn (highlights &SyntaxHighlights) line(row int) []SyntaxSpan {
	if row < 0 || row >= highlights.lines.len { return []SyntaxSpan{} }
	return highlights.lines[row].clone()
}

// display_line overlays a row's color tokens on its lexical spans: a token
// replaces the part of a lexical span that it covers.
pub fn (highlights &SyntaxHighlights) display_line(row int) []SyntaxSpan {
	if row < 0 || row >= highlights.lines.len { return []SyntaxSpan{} }
	lexical := &highlights.lines[row]
	if row >= highlights.tokens.len || highlights.tokens[row].len == 0 { return lexical.clone() }
	tokens := &highlights.tokens[row]
	mut pieces := []SyntaxSpan{cap: lexical.len + tokens.len}
	mut first_token := 0
	for span in *lexical {
		mut from := span.start
		for first_token < tokens.len && (*tokens)[first_token].end <= span.start { first_token++ }
		for index := first_token; index < tokens.len && (*tokens)[index].start < span.end; index++ {
			token := (*tokens)[index]
			if token.start > from { pieces << SyntaxSpan{ start: from, end: token.start, kind: span.kind } }
			from = imax(from, token.end)
		}
		if from < span.end { pieces << SyntaxSpan{ start: from, end: span.end, kind: span.kind } }
	}
	mut spans := []SyntaxSpan{cap: pieces.len + tokens.len}
	mut i := 0
	mut j := 0
	for i < pieces.len || j < tokens.len {
		if j >= tokens.len || (i < pieces.len && pieces[i].start < (*tokens)[j].start) {
			spans << pieces[i]
			i++
		} else {
			spans << (*tokens)[j]
			j++
		}
	}
	return spans
}

pub fn (highlights &SyntaxHighlights) visible_spans(row int, start int, end int) []SyntaxSpan {
	if row < 0 || row >= highlights.lines.len || end <= start { return []SyntaxSpan{} }
	if row < highlights.tokens.len && highlights.tokens[row].len > 0 {
		all := highlights.display_line(row)
		defer { drop_owned(all) }
		return all.filter(it.end > start && it.start < end)
	}
	first := highlights.first_overlapping_span(row, start)
	mut last := first
	for last < highlights.lines[row].len && highlights.lines[row][last].start < end { last++ }
	return highlights.lines[row][first..last].clone()
}

fn (mut highlights SyntaxHighlights) bracket_is_code(document &Document, row int, byte_column int) bool {
	highlights.prepare(document, row + 1)
	return highlights.is_code(row, byte_column)
}

fn (highlights &SyntaxHighlights) is_code(row int, byte_column int) bool {
	if row >= highlights.lines.len { return true }
	first := highlights.first_overlapping_span(row, byte_column)
	if first < highlights.lines[row].len {
		span := highlights.lines[row][first]
		if span.start <= byte_column { return span.kind !in [.comment, .string_literal] }
	}
	return true
}

// is_string reports whether a column is inside a string literal.
fn (highlights &SyntaxHighlights) is_string(row int, byte_column int) bool {
	if row >= highlights.lines.len { return false }
	first := highlights.first_overlapping_span(row, byte_column)
	if first < highlights.lines[row].len {
		span := highlights.lines[row][first]
		if span.start <= byte_column { return span.kind == .string_literal }
	}
	return false
}

fn (highlights &SyntaxHighlights) first_overlapping_span(row int, byte_column int) int {
	mut first := 0
	mut last := highlights.lines[row].len
	for first < last {
		middle := (first + last) / 2
		if highlights.lines[row][middle].end <= byte_column {
			first = middle + 1
		} else {
			last = middle
		}
	}
	return first
}

const v_keywords = [
	'as', 'asm', 'assert', 'break', 'const', 'continue', 'defer', 'else', 'enum',
	'false', 'fn', 'for', 'go', 'goto', 'if', 'import', 'in', 'interface', 'is',
	'lock', 'match', 'module', 'mut', 'nil', 'none', 'or', 'pub', 'return', 'rlock',
	'select', 'shared', 'spawn', 'static', 'struct', 'true', 'type', 'typeof',
	'union', 'unsafe', 'volatile',
]

const rust_keywords = [
	'as', 'async', 'await', 'break', 'const', 'continue', 'crate', 'dyn', 'else',
	'enum', 'extern', 'false', 'fn', 'for', 'if', 'impl', 'in', 'let', 'loop',
	'match', 'mod', 'move', 'mut', 'pub', 'ref', 'return', 'self', 'Self', 'static',
	'struct', 'super', 'trait', 'true', 'type', 'union', 'unsafe', 'use', 'where', 'while',
]

fn is_keyword(word &string, language SourceLanguage) bool {
	return match language {
		.vlang { *word in v_keywords }
		.rust { *word in rust_keywords }
		.json, .jsonc { *word in ['true', 'false', 'null'] }
		.plain, .markdown, .python, .javascript, .typescript, .tsx, .gomod, .env, .golang, .yaml, .css, .diff, .shell, .c, .cpp { false }
	}
}

fn syntax_byte(line &string, position int) u8 {
	if position >= line.len { return 0 }
	return (*line)[position]
}

fn identifier_start(ch u8) bool {
	// Leave non-ASCII identifiers intact instead of recognizing ASCII
	// keywords embedded in them or splitting a UTF-8 sequence.
	return ch == `_` || ch >= 0x80 || (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`)
}

fn decimal_digit(ch u8) bool {
	return ch >= `0` && ch <= `9`
}

fn identifier_continue(ch u8) bool {
	return identifier_start(ch) || decimal_digit(ch)
}

fn identifier_end(line &string, start int) int {
	mut at := start
	for identifier_continue(syntax_byte(line, at)) {
		at++
	}
	return at
}

fn number_digits(line &string, start int, base int, separators bool) int {
	mut at := start
	for at < line.len {
		ch := (*line)[at]
		lower := ch | 0x20
		if !(decimal_digit(ch) && int(ch - `0`) < base)
			&& !(base == 16 && lower >= `a` && lower <= `f`)
			&& !(ch == `_` && separators) {
			break
		}
		at++
	}
	return at
}

fn number_end(line &string, start int, language SourceLanguage) int {
	first := if syntax_byte(line, start) == `-` { start + 1 } else { start }
	separators := language !in [.json, .jsonc]
	base := if separators && syntax_byte(line, first) == `0` {
		match syntax_byte(line, first + 1) {
			`b` { 2 }
			`o` { 8 }
			`x` { 16 }
			else { 10 }
		}
	} else {
		10
	}
	mut at := number_digits(line, if base == 10 { first } else { first + 2 }, base, separators)
	if base == 10 {
		if syntax_byte(line, at) == `.` && decimal_digit(syntax_byte(line, at + 1)) {
			at = number_digits(line, at + 1, 10, separators)
		}
		if syntax_byte(line, at) in [`e`, `E`] {
			digits := if syntax_byte(line, at + 1) in [`+`, `-`] { at + 2 } else { at + 1 }
			if decimal_digit(syntax_byte(line, digits)) {
				at = number_digits(line, digits, 10, separators)
			}
		}
	}
	if language == .rust && identifier_start(syntax_byte(line, at)) {
		end := identifier_end(line, at)
		if (*line)[at..end] in ['i8', 'i16', 'i32', 'i64', 'i128', 'isize',
			'u8', 'u16', 'u32', 'u64', 'u128', 'usize', 'f32', 'f64'] {
			return end
		}
	}
	return at
}

fn block_comment_end(line &string, start int, language SourceLanguage, mut state LineSyntaxState) int {
	mut at := start
	for at < line.len {
		ch := (*line)[at]
		next := syntax_byte(line, at + 1)
		if ch == `*` && next == `/` {
			state.comment_depth--
			at += 2
			if state.comment_depth == 0 { break }
		} else if ch == `/` && next == `*`
			&& (language != .vlang || syntax_byte(line, at + 2) != `/`) {
			// V gives the closing marker precedence in the /*/ idiom.
			state.comment_depth++
			at += 2
		} else {
			at++
		}
	}
	return at
}

fn string_end(line &string, line_start int, start int, language SourceLanguage, mut state LineSyntaxState,
	mut quoted_ranges []QuotedRange) int {
	mut at := start
	for at < line.len {
		ch := (*line)[at]
		at++
		if state.raw_hashes < 0 && ch == `\\` && at < line.len {
			at++
		} else if ch == state.quote {
			if language == .plain && ch == `'` && identifier_continue(syntax_byte(line, at)) { continue }
			mut hashes := 0
			for hashes < state.raw_hashes && syntax_byte(line, at + hashes) == `#` { hashes++ }
			if state.raw_hashes < 0 || hashes == state.raw_hashes {
				state.quote = 0
				quoted_ranges << QuotedRange{
					start: state.quoted_start
					end: line_start + at + hashes
					content: SelectionRange{ start: state.content_start, end: line_start + at - 1 }
				}
				return at + hashes
			}
		}
	}
	return at
}

fn rust_character_end(line &string, quote int) int {
	start := quote + 1
	ch := syntax_byte(line, start)
	if ch == 0 || ch == `'` { return quote }
	mut at := start + 1
	if ch == `\\` {
		escape := syntax_byte(line, at)
		at++
		if escape == `x` {
			at += 2
		} else if escape == `u` && syntax_byte(line, at) == `{` {
			at++
			for at < line.len && syntax_byte(line, at) !in [`}`, `'`] { at++ }
			if syntax_byte(line, at) == `}` { at++ }
		}
	} else {
		for syntax_byte(line, at) & 0xc0 == 0x80 { at++ }
	}
	if syntax_byte(line, at) == `'` { return at + 1 }
	return quote
}

fn string_start(line &string, start int, language SourceLanguage, mut state LineSyntaxState) int {
	ch := syntax_byte(line, start)
	next := syntax_byte(line, start + 1)
	state.raw_hashes = -1
	if language == .rust {
		prefix := if ch in [`b`, `c`] { start + 1 } else { start }
		if syntax_byte(line, prefix) == `r` {
			mut at := prefix + 1
			for syntax_byte(line, at) == `#` { at++ }
			if syntax_byte(line, at) == `"` {
				state.quote = `"`
				state.raw_hashes = at - prefix - 1
				return at + 1
			}
		} else if syntax_byte(line, prefix) == `"` {
			state.quote = `"`
			return prefix + 1
		}
		return start
	}
	if language == .vlang && ch in [`r`, `c`] && next in [`"`, `'`] {
		state.quote = next
		if ch == `r` { state.raw_hashes = 0 }
		return start + 2
	}
	if ch == `"` || (language == .vlang && ch in [`'`, `\``]) {
		state.quote = ch
		return start + 1
	}
	return start
}

fn highlight_line(line &string, line_start int, language SourceLanguage, mut state LineSyntaxState,
	mut block_comments []SelectionRange, mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut spans := []SyntaxSpan{}
	mut at := 0
	for at < line.len {
		start := at
		ch := (*line)[start]
		next := syntax_byte(line, start + 1)
		mut kind := SyntaxKind.plain
		mut raw_string := false
		if state.comment_depth > 0 || (state.quote == 0 && language != .json && ch == `/` && next == `*`) {
			mut content := start
			if state.comment_depth == 0 {
				state.comment_depth = 1
				state.comment_start = line_start + start
				content += 2
			}
			at = block_comment_end(line, content, language, mut state)
			if state.comment_depth == 0 {
				block_comments << SelectionRange{ start: state.comment_start, end: line_start + at }
			}
			kind = .comment
		} else if state.quote != 0 {
			raw_string = state.raw_hashes >= 0
			at = string_end(line, line_start, start, language, mut state, mut quoted_ranges)
			kind = .string_literal
		} else if language != .json && ch == `/` && next == `/` {
			at = line.len
			kind = .comment
			third := syntax_byte(line, start + 2)
			if language == .rust && (third == `!` || (third == `/` && syntax_byte(line, start + 3) != `/`)) {
				tokens << SyntaxSpan{ start: start, end: at, kind: .comment_doc }
			}
		} else if language == .rust && (ch == `'` || (ch == `b` && next == `'`)) {
			quote := if ch == `b` { start + 1 } else { start }
			at = rust_character_end(line, quote)
			if at > quote {
				kind = .string_literal
				quoted_ranges << QuotedRange{
					start: line_start + start
					end: line_start + at
					content: SelectionRange{ start: line_start + quote + 1, end: line_start + at - 1 }
				}
			} else {
				at = identifier_end(line, quote + 1)
			}
		} else {
			content := string_start(line, start, language, mut state)
			if content > start {
				raw_string = state.raw_hashes >= 0
				state.quoted_start = line_start + start
				state.content_start = line_start + content
				at = string_end(line, line_start, content, language, mut state, mut quoted_ranges)
				kind = .string_literal
			} else if language == .rust && ch == `r` && next == `#` {
				at = identifier_end(line, start + 2)
			} else if identifier_start(ch) {
				at = identifier_end(line, start)
				word := (*line)[start..at]
				if is_keyword(&word, language) { kind = .keyword }
				if language == .rust {
					token := rust_identifier_kind(line, start, at, &word, mut state)
					// A macro's `!` takes the macro's color.
					macro := token == .function || (token == .keyword && kind != .keyword)
					if macro && syntax_byte(line, at) == `!` && syntax_byte(line, at + 1) != `=` { at++ }
					if token != .plain && !(token == .keyword && kind == .keyword) {
						tokens << SyntaxSpan{ start: start, end: at, kind: token }
					}
				}
			} else if decimal_digit(ch) || (language in [.json, .jsonc] && ch == `-` && decimal_digit(next)) {
				at = number_end(line, start, language)
				kind = .number
			} else if language == .rust {
				at = rust_punctuation_end(line, start)
				token := rust_punctuation_kind(line, start, at, mut state)
				if token != .plain { tokens << SyntaxSpan{ start: start, end: at, kind: token } }
			} else {
				at++
			}
		}
		if kind != .plain { spans << SyntaxSpan{ start: start, end: at, kind: kind } }
		if language == .rust && kind != .comment && at > start && ch !in [` `, `\t`] {
			state.rust_last = rust_token_class(line, start, at, kind)
		}
		if kind == .string_literal && language in [.json, .jsonc, .rust] && !raw_string {
			// A JSON string before a colon is a key.
			after, _ := rust_next_byte(line, at)
			key := language in [.json, .jsonc] && state.quote == 0 && after == `:`
			string_tokens(line, start, at, language, key, mut tokens)
		} else if language in [.json, .jsonc] && kind == .keyword {
			word := (*line)[start..at]
			defer { drop_owned(word) }
			// Zed's boolean shares the number color; null is a constant.
			tokens << SyntaxSpan{ start: start, end: at, kind: if word == 'null' { SyntaxKind.constant } else { SyntaxKind.number } }
		} else if language in [.json, .jsonc] && kind == .plain && at == start + 1 && (*line)[start] in [`,`, `:`, `{`, `}`, `[`, `]`] {
			tokens << SyntaxSpan{ start: start, end: at, kind: .punctuation }
		}
	}
	if language in [.json, .jsonc] { state.quote = 0 }
	return spans
}

// The kinds of open Rust brackets: parentheses, square brackets, blocks
// and expressions in braces, and struct, union and enum bodies.
const rust_paren = u64(0)
const rust_square = u64(1)
const rust_block = u64(2)
const rust_body = u64(3)

fn rust_push_bracket(mut state LineSyntaxState, kind u64) {
	state.rust_brackets = (state.rust_brackets << 2) | kind
	state.rust_depth++
}

fn rust_pop_bracket(mut state LineSyntaxState) {
	if state.rust_depth == 0 { return }
	state.rust_brackets >>= 2
	state.rust_depth--
}

// rust_track_brackets follows the brackets, generic angle brackets and type
// positions that Rust's highlights depend on.
fn rust_track_brackets(line &string, start int, end int, mut state LineSyntaxState) {
	ch := (*line)[start]
	if end == start + 2 {
		if ch == `-` && (*line)[start + 1] == `>` { state.rust_type = true }
		if ch == `=` && (*line)[start + 1] == `>` { state.rust_type = false }
		return
	}
	if end != start + 1 { return }
	match ch {
		`(` { rust_push_bracket(mut state, rust_paren) }
		`[` { rust_push_bracket(mut state, rust_square) }
		`{` {
			body := state.rust_declaration || (state.rust_depth > 0 && state.rust_brackets & 3 == rust_body)
			rust_push_bracket(mut state, if body { rust_body } else { rust_block })
			state.rust_declaration = false
			state.rust_type = false
			state.rust_angles = 0
		}
		`)`, `]` {
			rust_pop_bracket(mut state)
			if ch == `)` { state.rust_type = false }
		}
		`}` {
			rust_pop_bracket(mut state)
			state.rust_type = false
			state.rust_angles = 0
		}
		`<` {
			// `Vec<T>` and `impl<T>` open generics; `a < b` compares.
			if start > 0 && (identifier_continue((*line)[start - 1]) || (*line)[start - 1] == `:`) {
				state.rust_angles++
			}
		}
		`>` {
			if state.rust_angles > 0 { state.rust_angles-- }
		}
		`:` {
			state.rust_type = !state.rust_field
			state.rust_field = false
		}
		`;` {
			state.rust_type = false
			state.rust_declaration = false
		}
		// Arithmetic after `as u32` is an expression again.
		`=`, `|`, `+`, `-`, `/`, `%` { state.rust_type = false }
		`,` {
			if state.rust_angles == 0 { state.rust_type = false }
		}
		else {}
	}
}

// rust_token_class is the class of a Rust token that the next tokens look
// back at: `p` for `pub`, `k` for other keywords, `a` for other names, `s`
// for literals, `m` for `::`, `o` for other two-character operators, and
// otherwise the punctuation itself.
fn rust_token_class(line &string, start int, end int, kind SyntaxKind) u8 {
	if kind in [.string_literal, .number] { return `s` }
	ch := (*line)[start]
	if identifier_start(ch) {
		if end - start == 3 && ch == `p` && (*line)[start + 1] == `u` && (*line)[start + 2] == `b` { return `p` }
		return if kind == .keyword { `k` } else { `a` }
	}
	if end - start >= 2 { return if ch == `:` { `m` } else { `o` } }
	return ch
}

const rust_primitive_types = ['bool', 'char', 'str', 'i8', 'i16', 'i32', 'i64', 'i128', 'isize', 'u8', 'u16',
	'u32', 'u64', 'u128', 'usize', 'f32', 'f64']

// Zed's Rust operators, longest first.
const rust_operators = ['..=', '...', '<<=', '>>=', '!=', '%=', '&=', '&&', '*=', '+=', '-=', '->', '..', '/=',
	'<<', '<=', '==', '=>', '>=', '>>', '^=', '|=', '||', '::']

fn rust_next_byte(line &string, position int) (u8, int) {
	mut at := position
	for at < line.len && ((*line)[at] == ` ` || (*line)[at] == `\t`) { at++ }
	return syntax_byte(line, at), at
}

fn rust_previous_byte(line &string, position int) u8 {
	mut at := position - 1
	for at >= 0 && ((*line)[at] == ` ` || (*line)[at] == `\t`) { at-- }
	return if at >= 0 { (*line)[at] } else { 0 }
}

fn rust_all_caps(word &string) bool {
	mut letter := false
	for ch in *word {
		if ch >= `a` && ch <= `z` { return false }
		if ch >= `A` && ch <= `Z` { letter = true }
	}
	mut first := 0
	for first < word.len && (*word)[first] == `_` { first++ }
	return letter && first < word.len && (*word)[first] >= `A` && (*word)[first] <= `Z`
}

// rust_identifier_kind follows Zed's Rust highlights: definitions, calls,
// methods and macros are functions; uppercase names are types and all-caps
// names constants; fields and parameters share a color.
fn rust_identifier_kind(line &string, start int, end int, word &string, mut state LineSyntaxState) SyntaxKind {
	if *word in ['true', 'false', 'self'] {
		// Zed's boolean and variable.special share the number color.
		return .number
	}
	if *word == 'fn' {
		state.rust_signature = 1
		return .keyword
	}
	if *word == 'Self' { return .type_name }
	if state.rust_macro_rules {
		// macro_rules! names are Zed's function.special.definition.
		state.rust_macro_rules = false
		return .function
	}
	if *word == 'macro_rules' && syntax_byte(line, end) == `!` {
		state.rust_macro_rules = true
		return .keyword
	}
	if is_keyword(word, .rust) {
		if *word in ['struct', 'union', 'enum'] { state.rust_declaration = true }
		if *word in ['as', 'impl', 'dyn'] { state.rust_type = true }
		return .keyword
	}
	if state.rust_attribute >= 2 && word.bytes().all((it >= `a` && it <= `z`) || decimal_digit(it) || it == `_`) {
		return .attribute
	}
	field_after, field_at := rust_next_byte(line, end)
	if field_after == `:` && syntax_byte(line, field_at + 1) != `:` && state.rust_last in [`{`, `,`, `p`, `)`]
		&& state.rust_depth > 0 && state.rust_brackets & 3 >= rust_block {
		// Zed's field_identifier, in a declaration or a struct expression,
		// where the value after the colon is not a type.
		state.rust_field = state.rust_brackets & 3 == rust_block
		return .property
	}
	if field_after == `:` && syntax_byte(line, field_at + 1) != `:` && state.rust_last == `|` {
		// A typed closure parameter.
		return .property
	}
	// All-caps names are constants, except as type_identifiers.
	if rust_all_caps(word) { return if state.rust_angles > 0 || state.rust_type { SyntaxKind.type_name } else { SyntaxKind.constant } }
	first := (*word)[0]
	if (first >= `A` && first <= `Z`) || *word in rust_primitive_types { return .type_name }
	after, after_at := rust_next_byte(line, end)
	if after == `(` || (after == `!` && syntax_byte(line, after_at + 1) != `=`)
		|| (after == `:` && syntax_byte(line, after_at + 1) == `:` && syntax_byte(line, after_at + 2) == `<`) {
		return .function
	}
	if state.rust_signature == 1 && rust_previous_byte(line, start) != `.` {
		return .function
	}
	if state.rust_signature == 2 && after == `:` && syntax_byte(line, after_at + 1) != `:` {
		return .property
	}
	before := rust_previous_byte(line, start)
	if before == `.` && !(start >= 2 && (*line)[start - 2] == `.`) { return .property }
	return .plain
}

fn rust_punctuation_end(line &string, start int) int {
	for operator in rust_operators {
		if start + operator.len <= line.len && (*line)[start..start + operator.len] == operator {
			return start + operator.len
		}
	}
	return start + 1
}

fn rust_punctuation_kind(line &string, start int, end int, mut state LineSyntaxState) SyntaxKind {
	token := (*line)[start..end]
	ch := (*line)[start]
	rust_track_brackets(line, start, end, mut state)
	match ch {
		`(` {
			if state.rust_signature >= 2 {
				state.rust_signature++
			} else if state.rust_signature == 1 {
				state.rust_signature = 2
			}
			return .punctuation
		}
		`)` {
			if state.rust_signature > 2 {
				state.rust_signature--
			} else if state.rust_signature == 2 {
				state.rust_signature = 0
			}
			return .punctuation
		}
		`[` {
			if state.rust_attribute > 0 { state.rust_attribute++ }
			return .punctuation
		}
		`]` {
			if state.rust_attribute >= 2 {
				state.rust_attribute--
				if state.rust_attribute == 1 { state.rust_attribute = 0 }
			}
			return .punctuation
		}
		`{`, `}`, `;` {
			// A body or declaration end closes an unfinished signature.
			if state.rust_signature == 1 { state.rust_signature = 0 }
			return .punctuation
		}
		`#` {
			next := syntax_byte(line, start + 1)
			if next == `[` || (next == `!` && syntax_byte(line, start + 2) == `[`) {
				state.rust_attribute = 1
			}
			return .punctuation_special
		}
		else {}
	}
	if token in ['.', ',', '::'] { return .punctuation }
	if token in rust_operators || ch in [`%`, `&`, `*`, `+`, `-`, `:`, `<`, `=`, `>`, `@`, `^`, `|`, `?`, `!`, `/`] {
		return .operator
	}
	return .plain
}

// string_tokens adds a string's escape sequences, and for a JSON key the
// rest of the key in the property color, in order.
fn string_tokens(line &string, start int, end int, language SourceLanguage, key bool, mut tokens []SyntaxSpan) {
	mut from := start
	mut at := start
	for at < end {
		if (*line)[at] != `\\` {
			at++
			continue
		}
		escape_end := imin(end, string_escape_end(line, at, language))
		if key && at > from { tokens << SyntaxSpan{ start: from, end: at, kind: .property } }
		tokens << SyntaxSpan{ start: at, end: escape_end, kind: .string_escape }
		at = escape_end
		from = at
	}
	if key && end > from { tokens << SyntaxSpan{ start: from, end: end, kind: .property } }
}

fn string_escape_end(line &string, backslash int, language SourceLanguage) int {
	next := syntax_byte(line, backslash + 1)
	if next == 0 { return backslash + 1 }
	if next == `u` {
		if language in [.json, .jsonc] { return imin(line.len, backslash + 6) }
		if syntax_byte(line, backslash + 2) == `{` {
			mut at := backslash + 3
			for at < line.len && (*line)[at] != `}` { at++ }
			return imin(line.len, at + 1)
		}
	}
	if next == `x` && language == .rust { return imin(line.len, backslash + 4) }
	return backslash + 2
}

// ZedLanguage is a language Zed 1.31.0's language selector lists: its name,
// the first path suffix its icon comes from, and how zed.v highlights it.
pub struct ZedLanguage {
	source SourceLanguage
pub:
	name   string
	suffix string
}

// zed_languages are Zed's languages that aren't hidden, sorted by name
// ignoring case, as LanguageRegistry::language_names lists them, with V
// as Zed's V extension adds it. zed.v has no Git commit grammar, and
// highlights Go Work as Go Mod.
pub const zed_languages = [
	ZedLanguage{ source: .c, name: 'C', suffix: 'c' },
	ZedLanguage{ source: .cpp, name: 'C++', suffix: 'cc' },
	ZedLanguage{ source: .css, name: 'CSS', suffix: 'css' },
	ZedLanguage{ source: .diff, name: 'Diff', suffix: 'diff' },
	ZedLanguage{ source: .env, name: 'Env', suffix: '.env' },
	ZedLanguage{ source: .plain, name: 'Git Commit', suffix: 'TAG_EDITMSG' },
	ZedLanguage{ source: .golang, name: 'Go', suffix: 'go' },
	ZedLanguage{ source: .gomod, name: 'Go Mod', suffix: 'mod' },
	ZedLanguage{ source: .gomod, name: 'Go Work', suffix: 'work' },
	ZedLanguage{ source: .javascript, name: 'JavaScript', suffix: 'js' },
	ZedLanguage{ source: .json, name: 'JSON', suffix: 'json' },
	ZedLanguage{ source: .jsonc, name: 'JSONC', suffix: 'jsonc' },
	ZedLanguage{ source: .markdown, name: 'Markdown', suffix: 'md' },
	ZedLanguage{ source: .plain, name: 'Plain Text', suffix: 'txt' },
	ZedLanguage{ source: .python, name: 'Python', suffix: 'py' },
	ZedLanguage{ source: .rust, name: 'Rust', suffix: 'rs' },
	ZedLanguage{ source: .shell, name: 'Shell Script', suffix: 'sh' },
	ZedLanguage{ source: .tsx, name: 'TSX', suffix: 'tsx' },
	ZedLanguage{ source: .typescript, name: 'TypeScript', suffix: 'ts' },
	ZedLanguage{ source: .vlang, name: 'V', suffix: 'v' },
	ZedLanguage{ source: .yaml, name: 'YAML', suffix: 'yml' },
]

// force_language highlights the buffer as one of Zed's languages, by name.
pub fn (mut highlights SyntaxHighlights) force_language(name string) {
	for language in zed_languages {
		if language.name == name {
			highlights.forced = language.source
			return
		}
	}
}
