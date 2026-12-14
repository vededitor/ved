// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

struct StyledPathParts implements IClone {
	prefix        string
	rooted        bool
	physical_root bool
	verbatim      bool
	parts         []string
	starts        []int
	ends          []int
}

pub fn PathStyle.local() PathStyle {
	$if windows {
		return .windows
	}
	return .posix
}

pub fn (style PathStyle) primary_separator() string {
	return if style == .windows { '\\' } else { '/' }
}

fn path_drive_letter(byte u8) bool {
	return (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`)
}

fn (style PathStyle) path_parts(path string) StyledPathParts {
	verbatim := style == .windows && path.starts_with('\\\\?\\')
	text := if style == .windows && !verbatim { path.replace('\\', '/') } else { path.clone() }
	separator := if verbatim { '\\' } else { '/' }
	mut prefix_len := 0
	mut implicit_root := false
	if style == .windows {
		if verbatim {
			if path.starts_with('\\\\?\\UNC\\') {
				pieces := path[8..].split('\\')
				server := pieces[0]
				share := if pieces.len > 1 { pieces[1] } else { '' }
				prefix_len = 8 + server.len + if share.len > 0 { 1 + share.len } else { 0 }
			} else {
				tail := path[4..]
				if tail.len >= 2 && path_drive_letter(tail[0]) && tail[1] == `:` && (tail.len == 2 || tail[2] == `\\`) {
					prefix_len = 6
				} else {
					prefix_len = 4 + (tail.index('\\') or { tail.len })
				}
			}
		} else if text.starts_with('//./') {
			prefix_len = 4 + (text[4..].index('/') or { text.len - 4 })
			implicit_root = true
		} else if text.starts_with('//') {
			pieces := text[2..].split('/')
			if pieces.len >= 2 && pieces[0].len > 0 && pieces[1].len > 0 {
				prefix_len = 2 + pieces[0].len + 1 + pieces[1].len
				implicit_root = true
			}
		} else if text.len >= 2 && path_drive_letter(text[0]) && text[1] == `:` {
			prefix_len = 2
		}
	}
	body := text[prefix_len..]
	physical_root := body.starts_with(separator)
	rooted := physical_root || implicit_root
	has_root := rooted || verbatim
	include_current := !has_root && (body == '.' || body.starts_with('.' + separator))
	mut parts := []string{}
	mut starts := []int{}
	mut ends := []int{}
	mut offset := prefix_len
	for part in body.split(separator) {
		if part.len > 0 && (part != '.' || verbatim || (include_current && offset == prefix_len)) {
			parts << part.clone()
			starts << offset
			ends << offset + part.len
		}
		offset += part.len + 1
	}
	return StyledPathParts{ prefix: path[..prefix_len].clone(), rooted: rooted, physical_root: physical_root, verbatim: verbatim, parts: parts, starts: starts, ends: ends }
}

fn (style PathStyle) collect_parts(parts StyledPathParts) string {
	separator := style.primary_separator()
	mut result := parts.prefix.clone()
	if parts.rooted { result += separator }
	for i, part in parts.parts {
		if i > 0 { result += separator }
		result += part
	}
	return result
}

pub fn (style PathStyle) has_root(path string) bool {
	parsed := style.path_parts(path)
	return parsed.rooted || parsed.verbatim
}

// Native Path::is_absolute also requires a Windows prefix. A lone root or
// repeated leading separators without a valid UNC server/share are relative
// to the current drive, even though has_root is true.
pub fn (style PathStyle) is_absolute(path string) bool {
	parsed := style.path_parts(path)
	return (parsed.rooted || parsed.verbatim) && (style == .posix || parsed.prefix.len > 0)
}

pub fn (style PathStyle) join(left string, right string) string {
	right_parts := style.path_parts(right.clone())
	left_parts := style.path_parts(left.clone())
	if right_parts.prefix.len > 0 || (style == .posix && right_parts.rooted) {
		return right.clone()
	}
	separator := style.primary_separator()
	if left_parts.verbatim && right.len > 0 {
		mut parts := left_parts.parts.clone()
		mut rooted := left_parts.rooted
		if right_parts.rooted {
			parts.clear()
			rooted = true
		}
		for part in right_parts.parts {
			if part == '.' { continue }
			if part == '..' {
				if parts.len > 0 && parts.last() !in ['.', '..'] { parts.delete_last() }
			} else {
				parts << part.clone()
			}
		}
		mut prefix := left_parts.prefix.clone()
		if !rooted && parts.len > 0 { prefix += separator }
		return style.collect_parts(StyledPathParts{ prefix: prefix, rooted: rooted, parts: parts })
	}
	if right_parts.rooted { return left_parts.prefix + right }
	bare_drive := style == .windows && left_parts.prefix.len == 2 && left.len == 2
	return if left.len == 0 || left.ends_with('/') || (style == .windows && left.ends_with('\\')) || bare_drive {
		left + right
	} else {
		left + separator + right
	}
}

pub fn (style PathStyle) normalize_lexically(path string) string {
	parsed := style.path_parts(path.clone())
	mut parts := []string{}
	for part in parsed.parts {
		if part == '.' { continue }
		if part == '..' {
			if parts.len > 0 && parts.last() != '..' {
				parts.delete_last()
			} else if !parsed.rooted {
				parts << part.clone()
			}
		} else {
			parts << part.clone()
		}
	}
	result := style.collect_parts(StyledPathParts{ prefix: parsed.prefix.clone(), rooted: parsed.rooted, parts: parts })
	return if result.len == 0 && path.len > 0 { '.' } else { result }
}

pub fn (style PathStyle) file_name(path string) ?string {
	parts := style.path_parts(path)
	if parts.parts.len == 0 || parts.parts.last() in ['.', '..'] { return none }
	return parts.parts.last().clone()
}

pub fn (style PathStyle) parent(path string) ?string {
	parsed := style.path_parts(path.clone())
	if parsed.parts.len == 0 { return none }
	end := if parsed.parts.len > 1 {
		parsed.ends[parsed.parts.len - 2]
	} else {
		parsed.prefix.len + int(parsed.physical_root)
	}
	return path[..end].clone()
}

fn styled_prefix_equal(left string, right string, style PathStyle) bool {
	if style == .posix { return left == right }
	if left.len == 2 && right.len == 2 && left[1] == `:` && right[1] == `:` {
		return left.to_upper() == right.to_upper()
	}
	if left.starts_with('\\\\?\\') || right.starts_with('\\\\?\\') {
		if left.len == 6 && right.len == 6 && left[5] == `:` && right[5] == `:` {
			return left.to_upper() == right.to_upper()
		}
		return left == right
	}
	return left.replace('\\', '/') == right.replace('\\', '/')
}

pub fn (style PathStyle) starts_with(path string, prefix string) bool {
	actual := style.path_parts(path)
	base := style.path_parts(prefix)
	if base.prefix.len == 0 && !base.rooted && base.parts.len == 0 { return true }
	if !styled_prefix_equal(actual.prefix, base.prefix, style) || actual.parts.len < base.parts.len {
		return false
	}
	if (base.rooted && !actual.rooted) || (!base.rooted && actual.rooted && base.parts.len > 0) {
		return false
	}
	for i, part in base.parts { if actual.parts[i] != part { return false } }
	return true
}

pub fn (style PathStyle) strip_prefix(path string, prefix string) ?string {
	if !style.starts_with(path.clone(), prefix.clone()) { return none }
	actual := style.path_parts(path.clone())
	base := style.path_parts(prefix)
	end := if actual.parts.len > 0 {
		actual.ends.last()
	} else {
		actual.prefix.len + int(actual.physical_root)
	}
	if base.prefix.len == 0 && !base.rooted && base.parts.len == 0 { return path[..end].clone() }
	if base.parts.len == 0 && !base.rooted && actual.rooted {
		return path[actual.prefix.len..end].clone()
	}
	if base.parts.len >= actual.parts.len { return '' }
	return path[actual.starts[base.parts.len]..end].clone()
}

pub fn repo_path_from_native(path string, style PathStyle) !string {
	if style.has_root(path.clone()) { return error('absolute path not allowed: ${path}') }
	mut result := []string{}
	text := if style == .windows { path.replace('\\', '/') } else { path.clone() }
	for part in text.split('/') {
		if part in ['', '.'] { continue }
		if part == '..' {
			if result.len == 0 { return error('path is not relative: ${path}') }
			result.delete_last()
		} else {
			result << part.clone()
		}
	}
	return result.join('/')
}

pub fn repo_path_from_proto(path string) !string {
	mut trimmed := path.clone()
	for trimmed.starts_with('./') { trimmed = trimmed[2..].clone() }
	for trimmed.ends_with('/') && trimmed.len > 1 { trimmed = trimmed[..trimmed.len - 1].clone() }
	if PathStyle.posix.has_root(trimmed.clone()) {
		return error('absolute path not allowed: ${path}')
	}
	if trimmed == '' { return '' }
	for part in trimmed.split('/') {
		if part in ['', '.', '..'] { return error('invalid relative path ${path}') }
	}
	return trimmed
}

pub fn worktrees_directory_for_repo(anchor string, setting string, style PathStyle) !string {
	// Validate the original string before removing separators: "///" is rooted.
	if style.has_root(setting.clone()) {
		return error('git.worktree_directory must be a relative path, got: ${setting}')
	}
	if setting.len == 0 { return error('git.worktree_directory must not be empty') }
	trimmed := setting.trim_right('/\\')
	if trimmed == '..' {
		return error('git.worktree_directory must not be ".." (use "../some-name" instead)')
	}
	mut resolved := style.normalize_lexically(style.join(anchor.clone(), trimmed))
	if !style.starts_with(resolved.clone(), anchor.clone()) {
		if name := style.file_name(anchor.clone()) {
			resolved = style.normalize_lexically(style.join(resolved, name))
		}
	}
	parent := style.parent(anchor.clone()) or { anchor.clone() }
	if !style.starts_with(resolved.clone(), parent) {
		return error('git.worktree_directory resolved to ${resolved}, which is outside the project root and its parent directory. It must resolve to a subdirectory of ${anchor} or a sibling of it.')
	}
	return resolved
}

pub fn repo_identity_path(common_dir string, style PathStyle) string {
	if name := style.file_name(common_dir.clone()) {
		if name.starts_with('.') {
			return style.parent(common_dir.clone()) or { common_dir.clone() }
		}
	}
	return common_dir.clone()
}

pub fn linked_worktree_short_name(main_path string, linked_path string, style PathStyle) ?string {
	if main_path == linked_path { return none }
	project_name := style.file_name(main_path) or { return none }
	directory_name := style.file_name(linked_path.clone()) or { return none }
	if directory_name != project_name { return directory_name }
	parent := style.parent(linked_path) or { return none }
	return style.file_name(parent)
}

pub fn delta_checkout_short_name(clone &DeltaClone, folder_path string, style PathStyle) ?string {
	folder := clone.checkout_path or { folder_path.clone() }
	mut namespace := ?string(none)
	if parent := style.parent(clone.path) { namespace = style.file_name(parent) }
	directory := style.file_name(clone.path) or { return none }
	name := directory.trim_string_right('.git')
	clone_name := if name.len > 0 { ?string(name) } else { none }
	primary := !clone.is_linked_worktree && clone.checkout_path != none
	mut linked_name := ?string(none)
	if !primary {
		folder_name := style.file_name(folder.clone()) or { return none }
		repository_name := style.file_name(repo_identity_path(clone.path, style))
		mut parent_name := ?string(none)
		if ?string(folder_name) == clone_name || ?string(folder_name) == repository_name {
			if parent := style.parent(folder.clone()) { parent_name = style.file_name(parent) }
		}
		linked_name = if parent := parent_name {
			parent + '/' + folder_name
		} else {
			folder_name.clone()
		}
	}
	namespace_text := namespace or { '' }
	mut in_namespace := false
	if primary {
		if namespace_text.len > 0 {
			ns := namespace_text.clone()
			mut current := ?string(folder.clone())
			for {
				candidate := current or { break }
				if style.file_name(candidate) == ?string(ns) {
					in_namespace = true
					break
				}
				current = style.parent(candidate)
			}
		}
	}
	mut parts := []string{}
	if namespace_text.len > 0 { parts << namespace_text.clone() }
	if cn := clone_name {
		if !in_namespace || is_numbered_mount_name(cn.clone()) { parts << cn.clone() }
	}
	if ln := linked_name { parts << ln.clone() }
	if parts.len == 0 { return none }
	return parts.join('/')
}

pub fn is_numbered_mount_name(name string) bool {
	index := name.last_index('-') or { return false }
	number := name[index + 1..]
	return number.len > 0 && number.bytes().all(it >= `0` && it <= `9`)
}

pub fn is_delta_directory_name(name string) bool {
	return name.len == 12 && name.bytes().all(it in '0123456789abcdefghjkmnpqrstvwxyz'.bytes())
}

pub fn is_submodule_git_dir(path string) bool {
	// The external worktree helper accepts both .git and bare-project *.git directories.
	mut previous_was_git_dir := false
	for part in PathStyle.local().path_parts(path).parts {
		if previous_was_git_dir && part == 'modules' { return true }
		previous_was_git_dir = part != '..' && part.ends_with('.git')
	}
	return false
}

pub fn root_repository_group_path(folder string, common string, linked bool, source ?string, style PathStyle) string {
	if is_submodule_git_dir(common) { return folder.clone() }
	repository := repo_identity_path(common, style)
	// Rust's folder_path.starts_with uses the local platform's component rules.
	if !linked && repository != folder && PathStyle.local().starts_with(folder.clone(), repository.clone()) {
		return folder.clone()
	}
	if source_dir := source { return repo_identity_path(source_dir, style) }
	return repository
}

pub fn is_in_its_clone_slot(checkout &DeltaCheckout) bool {
	path := checkout.clone.checkout_path or { return false }
	name := PathStyle.local().file_name(path.clone()) or { return false }
	parent := PathStyle.local().parent(path) or { return false }
	namespace := PathStyle.local().file_name(parent) or { return false }
	clone_parent := PathStyle.local().parent(checkout.clone.path) or { return false }
	return PathStyle.local().file_name(checkout.clone.path) == ?string(name + '.git') && PathStyle.local().file_name(clone_parent) == ?string(namespace)
}
