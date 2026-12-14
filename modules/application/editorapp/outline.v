// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// Outline items for the languages besides Rust, following each language's
// outline.scm in Zed 1.31.0: the item's node range, and the context and name
// captures that make up its text.

fn (mut highlights SyntaxHighlights) prepare_outline(document &Document) {
	highlights.prepare(document, 0)
	if highlights.outline_ready { return }
	highlights.outline_ready = true
	if highlights.language !in [.rust, .golang, .python, .markdown, .json, .jsonc, .yaml, .css, .javascript, .typescript, .tsx, .c, .cpp] { return }
	highlights.extend_lines(document, document.line_count())
	match highlights.language {
		.rust, .golang, .javascript, .typescript, .tsx, .c, .cpp {
			mut outline := OutlineScanner{ text: &document.buffer.snapshot_value.visible_text }
			outline.tokens = highlights.outline_tokens(document)
			outline.match_brackets()
			match highlights.language {
				.rust { outline.block(0, outline.tokens.len, true) }
				.golang { outline.go_block(0, outline.tokens.len, true) }
				.c, .cpp { outline.c_file(highlights.language == .cpp) }
				else { outline.js_block(0, outline.tokens.len, .program) }
			}
			highlights.outline_items = outline.items
		}
		.python { highlights.outline_items = highlights.python_outline(document) }
		.markdown {
			highlights.outline_items = highlights.markdown_outline(document)
			highlights.add_fence_outlines(document)
		}
		.json, .jsonc {
			mut parser := JsonOutline{ text: &document.buffer.snapshot_value.visible_text, comments: highlights.language == .jsonc }
			parser.value()
			highlights.outline_items = parser.items
		}
		.yaml { highlights.outline_items = highlights.yaml_outline(document) }
		.css {
			mut parser := CssOutline{ text: &document.buffer.snapshot_value.visible_text }
			parser.block(0, parser.text.len)
			highlights.outline_items = parser.items
		}
		else {}
	}
}

fn capture(start int, end int, name bool) OutlineCapture {
	return OutlineCapture{ start: start, end: end, name: name }
}

// first_code returns the column of a row's first character that is not a
// space, or -1 for a blank row.
fn first_code(text &string, start int, end int) int {
	mut at := start
	for at < end && (*text)[at] in [` `, `\t`] { at++ }
	return if at < end { at - start } else { -1 }
}

// code_end returns the end of a row's code, before any comment and trailing
// spaces, or -1 when the row has none.
fn (highlights &SyntaxHighlights) code_end(document &Document, row int) int {
	text := &document.buffer.snapshot_value.visible_text
	start := document.line_start(row)
	mut end := document.line_end(row)
	if row < highlights.lines.len {
		for span in highlights.lines[row] {
			if span.kind == .comment {
				// A comment that continues a block comment from above does not end code.
				end = imin(end, start + span.start)
				break
			}
		}
	}
	for end > start && (*text)[end - 1] in [` `, `\t`, `\r`] { end-- }
	column := first_code(text, start, end)
	return if column < 0 { -1 } else { end }
}

