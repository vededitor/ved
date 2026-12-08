// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import os

const tab_bar_height = 38
const preferred_tab_width = 184
const tab_close_width = 30
const tab_control_width = 28

struct TabLayout implements Copy {
	first    int
	count    int
	width    int
	arrows_x int
}

pub fn (editor &'a Editor) document['a]() &'a editorapp.Document {
	return &editor.tabs[editor.active_tab].document
}

pub fn (mut editor Editor) open_path(path string) ! {
	target := editorapp.resolve_open_target(&path)!
	if target.directory {
		editor.open_project(target.path.clone())!
		return
	}
	editor.open_file(target.path.clone(), target.allows_new_file(), target.location)!
}

fn (mut editor Editor) open_typed_path(path string) ! {
	if path !in ['.', '..'] && !path.starts_with('./') && !path.starts_with('../') {
		editor.open_path(path)!
		return
	}
	base := if editor.document().path.len > 0 {
		os.dir(editor.document().path)
	} else if editor.project.tree.root.len > 0 {
		editor.project.tree.root.clone()
	} else {
		os.getwd()
	}
	editor.open_path('${base}${os.path_separator}${path}')!
}

fn (mut editor Editor) open_selected_file() ! {
	document := editor.document()
	selected_path := document.selected_text()
	defer { drop_owned(selected_path) }
	target := editorapp.resolve_selected_file(&selected_path, &document.path, &editor.project.tree.root)!
	location := target.location
	editor.open_file(target.path, false, location)!
}

fn (mut editor Editor) open_file_at_caret() ! {
	target := editor.document().file_at_caret(&editor.project.tree.root)!
	location := target.location
	editor.open_file(target.path, false, location)!
}

fn (mut editor Editor) open_file(target string, allow_new bool, location ?editorapp.FileLocation) ! {
	origin := editor.navigation_location()
	if index := editor.tab_for_path(&target) {
		editor.promote_preview_tab(index)
		editor.activate_tab(index)
		editor.focus_document()
	} else {
		tab := editor.read_file_tab(target, allow_new)!
		editor.insert_tab(tab, editor.tabs.len)
		if location == none { editor.clamp_reopened_viewport() or {} }
	}
	if point := location { editor.go_to_location(point) }
	editor.record_navigation(origin)
	editor.remember_recent_file(editor.active_tab)
}

fn (editor &Editor) read_file_tab(path string, allow_new bool) !Tab {
	document := if allow_new { editorapp.open_or_new_document(path)! } else { editorapp.open_document(path)! }
	if document.has_saved_file() {
		if closed := editor.closed_tab_for_path(&document.path) {
			return editor.closed_tabs[closed].restore_tab(document)
		}
	}
	return Tab{ document: document }
}

fn (editor &Editor) tab_for_path(path &string) ?int {
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].document.path == *path { return index }
	}
	if !os.exists(*path) { return none }
	for index in 0 .. editor.tabs.len {
		tab_path := editor.tabs[index].document.path.clone()
		if tab_path.len > 0 && (os.same_file(tab_path.clone(), path.clone()) or { false }) {
			return index
		}
	}
	return none
}

fn (mut editor Editor) add_tab(document editorapp.Document) {
	editor.insert_tab(Tab{ document: document }, editor.tabs.len)
}

fn (mut editor Editor) insert_tab(tab Tab, index int) {
	id := editor.next_tab_id()
	editor.tabs.insert(index, tab)
	editor.tabs[index].navigation_id = id
	editor.attach_navigation_for_tab(index)
	if index <= editor.active_tab { editor.active_tab++ }
	editor.activate_tab(index)
}

fn (mut editor Editor) activate_tab(index int) {
	if index == editor.active_tab { return }
	editor.tabs[editor.active_tab].document.break_undo_group()
	editor.active_tab = index
	editor.note_tab_activation()
	editor.tab_changed()
}

fn (mut editor Editor) note_tab_activation() {
	editor.tab_activation_clock++
	editor.tabs[editor.active_tab].last_activation = editor.tab_activation_clock
	editor.reveal_activated_project_file()
}

