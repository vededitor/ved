// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

pub interface ImageHost {
mut:
	path_from_text(value &string) Path
	native_path_is_absolute(path &Path) bool
	path_exists(path &Path) bool
	join_path(root &Path, suffix &string) Path
}

pub fn resolve_agent_image(dest_url &string, worktree_roots &[]Path, mut host ImageHost) []ImageSource {
	if dest_url.starts_with('http://') || dest_url.starts_with('https://') {
		return [ImageSource{ kind: .uri, uri: dest_url.clone() }]
	}
	mut path := host.path_from_text(dest_url)
	defer { path.drop() }
	if host.native_path_is_absolute(&path) && host.path_exists(&path) {
		return [ImageSource{ kind: .path, paths: [path.clone()] }]
	}
	for root in worktree_roots {
		mut absolute := host.join_path(root, dest_url)
		defer { absolute.drop() }
		if host.path_exists(&absolute) {
			return [ImageSource{ kind: .path, paths: [absolute.clone()] }]
		}
	}
	return []ImageSource{}
}

pub interface PathHost {
mut:
	project_path_style(project &Handle) PathStyle
	sanitized_path(path &Path) Path
	style_is_absolute(path &Path, style PathStyle) bool
	path_utf8(path &Path) ?string
	absolute_project_path(project &Handle, path &Path) []ProjectPath
	worktree_for_id(project &Handle, id u64) []Handle
	worktree_absolute_path(worktree &Handle) Path
	visible_worktrees(project &Handle) []Handle
	worktree_id(worktree &Handle) u64
	worktree_root_name(worktree &Handle) Path
	strip_path_prefix(path &Path, prefix &Path) []Path
	new_relative_path(path &Path, style PathStyle) !RelativePath
	has_open_buffer(project &Handle, path &ProjectPath) bool
	project_entry(project &Handle, path &ProjectPath) ?Entry
	worktree_entry(worktree &Handle, prefix &string) ?Entry
	valid_relative_component(component &string) bool
}

fn separator(value u8, style PathStyle) bool {
	return value == `/` || style == .windows && value == `\\`
}

fn components(value &string, style PathStyle) []string {
	mut result := []string{}
	mut start := 0
	for i in 0 .. value.len {
		if separator((*value)[i], style) {
			result << (*value)[start..i]
			start = i + 1
		}
	}
	result << (*value)[start..]
	return result
}

fn validate_path(project &Handle, project_path &ProjectPath, relative_path &string, style PathStyle, mut host PathHost) bool {
	if !host.has_open_buffer(project, project_path) {
		entry := host.project_entry(project, project_path) or { return false }
		if !entry.is_file { return false }
	}
	mut trees := host.worktree_for_id(project, project_path.worktree_id)
	defer { unsafe { trees.free() } }
	if trees.len == 0 { return false }
	mut tree := trees[0].clone()
	defer { tree.drop() }
	mut prefix := ''
	for component in components(relative_path, style) {
		if component == '' || component == '.' { continue }
		if component == '..' {
			entry := host.worktree_entry(&tree, &prefix) or { return false }
			if !entry.is_dir || entry.canonical_path_exists || prefix.len == 0 { return false }
			if slash := prefix.last_index('/') { prefix = prefix[..slash] } else { prefix = '' }
		} else {
			if !host.valid_relative_component(&component) { return false }
			prefix = if prefix.len == 0 { component.clone() } else { prefix + '/' + component }
		}
	}
	return true
}

pub fn project_path_for_file_link(project &Handle, input &Path, mut host PathHost) []ProjectPath {
	style := host.project_path_style(project)
	mut path := host.sanitized_path(input)
	defer { path.drop() }
	if host.style_is_absolute(&path, style) {
		mut projects := host.absolute_project_path(project, &path)
		defer { unsafe { projects.free() } }
		if projects.len == 0 { return []ProjectPath{} }
		mut project_path := projects[0].clone()
		defer { project_path.drop() }
		mut trees := host.worktree_for_id(project, project_path.worktree_id)
		defer { unsafe { trees.free() } }
		if trees.len == 0 { return []ProjectPath{} }
		mut tree := trees[0].clone()
		defer { tree.drop() }
		mut root := host.worktree_absolute_path(&tree)
		defer { root.drop() }
		root_text := host.path_utf8(&root) or { return []ProjectPath{} }
		mut root_length := root_text.len
		for root_length > 0 && separator(root_text[root_length - 1], style) { root_length-- }
		path_text := host.path_utf8(&path) or { return []ProjectPath{} }
		if root_length > path_text.len || root_length < path_text.len && path_text[root_length] & 0xc0 == 0x80 {
			return []ProjectPath{}
		}
		mut start := root_length
		for start < path_text.len && separator(path_text[start], style) { start++ }
		relative := &path_text[start..]
		if validate_path(project, &project_path, relative, style, mut host) {
			return [project_path.clone()]
		}
		return []ProjectPath{}
	}
	mut trees := host.visible_worktrees(project)
	defer { unsafe { trees.free() } }
	for tree in &trees {
		mut root_name := host.worktree_root_name(tree)
		defer { root_name.drop() }
		mut relatives := host.strip_path_prefix(&path, &root_name)
		defer { unsafe { relatives.free() } }
		relatives << path.clone()
		for relative_path in &relatives {
			mut relative := host.new_relative_path(relative_path, style) or { continue }
			defer { relative.drop() }
			mut candidate := ProjectPath{ worktree_id: host.worktree_id(tree), path: relative.clone() }
			defer { candidate.drop() }
			text := host.path_utf8(relative_path) or { continue }
			if validate_path(project, &candidate, &text, style, mut host) {
				return [candidate.clone()]
			}
		}
	}
	return []ProjectPath{}
}
