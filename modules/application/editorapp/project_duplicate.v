// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os
import strings

$if linux {
	#flag -pthread
}

$if linux || macos {
	#include "@VMODROOT/modules/application/editorapp/project_duplicate.h"
	fn C.zed_v_start_project_duplicate(source_parent int, parent int, source &char, stem_size int, folder int, keep_original_name int, device u64, inode u64, reserved &char, reserved_size int) voidptr
	fn C.zed_v_project_duplicate_ready(job voidptr) int
	fn C.zed_v_project_duplicate_result(job voidptr, error_code &int) &char
	fn C.zed_v_project_duplicate_parent_path(job voidptr, original &char) &char
	fn C.zed_v_wait_project_duplicate(job voidptr)
	fn C.zed_v_free_project_duplicate(job voidptr)
}

pub struct ProjectDuplicate implements Owned {
pub:
	root        string
	source_path string
	selection_path string
	folder      bool
	pasted      bool
mut:
	destination_parent string
	relative_parent string
	worker ProjectDuplicateWorker
}

pub struct ProjectCopySource implements Owned {
pub mut:
	entry ProjectEntryTarget
mut:
	folder bool
	stamp  DiskStamp
}

pub fn (tree &ProjectTree) copy_entry_source(index int) !ProjectCopySource {
	relative := tree.relative_entry_path(index) or { return error('Select a project file or folder first.') }
	defer { drop_owned(relative) }
	entry := tree.entry_target(&relative)!
	return project_copy_source(entry, tree.entries[index].folder)
}

fn project_copy_source(entry ProjectEntryTarget, folder bool) !ProjectCopySource {
	stamp := disk_stamp(&entry.path)
	if stamp.inode == 0 || stamp.is_directory() != folder {
		drop_owned(entry)
		return error('The selected project entry is unavailable.')
	}
	return ProjectCopySource{ entry: entry, folder: folder, stamp: stamp }
}

pub fn (tree &ProjectTree) begin_paste_entry(source &ProjectCopySource, index int, reserved_paths &[]string) !ProjectDuplicate {
	selection := tree.project_paste_selection(index)
	defer { drop_owned(selection) }
	destination := tree.project_paste_destination(source, index, &selection)!
	defer { drop_owned(destination) }
	return begin_project_copy(&source.entry, &destination, &selection, source.folder, true,
		source.stamp, reserved_paths)
}

fn (tree &ProjectTree) project_paste_selection(index int) string {
	return if index >= 0 && index < tree.entries.len { tree.entries[index].path.clone() } else { ''.to_owned() }
}

fn (tree &ProjectTree) project_paste_destination(source &ProjectCopySource, index int, selection &string) !ProjectEntryTarget {
	if source.entry.path.len == 0 { return error('Copy a project file or folder first.') }
	if tree.root.len == 0 { return error('Open a project folder to paste into.') }
	parent := if selection.len == 0 {
		tree.root.clone()
	} else if tree.entries[index].folder && *selection != source.entry.path {
		selection.clone()
	} else {
		os.dir(selection.clone())
	}
	defer { drop_owned(parent) }
	if source.folder {
		if child := project_relative_path(&source.entry.path, &parent) {
			drop_owned(child)
			return error('Choose a destination outside the source folder.')
		}
	}
	name := &source.entry.parts[source.entry.parts.len - 1]
	path := os.join_path(parent, *name)
	defer { drop_owned(path) }
	relative := tree.relative_path(&path) or { return error('Choose a destination inside the project folder.') }
	defer { drop_owned(relative) }
	return tree.entry_target(&relative)
}

struct ProjectDuplicateWorker implements Owned, Drop {
mut:
	handle voidptr
}

@[markused]
fn (mut worker ProjectDuplicateWorker) drop() {
	$if linux || macos {
		if worker.handle != unsafe { nil } {
			// The worker owns its descriptor and input. Join at teardown
			// so normal shutdown cannot leave a partial staging copy.
			C.zed_v_free_project_duplicate(worker.handle)
			worker.handle = unsafe { nil }
		}
	}
}

pub fn (tree &ProjectTree) begin_duplicate_entry(index int, reserved_paths &[]string) !ProjectDuplicate {
	relative := tree.relative_entry_path(index) or { return error('Select a project file or folder to duplicate.') }
	defer { drop_owned(relative) }
	source := tree.entry_target(&relative)!
	defer { drop_owned(source) }
	return begin_project_copy(&source, &source, &source.path, tree.entries[index].folder, false,
		DiskStamp{}, reserved_paths)
}

