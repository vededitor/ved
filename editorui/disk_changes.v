// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

// Keep pending gestures and modal decisions tied to the document the user
// saw. The next poll after the interaction can apply the new disk snapshot.
pub fn (mut editor Editor) check_disk_changes() {
	if !editor.running || editor.prompt != .none || editor.paste_valid || editor.mouse_selection.mode != .none
		|| editor.text_drag.active || editor.scrollbar_drag != none { return }
	editor.check_project_changes()
	for index in 0 .. editor.tabs.len {
		previous := editor.tabs[index].document.disk_status()
		if editor.check_tab_disk(index) {
			if index == editor.active_tab {
				editor.report('Reloaded ' + editor.tabs[index].document.path)
			}
		} else if previous != editor.tabs[index].document.disk_status() {
			editor.needs_redraw = true
			if index == editor.active_tab { editor.status = '' }
		}
	}
}

// Search can request a disk check while normal polling is paused. Keep
// the viewport anchored without replacing the search prompt's status.
fn (mut editor Editor) check_tab_disk(index int) bool {
	if !editor.reload_changed_tab(index) { return false }
	editor.recheck_search_tab(index)
	editor.forget_pending_search_save(&editor.tabs[index].document.path)
	return true
}

fn (mut editor Editor) reload_changed_tab(index int) bool {
	top := editor.tabs[index].viewport_offset()
	adjusted := editor.tabs[index].document.check_disk_tracking(top) or { return false }
	editor.tabs[index].restore_reloaded_view(adjusted)
	editor.needs_redraw = true
	return true
}

fn (tab &Tab) viewport_offset() int {
	return tab.document.line_start(tab.scroll_row) + tab.scroll_column
}

fn (mut tab Tab) restore_reloaded_view(offset int) {
	// Keep the start of the file pinned when the user has not scrolled.
	if tab.scroll_row != 0 || tab.scroll_column != 0 {
		tab.scroll_row = tab.document.position(offset).row
		tab.scroll_column = if tab.soft_wrap { offset - tab.document.line_start(tab.scroll_row) } else { 0 }
	}
	tab.preferred_x = -1
	tab.caret_at_wrap_end = false
}

fn disk_status_message(status editorapp.DiskStatus) string {
	return match status {
		.current { '' }
		.changed { 'File changed on disk. Use Reload File or Save As.' }
		.missing { 'File is missing on disk. Use Save As to keep a copy.' }
		.unavailable { 'File could not be reloaded. Use Reload File to check it.' }
	}
}
