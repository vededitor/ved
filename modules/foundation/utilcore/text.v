// SPDX-License-Identifier: GPL-3.0-or-later
// crates/util/src/util.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module utilcore

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

fn char_width(first u8) int {
	if first < 0x80 { return 1 }
	if first < 0xe0 { return 2 }
	if first < 0xf0 { return 3 }
	return 4
}

fn char_at(text &string, offset int) rune {
	width := char_width((*text)[offset])
	if width == 1 { return rune((*text)[offset]) }
	mut value := u32((*text)[offset] & u8(if width == 2 {
		0x1f
	} else if width == 3 {
		0x0f
	} else {
		0x07
	}))
	for i in 1 .. width { value = (value << 6) | u32((*text)[offset + i] & 0x3f) }
	return rune(value)
}

fn nth_char_boundary(text &string, count u64) ?int {
	mut index := 0
	mut found := u64(0)
	for index < text.len {
		if found == count { return index }
		index += char_width((*text)[index])
		found++
	}
	return none
}

fn char_boundary(text &string, index int) bool {
	return index == text.len || index >= 0 && index < text.len && (*text)[index] & 0xc0 != 0x80
}

// Rust's lines removes one CR only when it immediately precedes the consumed LF.
pub fn line_ranges(text &string) []ByteRange {
	mut result := []ByteRange{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] != `\n` { continue }
		end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
		result << ByteRange{ start: start, end: end }
		start = i + 1
	}
	if start < text.len { result << ByteRange{ start: start, end: text.len } }
	return result
}

pub fn truncate['a](text &'a string, max_chars u64) &'a string {
	if index := nth_char_boundary(text, max_chars) { return &(*text)[..index] }
	return text
}

// Parses the contents of an `os-release` file (as found at `/etc/os-release`
// and described by the systemd spec) into a human-readable string such as
// `"ubuntu 24.04"`, combining the `ID` and `VERSION_ID` fields.
//
// Returns `None` if no `ID` field is present. When `VERSION_ID` is absent
// (e.g. on rolling releases), only the `ID` is returned.
pub fn parse_os_release(content &string) ?string {
	mut id := ''
	mut version := ''
	mut has_id := false
	mut has_version := false
	for range in line_ranges(content) {
		line := &(*content)[range.start..range.end]
		if equals := line.index('=') {
			key := &(*line)[..equals]
			mut start := equals + 1
			mut end := line.len
			for start < end && (*line)[start] == `"` { start++ }
			for end > start && (*line)[end - 1] == `"` { end-- }
			if *key == 'ID' {
				id = (*line)[start..end]
				has_id = true
			}
			if *key == 'VERSION_ID' {
				version = (*line)[start..end]
				has_version = true
			}
		}
	}
	if !has_id { return none }
	if has_version { return '${id} ${version}' }
	return id
}

// Removes characters from the end of the string if its length is greater than `max_chars` and
// appends "..." to the string. Returns string unchanged if its length is smaller than max_chars.
pub fn truncate_and_trailoff(text &string, max_chars u64) string {
	assert max_chars >= 5
	// If the string's byte length is <= max_chars, walking the string can be skipped since the
	// number of chars is <= the number of bytes.
	if u64(text.len) <= max_chars { return text.clone() }
	if index := nth_char_boundary(text, max_chars) { return (*text)[..index] + '…' }
	return text.clone()
}

// Removes characters from the front of the string if its length is greater than `max_chars` and
// prepends the string with "...". Returns string unchanged if its length is smaller than max_chars.
pub fn truncate_and_remove_front(text &string, max_chars u64) string {
	assert max_chars >= 5
	// If the string's byte length is <= max_chars, walking the string can be skipped since the
	// number of chars is <= the number of bytes.
	if u64(text.len) <= max_chars { return text.clone() }
	mut indices := []int{}
	mut i := 0
	for i < text.len {
		indices << i
		i += char_width((*text)[i])
	}
	if u64(indices.len) >= max_chars {
		index := indices[indices.len - int(max_chars)]
		if index > 0 { return '…' + (*text)[index..] }
	}
	return text.clone()
}

// Takes only `max_lines` from the string and, if there were more than `max_lines-1`, appends a
// a newline and "..." to the string, so that `max_lines` are returned.
// Returns string unchanged if its length is smaller than max_lines.
pub fn truncate_lines_and_trailoff(text &string, max_lines u64) string {
	assert max_lines > 0
	mut lines := []string{}
	for range in line_ranges(text) {
		if u64(lines.len) >= max_lines { break }
		lines << (*text)[range.start..range.end]
	}
	if u64(lines.len) > max_lines - 1 {
		lines.delete_last()
		return lines.join('\n') + '\n…'
	}
	return lines.join('\n')
}

// Truncates the string at a character boundary, such that the result is less than `max_bytes` in
// length.
pub fn truncate_to_byte_limit['a](text &'a string, max_bytes u64) &'a string {
	if u64(text.len) < max_bytes { return text }
	mut i := int(max_bytes)
	for i > 0 {
		i--
		if char_boundary(text, i) { return &(*text)[..i] }
	}
	return &(*text)[..0]
}

// Takes a prefix of complete lines which fit within the byte limit. If the first line is longer
// than the limit, truncates at a character boundary.
pub fn truncate_lines_to_byte_limit['a](text &'a string, max_bytes u64) &'a string {
	if u64(text.len) < max_bytes { return text }
	mut i := int(max_bytes)
	for i > 0 {
		i--
		if char_boundary(text, i) && (*text)[i] == `\n` {
			// Since the i-th character is \n, valid to slice at i + 1.
			return &(*text)[..i + 1]
		}
	}
	return truncate_to_byte_limit(text, max_bytes)
}

pub struct TextRange['a] {
pub:
	range ByteRange
	text  &'a string
}

// Similar to `str::split`, but also provides byte-offset ranges of the results. Unlike
// `str::split`, this is not generic on pattern types and does not return an `Iterator`.
pub fn split_str_with_ranges['a](text &'a string, pattern fn (rune) bool) []TextRange['a] {
	mut result := []TextRange['a]{}
	mut start := 0
	mut i := 0
	for i < text.len {
		width := char_width((*text)[i])
		if pattern(char_at(text, i)) {
			if i > start {
				result << TextRange['a]{ range: ByteRange{ start: start, end: i }, text: &(*text)[start..i] }
			}
			start = i + width
		}
		i += width
	}
	if text.len > start {
		result << TextRange['a]{ range: ByteRange{ start: start, end: text.len }, text: &(*text)[start..] }
	}
	return result
}
