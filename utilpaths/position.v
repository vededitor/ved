// SPDX-License-Identifier: Apache-2.0
module utilpaths

import encoding.utf8

pub struct PositionCapture implements Copy {
pub:
	matched      bool
	match_start  int
	priority     int
	file_end     int
	row_start    int
	row_end      int
	column_start int
	column_end   int
}

pub fn position_from_path(value Path) PathWithPosition {
	return PathWithPosition{ path: value }
}

fn rust_space(r rune) bool {
	return r in [`\t`, `\n`, `\u000b`, `\u000c`, `\r`, ` `, `\u0085`, `\u00a0`, `\u1680`, `\u2028`,
		`\u2029`, `\u202f`, `\u205f`, `\u3000`] || (r >= `\u2000` && r <= `\u200a`)
}

pub fn trim_unicode(text &string) string {
	mut left := 0
	mut last := 0
	mut in_prefix := true
	mut i := 0
	for i < text.len {
		r, size := utf8.decode_rune_at(*text, i)
		if !rust_space(r) {
			in_prefix = false
			last = i + size
		} else if in_prefix {
			left = i + size
		}
		i += size
	}
	if last < left { return ''.clone() }
	return (*text)[left..last]
}

fn digit_end(text &string, start int, unicode UnicodeHooks) int {
	mut pos := start
	for pos < text.len {
		r, size := utf8.decode_rune_at(*text, pos)
		digit := if r < 128 { r >= `0` && r <= `9` } else { unicode.is_decimal_digit(r) }
		if !digit { break }
		pos += size
	}
	return pos
}

// paren_position captures a parenthesized location at open. On success,
// file_end is the byte offset immediately after the closing parenthesis.
pub fn paren_position(text &string, open int, unicode UnicodeHooks) PositionCapture {
	if open < 0 || open >= text.len || (*text)[open] != `(` { return PositionCapture{} }
	row_start := open + 1
	row_end := digit_end(text, row_start, unicode)
	if row_end == row_start || row_end >= text.len { return PositionCapture{} }
	if (*text)[row_end] == `)` {
		return PositionCapture{ matched: true, row_start: row_start, row_end: row_end, column_start: row_end, column_end: row_end, file_end: row_end + 1 }
	}
	if (*text)[row_end] !in [`,`, `:`] { return PositionCapture{} }
	column_start := row_end + 1
	column_end := digit_end(text, column_start, unicode)
	if column_start == column_end || column_end >= text.len || (*text)[column_end] != `)` {
		return PositionCapture{}
	}
	return PositionCapture{ matched: true, row_start: row_start, row_end: row_end, column_start: column_start, column_end: column_end, file_end: column_end + 1 }
}

fn only_colons(text &string, start int) bool {
	for i in start .. text.len { if (*text)[i] != `:` { return false } }
	return true
}

fn choose_capture(old PositionCapture, candidate PositionCapture) PositionCapture {
	if !candidate.matched { return old }
	if !old.matched || candidate.match_start < old.match_start || (candidate.match_start == old.match_start && candidate.priority < old.priority) {
		return candidate
	}
	return old
}

// Equivalent capture selection for ROW_COL_CAPTURE_REGEX: alternatives retain
// Rust regex leftmost-first priority; the first parenthesized alternative is
// intentionally not end-anchored (e.g. Types.hs:(617,9)-(670,28):).
pub fn capture_position_suffix(text &string, unicode UnicodeHooks) PositionCapture {
	mut selected := PositionCapture{}
	mut after_open := 0
	for open in 0 .. text.len {
		if (*text)[open] != `(` { continue }
		parsed := paren_position(text, open, unicode)
		if parsed.matched {
			if open > after_open + 1 && (*text)[open - 1] == `:` {
				candidate := PositionCapture{ ...parsed, match_start: after_open, priority: 0, file_end: open - 1 }
				selected = choose_capture(selected, candidate)
			}
			if open > after_open && only_colons(text, parsed.file_end) {
				candidate := PositionCapture{ ...parsed, match_start: after_open, priority: 1, file_end: open }
				selected = choose_capture(selected, candidate)
			}
		}
		after_open = open + 1
	}
	for separator_index in 1 .. text.len {
		if (*text)[separator_index] != `:` { continue }
		mut row_start := separator_index
		for row_start < text.len && (*text)[row_start] == `:` { row_start++ }
		if row_start == text.len {
			selected = choose_capture(selected, PositionCapture{ matched: true, priority: 2, file_end: separator_index, row_start: row_start, row_end: row_start, column_start: row_start, column_end: row_start })
			break
		}
		row_end := digit_end(text, row_start, unicode)
		if row_start == row_end { continue }
		if row_end < text.len && (*text)[row_end] == `:` {
			column_start := row_end + 1
			column_end := digit_end(text, column_start, unicode)
			if column_end > column_start && only_colons(text, column_end) {
				selected = choose_capture(selected, PositionCapture{ matched: true, priority: 2, file_end: separator_index, row_start: row_start, row_end: row_end, column_start: column_start, column_end: column_end })
				break
			}
		}
		if only_colons(text, row_end) {
			selected = choose_capture(selected, PositionCapture{ matched: true, priority: 2, file_end: separator_index, row_start: row_start, row_end: row_end, column_start: row_end, column_end: row_end })
			break
		}
	}
	return selected
}

