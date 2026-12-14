// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

pub fn plan_project_trash(source ProjectCopySource) !ProjectTrashEntry {
	parent := source.open_removal_parent()!
	defer { drop_owned(parent) }
	identity := source.stamp.identity()
	source.check_trash_identity(&parent, identity)!
	stamp := read_native_stamp(&source.entry.path, parent.fd)
	return ProjectTrashEntry{ source: source, parent_stamp: stamp, identity: identity }
}

pub fn (target &ProjectEntryTarget) capture_created_entry(folder bool) !ProjectTrashEntry {
	source := project_copy_source(target.clone(), folder)!
	return plan_project_trash(source)
}

pub fn (mut entry ProjectTrashEntry) track_saved_identity(path &string, before FileIdentity, after FileIdentity) {
	if entry.source.entry.path == *path && before.inode != 0 && after.inode != 0 && entry.identity == before {
		entry.identity = after
	}
}

// Check the captured entry again after the confirmation sheet closes. Open
// the parents without following symlinks, as for the other sidebar edits.
fn (source &ProjectCopySource) open_removal_parent() !FileDescriptor {
	if source.entry.parts.len == 0 { return error('Select a project file or folder first.') }
	root := source.entry.open_project_root()!
	defer { drop_owned(root) }
	return source.entry.open_parent(&root, false)
}

fn (source &ProjectCopySource) check_trash_identity(parent &FileDescriptor, identity FileIdentity) ! {
	name := &source.entry.parts[source.entry.parts.len - 1]
	mut metadata := C.stat{}
	if C.fstatat(parent.fd, &char(name.str), &metadata, C.AT_SYMLINK_NOFOLLOW) != 0
		|| u64(metadata.st_dev) != identity.device || u64(metadata.st_ino) != identity.inode {
		return error('The project entry changed before it could be moved to Trash.')
	}
}

fn (entry &ProjectTrashEntry) open_original_parent() !FileDescriptor {
	parent := entry.source.open_removal_parent()!
	stamp := read_native_stamp(&entry.source.entry.path, parent.fd)
	if stamp.inode == 0 || stamp.inode != entry.parent_stamp.inode || stamp.device != entry.parent_stamp.device {
		drop_owned(parent)
		return error('The original folder changed since the item was moved to Trash.')
	}
	return parent
}

pub fn (entry &ProjectTrashEntry) validate_trash() ! {
	parent := entry.open_original_parent()!
	defer { drop_owned(parent) }
	entry.source.check_trash_identity(&parent, entry.identity)!
}

pub fn (entry &ProjectTrashEntry) restore() ! {
	if entry.trash_path.len == 0 { return error('Use Finder to restore this item from Trash.') }
	parent := entry.open_original_parent()!
	defer { drop_owned(parent) }
	trash_directory := os.dir(entry.trash_path.clone())
	defer { drop_owned(trash_directory) }
	// Restore only the known item. macOS can allow named access to Trash
	// without allowing directory enumeration.
	trash_fd := C.open(trash_directory.str, C.O_SEARCH | C.O_DIRECTORY | C.O_NOFOLLOW | C.O_CLOEXEC, 0)
	if trash_fd < 0 { return error('Cannot open Trash: ${os.error_posix()}') }
	defer { C.close(trash_fd) }
	trashed_name := os.file_name(entry.trash_path.clone())
	defer { drop_owned(trashed_name) }
	destination := &entry.source.entry.parts[entry.source.entry.parts.len - 1]
	if C.zed_v_rename_project_entry_checked(trash_fd, trashed_name.str, parent.fd, destination.str,
		int(entry.source.folder), entry.identity.device, entry.identity.inode) != 0 {
		return error('Cannot restore ${*destination} from Trash: ${os.error_posix()}')
	}
}
