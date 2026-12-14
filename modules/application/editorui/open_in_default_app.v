// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import os

fn (mut editor Editor) open_project_entry_in_default_app() ! {
	$if macos {
		index := editor.project.selected
		if !editor.project.focused || index < 0 || index >= editor.project.tree.entries.len {
			return error('Select a file or folder in the project sidebar first.')
		}
		path := editor.project_entry_path(index)
		defer { drop_owned(path) }
		os.lstat(path.clone()) or { return error('Cannot open ${path} in its default app. ${err.msg()}') }
		editor.window.open_in_default_app(&path) or {
			return error('Cannot open ${path} in its default app. ${err.msg()}')
		}
	}
}