fn begin_project_copy(source &ProjectEntryTarget, destination &ProjectEntryTarget, selection &string, folder bool, pasted bool, stamp DiskStamp, reserved_paths &[]string) !ProjectDuplicate {
	$if linux || macos {
		source_root := source.open_project_root()!
		source_parent := source.open_parent(&source_root, false)!
		root := destination.open_project_root()!
		parent := destination.open_parent(&root, false)!
		name := &source.parts[source.parts.len - 1]
		dot := if folder { -1 } else { name.last_index_u8(`.`) }
		stem_end := if dot > 0 { dot } else { name.len }
		prefix := destination.path[..destination.path.len - name.len]
		relative := project_relative_path(&destination.root, &destination.path) or {
			return error('Choose a destination inside the project folder.')
		}
		mut reserved_names := strings.new_builder(0)
		defer { unsafe { reserved_names.free() } }
		for path in *reserved_paths {
			if path.len <= prefix.len || !path.starts_with(prefix) { continue }
			basename := path[prefix.len..]
			if !basename.contains('/') {
				reserved_names.write_string(basename)
				reserved_names.write_u8(0)
			}
		}
		reserved := reserved_names.str()
		handle := C.zed_v_start_project_duplicate(source_parent.fd, parent.fd, &char(name.str), stem_end,
			int(folder), int(pasted), stamp.device, stamp.inode, &char(reserved.str), reserved.len)
		unsafe { reserved.free() }
		if handle == unsafe { nil } {
			return error('Cannot start copying ${source.path}: ${os.error_posix()}')
		}
		return ProjectDuplicate{
			root: destination.root.clone()
			source_path: source.path.clone()
			selection_path: selection.clone()
			folder: folder
			pasted: pasted
			destination_parent: os.dir(destination.path.clone())
			relative_parent: relative[..relative.len - name.len]
			worker: ProjectDuplicateWorker{ handle: handle }
		}
	} $else {
		return error('Duplicating project entries requires macOS or Linux.')
	}
}

pub fn (job &ProjectDuplicate) ready() bool {
	$if linux || macos {
		return job.worker.handle != unsafe { nil } && C.zed_v_project_duplicate_ready(job.worker.handle) != 0
	}
	return false
}

pub fn (job &ProjectDuplicate) result() !ProjectEntryTarget {
	$if linux || macos {
		if !job.ready() { return error('The project copy has not finished.') }
		mut code := 0
		name := C.zed_v_project_duplicate_result(job.worker.handle, &code)
		if code != 0 {
			if job.pasted { return error('Cannot paste ${job.source_path}: ${os.posix_get_error_msg(code)}') }
			return error('Cannot duplicate ${job.source_path}: ${os.posix_get_error_msg(code)}')
		}
		basename := unsafe { cstring_to_vstring(name) }
		defer { drop_owned(basename) }
		original := &job.destination_parent
		native_parent := C.zed_v_project_duplicate_parent_path(job.worker.handle, &char(original.str))
		if native_parent == unsafe { nil } {
			return error('Created a copy but could not locate its destination. ${os.error_posix()}')
		}
		defer { unsafe { C.free(native_parent) } }
		parent := unsafe { cstring_to_vstring(native_parent) }
		defer { drop_owned(parent) }
		if parent == *original {
			relative := job.relative_parent + basename
			defer { drop_owned(relative) }
			return project_entry_target(&job.root, &relative)
		}
		resolved_root := os.real_path(job.root.clone())
		defer { drop_owned(resolved_root) }
		if parent == resolved_root { return project_entry_target(&job.root, &basename) }
		if relative_parent := project_relative_path(&resolved_root, &parent) {
			defer { drop_owned(relative_parent) }
			relative := os.join_path(relative_parent, basename)
			defer { drop_owned(relative) }
			return project_entry_target(&job.root, &relative)
		}
		return project_entry_target(&parent, &basename)
	} $else {
		return error('Duplicating project entries requires macOS or Linux.')
	}
}

pub fn (tree &ProjectTree) duplicate_entry(index int, reserved_paths &[]string) !ProjectEntryTarget {
	job := tree.begin_duplicate_entry(index, reserved_paths)!
	defer { drop_owned(job) }
	$if linux || macos {
		C.zed_v_wait_project_duplicate(job.worker.handle)
	}
	return job.result()
}
