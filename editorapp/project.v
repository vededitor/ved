// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import os

pub struct ProjectEntry implements IClone {
pub:
	path   string
	name   string
	depth  int
	folder bool
pub mut:
	expanded bool
}

// Visible children follow their parent in the array. Collapsing a folder
// removes that contiguous range, and only expansion reads the next directory.
pub struct ProjectTree implements Owned {
pub:
	root  string
	title string
pub mut:
	entries []ProjectEntry
}

pub fn open_project_tree(root string) !ProjectTree {
	if !utf8.validate_str(root) { return error('The project path must be valid UTF-8.') }
	entries := project_entries(&root, 0)!
	name := os.file_name(root)
	title := if name.len > 0 { name } else { root.clone() }
	return ProjectTree{ root: root, title: title, entries: entries }
}

pub fn (mut tree ProjectTree) refresh() ! {
	entries := project_entries(&tree.root, 0)!
	tree.entries = entries
}

pub fn (mut tree ProjectTree) toggle(index int) ! {
	if index < 0 || index >= tree.entries.len || !tree.entries[index].folder { return }
	depth := tree.entries[index].depth
	first := index + 1
	if tree.entries[index].expanded {
		mut end := first
		for end < tree.entries.len && tree.entries[end].depth > depth {
			end++
		}
		tree.replace_entries(first, end, []ProjectEntry{})
		tree.entries[index].expanded = false
	} else {
		entries := project_entries(&tree.entries[index].path, depth + 1)!
		tree.replace_entries(first, first, entries)
		tree.entries[index].expanded = true
	}
}

fn (mut tree ProjectTree) replace_entries(first int, end int, entries []ProjectEntry) {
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
}

fn project_entries(directory &string, depth int) ![]ProjectEntry {
	names := read_project_names(directory)!
	mut entries := []ProjectEntry{cap: names.len}
	for name in names {
		if !visible_project_name(&name) { continue }
		path := os.join_path(*directory, name)
		kind := project_entry_type(&path)
		if kind in [.directory, .regular] {
			entries << ProjectEntry{ path: path, name: name.clone(), depth: depth, folder: kind == .directory }
		}
	}
	entries.sort_with_compare(fn (a &ProjectEntry, b &ProjectEntry) int {
		if a.folder != b.folder { return if a.folder { -1 } else { 1 } }
		return compare_strings(&a.name, &b.name)
	})
	return entries
}

fn read_project_names(directory &string) ![]string {
	metadata := os.lstat(*directory) or { return error('Cannot read ${*directory}: ${err.msg()}') }
	if metadata.get_filetype() != .directory { return error('${*directory} is not a folder.') }
	return os.ls(*directory) or { return error('Cannot read ${*directory}: ${err.msg()}') }
}

fn visible_project_name(name &string) bool {
	return *name != '.git' && utf8.validate_str(*name)
}

fn project_entry_type(path &string) os.FileType {
	entry := os.lstat(*path) or { return .unknown }
	kind := entry.get_filetype()
	if kind != .symbolic_link { return kind }
	// File links are safe to open without recursing into a directory cycle.
	target := os.stat(*path) or { return .unknown }
	return if target.get_filetype() == .regular { .regular } else { .unknown }
}
