// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/snippet/src/snippet.rs.
module snippetcore

pub struct Range implements Copy {
pub:
	start i64
	end i64
}

pub struct TabStop implements IClone {
pub mut:
	ranges []Range
	choices ?[]string
}

pub struct Snippet implements IClone {
pub:
	text string
	tabstops []TabStop
}

struct ParseState {
mut:
	text string
	tabstops map[u64]TabStop
}

// The source is borrowed for the parse; the returned text, ranges and choices
// are independent owners. Internal offsets stand in for borrowed Rust suffixes.
pub fn parse(source &string) !Snippet {
	mut state := ParseState{}
	parse_snippet(source, 0, false, mut state) or {
		return error('failed to parse snippet: ${err.msg()}')
	}
	mut indices := state.tabstops.keys()
	indices.sort()
	mut tabstops := []TabStop{}
	for index in indices {
		if index != 0 { tabstops << state.tabstops[index].clone() }
	}
	if 0 in state.tabstops {
		tabstops << state.tabstops[u64(0)].clone()
	} else {
		end_range := Range{start: i64(state.text.len), end: i64(state.text.len)}
		if tabstops.len == 0 || tabstops.last().ranges != [end_range]
			|| tabstops.last().choices != none {
			tabstops << TabStop{ranges: [end_range]}
		}
	}
	return Snippet{text: state.text.clone(), tabstops: tabstops}
}

fn parse_snippet(source &string, start int, nested bool, mut state ParseState) !int {
	mut position := start
	for position < source.len {
		match (*source)[position] {
			`$` { position = parse_tabstop(source, position + 1, mut state)! }
			`\\` {
				// LSP snippet escapes only $, backslash and } outside a choice.
				position++
				if position < source.len && (*source)[position] in [`$`, `\\`, `}`] {
					state.text += (*source)[position..position + 1]
					position++
				} else { state.text += '\\' }
			}
			`}` {
				if nested { return position }
				state.text += '}'
				position++
			}
			else {
				mut end := position
				for end < source.len && (*source)[end] !in [`}`, `$`, `\\`] { end++ }
				state.text += (*source)[position..end]
				position = end
			}
		}
	}
	return position
}

fn parse_tabstop(source &string, start int, mut state ParseState) !int {
	tabstop_start := state.text.len
	mut position := start
	mut index := u64(0)
	mut choices := ?[]string(none)
	if position < source.len && (*source)[position] == `{` {
		parsed, after_integer := parse_int(source, position + 1)!
		index = parsed
		position = after_integer
		if position < source.len && (*source)[position] == `|` {
			after_choices, values := parse_choices(source, position + 1, mut state)!
			position = after_choices
			choices = values
		}
		if position < source.len && (*source)[position] == `:` {
			position = parse_snippet(source, position + 1, true, mut state)!
		}
		if position >= source.len || (*source)[position] != `}` {
			return error('expected a closing brace')
		}
		position++
	} else {
		parsed, after_integer := parse_int(source, position)!
		index = parsed
		position = after_integer
	}
	if index !in state.tabstops { state.tabstops[index] = TabStop{choices: choices} }
	state.tabstops[index].ranges << Range{start: i64(tabstop_start), end: i64(state.text.len)}
	return position
}

fn parse_int(source &string, start int) !(u64, int) {
	mut position := start
	mut value := u64(0)
	for position < source.len && (*source)[position] >= `0` && (*source)[position] <= `9` {
		digit := u64((*source)[position] - `0`)
		if value > (u64(0xffffffffffffffff) - digit) / 10 {
			return error('number too large to fit in target type')
		}
		value = value * 10 + digit
		position++
	}
	if position == start { return error('expected an integer') }
	return value, position
}

fn parse_choices(source &string, start int, mut state ParseState) !(int, []string) {
	mut position := start
	mut found_default_choice := false
	mut current_choice := ''
	mut choices := []string{}
	for position < source.len {
		match (*source)[position] {
			`\\` {
				position++
				if position < source.len {
					// Rust chars consumes one complete UTF-8 scalar after a backslash.
					mut end := position + 1
					for end < source.len && (*source)[end] & 0xc0 == 0x80 { end++ }
					current_choice += (*source)[position..end]
					if !found_default_choice { state.text += (*source)[position..end] }
					position = end
				}
			}
			`,` {
				found_default_choice = true
				position++
				choices << current_choice.clone()
				current_choice = ''
			}
			`|` {
				position++
				choices << current_choice.clone()
				return position, choices
			}
			else {
				mut end := position
				for end < source.len && (*source)[end] !in [`,`, `|`, `\\`] { end++ }
				if end == source.len {
					return error("Placeholder choice doesn't contain closing pipe-character '|'")
				}
				if !found_default_choice { state.text += (*source)[position..end] }
				current_choice += (*source)[position..end]
				position = end
			}
		}
	}
	return position, choices
}