fn (mut editor Editor) tab_changed() {
	if editor.is_tab_picker() || editor.prompt in [.bookmark_picker, .bookmark_label, .file_symbol_picker] { editor.dismiss_prompt() }
	editor.cancel_paste()
	editor.cancel_document_scrollbar_drag()
	editor.cancel_tab_drag()
	editor.cancel_text_drag()
	editor.mouse_selection = MouseSelection{}
	editor.project.focused = false
	editor.status = ''
	editor.changed()
	editor.follow_cursor = false
}

fn (mut editor Editor) cycle_tab(backwards bool) {
	offset := if backwards { editor.tabs.len - 1 } else { 1 }
	editor.activate_tab((editor.active_tab + offset) % editor.tabs.len)
}

fn (mut editor Editor) activate_tab_number(number int) {
	last := editor.tabs.len - 1
	index := if number == 9 { last } else { imin(number - 1, last) }
	editor.focus_document()
	editor.activate_tab(index)
}

fn (mut editor Editor) switch_last_active_tab() {
	mut target := -1
	mut latest := u64(0)
	for index in 0 .. editor.tabs.len {
		activation := editor.tabs[index].last_activation
		if index != editor.active_tab && activation > latest {
			target = index
			latest = activation
		}
	}
	if target < 0 {
		editor.report('No other tab is open.')
		return
	}
	editor.activate_tab(target)
}

fn (mut editor Editor) move_tab(index int, left bool) {
	offset := if left { -1 } else { 1 }
	target := index + offset
	if index < 0 || index >= editor.tabs.len || target < 0 || target >= editor.tabs.len {
		editor.report(if left { 'This is already the first tab.' } else { 'This is already the last tab.' })
		return
	}
	editor.reorder_tab(index, target)
}