// Python: classes and functions, each up to the end of its block.
fn (highlights &SyntaxHighlights) python_outline(document &Document) []OutlineItem {
	text := &document.buffer.snapshot_value.visible_text
	rows := document.line_count()
	mut items := []OutlineItem{}
	for row in 0 .. rows {
		line_start := document.line_start(row)
		line_end := document.line_end(row)
		indent := first_code(text, line_start, line_end)
		if indent < 0 || !highlights.is_code(row, indent) { continue }
		mut at := line_start + indent
		if !identifier_start((*text)[at]) { continue }
		mut word_end := identifier_end(text, at)
		mut captures := []OutlineCapture{}
		item_start := at
		if word_end - at == 5 && (*text)[at..word_end] == 'async' {
			captures << capture(at, word_end, false)
			at = word_end
			for at < line_end && (*text)[at] in [` `, `\t`] { at++ }
			if at >= line_end || !identifier_start((*text)[at]) { continue }
			word_end = identifier_end(text, at)
		}
		keyword := (*text)[at..word_end]
		if keyword != 'def' && keyword != 'class' {
			drop_owned(keyword)
			continue
		}
		drop_owned(keyword)
		captures << capture(at, word_end, false)
		mut name := word_end
		for name < line_end && (*text)[name] in [` `, `\t`] { name++ }
		if name >= line_end || !identifier_start((*text)[name]) { continue }
		name_end := identifier_end(text, name)
		captures << capture(name, name_end, true)
		// The header ends at its colon outside brackets.
		mut depth := 0
		mut colon := -1
		mut colon_row := row
		mut offset := name_end
		for colon < 0 && colon_row < rows {
			row_end := document.line_end(colon_row)
			row_start := document.line_start(colon_row)
			for offset < row_end {
				ch := (*text)[offset]
				if highlights.is_code(colon_row, offset - row_start) {
					if ch in [`(`, `[`, `{`] { depth++ }
					if ch in [`)`, `]`, `}`] { depth-- }
					if ch == `:` && depth <= 0 {
						colon = offset
						break
					}
				}
				offset++
			}
			if colon < 0 {
				colon_row++
				if colon_row < rows { offset = document.line_start(colon_row) }
			}
		}
		if colon < 0 { continue }
		mut end := highlights.code_end(document, colon_row)
		if end <= colon + 1 {
			// The body is the block indented below.
			end = colon + 1
			for body in colon_row + 1 .. rows {
				body_start := document.line_start(body)
				column := first_code(text, body_start, document.line_end(body))
				if column < 0 { continue }
				code := highlights.code_end(document, body)
				if code < 0 { continue }
				if column <= indent && highlights.is_code(body, column) { break }
				end = code
			}
		}
		items << OutlineItem{ start: item_start, end: end, captures: captures }
	}
	return items
}

// Markdown: ATX headings, each section running to the next heading of the
// same or a higher level.
fn (highlights &SyntaxHighlights) markdown_outline(document &Document) []OutlineItem {
	text := &document.buffer.snapshot_value.visible_text
	rows := imin(document.line_count(), highlights.lines.len)
	mut headings := []int{}
	mut levels := []int{}
	for row in 0 .. rows {
		spans := &highlights.lines[row]
		if spans.len == 0 || (*spans)[0].kind != .title { continue }
		start := document.line_start(row) + (*spans)[0].start
		if (*text)[start] != `#` { continue }
		mut hashes := start
		for hashes < document.line_end(row) && (*text)[hashes] == `#` { hashes++ }
		headings << row
		levels << hashes - start
	}
	mut items := []OutlineItem{}
	for index, row in headings {
		line_end := document.line_end(row)
		marker := document.line_start(row) + highlights.lines[row][0].start
		hashes := marker + levels[index]
		mut content := hashes
		for content < line_end && (*text)[content] in [` `, `\t`] { content++ }
		mut content_end := line_end
		for content_end > content && (*text)[content_end - 1] in [` `, `\t`, `\r`] { content_end-- }
		// A closing sequence of hashes is not content.
		mut closing := content_end
		for closing > content && (*text)[closing - 1] == `#` { closing-- }
		if closing < content_end && (closing == content || (*text)[closing - 1] in [` `, `\t`]) {
			content_end = closing
			for content_end > content && (*text)[content_end - 1] in [` `, `\t`] { content_end-- }
		}
		if content_end <= content { continue }
		mut end := document.len()
		for later in index + 1 .. headings.len {
			if levels[later] <= levels[index] {
				end = document.line_start(headings[later])
				break
			}
		}
		items << OutlineItem{
			start:    marker
			end:      end
			captures: [capture(marker, hashes, false), capture(content, content_end, true)]
		}
	}
	drop_owned(headings)
	drop_owned(levels)
	return items
}

