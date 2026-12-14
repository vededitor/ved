// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

fn (mut editor Editor) promote_preview_tab(index int) {
	if !editor.tabs[index].preview { return }
	editor.tabs[index].preview = false
	editor.needs_redraw = true
}

fn (mut editor Editor) replaceable_preview_tab() ?int {
	for index in 0 .. editor.tabs.len {
		if !editor.tabs[index].preview { continue }
		if !editor.tab_dirty(index) { return index }
		editor.promote_preview_tab(index)
	}
	return none
}

fn (mut editor Editor) open_file_preview(path string, location ?editorapp.FileLocation) ! {
	mut origin := editor.navigation_location()
	if index := editor.tab_for_path(&path) {
		editor.activate_tab(index)
	} else {
		tab := editor.read_file_tab(path, false)!
		editor.insert_preview_tab(tab, mut origin)
		if location == none { editor.clamp_reopened_viewport() or {} }
	}
	if point := location { editor.go_to_location(point) }
	editor.record_navigation(origin)
	editor.remember_recent_file(editor.active_tab)
}

fn (mut editor Editor) insert_preview_tab(tab Tab, mut origin NavigationLocation) {
	mut preview := tab
	preview.preview = !preview.document.is_dirty()
	index := editor.replaceable_preview_tab() or {
		editor.insert_file_tab(preview, editor.tabs.len)
		return
	}
	editor.recheck_closing_search_tab(index)
	// History may still need the active preview after its buffer is replaced.
	if origin.tab_id == editor.tabs[index].navigation_id {
		origin.detach_from_tab(&editor.tabs[index])
	}
	detach_navigation_locations(mut editor.navigation_back, &editor.tabs[index])
	detach_navigation_locations(mut editor.navigation_forward, &editor.tabs[index])
	preview.navigation_id = editor.next_tab_id()
	if editor.can_return_search_document(index) {
		// Exchange slots without moving the active index, then take ownership.
		editor.tabs << preview
		editor.swap_tab_slots(index, editor.tabs.len - 1)
		editor.return_last_tab_to_search()
	} else {
		editor.tabs[index] = preview
	}
	editor.attach_navigation_for_tab(index)
	editor.recheck_opened_file(index)
	if index == editor.active_tab {
		editor.note_tab_activation()
		editor.tab_changed()
	} else {
		editor.activate_tab(index)
	}
}
