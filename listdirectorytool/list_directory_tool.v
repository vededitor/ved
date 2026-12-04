// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed list_directory_tool.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module listdirectorytool

import sync.arc

pub const name = 'list_directory'

pub enum ToolKind {
	read
}

pub struct Input {
pub:
	path string
}

pub struct EventStream implements Owned {
pub:
	id u64
}

// Host implements its asynchronous input receiver; run consumes this interface.
pub interface InputSource {
mut:
	recv() !Input
}

pub struct RootEntry {
pub:
	present bool = true
	is_dir  bool
	display string
}

pub struct SkillEntry {
pub:
	display string
	is_dir  bool
}

pub struct ProjectPath {
pub:
	worktree_id      u64
	path             string
	canonical_target ?string
}

pub struct Entry {
pub:
	path    string
	parent  string
	display string
	is_dir  bool
}

pub struct Snapshot {
pub:
	entries []Entry
}

pub struct SettingsFlags {
pub:
	excluded     bool
	private_path bool
}

// Typed placeholders for project, filesystem, settings and authorization.
// Effectful defaults fail explicitly: permission checks never silently succeed.
// Callbacks can capture shared owners for asynchronous host state.
pub struct ProjectServices {
pub:
	root_entries         fn () ![]RootEntry                             = missing_roots
	resolve_global_skill fn (&string) ?string                           = no_global_skill
	list_global_skill    fn (&string) ![]SkillEntry                     = missing_skill_directory
	canonical_roots      fn () ![]string                                = missing_canonical_roots
	resolve_project_path fn (&string, &[]string) !ProjectPath           = missing_project_path
	snapshot             fn (u64) !Snapshot                             = missing_snapshot
	global_settings      fn (&string) !SettingsFlags                    = missing_global_settings
	worktree_settings    fn (u64, &string) !SettingsFlags               = missing_worktree_settings
	authorize_symlink    fn (&string, &string, &string, &EventStream) ! = missing_authorization
}

pub struct ListDirectoryTool {
pub:
	project arc.Arc[ProjectServices]
}

pub fn new(project arc.Arc[ProjectServices]) ListDirectoryTool {
	return ListDirectoryTool{ project: project }
}

pub fn kind() ToolKind {
	return .read
}

pub fn (tool &ListDirectoryTool) initial_title(input ?Input) string {
	if parsed := input {
		path := markdown_inline_code(&parsed.path)
		return "List the ${path} directory's contents"
	}
	return 'List directory'
}

// Global skills live outside all worktrees. This branch sorts its output;
// ordinary worktree output deliberately retains snapshot iterator order.
pub fn (tool &ListDirectoryTool) list_global_skill_directory(canonical_path &string, input_path &string) !string {
	services := tool.project.get()
	entries := services.list_global_skill(canonical_path)!
	mut folders := []string{}
	mut files := []string{}
	for entry in entries {
		if entry.is_dir {
			folders << entry.display.clone()
		} else {
			files << entry.display.clone()
		}
	}
	folders.sort()
	files.sort()
	return format_directory_output(&folders, &files, input_path)
}

pub fn (tool &ListDirectoryTool) build_directory_output(path &ProjectPath, input_path &string) !string {
	services := tool.project.get()
	snapshot := services.snapshot(path.worktree_id) or {
		return error('${*input_path} is not in a known worktree')
	}
	validate_entry(&snapshot, &path.path, input_path)!
	mut folders := []string{}
	mut files := []string{}
	for entry in snapshot.entries {
		if entry.parent != path.path {
			continue
		}
		// Skip private and excluded files and directories.
		global := services.global_settings(&entry.path)!
		if global.private_path || global.excluded {
			continue
		}
		local := services.worktree_settings(path.worktree_id, &entry.path)!
		if local.excluded || local.private_path {
			continue
		}
		// Host display paths include the worktree root and platform path style.
		if entry.is_dir {
			folders << entry.display.clone()
		} else {
			files << entry.display.clone()
		}
	}
	return format_directory_output(&folders, &files, input_path)
}