pub fn parse_u32(text &string) ?u32 {
	mut start := 0
	if text.len > 0 && (*text)[0] == `+` { start = 1 }
	if start >= text.len { return none }
	mut value := u64(0)
	for i in start .. text.len {
		if !ascii_digit((*text)[i]) { return none }
		value = value * 10 + u64((*text)[i] - `0`)
		if value > u64(4294967295) { return none }
	}
	return u32(value)
}

pub fn replace_file_name(input &string, name &string, replacement &string, style PathStyle) Path {
	if index := input.last_index(*name) { return path((*input)[..index] + *replacement, style) }
	return path(input.clone(), style)
}

pub fn parse_position(text &string, style PathStyle, unicode UnicodeHooks) PathWithPosition {
	trimmed := trim_unicode(text)
	trimmed_path := path(trimmed.clone(), style)
	file := file_name(&trimmed_path)
	if !file.found || file.text.len == 0 || !utf8.validate_str(file.text) {
		return position_from_path(path(text.clone(), style))
	}
	capture := capture_position_suffix(&file.text, unicode)
	if capture.matched { return position_from_capture(&trimmed, &file.text, capture, style) }
	return position_from_fallback(text, style)
}

fn position_from_capture(trimmed &string, file &string, capture PositionCapture, style PathStyle) PathWithPosition {
	row_text := (*file)[capture.row_start..capture.row_end]
	column_text := (*file)[capture.column_start..capture.column_end]
	replacement := (*file)[..capture.file_end]
	return PathWithPosition{ path: replace_file_name(trimmed, file, &replacement, style), row: parse_u32(&row_text), column: parse_u32(&column_text) }
}

fn position_from_fallback(text &string, style PathStyle) PathWithPosition {
	original := path(text.clone(), style)
	original_file := file_name(&original)
	if !original_file.found || !utf8.validate_str(original_file.text) {
		return position_from_path(clone_path(&original))
	}
	mut separators := []int{}
	mut index := original_file.text.len - 1
	for index >= 0 && separators.len < 2 {
		if original_file.text[index] == `:` { separators << index }
		index--
	}
	if separators.len == 0 { return position_from_path(clone_path(&original)) }
	first := separators.last()
	end := if separators.len == 2 { separators[0] } else { original_file.text.len }
	row_text := original_file.text[first + 1..end]
	row := parse_u32(&row_text) or { return position_from_path(clone_path(&original)) }
	base := original_file.text[..first]
	if separators.len == 2 {
		return position_fallback_with_column(text, &original_file.text, &base, separators[0] + 1, row, style)
	}
	return PathWithPosition{ path: replace_file_name(text, &original_file.text, &base, style), row: row }
}

pub fn position_map_path(value PathWithPosition, mapping fn (Path) !Path) !PathWithPosition {
	mapped := mapping(clone_path(&value.path))!
	return PathWithPosition{ path: mapped, row: value.row, column: value.column }
}

pub fn position_to_string(value &PathWithPosition, path_to_string fn (&Path) string) string {
	text := path_to_string(&value.path)
	if row := value.row {
		if column := value.column { return '${text}:${row}:${column}' }
		return '${text}:${row}'
	}
	return text.clone()
}

fn path_lossy(value &Path) string { return lossy_os(&value.raw, value.style) }

pub fn canonicalize_position_path(value &Path, argument &string, context &Context) !Path {
	curdir := context.hooks.current_dir(context.owner.get(), value.style) or { return error('retrieving current directory: ${err}') }
	mut current := clone_path(value)
	mut children := []string{}
	for {
		if canonical := context.hooks.canonicalize(context.owner.get(), &current) {
			return append_children(canonical, &children)
		}
		if path_equal(&current, &curdir) || current.raw.len == 0 {
			return append_children(clone_path(&curdir), &children)
		}
		name := file_name(&current)
		if !name.found { return error('parsing as path with position ${*argument}') }
		children << name.text.clone()
		parent := parent_path(&current)
		if !parent.found { panic('parsing as path with position ${*argument}') }
		current = clone_path(&parent.path)
	}
	return clone_path(value)
}

fn append_children(root Path, children &[]string) Path {
	mut result := clone_path(&root)
	mut i := children.len - 1
	for i >= 0 {
		child := path(children[i].clone(), root.style)
		result = path_join(&result, &child)
		i--
	}
	return result
}

pub fn parse_path_with_position(argument &string, context &Context, unicode UnicodeHooks) !string {
	style := if context.platform == .windows { PathStyle.windows } else { PathStyle.unix }
	input := path(argument.clone(), style)
	if existing := context.hooks.canonicalize(context.owner.get(), &input) {
		position := position_from_path(existing)
		return position_to_string(&position, path_lossy)
	}
	position := parse_position(argument, style, unicode)
	canonical := canonicalize_position_path(&position.path, argument, context)!
	result := PathWithPosition{ path: canonical, row: position.row, column: position.column }
	return position_to_string(&result, path_lossy)
}

fn position_fallback_with_column(text &string, filename &string, base &string, column_start int, row u32, style PathStyle) PathWithPosition {
	column_text := (*filename)[column_start..]
	return PathWithPosition{ path: replace_file_name(text, filename, base, style), row: row, column: parse_u32(&column_text) }
}
