// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

// SanitizedPath delegates Windows verbatim-prefix simplification to dunce.
// The host performs that operation; lexical path comparison never strips a
// prefix or treats a reserved/long/device name as an ordinary DOS path.
pub fn normalize_native_path(path string, fs &FsBridge) !string {
	if fs.style == .posix { return path.clone() }
	reply := fs.call(FsRequest{ operation: .sanitized_path, path: path })!
	return reply.path
}

pub fn native_rel_path(path string, style gitstore.PathStyle) !string {
	if utf8_prefix_length(path.bytes(), true) != path.len {
		return error('non utf-8 path')
	}
	mut relative := path.clone()
	for relative.starts_with('./') || (style == .windows && relative.starts_with('.\\')) {
		relative = relative[2..].clone()
	}
	for relative.len > 1 && (relative.ends_with('/') || (style == .windows && relative.ends_with('\\'))) {
		relative = relative[..relative.len - 1].clone()
	}
	if native_path_has_root(relative.clone(), style) {
		return error('absolute path not allowed: ${relative}')
	}
	text := if style == .windows { relative.replace('\\', '/') } else { relative.clone() }
	mut normalized := []string{}
	for component in text.split('/') {
		if component in ['', '.'] { continue }
		if component == '..' {
			if normalized.len == 0 { return error('path is not relative: ${relative}') }
			normalized.delete_last()
		} else {
			normalized << component.clone()
		}
	}
	return normalized.join('/')
}

// These keys follow std::path::Component/Prefix ordering. Offsets retain the
// original spelling for strip_prefix and parent, including verbatim paths.
enum NativePathComponentKind {
	prefix
	root
	current
	parent
	normal
}

struct NativePathComponent implements IClone {
	kind        NativePathComponentKind
	prefix_kind int
	first       string
	second      string
	start       int
	end         int
}

struct NativePathPrefix implements IClone {
	present bool
	length  int
	kind    int
	first   string
	second  string
}

fn native_path_drive_letter(value u8) bool {
	return (value >= `A` && value <= `Z`) || (value >= `a` && value <= `z`)
}

fn native_path_next_part(path string, start int, verbatim bool) (string, int) {
	mut end := start
	for end < path.len && path[end] != `\\` && (verbatim || path[end] != `/`) { end++ }
	return path[start..end].clone(), if end < path.len { end + 1 } else { end }
}

fn native_path_prefix(path string, style gitstore.PathStyle) NativePathPrefix {
	if style != .windows { return NativePathPrefix{} }
	spelling := path.replace('\\', '/')
	if spelling.starts_with('//') {
		if path.starts_with('\\\\?\\') {
			if spelling.starts_with('//?/UNC/') {
				server, rest := native_path_next_part(path.clone(), 8, true)
				share, _ := native_path_next_part(path.clone(), rest, true)
				return NativePathPrefix{
					present: true
					length:  8 + server.len + if share.len > 0 { 1 + share.len } else { 0 }
					kind:    1
					first:   server
					second:  share
				}
			}
			if path.len >= 6 && native_path_drive_letter(path[4]) && path[5] == `:`
				&& (path.len == 6 || path[6] in [`/`, `\\`]) {
				return NativePathPrefix{ present: true, length: 6, kind: 2, first: path[4..5].to_upper() }
			}
			prefix, _ := native_path_next_part(path.clone(), 4, true)
			return NativePathPrefix{ present: true, length: 4 + prefix.len, kind: 0, first: prefix }
		}
		if spelling.starts_with('//./') {
			prefix, _ := native_path_next_part(path.clone(), 4, false)
			return NativePathPrefix{ present: true, length: 4 + prefix.len, kind: 3, first: prefix }
		}
		server, rest := native_path_next_part(path.clone(), 2, false)
		share, _ := native_path_next_part(path.clone(), rest, false)
		if server.len > 0 && share.len > 0 {
			return NativePathPrefix{ present: true, length: 3 + server.len + share.len, kind: 4, first: server, second: share }
		}
	} else if path.len >= 2 && native_path_drive_letter(path[0]) && path[1] == `:` {
		return NativePathPrefix{ present: true, length: 2, kind: 5, first: path[..1].to_upper() }
	}
	return NativePathPrefix{}
}

