// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import os
import modules.text.textcase
import modules.foundation.utilpaths

pub struct ProjectEntry implements IClone {
pub:
	path   string
	name   string
	depth  int
	folder bool
pub mut:
	expanded bool
mut:
	directory_stamp DiskStamp
	compact_stamp ?DiskStamp
}

// Visible children follow their parent in the array. Collapsing a folder
// removes that contiguous range, and only expansion reads the next directory.
pub struct ProjectTree implements Owned {
pub:
	root  string
	title string
pub mut:
	entries []ProjectEntry
mut:
	root_stamp     DiskStamp
	root_available bool = true
	layout_revision u64
	git_scan        ProjectGitScan
}

pub fn open_project_tree(root string) !ProjectTree {
	if !utf8.validate_str(root) { return error('The project path must be valid UTF-8.') }
	stamp := disk_stamp(&root)
	entries := project_entries(&root, 0, 0)!
	name := os.file_name(root.clone())
	title := if name.len > 0 { name } else { root.clone() }
	return ProjectTree{ root: root, title: title, entries: entries, root_stamp: stamp }
}

pub fn (mut tree ProjectTree) refresh() ! {
	stamp := disk_stamp(&tree.root)
	entries := project_entries(&tree.root, 0, 0)!
	tree.entries = entries
	tree.layout_revision++
	tree.root_stamp = stamp
	tree.root_available = true
}

pub fn (tree &ProjectTree) revision() u64 { return tree.layout_revision }

pub fn (tree &ProjectTree) relative_path(path &string) ?string {
	return project_relative_path(&tree.root, path)
}

fn project_relative_path(root &string, path &string) ?string {
	if root.len == 0 || path.len <= root.len || !path.starts_with(*root) { return none }
	if root.ends_with(os.path_separator) { return (*path)[root.len..] }
	if (*path)[root.len] != os.path_separator[0] || path.len == root.len + 1 { return none }
	return (*path)[root.len + 1..]
}

pub fn (mut tree ProjectTree) reveal_file(path &string) !int {
	relative := tree.relative_path(path) or { return error('This file is outside the project folder.') }
	defer { drop_owned(relative) }
	if project_entry_type(path) != .regular { return error('This file is unavailable on disk.') }
	target := tree.entry_target(&relative) or { return error('This file is hidden from the project tree.') }
	defer { drop_owned(target) }
	row := tree.reveal_entry(&target) or { return error('This file could not be found in the project tree.') }
	if tree.entries[row].folder { return error('This file could not be found in the project tree.') }
	return row
}

// A visible row can be selected directly. Expand a hidden path only when it
// belongs to the project and Git does not mark it ignored.
pub fn (mut tree ProjectTree) reveal_activated_file(path &string) ?int {
	relative := tree.relative_path(path) or { return none }
	defer { drop_owned(relative) }
	if project_entry_type(path) != .regular { return none }
	for index, entry in tree.entries {
		if !entry.folder && entry.path == *path { return index }
	}
	if git_ignores_project_file(path) { return none }
	return tree.reveal_file(path) or { return none }
}

pub fn (mut tree ProjectTree) toggle(index int) ! {
	if index < 0 || index >= tree.entries.len || !tree.entries[index].folder { return }
	depth := tree.entries[index].depth
	first := index + 1
	if tree.entries[index].expanded {
		tree.collapse_branch(index)
	} else {
		stamp := disk_stamp(&tree.entries[index].path)
		entries := project_entries(&tree.entries[index].path, depth + 1, 0)!
		defer { drop_owned(entries) }
		tree.replace_entries(first, first, &entries)
		tree.entries[index].expanded = true
		tree.entries[index].directory_stamp = stamp
	}
}

