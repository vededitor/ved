// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

import encoding.utf8
import strconv

pub struct PathPosition implements IClone {
pub:
	path   string
	row    ?u32
	column ?u32
}

// Utilities from sibling util::markdown, retained here as small pure helpers.
// URI fragments remain part of absolute URLs, including non-HTTP schemes.
pub fn split_local_url_fragment(url &string) (string, string) {
	if has_uri_scheme(url) { return url.clone(), ''.to_owned() }
	if index := url.index('#') { return (*url)[..index], (*url)[index + 1..] }
	return url.clone(), ''.to_owned()
}

fn has_uri_scheme(url &string) bool {
	if url.len == 0 || !ascii_alpha((*url)[0]) { return false }
	for b in (*url).bytes()[1..] {
		if b == `:` { return true }
		if !ascii_alpha(b) && !(b >= `0` && b <= `9`) && b !in [`+`, `-`, `.`] { return false }
	}
	return false
}

fn ascii_alpha(c u8) bool { return (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) }

pub fn source_position_from_fragment(fragment &string) ?SourcePosition {
	mut value := if fragment.starts_with('L') { (*fragment)[1..] } else { fragment.clone() }
	if dash := value.index('-') { value = value[..dash] }
	mut split := -1
	for i, c in value.bytes() {
		if c in [`,`, `:`, `C`] {
			split = i
			break
		}
	}
	line := if split < 0 { value.clone() } else { value[..split] }
	row := parse_u32(&line) or { return none }
	if row == 0 { return none }
	mut column := u32(0)
	if split >= 0 {
		raw := value[split + 1..]
		parsed := parse_u32(&raw) or { u32(0) }
		if parsed > 0 { column = parsed - 1 }
	}
	return SourcePosition{ row: row - 1, column: column }
}

fn parse_u32(value &string) ?u32 {
	if value.len == 0 { return none }
	for c in value.bytes() { if c < `0` || c > `9` { return none } }
	parsed := strconv.parse_uint(*value, 10, 32) or { return none }
	return u32(parsed)
}

pub fn decode_url_path(url &string) string {
	mut result := []u8{cap: url.len}
	mut i := 0
	for i < url.len {
		if (*url)[i] == `%` && i + 2 < url.len {
			hi := hex_nibble((*url)[i + 1])
			lo := hex_nibble((*url)[i + 2])
			if hi >= 0 && lo >= 0 {
				result << u8(hi * 16 + lo)
				i += 3
				continue
			}
		}
		result << (*url)[i]
		i++
	}
	decoded := result.bytestr()
	if !utf8.validate_str(decoded) { return url.clone() }
	return decoded.clone()
}

fn hex_nibble(c u8) int {
	if c >= `0` && c <= `9` { return int(c - `0`) }
	if c >= `a` && c <= `f` { return int(c - `a`) + 10 }
	if c >= `A` && c <= `F` { return int(c - `A`) + 10 }
	return -1
}

fn is_separator(c u8, style PathStyle) bool { return c == `/` || (style == .windows && c == `\\`) }

fn has_root(path &string, style PathStyle) bool {
	if path.len == 0 { return false }
	if is_separator((*path)[0], style) { return true }
	return style == .windows && path.len >= 3 && ascii_alpha((*path)[0]) && (*path)[1] == `:` && is_separator((*path)[2], style)
}

fn is_absolute(path &string, style PathStyle) bool {
	if style == .posix { return path.starts_with('/') }
	return path.starts_with('\\\\') || path.starts_with('//') || (path.len >= 3 && ascii_alpha((*path)[0]) && (*path)[1] == `:` && is_separator((*path)[2], style))
}

fn parent_path(path &string, style PathStyle) string {
	mut end := path.len
	for end > 1 && is_separator((*path)[end - 1], style) { end-- }
	for i := end - 1; i >= 0; i-- {
		if is_separator((*path)[i], style) {
			return if i == 0 { (*path)[..1] } else { (*path)[..i] }
		}
	}
	return ''.to_owned()
}

fn join_path(base &string, child &string, style PathStyle) string {
	if has_root(child, style) { return child.clone() }
	if base.len == 0 { return child.clone() }
	sep := if style == .windows { '\\' } else { '/' }
	if is_separator((*base)[base.len - 1], style) { return *base + *child }
	return *base + sep + *child
}

