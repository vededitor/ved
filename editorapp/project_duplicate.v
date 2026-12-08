// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os
import strings

$if linux {
	#flag -pthread
}

$if linux || macos {
	#include "@VMODROOT/editorapp/project_duplicate.h"
	fn C.zed_v_start_project_duplicate(parent int, source &char, stem_size int, folder int, reserved &char, reserved_size int) voidptr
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
	folder      bool
mut:
	relative_parent string
	worker ProjectDuplicateWorker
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
	$if linux || macos {
		source := tree.entry_target(&relative)!
		defer { drop_owned(source) }
		root := source.open_project_root()!
		defer { drop_owned(root) }
		parent := source.open_parent(&root, false)!
		defer { drop_owned(parent) }
		name := tree.entries[index].name.clone()
		defer { drop_owned(name) }
		folder := tree.entries[index].folder
		dot := if folder { -1 } else { name.last_index_u8(`.`) }
		stem_end := if dot > 0 { dot } else { name.len }
		prefix := source.path[..source.path.len - name.len]
		defer { drop_owned(prefix) }
		mut reserved_names := strings.new_builder(0)
		defer { unsafe { reserved_names.free() } }
		for path in *reserved_paths {
			if path.len <= prefix.len || !path.starts_with(prefix) { continue }
			basename := path[prefix.len..]
			defer { drop_owned(basename) }
			if !basename.contains('/') {
				reserved_names.write_string(basename)
				reserved_names.write_u8(0)
			}
		}
		reserved := reserved_names.str()
		defer { drop_owned(reserved) }
		handle := C.zed_v_start_project_duplicate(parent.fd, &char(name.str), stem_end, int(folder),
			&char(reserved.str), reserved.len)
		if handle == unsafe { nil } {
			return error('Cannot start copying ${source.path}: ${os.error_posix()}')
		}
		return ProjectDuplicate{
			root: tree.root.clone()
			source_path: source.path.clone()
			folder: folder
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
			return error('Cannot duplicate ${job.source_path}: ${os.posix_get_error_msg(code)}')
		}
		basename := unsafe { cstring_to_vstring(name) }
		defer { drop_owned(basename) }
		original := os.dir(job.source_path.clone())
		defer { drop_owned(original) }
		native_parent := C.zed_v_project_duplicate_parent_path(job.worker.handle, &char(original.str))
		if native_parent == unsafe { nil } {
			return error('Created a copy but could not locate its destination. ${os.error_posix()}')
		}
		defer { unsafe { C.free(native_parent) } }
		parent := unsafe { cstring_to_vstring(native_parent) }
		defer { drop_owned(parent) }
		if parent == original {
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
