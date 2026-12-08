// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

// Keep pending gestures and modal decisions tied to the document the user
// saw. The next poll after the interaction can apply the new disk snapshot.
pub fn (mut editor Editor) check_disk_changes() {
	if !editor.running || editor.prompt != .none || editor.paste_valid || editor.mouse_selection.mode != .none
		|| editor.text_drag.active || editor.scrollbar_grab_y != none { return }
	editor.check_project_changes()
	for index in 0 .. editor.tabs.len {
		previous := editor.tabs[index].document.disk_status()
		if editor.tabs[index].document.check_disk() {
			editor.tabs[index].preferred_x = -1
			editor.tabs[index].caret_at_wrap_end = false
			editor.needs_redraw = true
			if index == editor.active_tab {
				editor.report('Reloaded ' + editor.tabs[index].document.path)
			}
		} else if previous != editor.tabs[index].document.disk_status() {
			editor.needs_redraw = true
			if index == editor.active_tab { editor.status = '' }
		}
	}
}

fn disk_status_message(status editorapp.DiskStatus) string {
	return match status {
		.current { '' }
		.changed { 'File changed on disk. Use Reload File or Save As.' }
		.missing { 'File is missing on disk. Use Save As to keep a copy.' }
		.unavailable { 'File could not be reloaded. Use Reload File to check it.' }
	}
}
