// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import textbuffer as tb

const navigation_history_limit = 128

struct NavigationLocation implements Copy {
	tab_id u64
	caret  tb.Anchor
}

fn (mut editor Editor) next_tab_id() u64 {
	editor.last_tab_id++
	return editor.last_tab_id
}

fn (editor &Editor) navigation_location() NavigationLocation {
	tab := &editor.tabs[editor.active_tab]
	return NavigationLocation{ tab_id: tab.navigation_id, caret: tab.document.caret_anchor() }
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
	if history.len > 0 && history.last() == location { return }
	if history.len == navigation_history_limit { history.delete(0) }
	history << location
}

fn (editor &Editor) navigation_tab_index(tab_id u64) ?int {
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].navigation_id == tab_id { return index }
	}
	return none
}

fn (mut editor Editor) navigate_history(backward bool) {
	origin := editor.navigation_location()
	mut at_current_location := false
	for {
		target := if backward {
			if editor.navigation_back.len == 0 { break }
			editor.navigation_back.pop()
		} else {
			if editor.navigation_forward.len == 0 { break }
			editor.navigation_forward.pop()
		}
		// Closed tabs have no buffer to resolve the anchor. A reopened tab has a
		// fresh identity, even if the file path is the same.
		index := editor.navigation_tab_index(target.tab_id) or { continue }
		offset := editor.tabs[index].document.offset_for_anchor(&target.caret)
		if index == editor.active_tab && offset == editor.tabs[index].document.cursor {
			at_current_location = true
			continue
		}
		if backward {
			push_navigation(mut editor.navigation_forward, origin)
		} else {
			push_navigation(mut editor.navigation_back, origin)
		}
		editor.activate_tab(index)
		editor.reveal_location(offset)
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
	editor.report(if backward { 'No earlier location in open tabs.' } else { 'No later location in open tabs.' })
}
