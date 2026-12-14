// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import encoding.utf8
import modules.foundation.pathcomponents

// Projection of pinned path::RelPath::new. Native absolute Path operations
// remain host methods so Windows prefixes and non-UTF-8 OS paths stay native.
pub fn relative_path(raw &string, style PathStyle) !string {
	if !utf8.validate_str(*raw) { return error('non utf-8 path') }
	mut path := raw.clone()
	for path.starts_with('./') || (style == .windows && path.starts_with('.\\')) {
		path = path[2..].clone()
	}
	for path.len > 1 && (path.ends_with('/') || (style == .windows && path.ends_with('\\'))) {
		path = path[..path.len - 1].clone()
	}
	style_for_parser := if style == .windows {
		pathcomponents.PathStyle.windows
	} else {
		pathcomponents.PathStyle.unix
	}
	prefix := pathcomponents.parse_prefix(style_for_parser, &path)
	prefix_len := if value := prefix { value.len() } else { 0 }
	physical_root := path.len > prefix_len && style_for_parser.is_sep_byte(path[prefix_len])
	rooted := physical_root || if value := prefix { value.has_implicit_root() } else { false }
	if rooted { return error('absolute path not allowed') }
	if style == .windows { path = path.replace('\\', '/') }
	mut components := []string{}
	for component in path.split('/') {
		if component == '' || component == '.' { continue }
		if component == '..' {
			if components.len == 0 { return error('path is not relative') }
			drop_owned(components.pop())
		} else {
			append_line(mut components, component.clone())
		}
	}
	return components.join('/')
}

pub fn strip_relative_prefix(path &string, prefix &string) ?string {
	if prefix.len == 0 { return path.clone() }
	if *path == *prefix { return ''.to_owned() }
	if path.starts_with('${*prefix}/') { return (*path)[prefix.len + 1..].clone() }
	return none
}

fn event_relative_path(path &string, root &string, worktree &Worktree, host &Host) ?string {
	if relative := relative_path(path, worktree.path_style) {
		return strip_relative_prefix(&relative, root)
	}
	suffix := host.strip_absolute_prefix(path, &worktree.absolute_path) or { return none }
	return relative_path(&suffix, worktree.path_style) or { return none }
}
