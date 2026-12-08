// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import os

// True means the native panel saved immediately. The caller can resume its
// close or Save All operation without nesting another native panel.
fn (mut editor Editor) begin_save_as() bool {
	path := editor.tabs[editor.active_tab].document.path.clone()
	defer { drop_owned(path) }
	editor.begin_prompt(.save_as, path.clone())
	$if macos {
		if !editor.window.is_headless() {
			name := if path.len > 0 { os.file_name(path.clone()) } else { 'Untitled'.to_owned() }
			defer { drop_owned(name) }
			directory := if path.len > 0 { os.dir(path.clone()) } else { editor.local_search_root() }
			defer { drop_owned(directory) }
			destination := editor.window.choose_save_path(&directory, &name) or {
				editor.report(err.msg())
				return false
			}
			if destination.len == 0 {
				drop_owned(destination)
				editor.cancel_prompt()
				return false
			}
			editor.begin_prompt(.save_as, destination.clone())
			return editor.attempt_save_as(destination, true)
		}
	}
	return false
}
