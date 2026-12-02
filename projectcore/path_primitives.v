// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

import encoding.utf8

// The selected project file uses these PathStyle/RelPath dependency operations.
// Their component rules follow crates/path at the recorded Zed revision. A
// cursor keeps byte offsets into a borrowed input; returned paths own a copy.
enum PathPrefixKind {
	absent
	disk
	unc
	device
	verbatim
	verbatim_disk
	verbatim_unc
}

enum PathPartKind {
	prefix
	root
	current
	parent
	normal
}

enum PathCursorState {
	prefix
	start_dir
	body
	done
}

struct PathPrefix {
	kind         PathPrefixKind
	len          int
	first_start  int
	first_end    int
	second_start int
	second_end   int
	drive        u8
}

struct PathPart {
	kind  PathPartKind
	start int
	end   int
}

struct PathCursor {
	style         PathStyle
	prefix        PathPrefix
	physical_root bool
mut:
	start int
	end   int
	front PathCursorState
	back  PathCursorState = .body
}

fn path_separator(ch u8, style PathStyle, verbatim bool) bool {
	return (ch == `/` && !verbatim) || (style == .windows && ch == `\\`)
}

fn (prefix &PathPrefix) is_verbatim() bool {
	return prefix.kind in [.verbatim, .verbatim_disk, .verbatim_unc]
}

fn (prefix &PathPrefix) implicit_root() bool {
	return prefix.kind !in [.absent, .disk]
}

fn path_component_end(value &string, start int, verbatim bool) int {
	mut end := start
	for end < value.len && !path_separator((*value)[end], .windows, verbatim) { end++ }
	return end
}

fn path_drive(value &string, start int) u8 {
	if start + 1 >= value.len || (*value)[start + 1] != `:` { return 0 }
	ch := (*value)[start]
	if ch >= `a` && ch <= `z` { return ch - (`a` - `A`) }
	return if ch >= `A` && ch <= `Z` { ch } else { 0 }
}

fn parse_path_prefix(value &string, style PathStyle) PathPrefix {
	if style != .windows { return PathPrefix{} }
	if value.len >= 2 && path_separator((*value)[0], style, false) && path_separator((*value)[1], style, false) {
		// The verbatim introducer itself requires backslashes. UNC's separator in
		// the first eight bytes follows the pinned prefix parser's normalization.
		if value.starts_with('\\\\?\\') {
			if value.len >= 8 && (*value)[4..7] == 'UNC' && path_separator((*value)[7], style, false) {
				server_end := path_component_end(value, 8, true)
				share_start := if server_end < value.len { server_end + 1 } else { server_end }
				share_end := path_component_end(value, share_start, true)
				length := 8 + server_end - 8 + if share_end > share_start {
					1 + share_end - share_start
				} else {
					0
				}
				return PathPrefix{ kind: .verbatim_unc, len: length, first_start: 8, first_end: server_end, second_start: share_start, second_end: share_end }
			}
			drive := path_drive(value, 4)
			if drive != 0 && (value.len == 6 || (*value)[6] == `\\`) {
				return PathPrefix{ kind: .verbatim_disk, len: 6, drive: drive }
			}
			end := path_component_end(value, 4, true)
			return PathPrefix{ kind: .verbatim, len: end, first_start: 4, first_end: end }
		}
		if value.len >= 4 && (*value)[2] == `.` && path_separator((*value)[3], style, false) {
			end := path_component_end(value, 4, false)
			return PathPrefix{ kind: .device, len: end, first_start: 4, first_end: end }
		}
		server_end := path_component_end(value, 2, false)
		share_start := if server_end < value.len { server_end + 1 } else { server_end }
		share_end := path_component_end(value, share_start, false)
		if server_end > 2 && share_end > share_start {
			return PathPrefix{ kind: .unc, len: share_end, first_start: 2, first_end: server_end, second_start: share_start, second_end: share_end }
		}
		return PathPrefix{}
	}
	drive := path_drive(value, 0)
	return if drive == 0 { PathPrefix{} } else { PathPrefix{ kind: .disk, len: 2, drive: drive } }
}

fn new_path_cursor(value &string, style PathStyle) PathCursor {
	prefix := parse_path_prefix(value, style)
	return PathCursor{
		style:         style
		prefix:        prefix
		end:           value.len
		front:         if style == .windows {
			PathCursorState.prefix
		} else {
			PathCursorState.start_dir
		}
		physical_root: prefix.len < value.len && path_separator((*value)[prefix.len], style, false)
	}
}

fn (cursor &PathCursor) rooted() bool {
	return cursor.physical_root || cursor.prefix.implicit_root()
}

fn (cursor &PathCursor) prefix_remaining() int {
	return if cursor.front == .prefix { cursor.prefix.len } else { 0 }
}

fn (cursor &PathCursor) include_current(value &string) bool {
	if cursor.rooted() { return false }
	start := cursor.start + cursor.prefix_remaining()
	if start >= cursor.end || (*value)[start] != `.` { return false }
	return start + 1 == cursor.end || path_separator((*value)[start + 1], cursor.style, cursor.prefix.is_verbatim())
}

