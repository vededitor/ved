// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import os

fn (editor &Editor) project_path_for_finder(index int) string {
	if index >= 0 && index < editor.project.tree.entries.len {
		return editor.project_entry_path(index)
	}
	return editor.project.tree.root.clone()
}

fn (mut editor Editor) reveal_current_path_in_finder() {
	path := if editor.project.focused {
		editor.project_path_for_finder(editor.project.selected)
	} else {
		editor.tabs[editor.active_tab].document.path.clone()
	}
	defer { drop_owned(path) }
	editor.reveal_in_finder(&path)
}

fn (mut editor Editor) reveal_in_finder(path &string) {
	$if macos {
		if path.len == 0 {
			editor.report('Open a file or folder to reveal it in Finder.')
			return
		}
		os.lstat(*path) or {
			editor.report('Cannot reveal ${*path} in Finder. ${err.msg()}')
			return
		}
		editor.window.reveal_in_finder(path) or { editor.report(err.msg()) }
	}
}
