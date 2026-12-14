// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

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
		editor.insert_tab(preview, editor.tabs.len)
		return
	}
	// History may still need the active preview after its buffer is replaced.
	if origin.tab_id == editor.tabs[index].navigation_id {
		origin.detach_from_tab(&editor.tabs[index])
	}
	detach_navigation_locations(mut editor.navigation_back, &editor.tabs[index])
	detach_navigation_locations(mut editor.navigation_forward, &editor.tabs[index])
	preview.navigation_id = editor.next_tab_id()
	if editor.can_return_saved_preview(index) {
		// Exchange slots without moving the active index, then take ownership.
		editor.tabs << preview
		editor.swap_tab_slots(index, editor.tabs.len - 1)
		editor.return_last_preview_to_search()
	} else {
		editor.tabs[index] = preview
	}
	editor.attach_navigation_for_tab(index)
	if index == editor.active_tab {
		editor.note_tab_activation()
		editor.tab_changed()
	} else {
		editor.activate_tab(index)
	}
}

// Only the search that supplied this clean preview can reclaim its undo history.
fn (mut editor Editor) can_return_saved_preview(index int) bool {
	$if macos {
		id := editor.tabs[index].saved_search_id
		if id == 0 || !editor.tabs[index].preview || editor.tabs[index].document.is_dirty() {
			return false
		}
		search := editor.search_view_tab() or { return false }
		if editor.tabs[search].navigation_id != id
			|| editor.search_buffer_index(&editor.tabs[index].document.path) != none { return false }
		return editor.tabs[index].document.retain_saved_history()
	}
	return false
}

fn (mut editor Editor) return_last_preview_to_search() {
	mut previous := editor.tabs.pop()
	editor.project_search.buffers << SearchViewBuffer{
		absolute_path: previous.document.path.clone()
		document: previous.document
		saved_replacement: true
	}
}
