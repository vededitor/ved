// SPDX-License-Identifier: GPL-3.0-or-later
// Markdown highlighting that follows Zed's Markdown and Markdown-inline
// highlight queries, recognized line by line.
module editorapp

// A Markdown node to color: the innermost node colors each byte, as Zed's
// highlight captures do.
struct MarkdownNode implements Copy {
	start int
	end   int
	kind  SyntaxKind
}

struct MarkdownDelimiter {
	pos       int
	length    int
	ch        u8
	can_open  bool
	can_close bool
mut:
	// Openers lose delimiters from their end, closers from their start.
	count     int
	used      int
}

// markdown_line returns a line's lexical spans and appends its color tokens.
// Fenced code in a known language is highlighted with that language.
fn markdown_line(line &string, line_start int, mut state LineSyntaxState, mut fence LineSyntaxState,
	mut block_comments []SelectionRange, mut quoted_ranges []QuotedRange, mut tokens []SyntaxSpan) []SyntaxSpan {
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	row := state.markdown_row
	state.markdown_row++
	// Front matter between `---` or `+++` lines, which Zed injects as YAML or
	// TOML.
	delimiter := end == 3 && (*line)[0] in [`-`, `+`] && (*line)[1] == (*line)[0] && (*line)[2] == (*line)[0]
	if row == 0 && delimiter {
		state.markdown_metadata = (*line)[0]
		return []SyntaxSpan{}
	}
	if state.markdown_metadata != 0 {
		if delimiter && (*line)[0] == state.markdown_metadata { state.markdown_metadata = 0 }
		return []SyntaxSpan{}
	}
	mut at := 0
	// Block quote markers.
	for {
		mut indent := at
		for indent < end && indent - at < 3 && (*line)[indent] == ` ` { indent++ }
		if indent < end && (*line)[indent] == `>` {
			tokens << SyntaxSpan{ start: indent, end: indent + 1, kind: .markup_punctuation }
			at = indent + 1
			if at < end && (*line)[at] == ` ` { at++ }
			continue
		}
		break
	}
	if state.fence != 0 {
		mut indent := at
		for indent < end && indent - at < 4 && (*line)[indent] == ` ` { indent++ }
		mut run := indent
		for run < end && (*line)[run] == state.fence { run++ }
		// A closing fence uses the opening character, at least as many times,
		// and nothing else.
		if indent - at < 4 && run - indent >= state.fence_length && (*line)[run..end].trim_space().len == 0 {
			state.fence = 0
			state.fence_length = 0
			state.fence_language = .plain
			return []SyntaxSpan{}
		}
		if state.fence_language == .plain { return []SyntaxSpan{} }
		if state.fence_language == .python { return python_line(line, line_start, mut fence, mut quoted_ranges, mut tokens) }
		if state.fence_language in [.c, .cpp] {
			return c_line(line, line_start, state.fence_language == .cpp, mut fence, mut block_comments,
				mut quoted_ranges, mut tokens)
		}
		if state.fence_language == .shell {
			return bash_line(line, line_start, 1, mut fence, mut quoted_ranges, mut tokens)
		}
		if state.fence_language == .yaml { return yaml_line(line, line_start, mut fence, mut quoted_ranges, mut tokens) }
		if state.fence_language == .css {
			return css_line(line, line_start, mut fence, mut block_comments, mut quoted_ranges, mut tokens)
		}
		if state.fence_language == .diff { return diff_line(line, mut tokens) }
		if state.fence_language == .golang {
			return go_line(line, line_start, mut fence, mut block_comments, mut quoted_ranges, mut tokens)
		}
		if state.fence_language in [.javascript, .typescript, .tsx] {
			return js_line(line, line_start, state.fence_language != .javascript, state.fence_language != .typescript,
				mut fence, mut block_comments,
				mut quoted_ranges, mut tokens)
		}
		return highlight_line(line, line_start, state.fence_language, mut fence, mut block_comments, mut quoted_ranges,
			mut tokens)
	}
	mut indent := at
	for indent < end && (*line)[indent] == ` ` { indent++ }
	if indent == end {
		state.markdown_blank = true
		state.markdown_paragraph_rows = 0
		return []SyntaxSpan{}
	}
	blank_before := state.markdown_blank
	state.markdown_blank = false
	width := indent - at
	if width >= 4 && !state.markdown_list && state.markdown_paragraph_rows == 0 {
		// An indented code block.
		return []SyntaxSpan{}
	}
	marker := (*line)[indent]
	if width < 4 && (marker == `\`` || marker == `~`) {
		mut run := indent
		for run < end && (*line)[run] == marker { run++ }
		info := (*line)[run..end].trim_space()
		if run - indent >= 3 && !(marker == `\`` && info.contains('`')) {
			state.fence = marker
			state.fence_length = run - indent
			state.fence_language = fence_language(info)
			state.markdown_paragraph_rows = 0
			fence = LineSyntaxState{}
			return []SyntaxSpan{}
		}
	}
	if width < 4 {
		mut hashes := indent
		for hashes < end && (*line)[hashes] == `#` { hashes++ }
		level := hashes - indent
		if level >= 1 && level <= 6 && (hashes == end || (*line)[hashes] in [` `, `\t`]) {
			state.markdown_paragraph_rows = 0
			markdown_inline(line, hashes, end, mut tokens)
			return [SyntaxSpan{ start: indent, end: end, kind: .title }]
		}
		// A setext underline turns the paragraph above into a heading.
		if state.markdown_paragraph_rows > 0 && marker in [`=`, `-`] && markdown_underline(line, indent, end, marker) {
			state.markdown_setext_rows = state.markdown_paragraph_rows
			state.markdown_paragraph_rows = 0
			return [SyntaxSpan{ start: indent, end: end, kind: .title }]
		}
		if markdown_thematic_break(line, indent, end) {
			state.markdown_paragraph_rows = 0
			return [SyntaxSpan{ start: indent, end: end, kind: .title }]
		}
	}
	mut content := indent
	if width < 4 || state.markdown_list {
		item := markdown_list_marker(line, indent, end)
		if item > indent {
			state.markdown_list = true
			state.markdown_paragraph_rows = 0
			mut marker_end := item
			for marker_end > indent && (*line)[marker_end - 1] in [` `, `\t`] { marker_end-- }
			tokens << SyntaxSpan{ start: indent, end: marker_end, kind: .markup_punctuation }
			content = item
			// A task list marker is plain.
			if content + 3 <= end && (*line)[content] == `[` && (*line)[content + 2] == `]`
				&& (*line)[content + 1] in [` `, `x`, `X`] && (content + 3 == end || (*line)[content + 3] in [` `, `\t`]) {
				content += 3
			}
			markdown_inline(line, content, end, mut tokens)
			return []SyntaxSpan{}
		}
	}
	if width == 0 && blank_before { state.markdown_list = false }
	if width < 4 && state.markdown_paragraph_rows == 0 && marker == `[` {
		if definition := markdown_link_definition(line, indent, end) {
			tokens << SyntaxSpan{ start: indent, end: definition.start, kind: .link_text }
			tokens << SyntaxSpan{ start: definition.start, end: definition.end, kind: .link_uri }
			if definition.end < end { tokens << SyntaxSpan{ start: definition.end, end: end, kind: .link_text } }
			return []SyntaxSpan{}
		}
	}
	state.markdown_paragraph_rows++
	markdown_inline(line, content, end, mut tokens)
	return []SyntaxSpan{}
}

