// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import time

struct ProjectExpansionFrame implements Owned {
	children []ProjectEntry
mut:
	next int
}

pub struct ProjectExpansion implements Owned {
pub:
	path string
mut:
	stamp    DiskStamp
	revision u64
	pending  []ProjectExpansionFrame
	entries  []ProjectEntry
}

// An index of -1 selects the project root, which has no row of its own.
pub fn (tree &ProjectTree) begin_branch_expansion(index int) !ProjectExpansion {
	if tree.root.len == 0 { return error('Open a folder before expanding the project.') }
	if index >= 0 && (index >= tree.entries.len || !tree.entries[index].folder) {
		return error('Select a project folder to expand.')
	}
	path := if index < 0 { tree.root.clone() } else { tree.entries[index].path.clone() }
	depth := if index < 0 { 0 } else { tree.entries[index].depth + 1 }
	stamp := disk_stamp(&path)
	children := project_entries(&path, depth, 0)!
	return ProjectExpansion{
		path: path
		stamp: stamp
		revision: tree.layout_revision
		pending: [ProjectExpansionFrame{ children: children }]
	}
}

// Read a bounded batch in preorder. Directory links and special files are
// excluded by the same listing used when opening one folder.
pub fn (mut expansion ProjectExpansion) advance() bool {
	deadline := time.sys_mono_now() + 5_000_000
	for _ in 0 .. 128 {
		if expansion.pending.len == 0 { return true }
		frame := expansion.pending.len - 1
		index := expansion.pending[frame].next
		if index >= expansion.pending[frame].children.len {
			complete := expansion.pending.pop()
			drop_owned(complete)
		} else {
			mut entry := expansion.pending[frame].children[index].clone()
			expansion.pending[frame].next++
			if entry.folder {
				stamp := disk_stamp(&entry.path)
				if children := project_entries(&entry.path, entry.depth + 1, 0) {
					entry.expanded = true
					entry.directory_stamp = stamp
					expansion.pending << ProjectExpansionFrame{ children: children }
				}
			}
			expansion.entries << entry
		}
		if time.sys_mono_now() >= deadline { break }
	}
	return expansion.pending.len == 0
}

pub fn (mut tree ProjectTree) apply_branch_expansion(expansion &ProjectExpansion) ! {
	if expansion.revision != tree.layout_revision {
		return error('The project changed while expanding folders.')
	}
	if expansion.path == tree.root {
		tree.replace_entries(0, tree.entries.len, &expansion.entries)
		tree.root_stamp = expansion.stamp
		return
	}
	for index, entry in tree.entries {
		if entry.path == expansion.path && entry.folder {
			tree.replace_entries(index + 1, tree.descendants_end(index), &expansion.entries)
			tree.entries[index].expanded = true
			tree.entries[index].directory_stamp = expansion.stamp
			return
		}
	}
}

pub fn (mut tree ProjectTree) collapse_branch(index int) {
	if index >= 0 {
		if index >= tree.entries.len || !tree.entries[index].expanded { return }
		empty := []ProjectEntry{}
		defer { drop_owned(empty) }
		tree.replace_entries(index + 1, tree.descendants_end(index), &empty)
		tree.entries[index].expanded = false
		$if macos {
			// Keep a manually collapsed folder closed when compact rows rebuild.
			tree.entries[index].compact_stamp = tree.entries[index].directory_stamp
		}
		return
	}
	mut roots := []ProjectEntry{}
	for row := 0; row < tree.entries.len; row = tree.descendants_end(row) {
		mut root := tree.entries[row].clone()
		root.expanded = false
		root.compact_stamp = none
		roots << root
	}
	tree.entries = roots
	tree.layout_revision++
}
