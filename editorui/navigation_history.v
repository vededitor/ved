// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import textbuffer as tb

const navigation_history_limit = 128

struct NavigationLocation implements Owned {
	tab_id   u64
	caret    tb.Anchor
mut:
	// A closed location has a path and coordinates that can be read without
	// the old buffer. On reopen they become an anchor in the new buffer.
	path     string
	position editorapp.Position
}

struct NavigationTarget implements Copy {
	tab    int
	offset int
}

fn (mut editor Editor) next_tab_id() u64 {
	editor.last_tab_id++
	return editor.last_tab_id
}

fn (editor &Editor) navigation_location() NavigationLocation {
	tab := &editor.tabs[editor.active_tab]
	return NavigationLocation{ tab_id: tab.navigation_id, caret: tab.document.caret_anchor() }
}

fn (mut editor Editor) jump_to_offset(offset int) {
	origin := editor.navigation_location()
	editor.reveal_location(offset)
	editor.record_navigation(origin)
}

fn (mut editor Editor) record_navigation(origin NavigationLocation) {
	tab := &editor.tabs[editor.active_tab]
	if origin.tab_id == tab.navigation_id && tab.document.offset_for_anchor(&origin.caret) == tab.document.cursor {
		return
	}
	push_navigation(mut editor.navigation_back, origin)
	editor.navigation_forward.clear()
}

fn push_navigation(mut history []NavigationLocation, location NavigationLocation) {
	last := history.len - 1
	if last >= 0 && history[last].path.len == 0 && history[last].tab_id == location.tab_id
		&& history[last].caret == location.caret { return }
	if history.len == navigation_history_limit { history.delete(0) }
	history << location
}

fn (editor &Editor) navigation_tab_index(tab_id u64) ?int {
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].navigation_id == tab_id { return index }
	}
	return none
}

fn detach_navigation_locations(mut locations []NavigationLocation, tab &Tab) {
	saved := tab.document.has_saved_file()
	for index := locations.len - 1; index >= 0; index-- {
		if locations[index].path.len != 0 || locations[index].tab_id != tab.navigation_id { continue }
		if !saved {
			locations.delete(index)
			continue
		}
		offset := tab.document.offset_for_anchor(&locations[index].caret)
		locations[index].position = tab.document.position(offset)
		locations[index].path = tab.document.path.clone()
	}
}

fn attach_navigation_locations(mut locations []NavigationLocation, tab &Tab, path &string) {
	if path.len == 0 { return }
	for index in 0 .. locations.len {
		if locations[index].path != *path { continue }
		position := locations[index].position
		offset := tab.document.offset_at(position.row, position.column)
		locations[index] = NavigationLocation{ tab_id: tab.navigation_id, caret: tab.document.navigation_anchor(offset) }
	}
}

fn (mut editor Editor) attach_navigation_for_tab(index int) {
	tab := &editor.tabs[index]
	if !tab.document.has_saved_file() { return }
	attach_navigation_locations(mut editor.navigation_back, tab, &tab.document.path)
	attach_navigation_locations(mut editor.navigation_forward, tab, &tab.document.path)
}

fn move_navigation_paths(mut locations []NavigationLocation, move &editorapp.ProjectEntryMove, destination &string) {
	for index in 0 .. locations.len {
		if locations[index].path.len == 0 { continue }
		if path := move.retarget(&locations[index].path, destination) {
			locations[index].path = path
		}
	}
}

fn (mut editor Editor) resolve_navigation(location &NavigationLocation) ?NavigationTarget {
	if location.path.len == 0 {
		index := editor.navigation_tab_index(location.tab_id)?
		return NavigationTarget{ tab: index, offset: editor.tabs[index].document.offset_for_anchor(&location.caret) }
	}
	index := if existing := editor.tab_for_path(&location.path) {
		existing
	} else {
		document := editorapp.open_document(location.path.clone()) or { return none }
		editor.add_tab(document)
		editor.remember_recent_file(editor.active_tab)
		editor.active_tab
	}
	tab := &editor.tabs[index]
	// The same file may already be open through another path.
	attach_navigation_locations(mut editor.navigation_back, tab, &location.path)
	attach_navigation_locations(mut editor.navigation_forward, tab, &location.path)
	offset := tab.document.offset_at(location.position.row, location.position.column)
	return NavigationTarget{ tab: index, offset: offset }
}

fn (mut editor Editor) navigate_history(backward bool) {
	origin := editor.navigation_location()
	mut at_current_location := false
	for {
		location := if backward {
			if editor.navigation_back.len == 0 { break }
			editor.navigation_back.pop()
		} else {
			if editor.navigation_forward.len == 0 { break }
			editor.navigation_forward.pop()
		}
		defer { drop_owned(location) }
		target := editor.resolve_navigation(&location) or { continue }
		if editor.tabs[target.tab].navigation_id == origin.tab_id
			&& target.offset == editor.tabs[target.tab].document.cursor {
			at_current_location = true
			continue
		}
		if backward {
			push_navigation(mut editor.navigation_forward, origin)
		} else {
			push_navigation(mut editor.navigation_back, origin)
		}
		editor.activate_tab(target.tab)
		editor.reveal_location(target.offset)
		return
	}
	// A saved location remains usable after a history command at that caret.
	if at_current_location {
		if backward {
			push_navigation(mut editor.navigation_back, origin)
		} else {
			push_navigation(mut editor.navigation_forward, origin)
		}
	}
	editor.report(if backward { 'No earlier location available.' } else { 'No later location available.' })
}

fn (mut editor Editor) request_clear_navigation_history() {
	if editor.navigation_back.len == 0 && editor.navigation_forward.len == 0
		&& editor.recent_files.len == 0 && editor.closed_tabs.len == 0 {
		editor.report('Navigation history is already empty.')
		return
	}
	editor.begin_prompt(.confirm_clear_navigation_history, ''.to_owned())
}

fn (mut editor Editor) clear_navigation_history() {
	editor.navigation_back.clear()
	editor.navigation_forward.clear()
	editor.recent_files.clear()
	editor.closed_tabs.clear()
	editor.dismiss_prompt()
	editor.report('Navigation history cleared.')
}
