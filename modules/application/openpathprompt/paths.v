module openpathprompt

import modules.foundation.utilpaths

/// Base for `./` and `../` in a remote project with no root or active file to resolve against.
/// The remote server expands `~` to its home directory, so this never names a client path.
pub const remote_home = '~'

pub struct QueryParts {
pub:
	directory string
	suffix    string
}

pub fn get_dir_and_suffix(query string, style utilpaths.PathStyle) QueryParts {
	match style {
		.unix {
			mut directory := ''.to_owned()
			mut suffix := ''.to_owned()
			if index := query.last_index('/') {
				directory = query[..index].clone()
				suffix = query[index + 1..].clone()
			} else {
				directory = query
			}
			if !directory.ends_with('/') { directory += '/' }
			return QueryParts{ directory: directory, suffix: suffix }
		}
		.windows {
			mut index := -1
			for i, byte in query.bytes() { if byte == `/` || byte == `\\` { index = i } }
			mut directory := ''.to_owned()
			mut suffix := ''.to_owned()
			if index >= 0 {
				directory = query[..index + 1].clone()
				suffix = query[index + 1..].clone()
			} else {
				directory = query
			}
			relative := directory == './' || directory == '.\\'
			if directory.len < 3 && !relative { directory = 'C:\\'.to_owned() }
			return QueryParts{ directory: directory, suffix: suffix }
		}
	}
}

fn separator(byte u8, style utilpaths.PathStyle) bool {
	return byte == `/` || (style == .windows && byte == `\\`)
}

fn own_style(value &utilpaths.Path, style utilpaths.PathStyle) utilpaths.Path {
	return utilpaths.path(value.raw.clone(), style)
}

fn parent_base(base &utilpaths.Path, style utilpaths.PathStyle) utilpaths.Path {
	styled := own_style(base, style)
	parent := utilpaths.parent_path(&styled)
	if parent.found {
		if parent.path.raw.len == 0 {
			child := utilpaths.path('..', style)
			return utilpaths.path_join(&styled, &child)
		}
		return parent.path
	}
	return styled
}

fn join_relative(base &utilpaths.Path, rest &string, style utilpaths.PathStyle) string {
	mut start := 0
	for start < rest.len && separator((*rest)[start], style) { start++ }
	child := utilpaths.path((*rest)[start..].clone(), style)
	styled := own_style(base, style)
	joined := utilpaths.path_join(&styled, &child)
	mut text := utilpaths.lossy_os(&joined.raw, style)
	if rest.len > 0 && separator((*rest)[rest.len - 1], style) && (text.len == 0 || !separator(text[text.len - 1], style)) {
		text += utilpaths.separator(style)
	}
	return text
}

/// Resolves `./`, `../`, `.` and `..` queries against `relative_to`, using `path_style`
/// so that remote paths are interpreted according to the remote OS rather than the local one.
// A single-component base like `~` has no lexical parent, so let the host resolve `..`.
// There is no parent above a root.
// Only the path style's own separators delimit `.` and `..`: on Unix, `.\nested` is a
// valid file name rather than a relative path.
// Repeated separators (`.//nested`) must not turn the operand into an absolute path,
// which `join` would use in place of the base.
// Joining onto a verbatim (`\\?\`) base drops the trailing separator, which callers
// rely on to tell a directory query from a directory and file name pair.
pub fn resolve_relative_path(path &string, relative_to &utilpaths.Path, style utilpaths.PathStyle) string {
	if path.len > 1 && (*path)[0] == `.` && separator((*path)[1], style) {
		rest := &(*path)[2..]
		return join_relative(relative_to, rest, style)
	}
	if path.len > 2 && path.starts_with('..') && separator((*path)[2], style) {
		rest := &(*path)[3..]
		parent := parent_base(relative_to, style)
		return join_relative(&parent, rest, style)
	}
	if *path == '.' { return utilpaths.lossy_os(&relative_to.raw, style) }
	if *path == '..' {
		parent := parent_base(relative_to, style)
		return utilpaths.lossy_os(&parent.raw, style)
	}
	return path.clone()
}

/// Query for the directory above `parent_path`, resolving `./` and `../` first so that a
/// relative query moves up from the directory it points at.
pub fn parent_directory_query(parent_path &string, relative_to &utilpaths.Path, style utilpaths.PathStyle) string {
	resolution := resolve_relative_path(parent_path, relative_to, style)
	mut end := resolution.len
	for end > 0 && resolution[end - 1] in [`/`, `\\`] { end-- }
	parts := get_dir_and_suffix(resolution[..end].clone(), style)
	return parts.directory
}

fn make_candidate(id int, text string, mut host Host) StringMatchCandidate {
	bag := host.char_bag(&text)
	return StringMatchCandidate{ id: id, string: text, char_bag: bag }
}

struct DirectoryItems {
mut:
	values []DirectoryItem
}

pub fn path_candidates(parent_is_root bool, children []DirectoryItem, mode SortMode, style utilpaths.PathStyle, mut host Host) []CandidateInfo {
	mut items := DirectoryItems{ values: children }
	if parent_is_root {
		items.values << DirectoryItem{ is_dir: true, path: utilpaths.path('', style) }
	}
	mut indices := []int{len: items.values.len, init: index}
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 {
			a := indices[j - 1]
			b := indices[j]
			a_file := match mode {
				.directories_first { !items.values[a].is_dir }
				.files_first { items.values[a].is_dir }
				.mixed { true }
			}
			b_file := match mode {
				.directories_first { !items.values[b].is_dir }
				.files_first { items.values[b].is_dir }
				.mixed { true }
			}
			if utilpaths.compare_paths(&items.values[a].path, a_file, &items.values[b].path, b_file) <= 0 {
				break
			}
			temporary := indices[j - 1]
			indices[j - 1] = indices[j]
			indices[j] = temporary
			j--
		}
	}
	mut result := []CandidateInfo{}
	for i, index in indices {
		text := utilpaths.lossy_os(&items.values[index].path.raw, style)
		result << CandidateInfo{ path: make_candidate(i, text, mut host), is_dir: items.values[index].is_dir }
	}
	return result
}

fn normalized_join(base string, child &string, style utilpaths.PathStyle) utilpaths.Path {
	parent := utilpaths.path(base, style)
	child_path := utilpaths.path(child.clone(), style)
	joined := utilpaths.path_join(&parent, &child_path)
	return utilpaths.path(if style == .windows {
		joined.raw.replace('/', '\\')
	} else {
		joined.raw.clone()
	}, style)
}