// Load sole directory children so the sidebar can combine their path
// components into one row while retaining an entry for each directory.
pub fn (mut tree ProjectTree) load_compact_folders(unfolded &map[string]bool) {
	for index := 0; index < tree.entries.len; index++ {
		if !tree.entries[index].folder || tree.entries[index].expanded
			|| tree.entries[index].compact_stamp != none || tree.entries[index].path in *unfolded { continue }
		stamp := disk_stamp(&tree.entries[index].path)
		if !stamp.is_directory() { continue }
		depth := tree.entries[index].depth
		children := project_entries(&tree.entries[index].path, depth + 1, 2) or { continue }
		defer { drop_owned(children) }
		if disk_stamp(&tree.entries[index].path) != stamp { continue }
		tree.entries[index].compact_stamp = stamp
		if children.len == 1 && children[0].folder {
			tree.replace_entries(index + 1, index + 1, &children)
			tree.entries[index].expanded = true
			tree.entries[index].directory_stamp = stamp
		}
	}
}

pub fn project_only_folder_child(path &string) ?string {
	children := project_entries(path, 0, 2) or { return none }
	defer { drop_owned(children) }
	if children.len == 1 && children[0].folder { return children[0].path.clone() }
	return none
}

fn (tree &ProjectTree) descendants_end(index int) int {
	depth := tree.entries[index].depth
	mut end := index + 1
	for end < tree.entries.len && tree.entries[end].depth > depth { end++ }
	return end
}

fn (mut tree ProjectTree) replace_entries(first int, end int, entries &[]ProjectEntry) {
	mut rows := []ProjectEntry{cap: tree.entries.len - (end - first) + entries.len}
	for index in 0 .. first {
		rows << tree.entries[index].clone()
	}
	for index in 0 .. entries.len {
		rows << entries[index].clone()
	}
	for index in end .. tree.entries.len {
		rows << tree.entries[index].clone()
	}
	tree.entries = rows
	tree.layout_revision++
}

fn project_entries(directory &string, depth int, limit int) ![]ProjectEntry {
	names := read_project_names(directory)!
	defer { drop_owned(names) }
	mut entries := []ProjectEntry{cap: if limit > 0 && limit < names.len { limit } else { names.len }}
	for index in 0 .. names.len {
		name := &names[index]
		if !visible_project_name(name) { continue }
		path := os.join_path(*directory, *name)
		kind := project_entry_type(&path)
		if kind in [.directory, .regular] {
			entries << ProjectEntry{ path: path, name: name.clone(), depth: depth, folder: kind == .directory }
			if entries.len == limit { break }
		} else {
			drop_owned(path)
		}
	}
	entries.sort_with_compare(fn (a &ProjectEntry, b &ProjectEntry) int {
		order := utilpaths.compare_rel_component(&a.name, !a.folder, &b.name, !b.folder,
			.directories_first, .default_order, utilpaths.UnicodeHooks{ lowercase: textcase.lowercase })
		return if order != 0 { order } else { compare_strings(&a.name, &b.name) }
	})
	return entries
}

fn read_project_names(directory &string) ![]string {
	metadata := os.lstat(*directory) or { return error('Cannot read ${*directory}: ${err.msg()}') }
	if metadata.get_filetype() != .directory { return error('${*directory} is not a folder.') }
	return os.ls(*directory) or { return error('Cannot read ${*directory}: ${err.msg()}') }
}

fn visible_project_name(name &string) bool {
	// A running copy publishes its destination only after staging is complete.
	return *name != '.git' && !is_project_copy_stage(name) && utf8.validate_str(*name)
}

fn is_project_copy_stage(name &string) bool {
	prefix := '.zed-v-copy-'
	if !name.starts_with(prefix) { return false }
	mut delimiter := -1
	for index in prefix.len .. name.len {
		byte := (*name)[index]
		if byte == `-` && delimiter < 0 && index > prefix.len {
			delimiter = index
		} else if byte < `0` || byte > `9` {
			return false
		}
	}
	return delimiter >= 0 && delimiter + 1 < name.len
}

fn project_entry_type(path &string) os.FileType {
	entry := os.lstat(*path) or { return .unknown }
	kind := entry.get_filetype()
	if kind != .symbolic_link { return kind }
	// File links are safe to open without recursing into a directory cycle.
	target := os.stat(*path) or { return .unknown }
	return if target.get_filetype() == .regular { .regular } else { .unknown }
}
