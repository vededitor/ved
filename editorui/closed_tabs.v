// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

const closed_tab_limit = 20

// Retain a location and view state only. Reopening a tab reads its current
// file, including when the user discarded changes before closing it.
struct ClosedFileTab implements Owned {
mut:
	path              string
	index             int
	cursor            editorapp.Position
	anchor            editorapp.Position
	scroll_row        int
	scroll_column     int
	scroll_x          f64
	soft_wrap         bool
	hide_line_numbers bool
	relative_numbers  bool
	caret_at_wrap_end bool
}

fn (mut editor Editor) remember_closed_tab(index int) {
	tab := &editor.tabs[index]
	if !tab.document.has_saved_file() { return }
	closed := ClosedFileTab{
		path:              tab.document.path.clone()
		index:             index
		cursor:            tab.document.position(tab.document.cursor)
		anchor:            tab.document.position(tab.document.anchor)
		scroll_row:        tab.scroll_row
		scroll_column:     tab.scroll_column
		scroll_x:          tab.scroll_x
		soft_wrap:         tab.soft_wrap
		hide_line_numbers: tab.hide_line_numbers
		relative_numbers:  tab.relative_numbers
		caret_at_wrap_end: tab.caret_at_wrap_end
	}
	for i in 0 .. editor.closed_tabs.len {
		if editor.closed_tabs[i].path == closed.path {
			editor.closed_tabs.delete(i)
			break
		}
	}
	if editor.closed_tabs.len == closed_tab_limit { editor.closed_tabs.delete(0) }
	editor.closed_tabs << closed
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
	if index := editor.tab_for_path(&editor.closed_tabs[history_index].path) {
		editor.closed_tabs.delete(history_index)
		editor.activate_tab(index)
		editor.focus_document()
		editor.remember_recent_file(index)
		return
	}
	mut tab := editor.closed_tabs[history_index].read_tab()!
	tab.navigation_id = editor.next_tab_id()
	index := imin(editor.closed_tabs[history_index].index, editor.tabs.len)
	editor.closed_tabs.delete(history_index)
	editor.tabs.insert(index, tab)
	editor.attach_navigation_for_tab(index)
	if index <= editor.active_tab { editor.active_tab++ }
	editor.activate_tab(index)
	editor.follow_cursor = true
	editor.remember_recent_file(index)
}

fn (closed &ClosedFileTab) read_tab() !Tab {
	mut document := editorapp.open_document(closed.path.clone())!
	anchor := document.offset_at(closed.anchor.row, closed.anchor.column)
	cursor := document.offset_at(closed.cursor.row, closed.cursor.column)
	document.select_range(anchor, cursor)
	return Tab{
		document:          document
		scroll_row:        closed.scroll_row
		scroll_column:     closed.scroll_column
		scroll_x:          closed.scroll_x
		soft_wrap:         closed.soft_wrap
		hide_line_numbers: closed.hide_line_numbers
		relative_numbers:  closed.relative_numbers
		caret_at_wrap_end: closed.caret_at_wrap_end
	}
}