// add_fence_outlines adds the outline items of a Markdown document's Rust
// and JSON fences, as Zed's outline includes its injected languages'.
fn (mut highlights SyntaxHighlights) add_fence_outlines(document &Document) {
	text := &document.buffer.snapshot_value.visible_text
	count := document.line_count()
	mut row := 0
	for row < count {
		start := document.line_start(row)
		line_end := document.line_end(row)
		column := first_code(text, start, line_end)
		if column < 0 || column > 3 {
			row++
			continue
		}
		open := start + column
		marker := (*text)[open]
		mut length := 0
		for open + length < line_end && (*text)[open + length] == marker { length++ }
		if marker !in [`\``, `~`] || length < 3 {
			row++
			continue
		}
		info := (*text)[open + length..line_end].trim_space()
		language := fence_language(info)
		// The closing fence repeats the marker at least as many times.
		mut close := row + 1
		for close < count {
			close_start := document.line_start(close)
			close_text := (*text)[close_start..document.line_end(close)].trim_space()
			if close_text.len >= length && close_text.bytes().all(it == marker) { break }
			close++
		}
		match language {
			.rust {
				mut outline := OutlineScanner{ text: text }
				outline.tokens = highlights.outline_tokens_rows(document, row + 1, close)
				outline.match_brackets()
				outline.block(0, outline.tokens.len, true)
				highlights.outline_items << outline.items
			}
			.json, .jsonc {
				content := document.line_start(row + 1)
				if content < document.line_start(close) {
					mut parser := JsonOutline{ text: text, comments: language == .jsonc, at: content }
					parser.value()
					highlights.outline_items << parser.items
				}
			}
			else {}
		}
		row = close + 1
	}
}

// JSON: each pair, named by its key's content.
struct JsonOutline {
	text     &string = unsafe { nil }
	comments bool
mut:
	at    int
	items []OutlineItem
}

fn (mut parser JsonOutline) skip_space() {
	for parser.at < parser.text.len {
		ch := (*parser.text)[parser.at]
		if ch in [` `, `\t`, `\r`, `\n`] {
			parser.at++
		} else if parser.comments && ch == `/` && syntax_byte(parser.text, parser.at + 1) == `/` {
			for parser.at < parser.text.len && (*parser.text)[parser.at] != `\n` { parser.at++ }
		} else if parser.comments && ch == `/` && syntax_byte(parser.text, parser.at + 1) == `*` {
			parser.at += 2
			for parser.at < parser.text.len && !((*parser.text)[parser.at] == `*` && syntax_byte(parser.text, parser.at + 1) == `/`) {
				parser.at++
			}
			parser.at = imin(parser.text.len, parser.at + 2)
		} else {
			break
		}
	}
}

fn (mut parser JsonOutline) string_end() int {
	mut at := parser.at + 1
	for at < parser.text.len && (*parser.text)[at] != `"` && (*parser.text)[at] != `\n` {
		if (*parser.text)[at] == `\\` { at++ }
		at++
	}
	return imin(parser.text.len, at + 1)
}

// value parses a value at the cursor and returns its end.
fn (mut parser JsonOutline) value() int {
	parser.skip_space()
	if parser.at >= parser.text.len { return parser.at }
	ch := (*parser.text)[parser.at]
	if ch == `"` {
		parser.at = parser.string_end()
		return parser.at
	}
	if ch == `{` || ch == `[` {
		closing := if ch == `{` { `}` } else { `]` }
		parser.at++
		for {
			parser.skip_space()
			if parser.at >= parser.text.len { return parser.at }
			next := (*parser.text)[parser.at]
			if next == closing {
				parser.at++
				return parser.at
			}
			if next == `,` {
				parser.at++
				continue
			}
			if ch == `{` && next == `"` {
				key := parser.at
				key_end := parser.string_end()
				parser.at = key_end
				parser.skip_space()
				if parser.at < parser.text.len && (*parser.text)[parser.at] == `:` {
					parser.at++
					end := parser.value()
					if key_end - 1 > key + 1 && (*parser.text)[key_end - 1] == `"` {
						parser.items << OutlineItem{ start: key, end: end, captures: [capture(key + 1, key_end - 1, true)] }
					}
				}
				continue
			}
			before := parser.at
			parser.value()
			if parser.at == before { parser.at++ }
		}
	}
	for parser.at < parser.text.len && (*parser.text)[parser.at] !in [`,`, `}`, `]`, ` `, `\t`, `\r`, `\n`, `/`] {
		parser.at++
	}
	return parser.at
}