fn (cursor &PathCursor) before_body(value &string) int {
	root := if int(cursor.front) <= int(PathCursorState.start_dir) && cursor.physical_root {
		1
	} else {
		0
	}
	current := if int(cursor.front) <= int(PathCursorState.start_dir) && cursor.include_current(value) {
		1
	} else {
		0
	}
	return cursor.prefix_remaining() + root + current
}

fn (cursor &PathCursor) part(value &string, start int, end int) ?PathPart {
	if start == end { return none }
	if (*value)[start..end] == '.' {
		return if cursor.prefix.is_verbatim() {
			PathPart{ kind: .current, start: start, end: end }
		} else {
			none
		}
	}
	return PathPart{ kind: if (*value)[start..end] == '..' {
		PathPartKind.parent
	} else {
		PathPartKind.normal
	}, start: start, end: end }
}

fn (mut cursor PathCursor) next_part(value &string) ?PathPart {
	for cursor.front != .done && cursor.back != .done && int(cursor.front) <= int(cursor.back) {
		match cursor.front {
			.prefix {
				cursor.front = .start_dir
				if cursor.prefix.len > 0 {
					start := cursor.start
					cursor.start += cursor.prefix.len
					return PathPart{ kind: .prefix, start: start, end: cursor.start }
				}
			}
			.start_dir {
				cursor.front = .body
				if cursor.physical_root {
					start := cursor.start
					cursor.start++
					return PathPart{ kind: .root, start: start, end: cursor.start }
				} else if cursor.style == .windows && cursor.prefix.kind != .absent {
					if cursor.prefix.implicit_root() && !cursor.prefix.is_verbatim() {
						return PathPart{ kind: .root, start: cursor.start, end: cursor.start }
					}
				} else if cursor.include_current(value) {
					start := cursor.start
					cursor.start++
					return PathPart{ kind: .current, start: start, end: cursor.start }
				}
			}
			.body {
				if cursor.start >= cursor.end {
					cursor.front = .done
					continue
				}
				start := cursor.start
				mut end := start
				for end < cursor.end && !path_separator((*value)[end], cursor.style, cursor.prefix.is_verbatim()) {
					end++
				}
				cursor.start = if end < cursor.end { end + 1 } else { end }
				if part := cursor.part(value, start, end) { return part }
			}
			.done { return none }
		}
	}
	return none
}

fn (mut cursor PathCursor) previous_part(value &string) ?PathPart {
	for cursor.front != .done && cursor.back != .done && int(cursor.front) <= int(cursor.back) {
		match cursor.back {
			.body {
				body_start := cursor.start + cursor.before_body(value)
				if cursor.end <= body_start {
					cursor.back = .start_dir
					continue
				}
				end := cursor.end
				mut start := end
				for start > body_start && !path_separator((*value)[start - 1], cursor.style, cursor.prefix.is_verbatim()) {
					start--
				}
				cursor.end = if start > body_start { start - 1 } else { start }
				if part := cursor.part(value, start, end) { return part }
			}
			.start_dir {
				cursor.back = if cursor.style == .windows {
					PathCursorState.prefix
				} else {
					PathCursorState.done
				}
				if cursor.physical_root {
					cursor.end--
					return PathPart{ kind: .root, start: cursor.end, end: cursor.end + 1 }
				} else if cursor.style == .windows && cursor.prefix.kind != .absent {
					if cursor.prefix.implicit_root() && !cursor.prefix.is_verbatim() {
						return PathPart{ kind: .root, start: cursor.end, end: cursor.end }
					}
				} else if cursor.include_current(value) {
					cursor.end--
					return PathPart{ kind: .current, start: cursor.end, end: cursor.end + 1 }
				}
			}
			.prefix {
				cursor.back = .done
				if cursor.prefix.len > 0 {
					return PathPart{ kind: .prefix, start: cursor.start, end: cursor.end }
				}
			}
			.done { return none }
		}
	}
	return none
}

fn (cursor &PathCursor) remaining(value &string) string {
	mut remaining := *cursor
	if remaining.front == .body {
		// Keep the first meaningful component and trim only separators and ignored
		// dot components before it.
		mut next := *cursor
		if first := next.next_part(value) {
			remaining.start = first.start
		} else {
			remaining.start = remaining.end
		}
	}
	if remaining.back == .body {
		mut next := remaining
		if last := next.previous_part(value) {
			remaining.end = last.end
		} else {
			remaining.end = remaining.start
		}
	}
	return (*value)[remaining.start..remaining.end].clone()
}

fn same_path_prefix(left &string, a &PathPrefix, right &string, b &PathPrefix) bool {
	return a.kind == b.kind && a.drive == b.drive
		&& (*left)[a.first_start..a.first_end] == (*right)[b.first_start..b.first_end]
		&& (*left)[a.second_start..a.second_end] == (*right)[b.second_start..b.second_end]
}

