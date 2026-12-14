// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

const closed_tab_limit = 20

struct ClosedSelection implements Copy {
	id     int
	cursor editorapp.Position
	anchor editorapp.Position
}

// Retain tab metadata only. Reopening a tab reads its current
// file, including when the user discarded changes before closing it.
struct ClosedFileTab implements Owned {
mut:
	path              string
	index             int
	selections        []ClosedSelection
	wordwise          bool
	bookmarks         map[int]string
	search_query      string
	search_options    editorapp.SearchOptions
	replacement       string
	scroll_row        int
	scroll_column     int
	scroll_x          f64
	read_only         bool
	soft_wrap         bool
	hide_line_numbers bool
	relative_numbers  bool
	caret_at_wrap_end bool
}

fn (mut editor Editor) remember_closed_tab(index int) {
	if editor.tabs[index].preview || !editor.tabs[index].document.has_saved_file() { return }
	// Keyboard events can close a tab before a pending caret reveal is drawn.
	if index == editor.active_tab && editor.follow_cursor { editor.ensure_visible() or {} }
	tab := &editor.tabs[index]
	mut selections := []ClosedSelection{cap: tab.document.selection_count()}
	for selection in tab.document.selections() {
		selections << ClosedSelection{
			id: selection.id
			cursor: tab.document.position(selection.cursor)
			anchor: tab.document.position(selection.anchor)
		}
	}
	closed := ClosedFileTab{
		path:              tab.document.path.clone()
		index:             index
		selections:        selections
		wordwise:          tab.document.select_next_state().wordwise
		bookmarks:         tab.document.bookmark_labels()
		search_query:      tab.search_query.clone()
		search_options:    tab.search_options
		replacement:       tab.replacement.clone()
		scroll_row:        tab.scroll_row
		scroll_column:     tab.scroll_column
		scroll_x:          tab.scroll_x
		read_only:         tab.document.read_only
		soft_wrap:         tab.soft_wrap
		hide_line_numbers: tab.hide_line_numbers
		relative_numbers:  tab.relative_numbers
		caret_at_wrap_end: tab.caret_at_wrap_end
	}
	if previous := editor.closed_tab_for_path(&closed.path) {
		editor.closed_tabs.delete(previous)
	}
	if editor.closed_tabs.len == closed_tab_limit { editor.closed_tabs.delete(0) }
	editor.closed_tabs << closed
}

fn (editor &Editor) closed_tab_for_path(path &string) ?int {
	for index in 0 .. editor.closed_tabs.len {
		if editor.closed_tabs[index].path == *path { return index }
	}
	return none
}

fn (mut editor Editor) reopen_closed_tab() ! {
	if editor.closed_tabs.len == 0 { return error('No closed file tabs to reopen.') }
	index := editor.closed_tabs.len - 1
	editor.reopen_closed_tab_at(index) or {
		editor.closed_tabs.delete(index)
		return err
	}
}

fn (mut editor Editor) reopen_closed_tab_at(history_index int) ! {
	origin := editor.navigation_location()
	index := if existing := editor.tab_for_path(&editor.closed_tabs[history_index].path) {
		editor.promote_preview_tab(existing)
		editor.activate_tab(existing)
		editor.focus_document()
		existing
	} else {
		path := editor.closed_tabs[history_index].path.clone()
		tab := editor.read_file_tab(path, false)!
		target := imin(editor.closed_tabs[history_index].index, editor.tabs.len)
		editor.insert_file_tab(tab, target)
		editor.clamp_reopened_viewport() or {}
		target
	}
	// Consume aliases only after restoring the target's state. An exact tab
	// or an unsaved search buffer can still own a different edit of an alias.
	resolved := &editor.tabs[index].document.path
	for row := editor.closed_tabs.len - 1; row >= 0; row-- {
		path := &editor.closed_tabs[row].path
		if row != history_index && *path != *resolved {
			if !buffer_has_file_alias(resolved, path) { continue }
			if editor.tab_for_exact_path(path) != none || editor.unsaved_search_buffer(path) != none {
				continue
			}
		}
		editor.closed_tabs.delete(row)
	}
	editor.record_navigation(origin)
	editor.remember_recent_file(index)
}

fn (mut editor Editor) clamp_reopened_viewport() ! {
	active := editor.active_tab
	if editor.tabs[active].scroll_row >= editor.document().line_count() {
		top := editor.last_page_top()!
		editor.set_display_top(top)
	}
	offset := editor.tabs[active].scroll_x
	if offset > 0 {
		lines := editor.visible_display_lines()!
		limit := editor.horizontal_scrollbar_limit(&lines, 0)!
		editor.set_horizontal_scroll_offset(offset, limit)
	}
}

fn (closed &ClosedFileTab) restore_tab(opened editorapp.Document) Tab {
	mut document := opened
	mut selections := []editorapp.SelectionState{cap: closed.selections.len}
	for saved in closed.selections {
		selections << editorapp.SelectionState{
			id: saved.id
			cursor: document.offset_at(saved.cursor.row, saved.cursor.column)
			anchor: document.offset_at(saved.anchor.row, saved.anchor.column)
		}
	}
	if selections.len == 1 {
		document.select_range(selections[0].anchor, selections[0].cursor)
	} else {
		document.set_selections(&selections)
	}
	// The file may have changed on disk. Recheck whether more matches exist.
	document.set_select_next_state(editorapp.SelectNextState{ wordwise: closed.wordwise })
	document.restore_bookmarks(&closed.bookmarks)
	document.read_only = closed.read_only
	return Tab{
		document:          document
		search_query:      closed.search_query.clone()
		search_options:    closed.search_options
		replacement:       closed.replacement.clone()
		scroll_row:        closed.scroll_row
		scroll_column:     closed.scroll_column
		scroll_x:          closed.scroll_x
		soft_wrap:         closed.soft_wrap
		hide_line_numbers: closed.hide_line_numbers
		relative_numbers:  closed.relative_numbers
		caret_at_wrap_end: closed.caret_at_wrap_end
	}
}
