// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include "@VMODROOT/editorapp/project_rename.h"
	fn C.zed_v_rename_project_entry(parent int, name &char, new_parent int, new_name &char, folder int) int
}

pub struct ProjectEntryMove implements Owned {
pub:
	source      ProjectEntryTarget
	destination ProjectEntryTarget
mut:
	folder bool
}

pub fn (tree &ProjectTree) relative_entry_path(index int) ?string {
	if index < 0 || index >= tree.entries.len { return none }
	start := tree.root.len + if tree.root.ends_with('/') { 0 } else { 1 }
	return tree.entries[index].path[start..]
}

pub fn (tree &ProjectTree) entry_rename(index int, name &string) !ProjectEntryMove {
	check_path(name)!
	if name.contains('/') || !valid_project_component(name) {
		return error('Enter a file or folder name in the current folder.')
	}
	current := tree.relative_entry_path(index) or { return error('Select a project file or folder to rename.') }
	defer { drop_owned(current) }
	parent_end := current.len - tree.entries[index].name.len
	relative := current[..parent_end] + *name
	defer { drop_owned(relative) }
	return tree.entry_move(index, &relative)
}

pub fn (tree &ProjectTree) entry_move(index int, relative &string) !ProjectEntryMove {
	current := tree.relative_entry_path(index) or { return error('Select a project file or folder to move.') }
	defer { drop_owned(current) }
	folder := tree.entries[index].folder
	if folder && relative.len > current.len && (*relative)[current.len] == `/` && relative.starts_with(current) {
		return error('Choose a destination outside the folder being moved.')
	}
	source := tree.entry_target(&current)!
	destination := tree.entry_target(relative) or {
		drop_owned(source)
		return err
	}
	return ProjectEntryMove{ source: source, destination: destination, folder: folder }
}

pub fn (move &ProjectEntryMove) apply() ! {
	if move.source.path == move.destination.path { return }
	$if linux || macos {
		root := move.source.open_project_root()!
		defer { drop_owned(root) }
		parent := move.source.open_parent(&root)!
		defer { drop_owned(parent) }
		new_parent := move.destination.open_parent(&root)!
		defer { drop_owned(new_parent) }
		name := &move.source.parts[move.source.parts.len - 1]
		new_name := &move.destination.parts[move.destination.parts.len - 1]
		if C.zed_v_rename_project_entry(parent.fd, &char(name.str), new_parent.fd, &char(new_name.str), int(move.folder)) != 0 {
			return error('Cannot rename ${move.source.path} to ${move.destination.path}: ${os.error_posix()}')
		}
	} $else {
		return error('Moving project entries requires macOS or Linux.')
	}
}

fn (move &ProjectEntryMove) matches_path(root &string, path &string) bool {
	return *path == *root || (move.folder && path.len > root.len
		&& (*path)[root.len] == `/` && path.starts_with(*root))
}

pub fn (move &ProjectEntryMove) destination_path() string {
	parent := os.real_path(os.dir(move.destination.path))
	defer { drop_owned(parent) }
	name := &move.destination.parts[move.destination.parts.len - 1]
	return os.join_path(parent, *name)
}

pub fn (move &ProjectEntryMove) destination_contains(path &string, destination &string) bool {
	return move.matches_path(destination, path)
}

pub fn (move &ProjectEntryMove) retarget(path &string, destination &string) ?string {
	if !move.matches_path(&move.source.path, path) { return none }
	return *destination + (*path)[move.source.path.len..]
}

// Restore expansion under the new location, including across parents.
pub fn (mut tree ProjectTree) reveal_moved_entry(index int, move &ProjectEntryMove) ?int {
	mut expanded := map[string]bool{}
	defer { drop_owned(expanded) }
	end := tree.descendants_end(index)
	for row in index .. end {
		if !tree.entries[row].expanded { continue }
		suffix := tree.entries[row].path[move.source.path.len..]
		defer { drop_owned(suffix) }
		expanded[suffix] = true
	}
	mut parent := index - 1
	depth := tree.entries[index].depth
	for parent >= 0 && tree.entries[parent].depth >= depth { parent-- }
	tree.check_directory(parent, true)
	selected := tree.reveal_entry(&move.destination) or { return none }
	new_depth := tree.entries[selected].depth
	length := tree.entries[selected].path.len
	for row := selected; row < tree.entries.len; row++ {
		if row > selected && tree.entries[row].depth <= new_depth { break }
		suffix := tree.entries[row].path[length..]
		defer { drop_owned(suffix) }
		if !tree.entries[row].expanded && suffix in expanded { tree.toggle(row) or {} }
	}
	return selected
}