// YAML: block mapping pairs with plain string keys, with a plain string
// value as context.
fn (highlights &SyntaxHighlights) yaml_outline(document &Document) []OutlineItem {
	text := &document.buffer.snapshot_value.visible_text
	rows := document.line_count()
	mut items := []OutlineItem{}
	for row in 0 .. rows {
		line_start := document.line_start(row)
		line_end := document.line_end(row)
		mut column := first_code(text, line_start, line_end)
		if column < 0 { continue }
		mut at := line_start + column
		// Sequence entries hold the mapping that follows their dash.
		for at < line_end && (*text)[at] == `-` && (at + 1 == line_end || (*text)[at + 1] in [` `, `\t`]) {
			at++
			for at < line_end && (*text)[at] in [` `, `\t`] { at++ }
		}
		if at >= line_end || (*text)[at] in [`"`, `'`, `[`, `{`, `&`, `*`, `!`, `|`, `>`, `%`, `@`, `#`, `,`, `?`, `:`, `-`] {
			continue
		}
		if !highlights.is_code(row, at - line_start) { continue }
		// The key ends at a colon before a space or the row's end.
		mut colon := at
		for colon < line_end {
			if (*text)[colon] == `:` && (colon + 1 == line_end || (*text)[colon + 1] in [` `, `\t`]) { break }
			if (*text)[colon] == `#` && colon > at && (*text)[colon - 1] in [` `, `\t`] {
				colon = line_end
				break
			}
			colon++
		}
		if colon >= line_end { continue }
		mut key_end := colon
		for key_end > at && (*text)[key_end - 1] in [` `, `\t`] { key_end-- }
		if key_end <= at || yaml_scalar_kind(text, at, key_end) != .string_literal { continue }
		key_column := at - line_start
		mut captures := [capture(at, key_end, true)]
		mut value := colon + 1
		for value < line_end && (*text)[value] in [` `, `\t`] { value++ }
		code := highlights.code_end(document, row)
		mut end := imax(code, colon + 1)
		block_scalar := value < line_end && (*text)[value] in [`|`, `>`]
		mut scalar := value
		// A tag or an anchor may come before the value.
		for scalar < code && (*text)[scalar] in [`!`, `&`] {
			for scalar < code && (*text)[scalar] !in [` `, `\t`] { scalar++ }
			for scalar < code && (*text)[scalar] in [` `, `\t`] { scalar++ }
		}
		if scalar >= code || block_scalar {
			// The value is the block below, or a block scalar.
			for body in row + 1 .. rows {
				body_start := document.line_start(body)
				body_column := first_code(text, body_start, document.line_end(body))
				if body_column < 0 { continue }
				body_code := highlights.code_end(document, body)
				if body_code < 0 && !block_scalar { continue }
				dash := (*text)[body_start + body_column] == `-` && !block_scalar
				if body_column < key_column || (body_column == key_column && !dash) { break }
				if body_code >= 0 { end = body_code }
			}
		} else {
			if scalar < code && (*text)[scalar] !in [`"`, `'`, `[`, `{`, `*`, `|`, `>`, `&`, `!`]
				&& yaml_scalar_kind(text, scalar, code) == .string_literal {
				captures << capture(scalar, code, false)
			}
		}
		items << OutlineItem{ start: at, end: end, captures: captures }
	}
	return items
}

// CSS: rule sets named by their selectors, media statements and imports of
// strings.
struct CssOutline {
	text &string = unsafe { nil }
mut:
	items []OutlineItem
}

// skip returns the offset after spaces and comments.
fn (parser &CssOutline) skip(from int, to int) int {
	mut at := from
	for at < to {
		ch := (*parser.text)[at]
		if ch in [` `, `\t`, `\r`, `\n`] {
			at++
		} else if ch == `/` && syntax_byte(parser.text, at + 1) == `*` {
			at = parser.comment_end(at, to)
		} else {
			break
		}
	}
	return at
}

fn (parser &CssOutline) comment_end(from int, to int) int {
	mut at := from + 2
	for at < to && !((*parser.text)[at] == `*` && syntax_byte(parser.text, at + 1) == `/`) { at++ }
	return imin(to, at + 2)
}