fn (mut editor Editor) reorder_tab(source int, target int) {
	if source == target || source < 0 || source >= editor.tabs.len || target < 0 || target >= editor.tabs.len { return }
	step := if source < target { 1 } else { -1 }
	for index := source; index != target; index += step {
		editor.swap_tabs(index, index + step)
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) swap_tabs(index int, target int) {
	// The adjacent slots are disjoint. Use byte storage for the exchange so
	// only the array owns the documents and no slice retains its backing buffer.
	unsafe {
		from := &editor.tabs[index]
		to := &editor.tabs[target]
		mut temporary := [sizeof(Tab)]u8{}
		size := int(sizeof(Tab))
		vmemcpy(&temporary[0], from, size)
		vmemcpy(from, to, size)
		vmemcpy(to, &temporary[0], size)
	}
	if editor.active_tab == index {
		editor.active_tab = target
	} else if editor.active_tab == target {
		editor.active_tab = index
	}
}

fn (mut editor Editor) close_tab(index int) {
	editor.cancel_paste()
	if editor.tabs[index].document.is_dirty() {
		editor.pending = .close_tab
		editor.confirm_tab_close(index)
		return
	}
	editor.remove_tab(index)
}

fn (mut editor Editor) close_other_tabs(keep int) {
	editor.promote_preview_tab(keep)
	if editor.tabs.len <= 1 {
		editor.report('No other tabs to close.')
		return
	}
	editor.begin_close_tabs(.close_other_tabs, keep)
}

fn (mut editor Editor) close_tabs_to_right(keep int) {
	if keep + 1 >= editor.tabs.len {
		editor.report('No tabs to the right.')
		return
	}
	editor.begin_close_tabs(.close_tabs_to_right, keep)
}

fn (mut editor Editor) close_tabs_to_left(keep int) {
	if keep == 0 {
		editor.report('No tabs to the left.')
		return
	}
	editor.begin_close_tabs(.close_tabs_to_left, keep)
}

fn (mut editor Editor) begin_close_tabs(action PendingAction, keep int) {
	if editor.follow_cursor { editor.ensure_visible() or {} }
	editor.pending = action
	editor.tab_to_keep = keep
	editor.tab_after_close = keep
	editor.next_close_tab = 0
	if action == .close_tabs_to_right {
		editor.next_close_tab = keep + 1
		editor.tab_after_close = imin(editor.active_tab, keep)
	} else if action == .close_tabs_to_left {
		editor.tab_after_close = imax(editor.active_tab, keep)
	}
	editor.finish_pending()
}

fn (mut editor Editor) confirm_tab_close(index int) {
	editor.activate_tab(index)
	editor.begin_prompt(.confirm_discard, ''.to_owned())
}

fn (mut editor Editor) advance_close_tabs() {
	action := editor.pending
	keep := if action == .quit { -1 } else { editor.tab_to_keep }
	first := if action == .close_tabs_to_right { keep + 1 } else { 0 }
	end := if action == .close_tabs_to_left { keep } else { editor.tabs.len }
	// Defer removal until every dirty tab is resolved so Cancel keeps all buffers.
	for index in editor.next_close_tab .. end {
		if index == keep || !editor.tabs[index].document.is_dirty() { continue }
		editor.next_close_tab = index + 1
		editor.confirm_tab_close(index)
		return
	}
	editor.pending = .none
	if action == .quit {
		editor.running = false
		return
	}
	if action == .close_all_tabs {
		// Install the replacement before removing the existing tabs.
		editor.add_tab(editorapp.new_untitled())
	} else {
		editor.activate_tab(editor.tab_after_close)
	}
	// Removing from the right preserves the positions used by Reopen Closed Tab.
	for index := end - 1; index >= first; index-- {
		if index != keep { editor.remove_tab(index) }
	}
}

fn (mut editor Editor) remove_tab(index int) {
	if editor.tabs.len == 1 {
		editor.running = false
		return
	}
	editor.remember_closed_tab(index)
	tab := &editor.tabs[index]
	detach_navigation_locations(mut editor.navigation_back, tab)
	detach_navigation_locations(mut editor.navigation_forward, tab)
	editor.tabs.delete(index)
	if index < editor.active_tab {
		editor.active_tab--
	} else if index == editor.active_tab {
		editor.active_tab = imin(index, editor.tabs.len - 1)
		editor.note_tab_activation()
	}
	editor.tab_changed()
}

fn (editor &Editor) tab_layout() TabLayout {
	pane_width := editor.width - editor.project_width()
	overflow := editor.tabs.len > pane_width / preferred_tab_width && editor.tabs.len > 1
	arrow_space := 2 * tab_control_width
	available := if overflow && pane_width > arrow_space + tab_close_width {
		pane_width - arrow_space
	} else {
		pane_width
	}
	// Fit the list button by narrowing visible tabs near the overflow boundary.
	arrows_x := if available < pane_width && available > tab_control_width + tab_close_width {
		available - tab_control_width
	} else {
		available
	}
	count := imin(editor.tabs.len, imax(1, available / preferred_tab_width))
	width := imin(preferred_tab_width, imax(1, arrows_x / count))
	first := if editor.tab_drag.source >= 0 {
		imin(editor.tab_drag.first, editor.tabs.len - count)
	} else {
		imax(0, imin(editor.active_tab + 1 - count, editor.tabs.len - count))
	}
	return TabLayout{ first: first, count: count, width: width, arrows_x: arrows_x }
}

fn (layout TabLayout) tab_at(x f64) ?int {
	if x < 0 || x >= layout.arrows_x { return none }
	slot := int(x) / layout.width
	if slot >= layout.count { return none }
	return layout.first + slot
}

fn (mut editor Editor) click_tab_bar(x f64, keep_open bool) {
	if x < 0 || x >= editor.width - editor.project_width() { return }
	layout := editor.tab_layout()
	if x >= layout.arrows_x {
		if x >= layout.arrows_x + 2 * tab_control_width {
			editor.begin_tab_picker(.tab_picker)
			return
		}
		index := if x < layout.arrows_x + tab_control_width {
			imax(0, editor.active_tab - 1)
		} else {
			imin(editor.tabs.len - 1, editor.active_tab + 1)
		}
		editor.activate_tab(index)
		return
	}
	index := layout.tab_at(x) or { return }
	if layout.width > tab_close_width && int(x) % layout.width >= layout.width - tab_close_width {
		editor.close_tab(index)
	} else {
		if keep_open { editor.promote_preview_tab(index) }
		editor.activate_tab(index)
		editor.tab_drag = TabDrag{ source: index, start_x: x, first: layout.first }
	}
}

fn document_title(document &editorapp.Document) string {
	return if document.path.len > 0 { os.file_name(document.path) } else { 'Untitled' }
}

fn (editor &Editor) tab_title(index int) string {
	path := editor.tabs[index].document.path.clone()
	title := document_title(&editor.tabs[index].document)
	if path.len > 0 {
		for other in 0 .. editor.tabs.len {
			if other != index && editor.tabs[other].document.path.len > 0
				&& os.file_name(editor.tabs[other].document.path) == title {
				return title + ' — ' + os.dir(path)
			}
		}
	}
	return title
}

fn (mut editor Editor) draw_tabs() ! {
	layout := editor.tab_layout()
	left := editor.editor_left()
	pane_width := editor.editor_right() - left
	close_mark := '×'
	previous_mark := '‹'
	next_mark := '›'
	editor.window.fill_rect(editorplatform.Rect{ x: left, width: pane_width, height: tab_bar_height }, editor.theme.panel)!
	$if macos {
		editor.window.fill_rect(editorplatform.Rect{ x: left, y: tab_bar_height - 1, width: pane_width, height: 1 }, editor.theme.border)!
	}
	for slot in 0 .. layout.count {
		index := layout.first + slot
		x := f64(left + slot * layout.width)
		active := index == editor.active_tab
		if active {
			editor.window.fill_rect(editorplatform.Rect{ x: x, width: layout.width, height: tab_bar_height }, editor.theme.background)!
			$if !macos {
				editor.window.fill_rect(editorplatform.Rect{ x: x, y: tab_bar_height - 2, width: layout.width, height: 2 }, editor.theme.accent)!
			}
		}
		$if macos {
			editor.window.fill_rect(editorplatform.Rect{ x: x + layout.width - 1, width: 1, height: tab_bar_height }, editor.theme.border)!
		}
		title := editor.tab_title(index)
		defer { drop_owned(title) }
		dirty := editor.tabs[index].document.is_dirty()
		warning := editor.tabs[index].document.disk_status() != .current
		reserved := if dirty && warning { 61 } else if dirty || warning { 48 } else { tab_close_width }
		editor.window.push_clip(editorplatform.Rect{ x: x, width: fmax(1, layout.width - reserved), height: tab_bar_height })!
		color := if active { editor.theme.foreground } else { editor.theme.muted }
		if editor.tabs[index].preview {
			editor.window.draw_ui_italic_text(&title, x + 12, 10, 13, color)!
		} else {
			editor.window.draw_ui_text(&title, x + 12, 10, 13, color)!
		}
		editor.window.pop_clip()!
		if (dirty || warning) && layout.width > reserved {
			mark := if dirty && warning { '• !' } else if dirty { '•' } else { '!' }
			editor.window.draw_ui_text(&mark, x + layout.width - reserved + 5, 9, 14, if warning { editor.theme.disk_warning_color } else { editor.theme.accent })!
		}
		if layout.width > tab_close_width {
			editor.window.draw_ui_text(&close_mark, x + layout.width - 20, 9, 14, editor.theme.muted)!
		}
	}
	if layout.arrows_x < pane_width {
		previous := if editor.tab_drag.moved { layout.first > 0 } else { editor.active_tab > 0 }
		next := if editor.tab_drag.moved { layout.first + layout.count < editor.tabs.len } else { editor.active_tab + 1 < editor.tabs.len }
		editor.window.draw_ui_text(&previous_mark, left + layout.arrows_x + 9, 8, 16,
			if editor.tab_drag.scroll_direction < 0 { editor.theme.accent } else if previous { editor.theme.foreground } else { editor.theme.muted })!
		editor.window.draw_ui_text(&next_mark, left + layout.arrows_x + tab_control_width + 9, 8, 16,
			if editor.tab_drag.scroll_direction > 0 { editor.theme.accent } else if next { editor.theme.foreground } else { editor.theme.muted })!
		list_x := layout.arrows_x + 2 * tab_control_width
		if list_x < pane_width {
			list_mark := '▾'
			editor.window.draw_ui_text(&list_mark, left + list_x + 9, 8, 16, editor.theme.foreground)!
		}
	}
	if editor.tab_drag.boundary >= 0 {
		x := left + (editor.tab_drag.boundary - layout.first) * layout.width
		editor.window.fill_rect(editorplatform.Rect{ x: fmax(left, x - 1), y: 3,
			width: 2, height: tab_bar_height - 6 }, editor.theme.accent)!
	}
}
