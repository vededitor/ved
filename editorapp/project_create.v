// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include <errno.h>
	#include <fcntl.h>
	#include <sys/stat.h>

	fn C.openat(dirfd int, path &char, flags int, mode u32) int
	fn C.mkdirat(dirfd int, path &char, mode u32) int
	fn C.fstatat(dirfd int, path &char, metadata &C.stat, flags int) int
}

pub struct ProjectEntryTarget implements Owned {
pub:
	path string
mut:
	root  string
	parts []string
}

pub fn (tree &ProjectTree) entry_target(relative &string) !ProjectEntryTarget {
	return project_entry_target(&tree.root, relative)
}

fn project_entry_target(root &string, relative &string) !ProjectEntryTarget {
	if root.len == 0 { return error('Open a project folder first.') }
	check_path(relative)!
	if relative.starts_with('/') { return error('Enter a path relative to the project folder.') }
	parts := relative.split('/')
	for part in parts {
		if !valid_project_component(&part) {
			drop_owned(parts)
			return error('Enter a project-relative path with a valid file or folder name.')
		}
	}
	return ProjectEntryTarget{ path: os.join_path(*root, *relative), root: root.clone(), parts: parts }
}

fn valid_project_component(name &string) bool {
	return name.len > 0 && *name !in ['.', '..'] && visible_project_name(name)
}

$if linux || macos {
	const project_directory_flags = C.O_RDONLY | C.O_DIRECTORY | C.O_NOFOLLOW | C.O_CLOEXEC

	fn (target &ProjectEntryTarget) open_project_root() !FileDescriptor {
		fd := C.open(&char(target.root.str), project_directory_flags, 0)
		if fd < 0 { return error('Cannot open project folder: ${os.error_posix()}') }
		return FileDescriptor{ fd: fd }
	}

	// Work relative to directory descriptors so a symlink in the selected
	// path cannot redirect a project edit.
	fn (target &ProjectEntryTarget) open_parent(root &FileDescriptor, create_missing bool) !FileDescriptor {
		fd := C.openat(root.fd, c'.', project_directory_flags, 0)
		if fd < 0 { return error('Cannot open project folder: ${os.error_posix()}') }
		mut parent := FileDescriptor{ fd: fd }
		for index in 0 .. target.parts.len - 1 {
			part := &target.parts[index]
			name := &char(part.str)
			mut child_fd := C.openat(parent.fd, name, project_directory_flags, 0)
			if create_missing && child_fd < 0 && C.errno == C.ENOENT {
				// Another create may have installed the directory since openat.
				if C.mkdirat(parent.fd, name, 0o777) == 0 || C.errno == C.EEXIST {
					child_fd = C.openat(parent.fd, name, project_directory_flags, 0)
				}
			}
			if child_fd < 0 {
				cause := os.error_posix()
				drop_owned(parent)
				return error('Cannot open project folder ${*part}: ${cause}')
			}
			parent = FileDescriptor{ fd: child_fd }
		}
		return parent
	}
}

// A read-only probe for inline feedback. Creation still claims the final
// name exclusively, since the filesystem can change as the user types.
pub fn (target &ProjectEntryTarget) exists() bool {
	$if linux || macos {
		if target.parts.len == 0 { return false }
		root := target.open_project_root() or { return false }
		defer { drop_owned(root) }
		parent := target.open_parent(&root, false) or { return false }
		defer { drop_owned(parent) }
		name := &target.parts[target.parts.len - 1]
		mut metadata := C.stat{}
		return C.fstatat(parent.fd, &char(name.str), &metadata, C.AT_SYMLINK_NOFOLLOW) == 0
	} $else {
		return false
	}
}

pub fn (target &ProjectEntryTarget) create(folder bool) ! {
	if target.parts.len == 0 { return error('A project entry path is required.') }
	$if linux || macos {
		root := target.open_project_root()!
		defer { drop_owned(root) }
		parent := target.open_parent(&root, true)!
		defer { drop_owned(parent) }
		name := &target.parts[target.parts.len - 1]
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

// Reveal an item by expanding its ancestors without collapsing open branches.
pub fn (mut tree ProjectTree) reveal_entry(target &ProjectEntryTarget) ?int {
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
