// SPDX-License-Identifier: GPL-3.0-or-later
// Local dependency adapter for the selected source's adjacent reindent module.
module editsession

pub struct LineIndent {
pub:
	spaces     int
	tabs       int
	line_blank bool
}

pub struct IndentDelta {
pub:
	character u8 = ` `
	length    int
}

fn line_indent(line &string) LineIndent {
	mut spaces := 0
	mut tabs := 0
	for value in line.bytes() {
		if value == ` ` {
			spaces++
		} else if value == `\t` {
			tabs++
		} else {
			return LineIndent{ spaces: spaces, tabs: tabs, line_blank: false }
		}
	}
	return LineIndent{ spaces: spaces, tabs: tabs, line_blank: true }
}

pub fn compute_indent_delta(buffer LineIndent, query LineIndent) IndentDelta {
	return if buffer.tabs > 0 {
		IndentDelta{ character: `\t`, length: buffer.tabs - query.tabs }
	} else {
		IndentDelta{ character: ` `, length: buffer.spaces - query.spaces }
	}
}

pub struct IndentPair {
pub:
	buffer LineIndent
	query  LineIndent
}

pub fn compute_rest_indent_delta(fallback IndentDelta, pairs &[]IndentPair) IndentDelta {
	mut found := false
	mut delta := fallback
	for pair in pairs {
		if pair.buffer.line_blank || pair.query.line_blank { continue }
		next := compute_indent_delta(pair.buffer, pair.query)
		if !found {
			delta = next
			found = true
		} else if delta != next {
			return fallback
		}
	}
	return delta
}

pub struct Reindenter {
mut:
	first_line_delta      IndentDelta
	rest_delta            IndentDelta
	buffer                string
	in_leading_whitespace bool = true
	on_first_line         bool = true
}

pub fn new_reindenter(first IndentDelta, rest IndentDelta) Reindenter {
	return Reindenter{ first_line_delta: first, rest_delta: rest }
}

pub fn (mut value Reindenter) push(chunk &string) string {
	value.buffer += *chunk
	return value.drain(false)
}

pub fn (mut value Reindenter) finish() string { return value.drain(true) }

fn (mut value Reindenter) drain(final bool) string {
	mut output := ''
	mut start := 0
	for {
		mut end := start
		for end < value.buffer.len && value.buffer[end] != `\n` { end++ }
		pending := end == value.buffer.len
		line := value.buffer[start..end].clone()
		delta := if value.on_first_line { value.first_line_delta } else { value.rest_delta }
		if value.in_leading_whitespace {
			mut whitespace := 0
			for whitespace < line.len && line[whitespace] == delta.character { whitespace++ }
			if whitespace < line.len {
				length := if whitespace + delta.length < 0 { 0 } else { whitespace + delta.length }
				output += delta.character.ascii_str().repeat(length) + line[whitespace..]
				value.in_leading_whitespace = false
			} else if pending && !final {
				break
			} else {
				output += line
			}
		} else {
			output += line
		}
		if pending {
			start = end
			break
		}
		value.in_leading_whitespace = true
		value.on_first_line = false
		output += '\n'
		start = end + 1
	}
	value.buffer = value.buffer[start..].clone()
	if final {
		output += value.buffer
		value.buffer = ''
	}
	return output
}
