// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/markdown/src/path_range.rs.
module markdownparser

pub fn (position LineCol) str() string {
	if col := position.col { return 'L${position.line}:${col}' }
	return 'L${position.line}'
}

// Rust's decimal u32 parser accepts a leading plus and rejects overflow.
fn coordinate(text string) ?u32 {
	start := if text.starts_with('+') { 1 } else { 0 }
	if start == text.len { return none }
	mut value := u64(0)
	for i in start .. text.len {
		if !text[i].is_digit() { return none }
		value = value * 10 + (text[i] - `0`)
		if value > max_u32 { return none }
	}
	return u32(value)
}

pub fn parse_line_col(text &string) ?LineCol {
	if colon := text.index(':') {
		return LineCol{line: coordinate(text[..colon])?, col: coordinate(text[colon + 1..])?}
	}
	return LineCol{line: coordinate(text.clone())?}
}

fn parse_fragment(fragment string) ?LineColRange {
	// Be tolerant to the model omitting the "L" prefix, lowercasing it,
	// or including it more than once.
	cleaned := fragment.replace_each(['L', '', 'l', ''])
	mut start := ?LineCol(none)
	for component in cleaned.split('-') {
		position := parse_line_col(&component) or { continue }
		if first := start { return LineColRange{start: first, end: position} }
		start = position
	}
	first := start or { return none }
	return LineColRange{start: first, end: first}
}

// Note: We could try out this as an alternative, and see how it does on evals.
//
// The closest to a standard way of including a filename is this:
// ```rust filename="path/to/file.rs#42:43"
// ```
//
// or, alternatively,
// ```rust filename="path/to/file.rs" lines="42:43"
// ```
//
// Examples where it's used this way:
// - https://mdxjs.com/guides/syntax-highlighting/#syntax-highlighting-with-the-meta-field
// - https://docusaurus.io/docs/markdown-features/code-blocks
// - https://spec.commonmark.org/0.31.2/#example-143
pub fn path_with_range(text &string) PathWithRange {
	// Sometimes the model will include a language at the start,
	// e.g. "```rust zed/crates/markdown/src/markdown.rs#L1"
	// We just discard that.
	trimmed := trim_metadata_range(text, SourceRange{end: text.len})
	// Only the separator search ignores trailing whitespace.
	space := if trimmed.is_empty() { -1 } else { text[..trimmed.end].last_index_u8(` `) }
	start := if space >= 0 { space + 1 } else { trimmed.start }
	hash := text.last_index_u8(`#`)
	if hash >= start {
		return PathWithRange{
			path: shared_text(text[start..hash])
			range: parse_fragment(text[hash + 1..])
		}
	}
	return PathWithRange{path: shared_text(text[start..])}
}
