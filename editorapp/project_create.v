// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include <fcntl.h>
	#include <sys/stat.h>

	fn C.openat(dirfd int, path &char, flags int, mode u32) int
	fn C.mkdirat(dirfd int, path &char, mode u32) int
}

pub struct ProjectEntryTarget implements Owned {
pub:
	path string
mut:
	root  string
	parts []string
}

pub fn (tree &ProjectTree) entry_target(relative &string) !ProjectEntryTarget {
	if tree.root.len == 0 { return error('Open a project folder first.') }
	check_path(relative)!
	if relative.starts_with('/') { return error('Enter a path relative to the project folder.') }
	parts := relative.split('/')
	for part in parts {
		if part.len == 0 || part in ['.', '..'] || !visible_project_name(&part) {
			drop_owned(parts)
			return error('Enter a project-relative path with a valid file or folder name.')
		}
	}
	return ProjectEntryTarget{ path: os.join_path(tree.root, *relative), root: tree.root.clone(), parts: parts }
}

pub fn (target &ProjectEntryTarget) create(folder bool) ! {
	if target.parts.len == 0 { return error('A project entry path is required.') }
	$if linux || macos {
		// Walk relative to directory descriptors so a symlink in the selected
		// path cannot redirect creation. The final filesystem call is exclusive.
		flags := C.O_RDONLY | C.O_DIRECTORY | C.O_NOFOLLOW | C.O_CLOEXEC
		root_fd := C.open(&char(target.root.str), flags, 0)
		if root_fd < 0 { return error('Cannot open project folder: ${os.error_posix()}') }
		mut parent := FileDescriptor{ fd: root_fd }
		defer { drop_owned(parent) }
		last := target.parts.len - 1
		for index in 0 .. last {
			part := &target.parts[index]
			fd := C.openat(parent.fd, &char(part.str), flags, 0)
			if fd < 0 { return error('Cannot open project folder ${*part}: ${os.error_posix()}') }
			parent = FileDescriptor{ fd: fd }
		}
		name := &target.parts[last]
		if folder {
			if C.mkdirat(parent.fd, &char(name.str), 0o777) != 0 {
				return error('Cannot create folder ${target.path}: ${os.error_posix()}')
			}
		} else {
			fd := C.openat(parent.fd, &char(name.str), C.O_WRONLY | C.O_CREAT | C.O_EXCL | C.O_CLOEXEC, 0o666)
			if fd < 0 { return error('Cannot create file ${target.path}: ${os.error_posix()}') }
			C.close(fd)
		}
	} $else {
		return error('Project entry creation requires macOS or Linux.')
	}
}

// Reveal a newly created item without collapsing branches that are already open.
pub fn (mut tree ProjectTree) reveal_created_entry(target &ProjectEntryTarget) ?int {
	if tree.root != target.root { return none }
	tree.check_disk()
	mut parent := -1
	mut path := tree.root.clone()
	for depth in 0 .. target.parts.len {
		path = os.join_path(path, target.parts[depth])
		if depth + 1 == target.parts.len {
			tree.check_directory(parent, true)
			return tree.child_for_path(parent, &path)
		}
		index := tree.child_for_path(parent, &path) or { return none }
		if !tree.entries[index].folder { return none }
		if !tree.entries[index].expanded { tree.toggle(index) or { return none } }
		parent = index
	}
	return none
}

fn (tree &ProjectTree) child_for_path(parent int, path &string) ?int {
	end := if parent < 0 { tree.entries.len } else { tree.descendants_end(parent) }
	for row := parent + 1; row < end; row = tree.descendants_end(row) {
		if tree.entries[row].path == *path { return row }
	}
	// A case-insensitive filesystem may list a different spelling of a parent.
	for row := parent + 1; row < end; row = tree.descendants_end(row) {
		if os.same_file(tree.entries[row].path.clone(), path.clone()) or { false } { return row }
	}
	return none
}