fn path_after_prefix(value &string, prefix &string, style PathStyle) ?PathCursor {
	mut path := new_path_cursor(value, style)
	mut root := new_path_cursor(prefix, style)
	for {
		expected := root.next_part(prefix) or { return path }
		actual := path.next_part(value) or { return none }
		if actual.kind != expected.kind { return none }
		if actual.kind == .prefix {
			if !same_path_prefix(value, &path.prefix, prefix, &root.prefix) { return none }
		} else if actual.kind in [.normal, .parent, .current] && (*value)[actual.start..actual.end] != (*prefix)[expected.start..expected.end] {
			return none
		}
	}
	return none
}

fn has_root(value &string, style PathStyle) bool {
	return new_path_cursor(value, style).rooted()
}

fn path_starts_with(value &string, prefix &string, style PathStyle) bool {
	if _ := path_after_prefix(value, prefix, style) { return true }
	return false
}

fn strip_prefix(value &string, prefix &string, style PathStyle) ?string {
	cursor := path_after_prefix(value, prefix, style) or { return none }
	return cursor.remaining(value)
}

fn parent_path(value &string, style PathStyle) ?string {
	mut cursor := new_path_cursor(value, style)
	last := cursor.previous_part(value) or { return none }
	if last.kind !in [.normal, .current, .parent] { return none }
	return cursor.remaining(value)
}

fn file_name(value &string, style PathStyle) ?string {
	mut cursor := new_path_cursor(value, style)
	last := cursor.previous_part(value) or { return none }
	if last.kind != .normal { return none }
	return (*value)[last.start..last.end].clone()
}

fn relative_path_bounds(value &string, style PathStyle) (int, int) {
	mut start := 0
	mut end := value.len
	for start + 1 < end && (*value)[start] == `.` && path_separator((*value)[start + 1], style, false) {
		start += 2
	}
	for end > start + 1 && path_separator((*value)[end - 1], style, false) { end-- }
	return start, end
}

fn from_unix_path(value &string) ?string {
	if !utf8.validate_str(*value) { return none }
	start, end := relative_path_bounds(value, .unix)
	text := (*value)[start..end].clone()
	if has_root(&text, .unix) { return none }
	if text.len == 0 { return '' }
	for part in text.split('/') { if part in ['', '.', '..'] { return none } }
	return text
}

fn relative_path(value &string, style PathStyle) ?string {
	if !utf8.validate_str(*value) { return none }
	start, end := relative_path_bounds(value, style)
	raw := (*value)[start..end].clone()
	if has_root(&raw, style) { return none }
	text := if style == .windows { raw.replace('\\', '/') } else { raw.clone() }
	mut parts := []string{}
	for part in text.split('/') {
		if part == '' || part == '.' { continue }
		if part == '..' {
			if parts.len == 0 { return none }
			parts.delete_last()
		} else {
			parts << part.clone()
		}
	}
	return parts.join('/')
}

struct JoinPathPart {
	kind  PathPartKind
	text  string
	drive bool
}

fn join_verbatim_path(base &string, child &string, style PathStyle) string {
	mut left := new_path_cursor(base, style)
	mut right := new_path_cursor(child, style)
	mut parts := []JoinPathPart{}
	for {
		part := left.next_part(base) or { break }
		parts << JoinPathPart{ kind: part.kind, text: (*base)[part.start..part.end].clone(), drive: part.kind == .prefix && left.prefix.kind == .disk }
	}
	for {
		part := right.next_part(child) or { break }
		match part.kind {
			.root {
				if parts.len > 1 { parts.trim(1) }
				parts << JoinPathPart{ kind: .root, text: '\\' }
			}
			.current {}
			.parent {
				if parts.len > 0 && parts.last().kind == .normal { parts.delete_last() }
			}
			else {
				parts << JoinPathPart{ kind: part.kind, text: (*child)[part.start..part.end].clone() }
			}
		}
	}
	mut result := ''
	mut need_separator := false
	for part in parts {
		if need_separator && part.kind != .root { result += '\\' }
		result += if part.kind == .root { '\\' } else { part.text }
		need_separator = match part.kind {
			.root { false }
			.prefix { !part.drive && part.text.len > 0 }
			else { true }
		}
	}
	return result
}

fn join_path(base &string, child &string, style PathStyle) string {
	left := new_path_cursor(base, style)
	right := new_path_cursor(child, style)
	if right.prefix.kind != .absent || (style == .unix && right.rooted()) { return child.clone() }
	if left.prefix.is_verbatim() && child.len > 0 { return join_verbatim_path(base, child, style) }
	if right.rooted() { return (*base)[..left.prefix.len] + *child }
	mut need_separator := base.len > 0 && !path_separator((*base)[base.len - 1], style, false)
	if left.prefix.kind == .disk && left.prefix.len == base.len { need_separator = false }
	separator := if style == .windows { '\\' } else { '/' }
	return if need_separator { *base + separator + *child } else { *base + *child }
}
