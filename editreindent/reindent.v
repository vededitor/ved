// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/edit_session/reindent.rs.
module editreindent

pub enum IndentKind { spaces tabs }

pub struct IndentDelta implements Copy {
pub:
	kind IndentKind
	count i64
}

pub fn (delta &IndentDelta) character() rune { return if delta.kind == .tabs { `\t` } else { ` ` } }
pub fn (delta &IndentDelta) len() i64 { return delta.count }

// Typed value adapter for language::LineIndent. No native buffer is retained.
pub struct LineIndent implements Copy {
pub:
	tabs u32
	spaces u32
	line_blank bool
}
pub struct IndentPair implements Copy {
pub:
	buffer LineIndent
	query LineIndent
}

pub fn compute_indent_delta(buffer_indent LineIndent, query_indent LineIndent) IndentDelta {
	if buffer_indent.tabs > 0 {
		return IndentDelta{kind: .tabs, count: i64(buffer_indent.tabs) - i64(query_indent.tabs)}
	}
	return IndentDelta{kind: .spaces, count: i64(buffer_indent.spaces) - i64(query_indent.spaces)}
}

// Consumes the pairs just as IntoIterator consumes its source collection.
// Blank lines do not vote; inconsistent remaining lines use the first delta.
pub fn compute_rest_indent_delta(first_line_delta IndentDelta, indent_pairs []IndentPair) IndentDelta {
	mut rest_delta := ?IndentDelta(none)
	for pair in indent_pairs {
		if pair.buffer.line_blank || pair.query.line_blank { continue }
		delta := compute_indent_delta(pair.buffer, pair.query)
		if existing := rest_delta {
			if existing != delta { return first_line_delta }
		} else { rest_delta = delta }
	}
	return rest_delta or { first_line_delta }
}

// The streaming adapter owns its incomplete leading whitespace. Non-whitespace
// content can be emitted immediately, even before a trailing newline arrives.
pub struct Reindenter implements Owned {
	first_line_delta IndentDelta
	rest_delta IndentDelta
mut:
	buffer string
	in_leading_whitespace bool = true
	on_first_line bool = true
}

pub fn with_deltas(first_line_delta IndentDelta, rest_delta IndentDelta) Reindenter {
	return Reindenter{first_line_delta: first_line_delta, rest_delta: rest_delta}
}

pub fn (mut reindenter Reindenter) push(chunk &string) string {
	reindenter.buffer += *chunk
	return reindenter.drain(false)
}

pub fn (mut reindenter Reindenter) finish() string { return reindenter.drain(true) }

fn (mut reindenter Reindenter) drain(is_final bool) string {
	mut indented := ''
	mut start := 0
	for {
		mut line_end := start
		for line_end < reindenter.buffer.len && reindenter.buffer[line_end] != `\n` { line_end++ }
		pending := line_end == reindenter.buffer.len
		delta := if reindenter.on_first_line { reindenter.first_line_delta } else { reindenter.rest_delta }
		if reindenter.in_leading_whitespace {
			mut whitespace_end := start
			for whitespace_end < line_end && reindenter.buffer[whitespace_end] == u8(delta.character()) { whitespace_end++ }
			if whitespace_end < line_end {
				// A non-whitespace byte ends the indentation; clamp outdents at zero.
				length := i64(whitespace_end - start) + delta.len()
				if length > 0 { indented += if delta.kind == .tabs { '\t'.repeat(int(length)) } else { ' '.repeat(int(length)) } }
				indented += reindenter.buffer[whitespace_end..line_end]
				reindenter.in_leading_whitespace = false
			} else if pending && !is_final {
				// Incomplete leading whitespace is retained for the next chunk.
				break
			} else {
				// Entirely whitespace lines are emitted without changing indentation.
				indented += reindenter.buffer[start..line_end]
			}
		} else { indented += reindenter.buffer[start..line_end] }
		if pending { start = line_end; break }
		reindenter.in_leading_whitespace = true
		reindenter.on_first_line = false
		indented += '\n'
		start = line_end + 1
	}
	reindenter.buffer = reindenter.buffer[start..].clone()
	if is_final {
		indented += reindenter.buffer
		reindenter.buffer = ''
	}
	return indented
}