// fence_language maps a code fence's info string to a highlighted language.
fn fence_language(info string) SourceLanguage {
	mut name := info.clone()
	for i in 0 .. info.len {
		if info[i] in [` `, `\t`, `{`, `,`] {
			name = info[..i]
			break
		}
	}
	return match name.to_lower() {
		'rust', 'rs' { .rust }
		'json' { .json }
		'jsonc' { .jsonc }
		'c', 'h' { .c }
		'cpp', 'c++', 'cc', 'cxx', 'hpp' { .cpp }
		'v', 'vlang' { .vlang }
		'python', 'py' { .python }
		'javascript', 'js', 'jsx' { .javascript }
		'typescript', 'ts' { .typescript }
		'tsx' { .tsx }
		'go', 'golang' { .golang }
		'sh', 'bash', 'shell', 'zsh' { .shell }
		'yaml', 'yml' { .yaml }
		'css' { .css }
		'diff', 'patch' { .diff }
		else { .plain }
	}
}

fn markdown_underline(line &string, start int, end int, marker u8) bool {
	mut at := start
	for at < end && (*line)[at] == marker { at++ }
	return (*line)[at..end].trim_space().len == 0
}

fn markdown_thematic_break(line &string, start int, end int) bool {
	marker := (*line)[start]
	if marker !in [`-`, `*`, `_`] { return false }
	mut count := 0
	for at in start .. end {
		ch := (*line)[at]
		if ch == marker {
			count++
		} else if ch != ` ` && ch != `\t` {
			return false
		}
	}
	return count >= 3
}