fn normalize_path(path &string, style PathStyle) string {
	value := if style == .windows { path.replace('\\', '/') } else { path.clone() }
	mut prefix := ''
	mut tail := value.clone()
	if style == .windows && value.len >= 2 && value[1] == `:` {
		prefix = value[..2]
		tail = value[2..]
	}
	rooted := tail.starts_with('/')
	mut components := []string{}
	for component in tail.split('/') {
		if component.len == 0 || component == '.' { continue }
		if component == '..' {
			if components.len > 0 && components.last() != '..' {
				components.delete_last()
			} else if !rooted {
				components << '..'
			}
		} else {
			components << component.clone()
		}
	}
	root := if rooted { '/' } else { '' }
	result := prefix + root + components.join('/')
	return if style == .windows { result.replace('/', '\\') } else { result.clone() }
}

fn relative_valid(path &string, style PathStyle) bool {
	if has_root(path, style) { return false }
	if style == .windows && path.len >= 2 && (*path)[1] == `:` { return false }
	normalized := if style == .windows { path.replace('\\', '/') } else { path.clone() }
	for part in normalized.split('/') {
		if part == '..' || part == '.' { return false }
	}
	return true
}

pub fn resolve_project_path_for_preview_image(decoded &string, workspace_relative &[]string, source &ProjectPath, project &ProjectSnapshot) []ProjectPath {
	mut wi := -1
	for i in 0 .. project.worktrees.len {
		if project.worktrees[i].id == source.worktree_id {
			wi = i
			break
		}
	}
	if wi < 0 { return []ProjectPath{} }
	style := project.worktrees[wi].path_style
	if workspace_relative.len == 0 && is_absolute(decoded, style) {
		for tree in project.worktrees {
			prefix := tree.root.clone()
			sep := if tree.path_style == .windows { '\\' } else { '/' }
			root_prefix := prefix.trim_right('/\\') + sep
			if decoded.starts_with(root_prefix) {
				return [ProjectPath{ worktree_id: tree.id, path: (*decoded)[root_prefix.len..] }]
			}
		}
		return []ProjectPath{}
	}
	if source.path.len == 0 { return []ProjectPath{} }
	directory := parent_path(&source.path, style)
	path := if workspace_relative.len > 0 {
		workspace_relative[0].clone()
	} else {
		joined := join_path(&directory, decoded, style)
		normalize_path(&joined, style)
	}
	if !relative_valid(&path, style) { return []ProjectPath{} }
	return [ProjectPath{ worktree_id: source.worktree_id, path: path }]
}

pub fn resolve_preview_image(url &string, base_directory &string, workspace_directory &string, project &[]ProjectSnapshot, source_path &[]ProjectPath, client_style PathStyle, host &Host) []ImageSource {
	if url.starts_with('data:') { return []ImageSource{} }
	if url.starts_with('http://') || url.starts_with('https://') {
		return [ImageSource{ kind: .uri, path: url.clone() }]
	}
	decoded := decode_url_path(url)
	mut workspace_relative := []string{}
	if decoded.starts_with('/') || decoded.starts_with('\\') { workspace_relative << decoded[1..] }
	if project.len == 1 && source_path.len == 1 {
		source_snapshot := source_path[0].clone()
		project_snapshot := project[0].clone()
		paths := resolve_project_path_for_preview_image(&decoded, &workspace_relative, &source_snapshot, &project_snapshot)
		if paths.len > 0 {
			for tree in project[0].worktrees {
				if tree.id != paths[0].worktree_id { continue }
				if !tree.is_local {
					return [ImageSource{ kind: .project, project: [project[0].handle.downgrade()], project_path: paths.clone() }]
				}
				path := join_path(&tree.root, &paths[0].path, tree.path_style)
				if host.path_exists(&path) { return [ImageSource{ kind: .path, path: path }] }
				return []ImageSource{}
			}
			return []ImageSource{}
		} else if project[0].is_remote {
			return []ImageSource{}
		}
	}
	mut path := ''
	if workspace_relative.len > 0 && workspace_directory.len > 0 {
		// A second leading separator remains rooted and must not replace the
		// workspace root during joining.
		relative := workspace_relative[0].clone()
		if has_root(&relative, client_style) { return []ImageSource{} }
		joined := join_path(workspace_directory, &relative, client_style)
		path = normalize_path(&joined, client_style)
	} else if has_root(&decoded, client_style) {
		path = decoded.clone()
	} else {
		if base_directory.len == 0 { return []ImageSource{} }
		joined := join_path(base_directory, &decoded, client_style)
		path = normalize_path(&joined, client_style)
	}
	if host.path_exists(&path) { return [ImageSource{ kind: .path, path: path }] }
	return []ImageSource{}
}
