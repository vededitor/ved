// SPDX-License-Identifier: GPL-3.0-or-later
module acpmention

import encoding.utf8
import strconv

enum DecodePercentEscapes {
	yes
	no
}

pub fn (style PathStyle) has_root(path &string) bool {
	if style == .posix { return path.starts_with('/') }
	return path.starts_with('/') || path.starts_with('\\')
		|| (path.len >= 3 && (*path)[0].is_letter() && (*path)[1] == `:` && (*path)[2] in [
			`/`,
			`\\`,
		])
}

fn unsigned(text &string) !u32 {
	if text.len == 0 { return error('invalid unsigned integer') }
	mut start := 0
	if (*text)[0] == `+` { start = 1 }
	if start == text.len { return error('invalid unsigned integer') }
	for byte in (*text)[start..].bytes() {
		if !byte.is_digit() { return error('invalid unsigned integer') }
	}
	value := strconv.parse_uint(*text, 10, 32)!
	return u32(value)
}

pub fn parse_line_range(fragment &string) !LineRange {
	range := fragment.trim_string_left('L')
	mut first := range.clone()
	mut last := range.clone()
	if split := range.index(':') {
		first = range[..split]
		last = range[split + 1..]
	} else if split := range.index('-') {
		// Also handle L10-20 and L10-L20 spellings.
		first = range[..split]
		last = range[split + 1..].trim_string_left('L')
	}
	// A single number such as L1872 is a one-line inclusive range.
	start := unsigned(&first) or { return error('Parsing line range start: ${err}') }
	end := unsigned(&last) or { return error('Parsing line range end: ${err}') }
	if start == 0 || end == 0 { return error('Line numbers should be 1-based') }
	return LineRange{ start: start - 1, end: end - 1 }
}

fn strip_backticks(input &string) string {
	if input.len >= 2 && input.starts_with('`') && input.ends_with('`') {
		return (*input)[1..input.len - 1]
	}
	return input.clone()
}

// Return the bare absolute-path target, stripping optional agent backticks.
fn bare_path_target(input &string, style PathStyle) ?string {
	target := strip_backticks(input)
	if style.has_root(&target) && !target.contains('://') { return target }
	return none
}

fn split_path_fragment(input &string) (string, ?string) {
	if index := input.index('#') { return (*input)[..index], (*input)[index + 1..] }
	return input.clone(), none
}

fn parse_absolute_path(input &string) !MentionUri {
	path, fragment := split_path_fragment(input)
	return absolute_path_mention(&path, fragment)
}

// Normalize hyperlink spellings before parsing the absolute path.
fn parse_hyperlink_path(input &string, style PathStyle, escapes DecodePercentEscapes) !MentionUri {
	path, fragment := split_path_fragment(input)
	normalized := normalize_path_mention(&path, style, escapes)
	return absolute_path_mention(&normalized, fragment)
}

fn absolute_path_mention(input &string, fragment ?string) !MentionUri {
	if text := fragment {
		if range := parse_line_range(&text) {
			return MentionUri{ kind: .selection, path: input.clone(), has_path: true, line_range: range }
		}
	}
	// PathWithPosition::parse_str is an external utility. This local typed
	// equivalent recognizes its path:row[:column] spelling without splitting a
	// Windows drive prefix. Rows are checked; columns saturate at zero.
	mut path := input.clone()
	mut row := ?u32(none)
	mut column := ?u32(none)
	if last_colon := path.last_index(':') {
		tail := path[last_colon + 1..]
		if last_number := unsigned(&tail) {
			prefix := path[..last_colon]
			if earlier := prefix.last_index(':') {
				candidate := prefix[earlier + 1..]
				if earlier_number := unsigned(&candidate) {
					row = earlier_number
					column = last_number
					path = prefix[..earlier]
				} else {
					row = last_number
					path = prefix.clone()
				}
			} else {
				row = last_number
				path = prefix.clone()
			}
		}
	}
	if value := row {
		if value == 0 { return error('Line numbers should be 1-based') }
		mut zero_column := ?u32(none)
		if col := column { zero_column = if col == 0 { u32(0) } else { col - 1 } }
		return MentionUri{
			kind:       .selection
			path:       path
			has_path:   true
			line_range: LineRange{value - 1, value - 1}
			column:     zero_column
		}
	}
	return MentionUri{ kind: .file, path: path, has_path: true }
}

