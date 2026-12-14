// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import os

fn (mut editor Editor) open_file_or_folder() {
	$if macos {
		if !editor.window.is_headless() {
			root := editor.local_search_root()
			defer { drop_owned(root) }
			directory := if root.len > 0 && os.is_dir(root) { root.clone() } else { ''.to_owned() }
			defer { drop_owned(directory) }
			paths := editor.window.choose_open_paths(&directory) or {
				editor.begin_prompt(.open, ''.to_owned())
				editor.report(err.msg())
				return
			}
			defer { drop_owned(paths) }
			mut message := ''.to_owned()
			for path in paths {
				editor.open_panel_path(&path) or {
					if message.len == 0 { message = err.msg() }
				}
			}
			if message.len > 0 { editor.report(message) }
			else { drop_owned(message) }
			editor.needs_redraw = true
			return
		}
	}
	editor.begin_prompt(.open, ''.to_owned())
}

// Panel selections are literal filesystem paths and may disappear while the
// panel is closing. Only typed paths can request positioned or new documents.
fn (mut editor Editor) open_panel_path(path &string) ! {
	target := editorapp.document_path(path)!
	if os.is_dir(target) {
		editor.open_project(target)!
	} else {
		editor.open_file(target, false, none)!
	}
}
