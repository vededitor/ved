// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import textbuffer as tb

const navigation_history_limit = 128

struct NavigationLocation implements Owned {
	tab_id            u64
	caret             tb.Anchor
	anchor            tb.Anchor
	caret_at_wrap_end bool
mut:
	// A closed location has a path and coordinates that can be read without
	// the old buffer. On reopen they become anchors in the new buffer.
	path            string
	caret_position  editorapp.Position
	anchor_position editorapp.Position
}

struct NavigationTarget implements Copy {
	tab    int
	cursor int
	anchor int
}

fn (mut editor Editor) next_tab_id() u64 {
	editor.last_tab_id++
	return editor.last_tab_id
}

fn (mut editor Editor) navigation_location() NavigationLocation {
	wrap_end := editor.tabs[editor.active_tab].caret_at_wrap_end && editor.caret_is_at_wrap_boundary()
	tab := &editor.tabs[editor.active_tab]
	return NavigationLocation{
		tab_id: tab.navigation_id
		caret: tab.document.caret_anchor()
		anchor: tab.document.navigation_anchor(tab.document.anchor)
		caret_at_wrap_end: wrap_end
	}
}

fn (mut editor Editor) jump_to_offset(offset int) {
	origin := editor.navigation_location()
	editor.reveal_location(offset)
	editor.record_navigation(origin)
}

fn (mut editor Editor) record_navigation(origin NavigationLocation) {
	tab := &editor.tabs[editor.active_tab]
	if origin.tab_id == tab.navigation_id && tab.document.offset_for_anchor(&origin.caret) == tab.document.cursor
		&& tab.document.offset_for_anchor(&origin.anchor) == tab.document.anchor
		&& editor.matches_navigation_wrap_side(origin.caret_at_wrap_end) {
		return
	}
	push_navigation(mut editor.navigation_back, origin)
	editor.navigation_forward.clear()
}

fn push_navigation(mut history []NavigationLocation, location NavigationLocation) {
	last := history.len - 1
	if last >= 0 && history[last].path.len == 0 && history[last].tab_id == location.tab_id
		&& history[last].caret == location.caret && history[last].anchor == location.anchor
		&& history[last].caret_at_wrap_end == location.caret_at_wrap_end { return }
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
		cursor := tab.document.offset_for_anchor(&locations[index].caret)
		anchor := tab.document.offset_for_anchor(&locations[index].anchor)
		locations[index].caret_position = tab.document.position(cursor)
		locations[index].anchor_position = tab.document.position(anchor)
		locations[index].path = tab.document.path.clone()
	}
}

fn attach_navigation_locations(mut locations []NavigationLocation, tab &Tab, path &string) {
	if path.len == 0 { return }
	for index in 0 .. locations.len {
		if locations[index].path != *path { continue }
		caret := locations[index].caret_position
		anchor := locations[index].anchor_position
		locations[index] = NavigationLocation{
			tab_id: tab.navigation_id
			caret: tab.document.navigation_anchor(tab.document.offset_at(caret.row, caret.column))
			anchor: tab.document.navigation_anchor(tab.document.offset_at(anchor.row, anchor.column))
			caret_at_wrap_end: locations[index].caret_at_wrap_end
		}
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
		document := &editor.tabs[index].document
		return NavigationTarget{
			tab: index
			cursor: document.offset_for_anchor(&location.caret)
			anchor: document.offset_for_anchor(&location.anchor)
		}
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
	return NavigationTarget{
		tab: index
		cursor: tab.document.offset_at(location.caret_position.row, location.caret_position.column)
		anchor: tab.document.offset_at(location.anchor_position.row, location.anchor_position.column)
	}
}

fn (mut editor Editor) matches_navigation_wrap_side(saved_wrap_end bool) bool {
	return saved_wrap_end == editor.tabs[editor.active_tab].caret_at_wrap_end || !editor.caret_is_at_wrap_boundary()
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
			&& target.cursor == editor.tabs[target.tab].document.cursor
			&& target.anchor == editor.tabs[target.tab].document.anchor
			&& editor.matches_navigation_wrap_side(location.caret_at_wrap_end) {
			at_current_location = true
			continue
		}
		if backward {
			push_navigation(mut editor.navigation_forward, origin)
		} else {
			push_navigation(mut editor.navigation_back, origin)
		}
		editor.activate_tab(target.tab)
		editor.reveal_selection(target.anchor, target.cursor, none, location.caret_at_wrap_end)
		return
	}
	// A saved location remains usable after a history command at the same selection.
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
