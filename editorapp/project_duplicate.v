// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

$if linux || macos {
	#include "@VMODROOT/editorapp/project_duplicate.h"
	fn C.zed_v_duplicate_project_entry(parent int, source &char, destination &char, folder int) int
}

pub fn (tree &ProjectTree) duplicate_entry(index int, reserved_paths &[]string) !ProjectEntryTarget {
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
		name_start := relative.len - name.len
		mut number := 0
		for {
			suffix := if number == 0 { ' copy'.to_owned() } else { ' copy ${number}' }
			defer { drop_owned(suffix) }
			candidate := relative[..name_start + stem_end] + suffix + name[stem_end..]
			defer { drop_owned(candidate) }
			target := tree.entry_target(&candidate)!
			number++
			if target.path in *reserved_paths {
				drop_owned(target)
				continue
			}
			basename := candidate[name_start..]
			defer { drop_owned(basename) }
			result := C.zed_v_duplicate_project_entry(parent.fd, &char(name.str), &char(basename.str), int(folder))
			if result == 0 { return target }
			if result < 0 {
				cause := os.error_posix()
				drop_owned(target)
				return error('Cannot duplicate ${source.path}: ${cause}')
			}
			drop_owned(target)
		}
	} $else {
		return error('Duplicating project entries requires macOS or Linux.')
	}
}