// markdown_list_marker returns where a list item's content starts, or start.
fn markdown_list_marker(line &string, start int, end int) int {
	mut at := start
	ch := (*line)[at]
	if ch in [`-`, `+`, `*`] {
		at++
	} else {
		for at < end && at - start < 9 && decimal_digit((*line)[at]) { at++ }
		if at == start || at == end || (*line)[at] !in [`.`, `)`] { return start }
		at++
	}
	if at == end { return at }
	if (*line)[at] !in [` `, `\t`] { return start }
	for at < end && (*line)[at] in [` `, `\t`] { at++ }
	return at
}

// markdown_link_definition finds the destination of `[label]: destination`.
fn markdown_link_definition(line &string, start int, end int) ?SelectionRange {
	unprotected := []bool{len: end}
	close := markdown_bracket_end(line, start, end, &unprotected) or { return none }
	if close == start + 1 || close + 1 >= end || (*line)[close + 1] != `:` { return none }
	mut at := close + 2
	for at < end && (*line)[at] in [` `, `\t`] { at++ }
	if at == end { return none }
	destination := at
	if (*line)[at] == `<` {
		for at < end && (*line)[at] != `>` { at++ }
		if at == end { return none }
		at++
	} else {
		for at < end && (*line)[at] !in [` `, `\t`] { at++ }
	}
	return SelectionRange{ start: destination, end: at }
}

fn markdown_escaped(line &string, at int, start int) bool {
	mut backslashes := 0
	for index := at - 1; index >= start && (*line)[index] == `\\`; index-- { backslashes++ }
	return backslashes % 2 == 1
}

// markdown_bracket_end returns the `]` that closes the `[` at start.
fn markdown_bracket_end(line &string, start int, end int, protected &[]bool) ?int {
	mut depth := 0
	for at in start .. end {
		if (*protected)[at] || markdown_escaped(line, at, start) { continue }
		ch := (*line)[at]
		if ch == `[` {
			depth++
		} else if ch == `]` {
			depth--
			if depth == 0 { return at }
		}
	}
	return none
}

fn markdown_punctuation(ch u8) bool {
	return ch in [`!`, `"`, `#`, `$`, `%`, `&`, `'`, `(`, `)`, `*`, `+`, `,`, `-`, `.`, `/`, `:`, `;`, `<`, `=`,
		`>`, `?`, `@`, `[`, `\\`, `]`, `^`, `_`, `\``, `{`, `|`, `}`, `~`]
}

fn markdown_space(ch u8) bool {
	return ch in [` `, `\t`, 0]
}

