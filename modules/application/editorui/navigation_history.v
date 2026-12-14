// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.text.textbuffer as tb

const navigation_history_limit = 128

struct NavigationSelection implements Copy {
	id int
mut:
	caret tb.Anchor
	anchor tb.Anchor
	caret_position editorapp.Position
	anchor_position editorapp.Position
}

struct NavigationLocation implements Owned {
	tab_id            u64
	caret             tb.Anchor
	anchor            tb.Anchor
	viewport_top      tb.Anchor
	scroll_x_em       ?f64
	caret_at_wrap_end bool
	preview           bool
	wordwise          bool
mut:
	// Only multi-selection locations need a list. Include the primary selection
	// so its id and direction survive sorting and merging after edits.
	selections        []NavigationSelection
	// A closed location has a path and coordinates that can be read without
	// the old buffer. On reopen they become anchors in the new buffer.
	path              string
	caret_position    editorapp.Position
	anchor_position   editorapp.Position
	viewport_position editorapp.Position
}

struct NavigationTarget implements Copy {
	tab          int
	cursor       int
	anchor       int
	viewport_top int
}

fn (mut editor Editor) next_tab_id() u64 {
	editor.last_tab_id++
	return editor.last_tab_id
}

fn navigation_selections(document &editorapp.Document, states []editorapp.SelectionState) []NavigationSelection {
	mut selections := []NavigationSelection{cap: states.len}
	for selection in states {
		selections << NavigationSelection{
			id: selection.id
			caret: document.navigation_anchor(selection.cursor)
			anchor: document.navigation_anchor(selection.anchor)
		}
	}
	return selections
}

fn (mut editor Editor) navigation_location() NavigationLocation {
	// A command can follow a caret move before the next frame has scrolled to it.
	if editor.follow_cursor { editor.ensure_visible() or {} }
	top := editor.first_display_line() or { DisplayLine{} }
	wrap_end := editor.tabs[editor.active_tab].caret_at_wrap_end && editor.caret_is_at_wrap_boundary()
	tab := &editor.tabs[editor.active_tab]
	selections := if tab.document.has_other_selections() {
		navigation_selections(&tab.document, tab.document.selections())
	} else { []NavigationSelection{} }
	return NavigationLocation{
		selections: selections
		tab_id: tab.navigation_id
		caret: tab.document.caret_anchor()
		anchor: tab.document.navigation_anchor(tab.document.anchor)
		viewport_top: tab.document.navigation_anchor(tab.document.line_start(top.row) + top.start)
		scroll_x_em: if tab.soft_wrap { none } else { ?f64(tab.scroll_x / editor.font_size) }
		caret_at_wrap_end: wrap_end
		preview: tab.preview
		wordwise: tab.document.select_next_state().wordwise
	}
}

fn (location &NavigationLocation) resolved_selections(document &editorapp.Document) []editorapp.SelectionState {
	mut all := []editorapp.SelectionState{cap: location.selections.len}
	for saved in location.selections {
		if location.path.len == 0 {
			all << editorapp.SelectionState{
				id: saved.id
				cursor: document.offset_for_anchor(&saved.caret)
				anchor: document.offset_for_anchor(&saved.anchor)
			}
		} else {
			all << editorapp.SelectionState{
				id: saved.id
				cursor: document.offset_at(saved.caret_position.row, saved.caret_position.column)
				anchor: document.offset_at(saved.anchor_position.row, saved.anchor_position.column)
			}
		}
	}
	return all
}

fn (location &NavigationLocation) matches_selections(document &editorapp.Document) bool {
	if location.selections.len == 0 { return !document.has_other_selections() }
	return location.resolved_selections(document) == document.selections()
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
		&& origin.matches_selections(&tab.document)
		&& editor.matches_navigation_wrap_side(origin.caret_at_wrap_end) {
		top := editor.document().offset_for_anchor(&origin.viewport_top)
		// Resolve any pending scroll to the caret before comparing the views.
		if editor.follow_cursor { editor.ensure_visible() or {} }
		if editor.matches_navigation_viewport(top, origin.scroll_x_em) { return }
	}
	push_navigation(mut editor.navigation_back, origin)
	editor.navigation_forward.clear()
}

fn push_navigation(mut history []NavigationLocation, location NavigationLocation) {
	last := history.len - 1
	if last >= 0 && history[last].path.len == 0 && history[last].tab_id == location.tab_id
		&& history[last].caret == location.caret && history[last].anchor == location.anchor
		&& history[last].selections == location.selections
		&& history[last].viewport_top == location.viewport_top && history[last].scroll_x_em == location.scroll_x_em
		&& history[last].caret_at_wrap_end == location.caret_at_wrap_end
		&& history[last].preview == location.preview {
		// Keep the most recent search mode without adding a duplicate stop.
		if history[last].wordwise != location.wordwise { history[last] = location }
		return
	}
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
		locations[index].detach_from_tab(tab)
	}
}

fn (mut location NavigationLocation) detach_from_tab(tab &Tab) {
	for mut selection in location.selections {
		selection.caret_position = tab.document.position(tab.document.offset_for_anchor(&selection.caret))
		selection.anchor_position = tab.document.position(tab.document.offset_for_anchor(&selection.anchor))
	}
	cursor := tab.document.offset_for_anchor(&location.caret)
	anchor := tab.document.offset_for_anchor(&location.anchor)
	top := tab.document.offset_for_anchor(&location.viewport_top)
	location.caret_position = tab.document.position(cursor)
	location.anchor_position = tab.document.position(anchor)
	location.viewport_position = tab.document.position(top)
	location.path = tab.document.path.clone()
}

