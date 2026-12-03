// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import encoding.utf8
import math

fn valid_utf8(raw &string) bool { return utf8.validate_str(*raw) }

pub fn separator(style PathStyle) string { return if style == .windows { '\\' } else { '/' } }

fn is_separator(ch u8, style PathStyle) bool {
	return ch == `/` || (style == .windows && ch == `\\`)
}

fn path_join(prefix &string, path &string, style PathStyle) string {
	if prefix.len == 0 { return path.clone() }
	if path.len == 0 { return prefix.clone() }
	return prefix.trim_right('/\\') + separator(style) + path.trim_left('/\\')
}

fn relative_path(raw &string, style PathStyle) ?string {
	if raw.len > 0 && is_separator((*raw)[0], style) { return none }
	if style == .windows && raw.len > 1 && (*raw)[1] == `:` { return none }
	converted := if style == .windows { raw.replace('\\', '/') } else { raw.clone() }
	mut parts := []string{}
	for part in converted.split('/') {
		if part == '' || part == '.' { continue }
		if part == '..' { return none }
		parts << part.clone()
	}
	return parts.join('/')
}

fn strip_prefix(path &string, prefix &string) ?string {
	if *path == *prefix { return ''.clone() }
	marker := prefix.trim_right('/') + '/'
	if path.starts_with(marker) { return (*path)[marker.len..] }
	return none
}

fn filename(path &string, style PathStyle) string {
	mut end := path.len
	for end > 0 && is_separator((*path)[end - 1], style) { end-- }
	mut start := end
	for start > 0 && !is_separator((*path)[start - 1], style) { start-- }
	return (*path)[start..end]
}

fn parent_path(path &string, style PathStyle) string {
	name := filename(path, style)
	if name.len == 0 { return ''.clone() }
	mut end := path.len
	for end > 0 && is_separator((*path)[end - 1], style) { end-- }
	return (*path)[..end - name.len].trim_right('/\\')
}

fn rust_space(r rune) bool {
	return r in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, `\u0085`, `\u00a0`, `\u1680`, `\u2028`, `\u2029`,
		`\u202f`, `\u205f`, `\u3000`] || (r >= `\u2000` && r <= `\u200a`)
}

fn trim_rust_space(raw &string) string {
	mut start := 0
	mut last := 0
	mut prefix := true
	mut i := 0
	for i < raw.len {
		r, size := utf8.decode_rune_at(*raw, i)
		if !rust_space(r) {
			prefix = false
			last = i + size
		} else if prefix {
			start = i + size
		}
		i += size
	}
	if last < start { return ''.clone() }
	return (*raw)[start..last]
}

// Flatten Unicode whitespace, then cap by Unicode scalar values, never bytes.
// BEGIN file_finder adapted L368
// Flattens a selection into a single-line file query, capped to a sane length,
// END file_finder adapted
// BEGIN file_finder adapted L369
// since the selection seeds a file-name lookup.
// END file_finder adapted
pub fn sanitize_file_query(selection &string) ?string {
	mut out := []rune{}
	mut pending_space := false
	for ch in selection.runes() {
		if rust_space(ch) {
			if out.len > 0 { pending_space = true }
			continue
		}
		if pending_space {
			out << ` `
			pending_space = false
		}
		out << ch
	}
	if out.len == 0 { return none }
	if out.len > max_seed_query_length { return out[..max_seed_query_length].string() }
	return out.string()
}

fn parse_u32(raw &string) ?u32 {
	mut start := 0
	if raw.len > 0 && (*raw)[0] == `+` { start = 1 }
	if start == raw.len { return none }
	mut n := u64(0)
	for i in start .. raw.len {
		ch := (*raw)[i]
		if ch < `0` || ch > `9` { return none }
		n = n * 10 + u64(ch - `0`)
		if n > 4294967295 { return none }
	}
	return u32(n)
}

pub struct ParsedLineRange implements IClone {
pub:
	path  string
	start u32
	end   OptionalInt
}

pub fn parse_line_range_query(raw_query &string) ?ParsedLineRange {
	colon := raw_query.last_index(':') or { return none }
	if colon == 0 { return none }
	range := (*raw_query)[colon + 1..]
	dash := range.index('-') or { return none }
	start_text := range[..dash]
	start := parse_u32(&start_text) or { return none }
	if start == 0 { return none }
	end_text := range[dash + 1..]
	mut ending := OptionalInt{}
	if end := parse_u32(&end_text) {
		if end != 0 && end >= start { ending = OptionalInt{true, end} }
	}
	return ParsedLineRange{(*raw_query)[..colon], start, ending}
}

