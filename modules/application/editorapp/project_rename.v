// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include "@VMODROOT/modules/application/editorapp/project_rename.h"
	fn C.zed_v_rename_project_entry_checked(parent int, name &char, new_parent int, new_name &char, folder int, device u64, inode u64) int
}

pub struct ProjectEntryMove implements Owned {
pub:
	source ProjectEntryTarget
pub mut:
	destination ProjectEntryTarget
mut:
	folder   bool
	identity FileIdentity
}

pub fn (tree &ProjectTree) relative_entry_path(index int) ?string {
	if index < 0 || index >= tree.entries.len { return none }
	return tree.relative_path(&tree.entries[index].path)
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
	identity := disk_stamp(&source.path).identity()
	return ProjectEntryMove{ source: source, destination: destination, folder: folder, identity: identity }
}

pub fn (move &ProjectEntryMove) apply() ! {
	if move.source.path == move.destination.path { return }
	$if linux || macos {
		root := move.source.open_project_root()!
		defer { drop_owned(root) }
		parent := move.source.open_parent(&root, false)!
		defer { drop_owned(parent) }
		new_parent := if move.destination.root == move.source.root {
			move.destination.open_parent(&root, false)!
		} else {
			destination_root := move.destination.open_project_root()!
			defer { drop_owned(destination_root) }
			move.destination.open_parent(&destination_root, false)!
		}
		defer { drop_owned(new_parent) }
		name := &move.source.parts[move.source.parts.len - 1]
		new_name := &move.destination.parts[move.destination.parts.len - 1]
		if C.zed_v_rename_project_entry_checked(parent.fd, &char(name.str), new_parent.fd,
			&char(new_name.str), int(move.folder), move.identity.device, move.identity.inode) != 0 {
			return error('Cannot rename ${move.source.path} to ${move.destination.path}: ${os.error_posix()}')
		}
	} $else {
		return error('Moving project entries requires macOS or Linux.')
	}
}

pub fn (move &ProjectEntryMove) copy_for_replay(reverse bool) ProjectEntryMove {
	return ProjectEntryMove{
		source: if reverse { move.destination.clone() } else { move.source.clone() }
		destination: if reverse { move.source.clone() } else { move.destination.clone() }
		folder: move.folder
		identity: move.identity
	}
}

fn (target &ProjectEntryTarget) clone() ProjectEntryTarget {
	return ProjectEntryTarget{ root: target.root.clone(), path: target.path.clone(), parts: target.parts.map(it.clone()) }
}

pub fn (mut move ProjectEntryMove) use_listed_destination(path &string) {
	if move.destination.path == *path { return }
	root := move.destination.root.clone()
	defer { drop_owned(root) }
	relative := project_relative_path(&root, path) or { return }
	defer { drop_owned(relative) }
	move.destination = project_entry_target(&root, &relative) or { return }
}

pub fn (mut move ProjectEntryMove) track_saved_entry(path &string, before FileIdentity, after FileIdentity, reverse bool) ?string {
	from := if reverse { &move.destination.path } else { &move.source.path }
	if !move.matches_path(from, path) { return none }
	if *from == *path && before.inode != 0 && after.inode != 0 && move.identity == before {
		move.identity = after
	}
	to := if reverse { &move.source.path } else { &move.destination.path }
	return *to + (*path)[from.len..]
}

fn (move &ProjectEntryMove) matches_path(root &string, path &string) bool {
	return project_entry_contains(root, path, move.folder)
}

fn project_entry_contains(root &string, path &string, folder bool) bool {
	return *path == *root || (folder && path.len > root.len
		&& (*path)[root.len] == `/` && path.starts_with(*root))
}

pub fn (source &ProjectCopySource) contains_path(path &string) bool {
	return source.entry.path.len > 0 && project_entry_contains(&source.entry.path, path, source.folder)
}

pub fn (mut source ProjectCopySource) retarget_move(move &ProjectEntryMove, destination &string) {
	path := move.retarget(&source.entry.path, destination) or { return }
	defer { drop_owned(path) }
	root := &move.destination.root
	relative := project_relative_path(root, &path) or { return }
	defer { drop_owned(relative) }
	source.entry = project_entry_target(root, &relative) or { return }
}

pub fn (tree &ProjectTree) paste_entry_move(source &ProjectCopySource, index int, reserved_paths &[]string) !ProjectEntryMove {
	selection := tree.project_paste_selection(index)
	defer { drop_owned(selection) }
	initial := tree.project_paste_destination(source, index, &selection)!
	defer { drop_owned(initial) }
	initial_relative := tree.relative_path(&initial.path) or { return error('Choose a destination inside the project folder.') }
	defer { drop_owned(initial_relative) }
	name := &source.entry.parts[source.entry.parts.len - 1]
	parent := initial_relative[..initial_relative.len - name.len]
	defer { drop_owned(parent) }
	dot := if source.folder { -1 } else { name.last_index_u8(`.`) }
	stem_end := if dot > 0 { dot } else { name.len }
	stem := (*name)[..stem_end]
	defer { drop_owned(stem) }
	extension := (*name)[stem_end..]
	defer { drop_owned(extension) }
	for number := 0; ; number++ {
		relative := match number {
			0 { initial_relative.clone() }
			1 { '${parent}${stem} copy${extension}' }
			else { '${parent}${stem} copy ${number - 1}${extension}' }
		}
		target := tree.entry_target(&relative)!
		mut reserved := false
		for path in *reserved_paths {
			if project_entry_contains(&target.path, &path, source.folder) {
				reserved = true
				break
			}
		}
		if !reserved && !target.exists() {
			original_relative := project_relative_path(&source.entry.root, &source.entry.path) or {
				drop_owned(target)
				return error('The cut project entry is unavailable.')
			}
			original := project_entry_target(&source.entry.root, &original_relative) or {
				drop_owned(target)
				return err
			}
			return ProjectEntryMove{ source: original, destination: target, folder: source.folder, identity: source.stamp.identity() }
		}
		drop_owned(target)
	}
	return error('No available paste destination.')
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
