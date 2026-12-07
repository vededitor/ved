// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include "@VMODROOT/editorapp/project_rename.h"
	fn C.zed_v_rename_project_entry(parent int, name &char, new_name &char, folder int) int
}

pub struct ProjectEntryRename implements Owned {
pub:
	source      string
	destination ProjectEntryTarget
mut:
	name     string
	new_name string
	folder   bool
}

pub fn (tree &ProjectTree) entry_rename(index int, name &string) !ProjectEntryRename {
	if index < 0 || index >= tree.entries.len { return error('Select a project file or folder to rename.') }
	check_path(name)!
	if name.contains('/') || !valid_project_component(name) {
		return error('Enter a file or folder name in the current folder.')
	}
	entry := &tree.entries[index]
	start := tree.root.len + if tree.root.ends_with('/') { 0 } else { 1 }
	parent_end := entry.path.len - entry.name.len
	relative := entry.path[start..parent_end] + *name
	target := tree.entry_target(&relative)!
	return ProjectEntryRename{
		source: entry.path.clone()
		destination: target
		name: entry.name.clone()
		new_name: name.clone()
		folder: entry.folder
	}
}

pub fn (rename &ProjectEntryRename) apply() ! {
	if rename.source == rename.destination.path { return }
	$if linux || macos {
		parent := rename.destination.open_parent()!
		defer { drop_owned(parent) }
		if C.zed_v_rename_project_entry(parent.fd, &char(rename.name.str), &char(rename.new_name.str), int(rename.folder)) != 0 {
			return error('Cannot rename ${rename.name} to ${rename.new_name}: ${os.error_posix()}')
		}
	} $else {
		return error('Project entry renaming requires macOS or Linux.')
	}
}

fn (rename &ProjectEntryRename) matches_path(root &string, path &string) bool {
	return *path == *root || (rename.folder && path.len > root.len
		&& (*path)[root.len] == `/` && path.starts_with(*root))
}

pub fn (rename &ProjectEntryRename) destination_contains(path &string) bool {
	return rename.matches_path(&rename.destination.path, path)
}

pub fn (rename &ProjectEntryRename) retarget(path &string) ?string {
	if !rename.matches_path(&rename.source, path) { return none }
	return rename.destination.path + (*path)[rename.source.len..]
}

// Keep the renamed branch expanded before refreshing its parent's order.
pub fn (mut tree ProjectTree) reveal_renamed_entry(index int, rename &ProjectEntryRename) ?int {
	end := tree.descendants_end(index)
	for row in index .. end {
		entry := tree.entries[row].clone()
		defer { drop_owned(entry) }
		path := rename.retarget(&entry.path) or { continue }
		tree.entries[row] = ProjectEntry{
			path: path
			name: os.file_name(path)
			depth: entry.depth
			folder: entry.folder
			expanded: entry.expanded
			directory_stamp: entry.directory_stamp
		}
	}
	return tree.reveal_entry(&rename.destination)
}