pub fn parse_file_search_query(raw &string, host &Host) !FileSearchQuery {
	raw_query := trim_rust_space(raw).trim_right(':')
	if range := parse_line_range_query(&raw_query) {
		return FileSearchQuery{ raw_query: raw_query, path_end: range.path.len, path_position: range.path.clone(), row: OptionalInt{true, range.start}, line_range: LineRange{range.end.present, range.start, range.end.value} }
	}
	position := host.api().parse_position(&raw_query)!
	path_trimmed := position.path.trim_right(':')
	end := if path_trimmed == raw_query { raw_query.len } else { position.path.len }
	return FileSearchQuery{ raw_query: raw_query.clone(), path_end: end, path_position: position.path.clone(), row: position.row, column: position.column }
}

pub fn buffer_range_for_line_range(buffer &BufferSnapshot, lines LineRange) TextRange {
	maxp := buffer.max_point()
	start_row := if lines.start > 0 { lines.start - 1 } else { u32(0) }
	return TextRange{if start_row > maxp.row { maxp } else { Point{start_row, 0} }, if lines.end > maxp.row {
		maxp
	} else {
		Point{lines.end, 0}
	}}
}

pub fn (q &FileSearchQuery) selection_range(buffer &BufferSnapshot) ?TextRange {
	return file_finder_file_search_query_selection_range(q, buffer)
}

fn file_finder_file_search_query_selection_range(q &FileSearchQuery, buffer &BufferSnapshot) ?TextRange {
	if q.line_range.present { return buffer_range_for_line_range(buffer, q.line_range) }
	if !q.row.present { return none }
	row := if q.row.value > 0 { q.row.value - 1 } else { u32(0) }
	col := if q.column.present && q.column.value > 0 { q.column.value - 1 } else { u32(0) }
	point := buffer.point_from_external_input(row, col)
	return TextRange{point, point}
}

// BEGIN file_finder adapted L427
// Use a custom ordering for file finder: the regular one
// END file_finder adapted
// BEGIN file_finder adapted L428
// defines max element with the highest score and the latest alphanumerical path (in case of a tie on other params), e.g:
// END file_finder adapted
// BEGIN file_finder adapted L429
// V order example: [PathMatch{score: 0.5, path: 'c/d'}, PathMatch{score: 0.5, path: '/a/b'}].
// END file_finder adapted
// BEGIN file_finder adapted L430
// Continue the explanation below.
// END file_finder adapted
// BEGIN file_finder adapted L431
// In the file finder, we would prefer to have the max element with the highest score and the earliest alphanumerical path, e.g:
// END file_finder adapted
// BEGIN file_finder adapted L432
// Preferred V order: [PathMatch{score: 0.5, path: '/a/b'}, PathMatch{score: 0.5, path: 'c/d'}].
// END file_finder adapted
// BEGIN file_finder adapted L433
// as the files are shown in the project panel lists.
// END file_finder adapted
pub fn project_panel_cmp(a &PathMatch, b &PathMatch) int {
	if !math.is_nan(a.score) && !math.is_nan(b.score) && a.score != b.score {
		return if a.score > b.score { 1 } else { -1 }
	}
	if a.worktree_id != b.worktree_id { return if a.worktree_id > b.worktree_id { 1 } else { -1 } }
	if a.distance_to_relative_ancestor != b.distance_to_relative_ancestor {
		return if a.distance_to_relative_ancestor < b.distance_to_relative_ancestor {
			1
		} else {
			-1
		}
	}
	return -compare_strings(a.path, b.path)
}

pub fn project_panel_partial_cmp(a &PathMatch, b &PathMatch) ?int { return project_panel_cmp(a, b) }

pub fn full_path_budget(file_name &string, normal_em f64, small_em f64, max_width f64) int {
	value := ((max_width / 0.8) - f64(file_name.len) * normal_em) / small_em
	if math.is_nan(value) || value <= 0 { return 0 }
	if math.is_inf(value, 1) || value > f64(2147483647) { return 2147483647 }
	return int(value)
}
