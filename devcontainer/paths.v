// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainer

import encoding.utf8
import os

pub const native_platform_name = os.user_os()

enum PathPartKind {
	prefix
	root
	current
	parent
	normal
}

struct PathPart implements IClone {
	kind  PathPartKind
	start int
	end   int
	value string
}

struct PathParts implements IClone {
	windows    bool
	verbatim   bool
	drive      bool
	prefix_len int
	parts      []PathPart
}

fn path_drive_letter(character u8) bool {
	return (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`)
}

fn windows_path(_ string) bool {
	$if windows {
		return true
	} $else {
		return false
	}
}

fn path_separator(character u8, windows bool, verbatim bool) bool {
	return if verbatim {
		character == `\\`
	} else {
		character == `/` || (windows && character == `\\`)
	}
}

fn path_component_end(path string, start int, windows bool, verbatim bool) int {
	mut end := start
	for end < path.len && !path_separator(path[end], windows, verbatim) { end++ }
	return end
}

// Keep byte ranges as well as components. Rust parent()/strip_prefix() return
// slices of the original path, preserving separators inside the remaining path.
// Repeated separators and non-leading dots disappear only at component edges.
fn path_parts(path string, windows_hint bool) PathParts {
	windows := windows_hint || windows_path(path.clone())
	mut prefix_len := 0
	mut drive := false
	mut verbatim := false
	mut implicit_root := false
	if windows && path.len >= 2 && path_drive_letter(path[0]) && path[1] == `:` {
		prefix_len = 2
		drive = true
	} else if windows && path.starts_with('\\\\?\\') {
		verbatim = true
		if path.len >= 6 && path_drive_letter(path[4]) && path[5] == `:`
			&& (path.len == 6 || path_separator(path[6], true, false)) {
			prefix_len = 6
			// Prefix::is_drive covers ordinary Disk prefixes; verbatim disk
			// prefixes have an implicit root like other verbatim prefixes.
			implicit_root = true
		} else if path.starts_with('\\\\?\\UNC\\') {
			server_end := path_component_end(path.clone(), 8, true, true)
			share_end := if server_end < path.len {
				path_component_end(path.clone(), server_end + 1, true, true)
			} else {
				server_end
			}
			prefix_len = if share_end > server_end + 1 { share_end } else { server_end }
			implicit_root = true
		} else {
			prefix_len = path_component_end(path.clone(), 4, true, true)
			implicit_root = true
		}
	} else if windows && path.len >= 2 && path_separator(path[0], true, false) && path_separator(path[1], true, false) {
		if path.len >= 4 && path[2] == `.` && path_separator(path[3], true, false) {
			prefix_len = path_component_end(path.clone(), 4, true, false)
			implicit_root = true
		} else {
			server_end := path_component_end(path.clone(), 2, true, false)
			if server_end > 2 && server_end < path.len {
				share_end := path_component_end(path.clone(), server_end + 1, true, false)
				if share_end > server_end + 1 {
					prefix_len = share_end
					implicit_root = true
				}
			}
		}
	}
	mut parts := []PathPart{}
	if prefix_len > 0 {
		parts << PathPart{ kind: .prefix, end: prefix_len, value: path[..prefix_len].clone() }
	}
	physical_root := prefix_len < path.len && path_separator(path[prefix_len], windows, false)
	mut offset := prefix_len
	if physical_root || implicit_root {
		if physical_root { offset++ }
		parts << PathPart{
			kind:  .root
			start: prefix_len
			end:   offset
			value: if windows {
				'\\'
			} else {
				'/'
			}
		}
	}
	for offset < path.len {
		if path_separator(path[offset], windows, verbatim) {
			offset++
			continue
		}
		end := path_component_end(path.clone(), offset, windows, verbatim)
		value := path[offset..end].clone()
		if value != '.' || verbatim || (offset == prefix_len && !physical_root && !implicit_root) {
			kind := if value == '.' {
				PathPartKind.current
			} else if value == '..' {
				PathPartKind.parent
			} else {
				PathPartKind.normal
			}
			parts << PathPart{ kind: kind, start: offset, end: end, value: value.clone() }
		}
		offset = end
	}
	return PathParts{ windows: windows, verbatim: verbatim, drive: drive, prefix_len: prefix_len, parts: parts }
}

fn path_has_root(parts &PathParts) bool {
	for part in parts.parts { if part.kind == .root { return true } }
	return false
}

fn path_render_parts(parts []PathPart, windows bool, drive bool) string {
	separator := if windows { '\\' } else { '/' }
	mut rendered := ''
	mut need_separator := false
	for part in parts {
		if need_separator && part.kind != .root { rendered += separator }
		rendered += part.value
		need_separator = match part.kind {
			.root { false }
			.prefix { !drive && part.value.len > 0 }
			else { true }
		}
	}
	return rendered
}

pub fn path_is_absolute(path string) bool {
	parsed := path_parts(path, false)
	return path_has_root(&parsed) && (!parsed.windows || parsed.prefix_len > 0)
}

pub fn path_join(base string, child string) string {
	base_parts := path_parts(base.clone(), false)
	child_parts := path_parts(child.clone(), base_parts.windows)
	child_root := path_has_root(&child_parts)
	if child_parts.prefix_len > 0 || (!child_parts.windows && child_root) { return child.clone() }
	if base_parts.verbatim && child.len > 0 {
		mut combined := base_parts.parts.clone()
		for part in child_parts.parts {
			match part.kind {
				.root {
					if combined.len > 1 { combined = combined[..1].clone() }
					combined << part.clone()
				}
				.current {}
				.parent {
					if combined.len > 0 && combined.last().kind == .normal {
						combined.delete_last()
					}
				}
				else { combined << part.clone() }
			}
		}
		return path_render_parts(combined, true, base_parts.drive)
	}
	if child_root { return base[..base_parts.prefix_len].clone() + child }
	mut need_separator := base.len > 0 && !path_separator(base[base.len - 1], base_parts.windows, false)
	if base_parts.drive && base_parts.prefix_len == base.len { need_separator = false }
	if !need_separator { return base + child }
	return base + (if base_parts.windows { '\\' } else { '/' }) + child
}

pub fn path_parent(path string) ?string {
	parsed := path_parts(path.clone(), false)
	if parsed.parts.len == 0 || parsed.parts.last().kind in [.prefix, .root] { return none }
	if parsed.parts.len == 1 { return '' }
	return path[..parsed.parts[parsed.parts.len - 2].end].clone()
}

pub fn path_file_name(path string) ?string {
	parsed := path_parts(path, false)
	if parsed.parts.len == 0 || parsed.parts.last().kind != .normal { return none }
	name := parsed.parts.last().value.clone()
	// Every manifest caller pairs file_name() with OsStr::to_str().
	if !utf8.validate_str(name) { return none }
	return name
}

pub fn normalize_path(path string) string {
	parsed := path_parts(path, false)
	mut normalized := []PathPart{}
	for part in parsed.parts {
		match part.kind {
			.current {}
			.parent {
				// util::paths::normalize_path calls PathBuf::pop(): walking
				// above a root or prefix leaves that root or prefix intact.
				if normalized.len > 0 && normalized.last().kind !in [.root, .prefix] {
					normalized.delete_last()
				}
			}
			else { normalized << part.clone() }
		}
	}
	return path_render_parts(normalized, parsed.windows, parsed.drive)
}

fn path_equal_component(left &PathPart, right &PathPart, windows bool) bool {
	if left.kind != right.kind { return false }
	if left.kind == .root { return true }
	if left.kind != .prefix || !windows { return left.value == right.value }
	left_value := left.value.replace('\\', '/')
	right_value := right.value.replace('\\', '/')
	if left_value.len == 2 && right_value.len == 2 && left_value[1] == `:` && right_value[1] == `:` {
		return left_value.to_upper() == right_value.to_upper()
	}
	if left_value.len == 6 && right_value.len == 6 && left_value.starts_with('//?/') && right_value.starts_with('//?/') && left_value[5] == `:` && right_value[5] == `:` {
		return left_value.to_upper() == right_value.to_upper()
	}
	return left_value == right_value
}

pub fn path_relative(root string, path string) !string {
	windows := windows_path(root.clone()) || windows_path(path.clone())
	base := path_parts(root, windows)
	target := path_parts(path.clone(), windows)
	if base.parts.len > target.parts.len { return error('Path is not inside its parent') }
	for index, part in base.parts {
		if !path_equal_component(&part, &target.parts[index], windows) {
			return error('Path is not inside its parent')
		}
	}
	if base.parts.len == target.parts.len { return '' }
	return path[target.parts[base.parts.len].start..target.parts.last().end].clone()
}

pub fn normalize_label_path(path string, windows bool) string {
	if !windows { return path.clone() }
	normalized := path.replace('/', '\\')
	if normalized.len >= 2 && normalized[1] == `:` {
		return normalized[..1].to_lower() + normalized[1..]
	}
	return normalized
}