// Rust's spawned task owns its Arc, input receiver and event stream. Hosts may
// spawn this function; recv and service callbacks supply awaited native work.
pub fn run(tool arc.Arc[ListDirectoryTool], input_source InputSource, event_stream EventStream) !string {
	mut input := input_source
	project := tool.get().project.clone()
	services := project.get()
	received := input.recv()!
	// Models sometimes send a glob despite the path instructions. For these
	// exact spellings, list root worktree directories instead.
	if received.path in ['.', '', './', '*'] {
		roots := services.root_entries()!
		mut output := []string{}
		for root in roots {
			if root.present && root.is_dir {
				output << root.display.clone()
			}
		}
		return output.join('\n')
	}
	// Global skills are outside all worktrees. Resolve that supported tree
	// before ordinary project-path resolution would reject the path.
	if skill_path := services.resolve_global_skill(&received.path) {
		return tool.get().list_global_skill_directory(&skill_path, &received.path)
	}
	canonical_roots := services.canonical_roots()!
	path := services.resolve_project_path(&received.path, &canonical_roots)!
	snapshot := services.snapshot(path.worktree_id) or {
		return error('${received.path} is not in a known worktree')
	}
	// Check global exclusions/private files, then worktree exclusions/private
	// paths synchronously, before requesting any symlink authorization.
	global := services.global_settings(&path.path)!
	if global.excluded {
		return error("Cannot list directory because its path matches the user's global `file_scan_exclusions` setting: ${received.path}")
	}
	if global.private_path {
		return error("Cannot list directory because its path matches the user's global `private_files` setting: ${received.path}")
	}
	local := services.worktree_settings(path.worktree_id, &path.path)!
	if local.excluded {
		return error("Cannot list directory because its path matches the user's worktree `file_scan_exclusions` setting: ${received.path}")
	}
	if local.private_path {
		return error("Cannot list directory because its path matches the user's worktree `private_paths` setting: ${received.path}")
	}
	validate_entry(&snapshot, &path.path, &received.path)!
	if target := path.canonical_target {
		services.authorize_symlink(&name, &received.path, &target, &event_stream)!
	}
	return tool.get().build_directory_output(&path, &received.path)
}

fn validate_entry(snapshot &Snapshot, path &string, input_path &string) ! {
	for entry in snapshot.entries {
		if entry.path == *path {
			if !entry.is_dir {
				return error('${*input_path} is not a directory.')
			}
			return
		}
	}
	return error('Path not found: ${*input_path}')
}

fn format_directory_output(folders &[]string, files &[]string, input_path &string) string {
	mut output := ''
	if folders.len > 0 {
		output += '# Folders:\n' + folders.join('\n') + '\n'
	}
	if files.len > 0 {
		output += '\n# Files:\n' + files.join('\n') + '\n'
	}
	if output.len == 0 {
		return '${*input_path} is empty.\n'
	}
	return output
}

// Adapted from Zed util::markdown::MarkdownInlineCode (Apache-2.0),
// from pulldown-cmark-to-cmark 20.0.0 with Zed's whitespace modification.
// Unicode White_Space matches Rust char::is_whitespace.
fn markdown_inline_code(path &string) string {
	mut chars := []rune{}
	mut all_whitespace := true
	mut current := 0
	mut longest := 0
	for ch in path.runes() {
		is_space := ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000,
			0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028,
			0x2029, 0x202f, 0x205f, 0x3000]
		if is_space {
			chars << rune(0x20)
			current = 0
		} else {
			chars << ch
			all_whitespace = false
			if ch == rune(0x60) {
				current++
				if current > longest {
					longest = current
				}
			} else {
				current = 0
			}
		}
	}
	text := chars.string()
	if all_whitespace {
		return '`' + text + '`'
	}
	fence := '`'.repeat(longest + 1)
	space := if text.starts_with('`') || text.ends_with('`')
		|| (text.starts_with(' ') && text.ends_with(' ')) {
		' '
	} else {
		''
	}
	return fence + space + text + space + fence
}

fn missing_roots() ![]RootEntry {
	return error('project.worktrees is not connected')
}

fn no_global_skill(_ &string) ?string {
	return none
}

fn missing_skill_directory(_ &string) ![]SkillEntry {
	return error('GlobalSkillFiles.list_directory is not connected')
}

fn missing_canonical_roots() ![]string {
	return error('canonicalize_worktree_roots is not connected')
}

fn missing_project_path(_ &string, _ &[]string) !ProjectPath {
	return error('resolve_project_path is not connected')
}

fn missing_snapshot(_ u64) !Snapshot {
	return error('project.worktree_for_id/snapshot is not connected')
}

fn missing_global_settings(_ &string) !SettingsFlags {
	return error('WorktreeSettings.get_global is not connected')
}

fn missing_worktree_settings(_ u64, _ &string) !SettingsFlags {
	return error('WorktreeSettings.get is not connected')
}

fn missing_authorization(_ &string, _ &string, _ &string, _ &EventStream) ! {
	return error('authorize_symlink_access is not connected')
}
