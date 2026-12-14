// SPDX-License-Identifier: GPL-3.0-or-later
// YAML highlighting that follows Zed's YAML highlight query.
module editorapp

const yaml_booleans = ['true', 'false', 'True', 'False', 'TRUE', 'FALSE']

const yaml_nulls = ['null', 'Null', 'NULL', '~']

// yaml_line returns a YAML line's lexical spans and appends its color tokens.
fn yaml_line(line &string, line_start int, mut state LineSyntaxState, mut quoted_ranges []QuotedRange,
	mut tokens []SyntaxSpan) []SyntaxSpan {
	mut spans := []SyntaxSpan{}
	mut end := line.len
	for end > 0 && ((*line)[end - 1] == `\r` || (*line)[end - 1] == `\n`) { end-- }
	mut indent := 0
	for indent < end && (*line)[indent] == ` ` { indent++ }
	// A block scalar continues while its lines are indented past its parent.
	if state.yaml_block >= 0 {
		if indent == end || indent > state.yaml_block {
			if indent < end { spans << SyntaxSpan{ start: indent, end: end, kind: .string_literal } }
			return spans
		}
		state.yaml_block = -1
	}
	// A quoted scalar continues across lines.
	mut at := indent
	if state.yaml_quote != 0 {
		at = yaml_quoted(line, line_start, 0, end, mut state, mut spans, mut tokens, mut quoted_ranges)
	}
	if at == indent && end - indent >= 3 && (bytes_at(line, indent, &yaml_document_start)
		|| bytes_at(line, indent, &yaml_document_end)) && (indent + 3 == end || (*line)[indent + 3] == ` `) {
		tokens << SyntaxSpan{ start: indent, end: indent + 3, kind: .punctuation_special }
		at = indent + 3
	}
	mut flow := state.yaml_flow
	for at < end {
		ch := (*line)[at]
		if ch == ` ` || ch == `\t` {
			at++
			continue
		}
		start := at
		if ch == `#` && (at == 0 || (*line)[at - 1] in [` `, `\t`]) {
			spans << SyntaxSpan{ start: at, end: end, kind: .comment }
			break
		}
		next := if at + 1 < end { (*line)[at + 1] } else { u8(0) }
		if (ch == `-` || ch == `?`) && (next == ` ` || next == 0) {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if ch == `:` && (next == ` ` || next == 0 || (flow > 0 && next in [`,`, `]`, `}`])) {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if ch in [`[`, `{`] {
			flow++
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if ch in [`]`, `}`] {
			if flow > 0 { flow-- }
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if ch == `,` && flow > 0 {
			tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
			at++
			continue
		}
		if ch == `&` || ch == `*` {
			// Anchors and aliases.
			mut name_end := at + 1
			for name_end < end && (*line)[name_end] !in [` `, `\t`, `,`, `]`, `}`] { name_end++ }
			if name_end > at + 1 {
				tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation_special }
				tokens << SyntaxSpan{ start: at + 1, end: name_end, kind: .type_name }
				at = name_end
				continue
			}
		}
		if ch == `!` {
			mut tag_end := at + 1
			for tag_end < end && (*line)[tag_end] !in [` `, `\t`, `,`, `]`, `}`] { tag_end++ }
			tokens << SyntaxSpan{ start: at, end: tag_end, kind: .type_name }
			at = tag_end
			continue
		}
		if (ch == `|` || ch == `>`) && flow == 0 {
			// A block scalar header such as `|-` or `>2`.
			mut header_end := at + 1
			for header_end < end && ((*line)[header_end] in [`-`, `+`] || decimal_digit((*line)[header_end])) { header_end++ }
			rest := yaml_skip(line, header_end, end)
			if rest == end || (*line)[rest] == `#` {
				tokens << SyntaxSpan{ start: at, end: at + 1, kind: .punctuation }
				state.yaml_block = indent
				at = header_end
				continue
			}
		}
		if ch == `"` || ch == `'` {
			state.yaml_quote = ch
			state.yaml_string_start = line_start + at
			before := spans.len
			token_count := tokens.len
			at = yaml_quoted(line, line_start, at + 1, end, mut state, mut spans, mut tokens, mut quoted_ranges)
			if spans.len > before {
				// The quoted span starts at its opening quote.
				last := spans.pop()
				spans << SyntaxSpan{ start: start, end: last.end, kind: .string_literal }
			}
			if yaml_is_key(line, at, end, flow) {
				tokens.trim(token_count)
				tokens << SyntaxSpan{ start: start, end: at, kind: .property }
			}
			continue
		}
		// A plain scalar runs to a `: `, ` #`, or a flow indicator.
		mut scalar_end := at
		for scalar_end < end {
			c := (*line)[scalar_end]
			if c == `:` && (scalar_end + 1 == end || (*line)[scalar_end + 1] in [` `, `\t`]
				|| (flow > 0 && (*line)[scalar_end + 1] in [`,`, `]`, `}`])) {
				break
			}
			if c == `#` && (*line)[scalar_end - 1] in [` `, `\t`] { break }
			if flow > 0 && c in [`,`, `]`, `}`, `[`, `{`] { break }
			scalar_end++
		}
		mut value_end := scalar_end
		for value_end > at && (*line)[value_end - 1] in [` `, `\t`] { value_end-- }
		if yaml_is_key(line, scalar_end, end, flow) {
			tokens << SyntaxSpan{ start: at, end: value_end, kind: .property }
		} else {
			spans << SyntaxSpan{ start: at, end: value_end, kind: yaml_scalar_kind(line, at, value_end) }
		}
		at = scalar_end
	}
	state.yaml_flow = flow
	return spans
}

const yaml_document_start = '---'
const yaml_document_end = '...'

fn yaml_skip(line &string, at int, end int) int {
	mut next := at
	for next < end && (*line)[next] in [` `, `\t`] { next++ }
	return next
}

// yaml_is_key reports whether a scalar ending at `at` is a mapping key.
fn yaml_is_key(line &string, at int, end int, flow int) bool {
	next := yaml_skip(line, at, end)
	if next >= end || (*line)[next] != `:` { return false }
	return next + 1 == end || (*line)[next + 1] in [` `, `\t`] || (flow > 0 && (*line)[next + 1] in [`,`, `]`, `}`])
}

fn yaml_scalar_kind(line &string, start int, end int) SyntaxKind {
	if word_in(line, start, end, yaml_booleans) { return .number }
	if word_in(line, start, end, yaml_nulls) { return .constant }
	mut at := start
	if at < end && (*line)[at] in [`-`, `+`] { at++ }
	if at < end && (*line)[at] == `.` && end - at == 4 { return .number }
	if at + 1 < end && (*line)[at] == `0` && (*line)[at + 1] in [`x`, `o`] {
		for index in at + 2 .. end {
			if !(*line)[index].is_hex_digit() { return .string_literal }
		}
		return if end > at + 2 { SyntaxKind.number } else { SyntaxKind.string_literal }
	}
	mut digits := false
	mut dot := false
	for index in at .. end {
		ch := (*line)[index]
		if decimal_digit(ch) {
			digits = true
		} else if ch == `.` && !dot {
			dot = true
		} else if ch in [`e`, `E`] && digits && index + 1 < end {
			continue
		} else if ch in [`+`, `-`] && index > at && (*line)[index - 1] in [`e`, `E`] {
			continue
		} else {
			return .string_literal
		}
	}
	return if digits { SyntaxKind.number } else { SyntaxKind.string_literal }
}

fn yaml_quoted(line &string, line_start int, from int, end int, mut state LineSyntaxState, mut spans []SyntaxSpan,
	mut tokens []SyntaxSpan, mut quoted_ranges []QuotedRange) int {
	quote := state.yaml_quote
	mut at := from
	for at < end {
		ch := (*line)[at]
		if quote == `"` && ch == `\\` && at + 1 < end {
			tokens << SyntaxSpan{ start: at, end: imin(at + 2, end), kind: .string_escape }
			at += 2
			continue
		}
		if quote == `'` && ch == `'` && at + 1 < end && (*line)[at + 1] == `'` {
			// A doubled quote is Zed's escape sequence in single quotes.
			tokens << SyntaxSpan{ start: at, end: at + 2, kind: .string_escape }
			at += 2
			continue
		}
		at++
		if ch == quote {
			state.yaml_quote = 0
			quoted_ranges << QuotedRange{
				start: state.yaml_string_start
				end: line_start + at
				content: SelectionRange{ start: state.yaml_string_start + 1, end: line_start + at - 1 }
			}
			break
		}
	}
	spans << SyntaxSpan{ start: from, end: at, kind: .string_literal }
	return at
}