fn attach_navigation_locations(mut locations []NavigationLocation, tab &Tab, path &string) {
	if path.len == 0 { return }
	for index in 0 .. locations.len {
		if locations[index].path != *path { continue }
		caret := locations[index].caret_position
		anchor := locations[index].anchor_position
		top := locations[index].viewport_position
		selections := navigation_selections(&tab.document, locations[index].resolved_selections(&tab.document))
		locations[index] = NavigationLocation{
			selections: selections
			tab_id: tab.navigation_id
			caret: tab.document.navigation_anchor(tab.document.offset_at(caret.row, caret.column))
			anchor: tab.document.navigation_anchor(tab.document.offset_at(anchor.row, anchor.column))
			viewport_top: tab.document.navigation_anchor(tab.document.offset_at(top.row, top.column))
			scroll_x_em: locations[index].scroll_x_em
			caret_at_wrap_end: locations[index].caret_at_wrap_end
			preview: locations[index].preview
			wordwise: locations[index].wordwise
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

fn (mut editor Editor) resolve_navigation(location &NavigationLocation, mut origin NavigationLocation) ?NavigationTarget {
	if location.path.len == 0 {
		index := editor.navigation_tab_index(location.tab_id)?
		document := &editor.tabs[index].document
		return NavigationTarget{
			tab: index
			cursor: document.offset_for_anchor(&location.caret)
			anchor: document.offset_for_anchor(&location.anchor)
			viewport_top: document.offset_for_anchor(&location.viewport_top)
		}
	}
	index := if existing := editor.tab_for_path(&location.path) {
		existing
	} else {
		tab := editor.read_file_tab(location.path.clone(), false) or { return none }
		if location.preview {
			editor.insert_preview_tab(tab, mut origin)
		} else {
			editor.insert_file_tab(tab, editor.tabs.len)
		}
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
		viewport_top: tab.document.offset_at(location.viewport_position.row, location.viewport_position.column)
	}
}

fn (mut editor Editor) matches_navigation_wrap_side(saved_wrap_end bool) bool {
	return saved_wrap_end == editor.tabs[editor.active_tab].caret_at_wrap_end || !editor.caret_is_at_wrap_boundary()
}

fn (mut editor Editor) navigation_display_top(offset int) !DisplayLine {
	document := editor.document()
	row := document.position(offset).row
	return editor.display_line(row, offset - document.line_start(row))
}

fn (editor &Editor) navigation_scroll_x(scroll_x_em ?f64) f64 {
	tab := &editor.tabs[editor.active_tab]
	if tab.soft_wrap { return 0.0 }
	saved := scroll_x_em or { return tab.scroll_x }
	return saved * editor.font_size
}

fn (mut editor Editor) matches_navigation_viewport(offset int, scroll_x_em ?f64) bool {
	delta := editor.navigation_scroll_x(scroll_x_em) - editor.tabs[editor.active_tab].scroll_x
	if delta < -0.5 || delta > 0.5 { return false }
	top := editor.navigation_display_top(offset) or { return true }
	current := editor.first_display_line() or { return true }
	return top == current
}

fn (mut editor Editor) restore_navigation_viewport(offset int, scroll_x_em ?f64) {
	top := editor.navigation_display_top(offset) or { return }
	if scroll_x_em == none && !editor.tabs[editor.active_tab].soft_wrap {
		editor.ensure_visible() or {}
	}
	editor.set_display_top(top)
	editor.tabs[editor.active_tab].scroll_x = editor.navigation_scroll_x(scroll_x_em)
	editor.follow_cursor = false
}

fn (mut editor Editor) navigate_history(backward bool) {
	mut origin := editor.navigation_location()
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
		target := editor.resolve_navigation(&location, mut origin) or { continue }
		if editor.tabs[target.tab].navigation_id == origin.tab_id
			&& target.cursor == editor.tabs[target.tab].document.cursor
			&& target.anchor == editor.tabs[target.tab].document.anchor
			&& location.matches_selections(&editor.tabs[target.tab].document)
			&& editor.matches_navigation_wrap_side(location.caret_at_wrap_end)
			&& editor.matches_navigation_viewport(target.viewport_top, location.scroll_x_em) {
			at_current_location = true
			continue
		}
		if backward {
			push_navigation(mut editor.navigation_forward, origin)
		} else {
			push_navigation(mut editor.navigation_back, origin)
		}
		editor.activate_tab(target.tab)
		if location.selections.len > 0 {
			selections := location.resolved_selections(&editor.tabs[target.tab].document)
			editor.tabs[target.tab].document.select_ranges(&selections)
		} else {
			editor.tabs[target.tab].document.select_range(target.anchor, target.cursor)
		}
		editor.tabs[target.tab].document.set_select_next_state(editorapp.SelectNextState{ wordwise: location.wordwise })
		editor.reveal_current_selection(none, location.caret_at_wrap_end)
		editor.restore_navigation_viewport(target.viewport_top, location.scroll_x_em)
		return
	}
	// Keep a saved location available when the selection and view already match.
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