// markdown_inline colors a line's inline content between start and end, as
// Zed's Markdown-inline query does.
fn markdown_inline(line &string, start int, end int, mut tokens []SyntaxSpan) {
	if start >= end { return }
	mut protected := []bool{len: end}
	mut nodes := []MarkdownNode{}
	// Code spans and autolinks bind before links and emphasis.
	mut at := start
	for at < end {
		ch := (*line)[at]
		if ch == `\`` && !markdown_escaped(line, at, start) {
			mut run := at
			for run < end && (*line)[run] == `\`` { run++ }
			length := run - at
			mut search := run
			mut close := -1
			for search < end {
				if (*line)[search] == `\`` {
					mut other := search
					for other < end && (*line)[other] == `\`` { other++ }
					if other - search == length {
						close = search
						break
					}
					search = other
				} else {
					search++
				}
			}
			if close < 0 {
				at = run
				continue
			}
			nodes << MarkdownNode{ start: at, end: close + length, kind: .text_literal }
			for index in at .. close + length { protected[index] = true }
			at = close + length
			continue
		}
		if ch == `<` && !markdown_escaped(line, at, start) {
			if close := markdown_autolink_end(line, at, end) {
				nodes << MarkdownNode{ start: at, end: close, kind: .link_uri }
				for index in at .. close { protected[index] = true }
				at = close
				continue
			}
		}
		at++
	}
	// Links, images and reference links.
	at = start
	for at < end {
		ch := (*line)[at]
		if protected[at] || ch != `[` || markdown_escaped(line, at, start) {
			at++
			continue
		}
		close := markdown_bracket_end(line, at, end, &protected) or {
			at++
			continue
		}
		node_start := if at > start && (*line)[at - 1] == `!` && !protected[at - 1] { at - 1 } else { at }
		after := close + 1
		if after < end && (*line)[after] == `(` {
			if link := markdown_inline_link(line, after, end, &protected) {
				nodes << MarkdownNode{ start: node_start, end: link.end, kind: .link_text }
				nodes << MarkdownNode{ start: after, end: after + 1, kind: .link_uri }
				nodes << MarkdownNode{ start: link.end - 1, end: link.end, kind: .link_uri }
				if link.destination.end > link.destination.start {
					nodes << MarkdownNode{ start: link.destination.start, end: link.destination.end, kind: .link_uri }
				}
				for index in after .. link.end { protected[index] = true }
				at = link.end
				continue
			}
		}
		if after < end && (*line)[after] == `[` {
			if label_end := markdown_bracket_end(line, after, end, &protected) {
				nodes << MarkdownNode{ start: node_start, end: label_end + 1, kind: .link_text }
				at = label_end + 1
				continue
			}
		}
		if close > at + 1 {
			nodes << MarkdownNode{ start: node_start, end: close + 1, kind: .link_text }
		}
		at = close + 1
	}
	markdown_emphasis(line, start, end, &protected, mut nodes)
	// Outer nodes first, so the innermost node colors each byte.
	nodes.sort_with_compare(fn (a &MarkdownNode, b &MarkdownNode) int {
		length_a := a.end - a.start
		length_b := b.end - b.start
		if length_a != length_b { return if length_a > length_b { -1 } else { 1 } }
		return if a.start < b.start { -1 } else if a.start > b.start { 1 } else { 0 }
	})
	if nodes.len == 0 { return }
	mut kinds := []SyntaxKind{len: end - start, init: SyntaxKind.plain}
	for node in nodes {
		for index in node.start .. node.end { kinds[index - start] = node.kind }
	}
	mut run := 0
	for run < kinds.len {
		kind := kinds[run]
		mut next := run + 1
		for next < kinds.len && kinds[next] == kind { next++ }
		if kind != .plain { tokens << SyntaxSpan{ start: start + run, end: start + next, kind: kind } }
		run = next
	}
}

struct MarkdownInlineLink {
	end         int
	destination SelectionRange
}

// markdown_inline_link parses `(destination "title")` from its `(`.
fn markdown_inline_link(line &string, open int, end int, protected &[]bool) ?MarkdownInlineLink {
	mut at := open + 1
	for at < end && (*line)[at] in [` `, `\t`] { at++ }
	destination_start := at
	mut destination_end := at
	if at < end && (*line)[at] == `<` {
		for at < end && (*line)[at] != `>` && (*line)[at] != `\n` { at++ }
		if at == end { return none }
		at++
		destination_end = at
	} else {
		mut depth := 0
		for at < end {
			ch := (*line)[at]
			if ch in [` `, `\t`] { break }
			if !markdown_escaped(line, at, open) {
				if ch == `(` {
					depth++
				} else if ch == `)` {
					if depth == 0 { break }
					depth--
				}
			}
			at++
		}
		destination_end = at
	}
	for at < end && (*line)[at] in [` `, `\t`] { at++ }
	if at < end && (*line)[at] in [`"`, `'`, `(`] {
		quote := if (*line)[at] == `(` { `)` } else { (*line)[at] }
		at++
		for at < end && ((*line)[at] != quote || markdown_escaped(line, at, open)) { at++ }
		if at == end { return none }
		at++
		for at < end && (*line)[at] in [` `, `\t`] { at++ }
	}
	if at >= end || (*line)[at] != `)` || (*protected)[at] { return none }
	return MarkdownInlineLink{
		end: at + 1
		destination: SelectionRange{ start: destination_start, end: destination_end }
	}
}