fn normalize_path_mention(input &string, style PathStyle, escapes DecodePercentEscapes) string {
	decoded := if escapes == .yes { decode_path_escapes(input) } else { input.clone() }
	if style != .windows { return decoded }
	return to_native_windows_path(&decoded) or { decoded.clone() }
}

fn hex_digit(byte u8) ?u8 {
	if byte >= `0` && byte <= `9` { return byte - `0` }
	if byte >= `a` && byte <= `f` { return byte - `a` + 10 }
	if byte >= `A` && byte <= `F` { return byte - `A` + 10 }
	return none
}

// Decode percent escapes while preserving separator escapes (%2F and %5C),
// so decoding cannot change directory traversal. Invalid sequences are kept;
// non-UTF-8 results leave the entire input unchanged. This API returns an owned
// string; equality to the input preserves the Cow::Owned distinction needed by
// parse_hyperlink_literal without letting a borrowed view escape its owner.
pub fn decode_path_escapes(input &string) string {
	if !input.contains('%') { return input.clone() }
	mut decoded := []u8{cap: input.len}
	mut index := 0
	for index < input.len {
		if (*input)[index] == `%` && index + 2 < input.len {
			if high := hex_digit((*input)[index + 1]) {
				if low := hex_digit((*input)[index + 2]) {
					byte := (high << 4) | low
					if byte != `/` && byte != `\\` {
						decoded << byte
						index += 3
						continue
					}
				}
			}
		}
		decoded << (*input)[index]
		index++
	}
	text := decoded.bytestr()
	if utf8.validate_str(text) { return text }
	return input.clone()
}

fn join_drive(drive u8, rest &string) string {
	return '${drive.ascii_str().to_upper()}:\\${rest.replace('/', '\\')}'
}

// Normalize Windows-compatible spellings to uppercase drive/backslash form.
// Return none when no spelling change is necessary.
pub fn to_native_windows_path(path &string) ?string {
	mut drive_offset := 0
	mut drive := u8(0)
	if path.starts_with('/') {
		// URL-style /C:/foo, or lowercase-only MSYS/Git Bash /c/foo.
		if path.len >= 4 && (*path)[1].is_letter() && (*path)[2] == `:` && (*path)[3] in [
			`/`,
			`\\`,
		] {
			drive = (*path)[1]
			drive_offset = 4
		} else if path.len >= 3 && (*path)[1] >= `a` && (*path)[1] <= `z` && (*path)[2] in [
			`/`,
			`\\`,
		] {
			drive = (*path)[1]
			drive_offset = 3
		}
	}
	mut normalized := ?string(none)
	if drive_offset > 0 {
		tail := (*path)[drive_offset..]
		normalized = join_drive(drive, &tail)
	} else if path.len >= 2 && (*path)[0].is_letter() && (*path)[1] == `:` {
		// Native prefixes uppercase the drive and normalize separators.
		if !((*path)[0] >= `A` && (*path)[0] <= `Z` && !path.contains('/')) {
			normalized = '${(*path)[0].ascii_str().to_upper()}:${(*path)[2..].replace('/', '\\')}'
		}
	} else if path.contains('/') {
		normalized = path.replace('/', '\\')
	}
	return normalized
}

pub fn parse_hyperlink(input &string, style PathStyle) !MentionUri {
	// Hyperlinks decode percent escapes and normalize compatible Windows paths;
	// canonical parse stays strict so mention URIs round-trip verbatim.
	if target := bare_path_target(input, style) {
		return parse_hyperlink_path(&target, style, .yes) or {
			return error('Invalid hyperlink path target: ${input}: ${err}')
		}
	}
	return parse(input, style)
}

// Literal fallback for filenames containing escapes such as a%20b.rs. URLs
// have unambiguous escapes and never receive this alternate interpretation.
pub fn parse_hyperlink_literal(input &string, style PathStyle) ?MentionUri {
	target := bare_path_target(input, style) or { return none }
	path, fragment := split_path_fragment(&target)
	_ = fragment
	if decode_path_escapes(&path) == path { return none }
	return parse_hyperlink_path(&target, style, .no) or { return none }
}