fn (parser &CssOutline) string_end(from int, to int) int {
	quote := (*parser.text)[from]
	mut at := from + 1
	for at < to && (*parser.text)[at] != quote && (*parser.text)[at] != `\n` {
		if (*parser.text)[at] == `\\` { at++ }
		at++
	}
	return imin(to, at + 1)
}

// find returns the first of the wanted characters outside strings,
// comments and brackets, or `to`.
fn (parser &CssOutline) find(from int, to int, wanted string) int {
	mut at := from
	mut depth := 0
	for at < to {
		ch := (*parser.text)[at]
		if ch == `"` || ch == `'` {
			at = parser.string_end(at, to)
			continue
		}
		if ch == `/` && syntax_byte(parser.text, at + 1) == `*` {
			at = parser.comment_end(at, to)
			continue
		}
		if depth == 0 && wanted.index_u8(ch) >= 0 { return at }
		if ch in [`(`, `[`] { depth++ }
		if ch in [`)`, `]`] && depth > 0 { depth-- }
		at++
	}
	return to
}

// block_end returns the offset after the `}` that closes the block opened
// at `open`.
fn (parser &CssOutline) block_end(open int, to int) int {
	mut at := open + 1
	mut depth := 1
	for at < to {
		ch := (*parser.text)[at]
		if ch == `"` || ch == `'` {
			at = parser.string_end(at, to)
			continue
		}
		if ch == `/` && syntax_byte(parser.text, at + 1) == `*` {
			at = parser.comment_end(at, to)
			continue
		}
		if ch == `{` { depth++ }
		if ch == `}` {
			depth--
			if depth == 0 { return at + 1 }
		}
		at++
	}
	return to
}

fn (parser &CssOutline) trimmed_end(from int, to int) int {
	mut end := to
	for end > from && (*parser.text)[end - 1] in [` `, `\t`, `\r`, `\n`] { end-- }
	return end
}

fn (mut parser CssOutline) block(from int, to int) {
	mut at := from
	for at < to {
		at = parser.skip(at, to)
		if at >= to { break }
		ch := (*parser.text)[at]
		if ch == `}` || ch == `;` {
			at++
			continue
		}
		if ch == `@` {
			mut word_end := at + 1
			for word_end < to && ((*parser.text)[word_end] == `-` || identifier_continue((*parser.text)[word_end])) { word_end++ }
			keyword := (*parser.text)[at..word_end]
			stop := parser.find(word_end, to, ';{')
			if stop < to && (*parser.text)[stop] == `{` {
				end := parser.block_end(stop, to)
				if keyword == '@media' {
					query := parser.skip(word_end, stop)
					query_end := parser.trimmed_end(query, stop)
					if query_end > query {
						parser.items << OutlineItem{ start: at, end: end, captures: [capture(at, word_end, false),
							capture(query, query_end, true)] }
					}
				}
				if keyword != '@keyframes' && !keyword.ends_with('-keyframes') { parser.block(stop + 1, end - 1) }
				at = end
			} else {
				if keyword == '@import' {
					value := parser.skip(word_end, stop)
					if value < stop && (*parser.text)[value] in [`"`, `'`] {
						value_end := parser.string_end(value, stop)
						// The query's root is the stylesheet.
						parser.items << OutlineItem{ start: at, end: imin(stop + 1, to), captures: [capture(at, word_end, false),
							capture(value, value_end, true)], root_start: 0, root_end: parser.text.len }
					}
				}
				at = imin(stop + 1, to)
			}
			drop_owned(keyword)
			continue
		}
		stop := parser.find(at, to, '{;}')
		if stop >= to || (*parser.text)[stop] != `{` {
			at = stop + 1
			continue
		}
		end := parser.block_end(stop, to)
		mut captures := []OutlineCapture{}
		mut selector := at
		for selector < stop {
			comma := parser.find(selector, stop, ',')
			selector_end := parser.trimmed_end(selector, comma)
			if selector_end > selector { captures << capture(selector, selector_end, true) }
			if comma >= stop { break }
			captures << capture(comma, comma + 1, true)
			selector = parser.skip(comma + 1, stop)
		}
		if captures.len > 0 {
			parser.items << OutlineItem{ start: at, end: end, captures: captures }
		} else {
			drop_owned(captures)
		}
		at = end
	}
}