// markdown_autolink_end returns the end of `<scheme:...>` or `<user@host>`.
fn markdown_autolink_end(line &string, open int, end int) ?int {
	body := open + 1
	mut close := -1
	for index in body .. end {
		ch := (*line)[index]
		if ch == `>` {
			close = index
			break
		}
		if ch in [` `, `\t`, `<`] { return none }
	}
	if close <= body { return none }
	// A URI: a scheme of 2 to 32 characters, then a colon.
	mut scheme := body
	if (*line)[scheme].is_letter() {
		scheme++
		for scheme < close && ((*line)[scheme].is_letter() || (*line)[scheme].is_digit()
			|| (*line)[scheme] in [`+`, `.`, `-`]) {
			scheme++
		}
		if scheme < close && (*line)[scheme] == `:` && scheme - body >= 2 && scheme - body <= 32 { return close + 1 }
	}
	// An email address.
	mut at_sign := -1
	for index in body .. close {
		if (*line)[index] == `\\` { return none }
		if (*line)[index] == `@` && at_sign < 0 { at_sign = index }
	}
	if at_sign <= body || at_sign == close - 1 { return none }
	return close + 1
}

// markdown_emphasis matches `*` and `_` delimiter runs with CommonMark's
// rules, as tree-sitter-markdown-inline does.
fn markdown_emphasis(line &string, start int, end int, protected &[]bool, mut nodes []MarkdownNode) {
	mut delimiters := []MarkdownDelimiter{}
	mut at := start
	for at < end {
		ch := (*line)[at]
		if (*protected)[at] || (ch != `*` && ch != `_`) || markdown_escaped(line, at, start) {
			at++
			continue
		}
		mut run := at
		for run < end && (*line)[run] == ch && !(*protected)[run] { run++ }
		before := if at > start { (*line)[at - 1] } else { u8(0) }
		after := if run < end { (*line)[run] } else { u8(0) }
		left := !markdown_space(after) && (!markdown_punctuation(after) || markdown_space(before)
			|| markdown_punctuation(before))
		right := !markdown_space(before) && (!markdown_punctuation(before) || markdown_space(after)
			|| markdown_punctuation(after))
		can_open := if ch == `*` { left } else { left && (!right || markdown_punctuation(before)) }
		can_close := if ch == `*` { right } else { right && (!left || markdown_punctuation(after)) }
		delimiters << MarkdownDelimiter{
			pos: at
			length: run - at
			ch: ch
			can_open: can_open
			can_close: can_close
			count: run - at
		}
		at = run
	}
	for closer in 0 .. delimiters.len {
		if !delimiters[closer].can_close { continue }
		for delimiters[closer].count > 0 {
			mut opener := -1
			for index := closer - 1; index >= 0; index-- {
				candidate := delimiters[index]
				if candidate.ch != delimiters[closer].ch || !candidate.can_open || candidate.count == 0 { continue }
				// The rule of three for runs that can both open and close.
				if (candidate.can_close || delimiters[closer].can_open)
					&& (candidate.length + delimiters[closer].length) % 3 == 0
					&& !(candidate.length % 3 == 0 && delimiters[closer].length % 3 == 0) {
					continue
				}
				opener = index
				break
			}
			if opener < 0 { break }
			used := if delimiters[opener].count >= 2 && delimiters[closer].count >= 2 { 2 } else { 1 }
			node_start := delimiters[opener].pos + delimiters[opener].count - used
			node_end := delimiters[closer].pos + delimiters[closer].used + used
			nodes << MarkdownNode{ start: node_start, end: node_end, kind: if used == 2 { SyntaxKind.strong } else { SyntaxKind.emphasis } }
			delimiters[opener].count -= used
			delimiters[closer].count -= used
			delimiters[closer].used += used
			for index in opener + 1 .. closer { delimiters[index].count = 0 }
		}
	}
}
