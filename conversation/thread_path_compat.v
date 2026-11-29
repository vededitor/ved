// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// PathWithPosition compatibility for crates/util/src/paths.rs:495-727.
// This is the same ordered, unanchored alternation as ROW_COL_CAPTURE_REGEX,
// followed by its rsplitn(3, ':') fallback. In particular the first `:(row)`
// branch permits trailing compiler diagnostics; the other branches end at
// the filename's trailing colons. A malformed numeric column must not turn
// arbitrary parenthesized filename text into a source position.
struct ThreadPathCapture {
	end    int
	row    string
	column string
}

struct ThreadParenthesizedPosition {
	end    int
	row    string
	column string
}

// Unicode 16 Decimal_Number ranges used by the pinned regex-syntax 0.8.11.
// Source: https://github.com/rust-lang/regex/blob/regex-syntax-0.8.11/regex-syntax/src/unicode_tables/perl_decimal.rs
// Blob: 18996c2bfcb0f42a105d29fdc6ddcc618135b4e0. Matching is Unicode-aware;
// converting a matched number to Rust's u32 still only accepts ASCII digits.
const thread_regex_decimal_ranges = [
	+u32(0x30),
	u32(0x39),
	u32(0x660),
	u32(0x669),
	u32(0x6f0),
	u32(0x6f9),
	u32(0x7c0),
	u32(0x7c9),
	u32(0x966),
	u32(0x96f),
	u32(0x9e6),
	u32(0x9ef),
	u32(0xa66),
	u32(0xa6f),
	u32(0xae6),
	u32(0xaef),
	u32(0xb66),
	u32(0xb6f),
	u32(0xbe6),
	u32(0xbef),
	u32(0xc66),
	u32(0xc6f),
	u32(0xce6),
	u32(0xcef),
	u32(0xd66),
	u32(0xd6f),
	u32(0xde6),
	u32(0xdef),
	u32(0xe50),
	u32(0xe59),
	u32(0xed0),
	u32(0xed9),
	u32(0xf20),
	u32(0xf29),
	u32(0x1040),
	u32(0x1049),
	u32(0x1090),
	u32(0x1099),
	u32(0x17e0),
	u32(0x17e9),
	u32(0x1810),
	u32(0x1819),
	u32(0x1946),
	u32(0x194f),
	u32(0x19d0),
	u32(0x19d9),
	u32(0x1a80),
	u32(0x1a89),
	u32(0x1a90),
	u32(0x1a99),
	u32(0x1b50),
	u32(0x1b59),
	u32(0x1bb0),
	u32(0x1bb9),
	u32(0x1c40),
	u32(0x1c49),
	u32(0x1c50),
	u32(0x1c59),
	u32(0xa620),
	u32(0xa629),
	u32(0xa8d0),
	u32(0xa8d9),
	u32(0xa900),
	u32(0xa909),
	u32(0xa9d0),
	u32(0xa9d9),
	u32(0xa9f0),
	u32(0xa9f9),
	u32(0xaa50),
	u32(0xaa59),
	u32(0xabf0),
	u32(0xabf9),
	u32(0xff10),
	u32(0xff19),
	u32(0x104a0),
	u32(0x104a9),
	u32(0x10d30),
	u32(0x10d39),
	u32(0x10d40),
	u32(0x10d49),
	u32(0x11066),
	u32(0x1106f),
	u32(0x110f0),
	u32(0x110f9),
	u32(0x11136),
	u32(0x1113f),
	u32(0x111d0),
	u32(0x111d9),
	u32(0x112f0),
	u32(0x112f9),
	u32(0x11450),
	u32(0x11459),
	u32(0x114d0),
	u32(0x114d9),
	u32(0x11650),
	u32(0x11659),
	u32(0x116c0),
	u32(0x116c9),
	u32(0x116d0),
	u32(0x116e3),
	u32(0x11730),
	u32(0x11739),
	u32(0x118e0),
	u32(0x118e9),
	u32(0x11950),
	u32(0x11959),
	u32(0x11bf0),
	u32(0x11bf9),
	u32(0x11c50),
	u32(0x11c59),
	u32(0x11d50),
	u32(0x11d59),
	u32(0x11da0),
	u32(0x11da9),
	u32(0x11f50),
	u32(0x11f59),
	u32(0x16130),
	u32(0x16139),
	u32(0x16a60),
	u32(0x16a69),
	u32(0x16ac0),
	u32(0x16ac9),
	u32(0x16b50),
	u32(0x16b59),
	u32(0x16d70),
	u32(0x16d79),
	u32(0x1ccf0),
	u32(0x1ccf9),
	u32(0x1d7ce),
	u32(0x1d7ff),
	u32(0x1e140),
	u32(0x1e149),
	u32(0x1e2f0),
	u32(0x1e2f9),
	u32(0x1e4f0),
	u32(0x1e4f9),
	u32(0x1e5f1),
	u32(0x1e5fa),
	u32(0x1e950),
	u32(0x1e959),
	u32(0x1fbf0),
	u32(0x1fbf9),
]

fn thread_regex_decimal(character rune) bool {
	for index := 0; index < thread_regex_decimal_ranges.len; index += 2 {
		if u32(character) >= thread_regex_decimal_ranges[index] && u32(character) <= thread_regex_decimal_ranges[index + 1] {
			return true
		}
	}
	return false
}

fn thread_decimal_end(text string, start int) int {
	mut end := start
	for character in text[start..].runes() {
		if !thread_regex_decimal(character) { break }
		end += character.str().len
	}
	return end
}

