// SPDX-License-Identifier: GPL-3.0-or-later
module pathcomponents

pub fn (style PathStyle) primary_separator() string { return if style == .windows { '\\' } else { '/' } }
pub fn (style PathStyle) is_sep_byte(byte u8) bool { return byte == `/` || (style == .windows && byte == `\\`) }
pub fn (style PathStyle) is_verbatim_sep(byte u8) bool { return if style == .windows { byte == `\\` } else { byte == `/` } }

fn part_end(path &string, start int, verbatim bool) int {
	mut end := start
	for end < path.len {
		byte := (*path)[end]
		if byte == `\\` || (!verbatim && byte == `/`) { break }
		end++
	}
	return end
}
fn drive(path &string, start int) ?u8 {
	if start + 1 >= path.len || (*path)[start + 1] != `:` { return none }
	c := (*path)[start]
	if c >= `A` && c <= `Z` { return c }
	if c >= `a` && c <= `z` { return c - 32 }
	return none
}

// Typed PathStyle/windows_prefix sibling adapter; the runtime style is honored
// on every host and the raw bytes are retained, including non-UTF-8 paths.
pub fn parse_prefix(style PathStyle, path &string) ?Prefix {
	if style != .windows { return none }
	if path.len >= 2 && style.is_sep_byte((*path)[0]) && style.is_sep_byte((*path)[1]) {
		if path.len >= 4 && path[..4] == '\\\\?\\' {
			if path.len >= 8 && path[4..8].replace('/', '\\') == 'UNC\\' {
				first_end := part_end(path, 8, true)
				second_start := if first_end < path.len { first_end + 1 } else { path.len }
				return Prefix{kind: .verbatim_unc, first_start: 8, first_end: first_end, second_start: second_start, second_end: part_end(path, second_start, true)}
			}
			if letter := drive(path, 4) {
				if path.len == 6 || (*path)[6] == `\\` { return Prefix{kind: .verbatim_disk, drive: letter} }
			}
			return Prefix{kind: .verbatim, first_start: 4, first_end: part_end(path, 4, true)}
		}
		if path.len >= 4 && (*path)[2] == `.` && style.is_sep_byte((*path)[3]) {
			return Prefix{kind: .device_ns, first_start: 4, first_end: part_end(path, 4, false)}
		}
		first_end := part_end(path, 2, false)
		second_start := if first_end < path.len { first_end + 1 } else { path.len }
		second_end := part_end(path, second_start, false)
		if first_end > 2 && second_end > second_start {
			return Prefix{kind: .unc, first_start: 2, first_end: first_end, second_start: second_start, second_end: second_end}
		}
		return none
	}
	if letter := drive(path, 0) { return Prefix{kind: .disk, drive: letter} }
	return none
}

pub struct PathBuf {
pub mut:
	value string
}

pub fn (mut owner PathBuf) styled_push(path &string, style PathStyle) {
	owner.value = styled_push(&owner.value, path, style)
}

pub fn styled_push(original &string, path &string, style PathStyle) string {
	mut buffer := original.clone()
	mut need_sep := buffer.len > 0 && !style.is_sep_byte(buffer[buffer.len - 1])
	components := new_components(style, &buffer)
	if components.prefix_len() > 0 && components.prefix_len() == buffer.len {
		if prefix := components.prefix() { if prefix.is_drive() { need_sep = false } }
	}
	path_components := new_components(style, path)
	absolute := path_components.has_root() && (style == .unix || path_components.prefix() != none)
	if absolute || path_components.prefix() != none {
		return path.clone()
	}
	if components.prefix_verbatim() && path.len > 0 {
		// Preserve components as owned strings only when constructing the new owner.
		mut parts := []string{}
		mut kinds := []ComponentKind{}
		mut prefixes := []bool{}
		mut left := components.clone()
		for {
			component := left.next() or { break }
			parts << component.as_os_str(style)
			kinds << component.kind
			prefixes << if prefix := component.parsed { !prefix.is_drive() && prefix.len() > 0 } else { false }
		}
		mut right := path_components.clone()
		for {
			component := right.next() or { break }
			match component.kind {
				.root_dir {
					parts = parts[..1].clone(); kinds = kinds[..1].clone(); prefixes = prefixes[..1].clone()
					parts << style.primary_separator(); kinds << .root_dir; prefixes << false
				}
				.cur_dir {}
				.parent_dir {
					if kinds.len > 0 && kinds.last() == .normal { parts.delete_last(); kinds.delete_last(); prefixes.delete_last() }
				}
				else { parts << component.as_os_str(style); kinds << component.kind; prefixes << false }
			}
		}
		mut result := ''
		mut separator := false
		for i, part in parts {
			if separator && kinds[i] != .root_dir { result += style.primary_separator() }
			result += part
			separator = match kinds[i] { .root_dir { false } .prefix { prefixes[i] } else { true } }
		}
		return result
	}
	if path_components.has_root() {
		prefix_len := components.prefix_len()
		prefix := buffer[..prefix_len]
		buffer = prefix + *path
	} else {
		separator := if need_sep { style.primary_separator() } else { '' }
		buffer = buffer + separator + *path
	}
	return buffer
}