fn native_path_components(path string, style gitstore.PathStyle) []NativePathComponent {
	prefix := native_path_prefix(path.clone(), style)
	verbatim := prefix.present && prefix.kind <= 2
	physical_root := path.len > prefix.length && (path[prefix.length] == `/`
		|| (style == .windows && path[prefix.length] == `\\`))
	implicit_root := prefix.present && prefix.kind != 5
	mut components := []NativePathComponent{}
	if prefix.present {
		components << NativePathComponent{ kind: .prefix, prefix_kind: prefix.kind, first: prefix.first, second: prefix.second, end: prefix.length }
	}
	mut start := prefix.length
	if physical_root {
		components << NativePathComponent{ kind: .root, start: start, end: start + 1 }
		start++
	} else if implicit_root && !verbatim {
		components << NativePathComponent{ kind: .root, start: start, end: start }
	} else if !prefix.present && path.len > start && path[start] == `.`
		&& (path.len == start + 1 || path[start + 1] == `/`
			|| (style == .windows && path[start + 1] == `\\`)) {
		components << NativePathComponent{ kind: .current, first: '.', start: start, end: start + 1 }
		start++
	}
	mut end := start
	for end <= path.len {
		separator := end == path.len || (if verbatim {
			path[end] == `\\`
		} else {
			path[end] == `/` || (style == .windows && path[end] == `\\`)
		})
		if !separator {
			end++
			continue
		}
		part := path[start..end].clone()
		if part.len > 0 && (part != '.' || verbatim) {
			kind := if part == '.' {
				NativePathComponentKind.current
			} else if part == '..' {
				NativePathComponentKind.parent
			} else {
				NativePathComponentKind.normal
			}
			components << NativePathComponent{ kind: kind, first: part, start: start, end: end }
		}
		end++
		start = end
	}
	return components.clone()
}

pub fn native_path_has_root(path string, style gitstore.PathStyle) bool {
	prefix := native_path_prefix(path.clone(), style)
	return (path.len > prefix.length && (path[prefix.length] == `/`
		|| (style == .windows && path[prefix.length] == `\\`))) || (prefix.present && prefix.kind != 5)
}

fn compare_native_component(left &NativePathComponent, right &NativePathComponent) int {
	if left.kind != right.kind { return if int(left.kind) < int(right.kind) { -1 } else { 1 } }
	if left.kind == .prefix && left.prefix_kind != right.prefix_kind {
		return if left.prefix_kind < right.prefix_kind { -1 } else { 1 }
	}
	if left.first != right.first { return if left.first < right.first { -1 } else { 1 } }
	if left.second != right.second { return if left.second < right.second { -1 } else { 1 } }
	return 0
}

pub fn compare_native_paths(left string, right string, style gitstore.PathStyle) int {
	a := native_path_components(left, style)
	b := native_path_components(right, style)
	for i in 0 .. if a.len < b.len { a.len } else { b.len } {
		comparison := compare_native_component(a[i], b[i])
		if comparison != 0 { return comparison }
	}
	return if a.len < b.len {
		-1
	} else if a.len > b.len {
		1
	} else {
		0
	}
}

pub fn native_paths_equal(left string, right string, style gitstore.PathStyle) bool {
	return compare_native_paths(left, right, style) == 0
}

pub fn native_path_depth(path string, style gitstore.PathStyle) int {
	return native_path_components(path, style).len
}

pub fn native_path_starts_with(path string, prefix string, style gitstore.PathStyle) bool {
	a := native_path_components(path, style)
	b := native_path_components(prefix, style)
	if a.len < b.len { return false }
	for i, component in b { if compare_native_component(a[i], component) != 0 { return false } }
	return true
}

pub fn native_path_ends_with(path string, suffix string, style gitstore.PathStyle) bool {
	a := native_path_components(path, style)
	b := native_path_components(suffix, style)
	if a.len < b.len { return false }
	for i, component in b {
		if compare_native_component(a[a.len - b.len + i], component) != 0 { return false }
	}
	return true
}

pub fn native_strip_prefix(path string, prefix string, style gitstore.PathStyle) ?string {
	a := native_path_components(path.clone(), style)
	b := native_path_components(prefix, style)
	if a.len < b.len { return none }
	for i, component in b { if compare_native_component(a[i], component) != 0 { return none } }
	if a.len == b.len { return '' }
	return path[a[b.len].start..a.last().end].clone()
}

pub fn native_path_parent(path string, style gitstore.PathStyle) ?string {
	components := native_path_components(path.clone(), style)
	if components.len == 0 || components.last().kind in [.prefix, .root] { return none }
	if components.len == 1 { return '' }
	return path[..components[components.len - 2].end].clone()
}

pub fn native_file_name(path string, style gitstore.PathStyle) ?string {
	components := native_path_components(path, style)
	if components.len == 0 || components.last().kind != .normal { return none }
	return components.last().first.clone()
}

pub fn native_path_extension(path string, style gitstore.PathStyle) ?string {
	name := native_file_name(path, style) or { return none }
	index := name.last_index('.') or { return none }
	if index == 0 { return none }
	return name[index + 1..].clone()
}

pub fn native_path_has_component(path string, name string, style gitstore.PathStyle) bool {
	for component in native_path_components(path, style) {
		if component.kind == .normal && component.first == name { return true }
	}
	return false
}

pub fn native_path_list_contains(paths []string, path string, style gitstore.PathStyle) bool {
	for candidate in paths { if native_paths_equal(candidate, path.clone(), style) { return true } }
	return false
}