fn thread_only_colons(text string, start int) bool {
	for index := start; index < text.len; index++ { if text[index] != `:` { return false } }
	return true
}

fn thread_parenthesized_position(text string, start int) ?ThreadParenthesizedPosition {
	if start >= text.len || text[start] != `(` { return none }
	row_start := start + 1
	row_end := thread_decimal_end(text, row_start)
	if row_end == row_start { return none }
	mut end := row_end
	mut column := ''
	if end < text.len && text[end] in [`,`, `:`] {
		column_start := end + 1
		end = thread_decimal_end(text, column_start)
		if end == column_start { return none }
		column = text[column_start..end].clone()
	}
	if end >= text.len || text[end] != `)` { return none }
	return ThreadParenthesizedPosition{ end: end + 1, row: text[row_start..row_end].clone(), column: column }
}

fn thread_path_suffix_capture(filename string) ?ThreadPathCapture {
	for start := 0; start < filename.len; start++ {
		if filename[start] & 0xc0 == 0x80 { continue }
		mut open := start
		for open < filename.len && filename[open] != `(` { open++ }
		if open < filename.len && open > start {
			if position := thread_parenthesized_position(filename, open) {
				if open > start + 1 && filename[open - 1] == `:` {
					return ThreadPathCapture{ end: open - 1, row: position.row.clone(), column: position.column.clone() }
				}
				if thread_only_colons(filename, position.end) {
					return ThreadPathCapture{ end: open, row: position.row.clone(), column: position.column.clone() }
				}
			}
		}
		for prefix_end := start + 1; prefix_end < filename.len; prefix_end++ {
			if filename[prefix_end] != `:` { continue }
			mut row_start := prefix_end
			for row_start < filename.len && filename[row_start] == `:` { row_start++ }
			row_end := thread_decimal_end(filename, row_start)
			if row_end > row_start {
				if row_end < filename.len && filename[row_end] == `:` {
					column_start := row_end + 1
					column_end := thread_decimal_end(filename, column_start)
					if column_end > column_start && thread_only_colons(filename, column_end) {
						return ThreadPathCapture{ end: prefix_end, row: filename[row_start..row_end].clone(), column: filename[column_start..column_end].clone() }
					}
				}
				if thread_only_colons(filename, row_end) {
					return ThreadPathCapture{ end: prefix_end, row: filename[row_start..row_end].clone() }
				}
			}
			if row_start == filename.len { return ThreadPathCapture{ end: prefix_end } }
		}
	}
	return none
}

// Rust's unsigned FromStr accepts one leading + and otherwise no whitespace,
// with checked overflow. This also preserves fragment behavior (#L+2).
fn thread_parse_fragment_number(text string) ?u32 {
	value := if text.starts_with('+') { text[1..] } else { text }
	if value == '' { return none }
	mut number := u64(0)
	for byte in value {
		if byte < `0` || byte > `9` { return none }
		number = number * 10 + u64(byte - `0`)
		if number > u64(0xffffffff) { return none }
	}
	return u32(number)
}

fn thread_native_separator(byte u8) bool {
	$if windows {
		return byte in [`/`, `\\`]
	}
	return byte == `/`
}

fn thread_native_file_name(text string) ?string {
	mut end := text.len
	for end > 0 {
		for end > 0 && thread_native_separator(text[end - 1]) { end-- }
		if end == 0 { return none }
		mut start := end
		for start > 0 && !thread_native_separator(text[start - 1]) { start-- }
		part := text[start..end]
		if part == '.' {
			end = start
			continue
		}
		if part == '..' { return none }
		$if windows {
			if start == 0 && part.len >= 2 && part[0].is_letter() && part[1] == `:` {
				if part.len == 2 { return none }
				return part[2..].clone()
			}
		}
		return part.clone()
	}
	return none
}

fn thread_replace_file_name(input string, filename string, replacement string) string {
	index := input.last_index(filename) or { return input.clone() }
	return input[..index] + replacement
}

fn thread_parse_path_position(text string) PathWithPosition {
	trimmed := thread_trim(text.clone())
	filename := thread_native_file_name(trimmed.clone()) or { return PathWithPosition{ path: text.clone() } }
	if capture := thread_path_suffix_capture(filename.clone()) {
		return PathWithPosition{ path: thread_replace_file_name(trimmed, filename.clone(), filename[..capture.end].clone()), row: thread_parse_fragment_number(capture.row), column: thread_parse_fragment_number(capture.column) }
	}
	original_filename := thread_native_file_name(text.clone()) or { return PathWithPosition{ path: text.clone() } }
	mut indices := []int{}
	for index := original_filename.len - 1; index >= 0 && indices.len < 2; index-- {
		if original_filename[index] == `:` { indices << index }
	}
	indices.reverse_in_place()
	mut parts := []string{}
	mut start := 0
	for index in indices {
		parts << original_filename[start..index].clone()
		start = index + 1
	}
	parts << original_filename[start..].clone()
	if parts.len < 2 { return PathWithPosition{ path: text.clone() } }
	if row := thread_parse_fragment_number(parts[1]) {
		mut column := ?u32(none)
		if parts.len > 2 { column = thread_parse_fragment_number(parts[2]) }
		return PathWithPosition{ path: thread_replace_file_name(text.clone(), original_filename, parts[0].clone()), row: row, column: column }
	}
	return PathWithPosition{ path: text.clone() }
}

// A rooted Windows candidate must first be accepted as a bare MentionUri.
// Paths containing :// are URI-parsed instead; no rooted such spelling maps
// to the File or Selection variants retained by file_link_candidates.
fn thread_windows_file_link_is_path(path string) bool { return !path.contains('://') }
