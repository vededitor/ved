// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import os

const tab_bar_height = 32
const preferred_tab_width = 184
const tab_close_width = 30
const tab_control_width = 28

// Zed 1.31.0's pane tab bar on macOS. Go Back and Go Forward come before the
// tabs and New, Split and Zoom after them. Each is a 22-point button around a
// 14-point icon, 4 points apart, with 6 points of padding and a border toward
// the tabs.
const tab_bar_button_pitch = 26.0
const tab_bar_icon_size = 14.0
const tab_bar_icon_inset = 10.0
const tab_bar_start_width = $if macos { 61 } $else { 0 }
const tab_bar_buttons_width = $if macos { 87 } $else { 0 }

// tab_bar_end_width is the width of the tab bar's end buttons. Zed shows them
// only while the pane has focus.
fn (editor &Editor) tab_bar_end_width() int {
	// The pane is unfocused while the project panel or a modal has the
	// keyboard; the search bar and the editor's and tabs' menus are part of
	// the pane.
	mut modal := editor.prompt !in [.none, .document_menu, .tab_menu, .selections_menu, .editor_controls_menu] && !editor.search_bar_shown()
	$if macos {
		// The search tab's query is part of the pane.
		if editor.prompt == .project_search && editor.search_view_active() { modal = false }
	}
	return if editor.project.focused || modal { 0 } else { tab_bar_buttons_width }
}
// A Zed tab holds 4 points of padding, a 12-point indicator slot, the label,
// a 14-point close slot and 4 more points of padding, with 4-point gaps and a
// border or 1-point inset on each side.
const tab_label_left = 21.0
// A tab's icon: 14 points, then a 4-point gap.
const tab_icon_width = 18.0
const tab_label_extra = 44.0
const tab_close_right = 19.0
const tab_label_size = $if macos { 14.0 } $else { 13.0 }
const tab_label_top = 6.0
const tab_bar_icon_top = 8.5

struct TabLayout implements Copy {
	first    int
	count    int
	// The width of every tab on Linux. macOS tabs fit their labels.
	width    int
	// The overflow controls start here, relative to the pane.
	arrows_x int
	// The first tab starts here, relative to the pane.
	start    int
	overflow bool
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

fn (mut editor Editor) open_file_references(at_caret bool) ! {
	targets := editor.document().file_references(&editor.project.tree.root, at_caret)!
	for target in targets {
		editor.open_file(target.path.clone(), false, target.location)!
	}
}

fn (mut editor Editor) open_file(target string, allow_new bool, location ?editorapp.FileLocation) ! {
	origin := editor.navigation_location()
	if index := editor.tab_for_path(&target) {
		editor.promote_preview_tab(index)
		editor.activate_tab(index)
		editor.focus_document()
	} else {
		tab := editor.read_file_tab(target, allow_new)!
		editor.insert_file_tab(tab, editor.tabs.len)
		if location == none { editor.clamp_reopened_viewport() or {} }
	}
	if point := location { editor.go_to_location(point) }
	editor.record_navigation(origin)
	editor.remember_recent_file(editor.active_tab)
}

fn (mut editor Editor) read_file_tab(path string, allow_new bool) !Tab {
	buffer := editor.unsaved_search_file(&path) or { -1 }
	return editor.read_file_tab_with_buffer(path, allow_new, buffer)
}

// Project Search passes the same buffer it validated before taking ownership.
fn (mut editor Editor) read_file_tab_with_buffer(path string, allow_new bool, buffer int) !Tab {
	// A saved search replacement still owns its undo history. Only reuse
	// the exact path, after resolving unsaved edits and open aliases.
	mut source := buffer
	if source < 0 {
		if index := editor.search_buffer_index(&path) {
			mut cached := &editor.project_search.buffers[index].document
			if !cached.is_dirty() && cached.verify_cached_snapshot() { source = index }
		}
	}
	mut saved_search := SavedSearchOrigin{}
	document := if source >= 0 {
		owned := editor.take_search_buffer(source)
		// Preserve the last saved history even if another replacement has
		// already cleared the document's live redo stack.
		saved_search = owned.saved_search
		$if macos {
			if saved_search.tab_id == 0 && owned.document.is_dirty() {
				saved_search = editor.saved_search_origin(&owned.document)
			}
		}
		owned.document
	} else if allow_new {
		editorapp.open_or_new_document(path)!
	} else {
		editorapp.open_document(path)!
	}
	// Keep unsaved replacements transferred from the search buffer.
	if source < 0 || !document.is_dirty() {
		editor.forget_pending_search_save(&document.path)
	}
	if document.has_saved_file() {
		if closed := editor.closed_tab_for_path(&document.path) {
			mut restored := editor.closed_tabs[closed].restore_tab(document)
			restored.saved_search = saved_search
			return restored
		}
	}
	return Tab{ document: document, saved_search: saved_search }
}

fn (editor &Editor) tab_for_exact_path(path &string) ?int {
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].document.path == *path { return index }
	}
	return none
}

// A replacement symlink doesn't turn the original buffer into an alias
// of its new destination. Keep ordinary hard-link matching intact.
fn buffer_has_file_alias(stored &string, path &string) bool {
	return stored.len > 0 && (os.same_file(stored.clone(), path.clone()) or { false })
		&& editorapp.is_canonical_path(stored)
}

fn (editor &Editor) tab_for_path(path &string) ?int {
	if index := editor.tab_for_exact_path(path) { return index }
	// A separately edited search result takes priority over an alias tab.
	if editor.unsaved_search_buffer(path) != none { return none }
	if !os.exists(*path) { return none }
	for index in 0 .. editor.tabs.len {
		if buffer_has_file_alias(&editor.tabs[index].document.path, path) {
			return index
		}
	}
	return none
}

fn (mut editor Editor) add_tab(document editorapp.Document) {
	editor.insert_tab(Tab{ document: document }, editor.tabs.len)
}

fn (mut editor Editor) insert_file_tab(tab Tab, index int) {
	editor.insert_tab(tab, index)
	editor.recheck_opened_file(index)
}

fn (mut editor Editor) recheck_opened_file(index int) {
	// Reopened files and replacement previews can occupy a slot the scan
	// already passed, even when it hasn't seen this path yet.
	if editor.project_search_pending() || editor.project_search.only_open_files() {
		editor.project_search.next_tab = imin(editor.project_search.next_tab, index)
	}
	// The disk scan may have read an older version before this tab opened.
	// Transferred drafts already belong to the search and retain their history.
	if editor.tabs[index].document.is_dirty() { return }
	if editor.project_search.has_pending_files() {
		editor.recheck_search_tab(index)
	} else if editor.search_matches_changed(index) {
		// A completed scan skips paths it has already seen, even if
		// matches moved without changing the total.
		editor.refresh_search_link(&editor.tabs[index].document.path, index)
	} else {
		return
	}
	editor.forget_pending_search_save(&editor.tabs[index].document.path)
}

fn (mut editor Editor) insert_tab(tab Tab, index int) {
	id := editor.next_tab_id()
	editor.tabs.insert(index, tab)
	editor.tabs[index].navigation_id = id
	editor.attach_navigation_for_tab(index)
	if index <= editor.active_tab { editor.active_tab++ }
	editor.activate_tab(index)
	// Zed's later editors start the hide timer as they open.
	editor.show_scrollbars()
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
	if editor.is_tab_picker() || editor.prompt in [.bookmark_picker, .bookmark_label, .file_symbol_picker, .language_selector] { editor.dismiss_prompt() }
	editor.cancel_paste()
	editor.cancel_document_scrollbar_drag()
	editor.cancel_tab_drag()
	editor.cancel_text_drag()
	editor.mouse_selection = MouseSelection{}
	editor.project.focused = false
	editor.status = ''
	editor.changed()
	editor.follow_cursor = false
	$if macos { editor.sync_search_view_focus() }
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

fn (mut editor Editor) swap_tab_slots(index int, target int) {
	// The two slots are disjoint. Use byte storage for the exchange so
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
}

fn (mut editor Editor) swap_tabs(index int, target int) {
	editor.swap_tab_slots(index, target)
	// Revisit an unsearched tab that crossed into the scanned range.
	first := imin(index, target)
	if first < editor.project_search.next_tab && imax(index, target) >= editor.project_search.next_tab {
		editor.project_search.next_tab = first
	}
	if editor.active_tab == index {
		editor.active_tab = target
	} else if editor.active_tab == target {
		editor.active_tab = index
	}
}

fn (mut editor Editor) close_tab(index int) {
	editor.cancel_paste()
	if editor.tab_dirty(index) {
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

// close_clean_tabs closes the tabs without unsaved changes, as Zed's Close
// Clean does. With every tab clean, that is Close All.
fn (mut editor Editor) close_clean_tabs() {
	if !editor.has_dirty_tab() {
		editor.begin_close_tabs(.close_all_tabs, -1)
		return
	}
	for index := editor.tabs.len - 1; index >= 0; index-- {
		if !editor.tab_dirty(index) { editor.remove_tab(index) }
	}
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
		if index == keep || !editor.tab_dirty(index) { continue }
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

// Only the originating search can reclaim a closing document at its saved transaction.
fn (mut editor Editor) can_return_search_document(index int) bool {
	$if macos {
		origin := &editor.tabs[index].saved_search
		document := &editor.tabs[index].document
		if origin.tab_id == 0 || origin.path != document.path { return false }
		search := editor.search_view_tab() or { return false }
		if editor.tabs[search].navigation_id != origin.tab_id
			|| editor.search_buffer_index(&origin.path) != none { return false }
		if !editor.tabs[index].document.restore_saved_checkpoint(&origin.checkpoint) { return false }
		return editor.tabs[index].document.retain_saved_history()
	}
	return false
}

fn (mut editor Editor) return_last_tab_to_search() {
	mut previous := editor.tabs.pop()
	// Permanent tabs restore their settings from ClosedFileTab. Preview
	// settings expire when the preview is closed or replaced.
	previous.document.clear_closed_tab_state()
	$if macos {
		previous.saved_search = editor.saved_search_origin(&previous.document)
	}
	editor.project_search.buffers << SearchViewBuffer{
		absolute_path: previous.document.path.clone()
		document: previous.document
		saved_search: previous.saved_search
	}
}

fn (mut editor Editor) remove_tab(index int) {
	if editor.tabs.len == 1 {
		editor.running = false
		return
	}
	editor.remember_closed_tab(index)
	$if macos {
		if editor.tabs[index].project_search { editor.close_search_view() }
	}
	editor.recheck_closing_search_tab(index)
	tab := &editor.tabs[index]
	detach_navigation_locations(mut editor.navigation_back, tab)
	detach_navigation_locations(mut editor.navigation_forward, tab)
	if editor.can_return_search_document(index) {
		// Keep the remaining tabs in order and adjust the active index below.
		for slot in index .. editor.tabs.len - 1 {
			editor.swap_tab_slots(slot, slot + 1)
		}
		editor.return_last_tab_to_search()
	} else {
		editor.tabs.delete(index)
	}
	// Keep the next unsearched tab in view as later slots shift left.
	if index < editor.project_search.next_tab { editor.project_search.next_tab-- }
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
	$if macos {
		return editor.fitted_tab_layout(pane_width)
	}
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
	return TabLayout{ first: first, count: count, width: width, arrows_x: arrows_x, overflow: arrows_x < pane_width }
}

// fitted_tab_layout sizes each tab to its label, as Zed does. When the tabs do
// not fit, the overflow controls take the end of the tab area.
fn (editor &Editor) fitted_tab_layout(pane_width int) TabLayout {
	n := editor.tabs.len
	area := imax(0, pane_width - tab_bar_start_width - editor.tab_bar_end_width())
	mut total := 0.0
	for index in 0 .. n { total += editor.tab_width_at(index) }
	if total <= f64(area) || n <= 1 {
		return TabLayout{ count: n, arrows_x: tab_bar_start_width + area, start: tab_bar_start_width }
	}
	capacity := f64(imax(0, area - 3 * tab_control_width))
	mut first := 0
	mut used := 0.0
	if editor.tab_drag.source >= 0 {
		first = imax(0, imin(editor.tab_drag.first, n - 1))
	} else {
		first = editor.active_tab
		used = editor.tab_width_at(first)
		for first > 0 && used + editor.tab_width_at(first - 1) <= capacity {
			first--
			used += editor.tab_width_at(first)
		}
		used = 0
	}
	mut count := 0
	for first + count < n {
		width := editor.tab_width_at(first + count)
		if count > 0 && used + width > capacity { break }
		used += width
		count++
	}
	return TabLayout{
		first: first
		count: count
		arrows_x: tab_bar_start_width + int(capacity)
		start: tab_bar_start_width
		overflow: true
	}
}

fn (editor &Editor) tab_width_at(index int) f64 {
	return if index < editor.tab_widths.len { editor.tab_widths[index] } else { f64(preferred_tab_width) }
}

fn (editor &Editor) tab_slot_width(layout TabLayout, index int) f64 {
	$if macos {
		return editor.tab_width_at(index)
	}
	return f64(layout.width)
}

// tab_left is the left edge of a visible tab, relative to the pane.
fn (editor &Editor) tab_left(layout TabLayout, index int) f64 {
	$if macos {
		mut x := f64(layout.start)
		for other in layout.first .. index { x += editor.tab_width_at(other) }
		return x
	}
	return f64(layout.start + (index - layout.first) * layout.width)
}

fn (editor &Editor) tab_at(layout TabLayout, x f64) ?int {
	if x < layout.start || x >= layout.arrows_x { return none }
	mut left := f64(layout.start)
	for index in layout.first .. layout.first + layout.count {
		right := left + editor.tab_slot_width(layout, index)
		if x < right { return index }
		left = right
	}
	return none
}

// tab_x is the window x at `fraction` of the width of the tab in visible
// `slot`, for tests. 0.5 is the tab's middle.
pub fn (mut editor Editor) tab_x(slot int, fraction f64) f64 {
	editor.measure_tabs()
	layout := editor.tab_layout()
	index := layout.first + slot
	return f64(editor.editor_left()) + editor.tab_left(layout, index) + fraction * editor.tab_slot_width(layout, index)
}

// tab_close_x is the window x of the middle of a visible tab's close button.
pub fn (mut editor Editor) tab_close_x(slot int) f64 {
	right := editor.tab_x(slot, 1)
	return $if macos { right - tab_close_right + tab_bar_icon_size / 2 } $else { right - 14 }
}

// tab_control_x is the window x of the middle of an overflow control, for
// tests: 0 is the previous tab, 1 the next tab and 2 the tab list.
pub fn (mut editor Editor) tab_control_x(control int) f64 {
	editor.measure_tabs()
	layout := editor.tab_layout()
	return f64(editor.editor_left() + layout.arrows_x + control * tab_control_width + tab_control_width / 2)
}

// measure_tabs caches label-based tab widths for layout and hit testing.
fn (mut editor Editor) measure_tabs() {
	$if macos {
		mut widths := []f64{cap: editor.tabs.len}
		for index in 0 .. editor.tabs.len {
			title := editor.tab_title(index)
			defer { drop_owned(title) }
			metrics := if editor.tabs[index].preview {
				editor.window.measure_ui_italic_text(&title, tab_label_size) or { return }
			} else {
				editor.window.measure_ui_text(&title, tab_label_size) or { return }
			}
			// Tabs end on whole points, like Zed's. The search tab's icon
			// comes first, 4 points before its label.
			icon := if editor.tabs[index].project_search { tab_icon_width } else { 0.0 }
			widths << math.ceil(metrics.width + tab_label_extra + icon)
		}
		editor.tab_widths = widths
	}
}

fn (mut editor Editor) track_tab_hover(x f64, y f64) {
	mut hovered := -1
	if y >= 0 && y < tab_bar_height {
		hovered = editor.tab_at(editor.tab_layout(), x - editor.editor_left()) or { -1 }
	}
	if hovered != editor.hovered_tab {
		editor.hovered_tab = hovered
		editor.needs_redraw = true
	}
}

fn (mut editor Editor) click_tab_bar_button(x f64, pane_width int) {
	if x < tab_bar_start_width {
		if x >= 6 && x < 6 + tab_bar_button_pitch - 4 {
			editor.navigate_history(true)
		} else if x >= 6 + tab_bar_button_pitch && x < 6 + 2 * tab_bar_button_pitch - 4 {
			editor.navigate_history(false)
		}
		return
	}
	button := int((x - (pane_width - editor.tab_bar_end_width() + 7)) / tab_bar_button_pitch)
	match button {
		0 { editor.add_tab(editorapp.new_untitled()) }
		1 { editor.report('Split panes are not available yet.') }
		2 { editor.toggle_pane_zoom() }
		else {}
	}
}

fn (mut editor Editor) toggle_pane_zoom() {
	editor.pane_zoomed = !editor.pane_zoomed
	if editor.pane_zoomed && editor.project.focused { editor.focus_document() }
	editor.changed()
}

fn (mut editor Editor) click_tab_bar(x f64, keep_open bool) {
	pane_width := editor.width - editor.project_width()
	if x < 0 || x >= pane_width { return }
	$if macos {
		if x < tab_bar_start_width || x >= pane_width - editor.tab_bar_end_width() {
			editor.click_tab_bar_button(x, pane_width)
			return
		}
	}
	layout := editor.tab_layout()
	if layout.overflow && x >= layout.arrows_x {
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
	index := editor.tab_at(layout, x) or { return }
	right := editor.tab_left(layout, index) + editor.tab_slot_width(layout, index)
	on_close := $if macos {
		x >= right - tab_close_right - 2 && x < right - 3
	} $else {
		layout.width > tab_close_width && int(x) % layout.width >= layout.width - tab_close_width
	}
	if on_close {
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
	$if macos {
		if editor.tabs[index].project_search { return editor.search_view_title() }
	}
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
	$if macos {
		editor.measure_tabs()
		editor.draw_fitted_tabs()!
		return
	}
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
		dirty := editor.tab_dirty(index)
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
			editor.window.draw_ui_text(&mark, x + layout.width - reserved + 5, 9, 14, if warning { editor.theme.warning_color } else { editor.theme.accent })!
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

fn (mut editor Editor) draw_fitted_tabs() ! {
	// The drawing primitives below are macOS-only.
	$if macos {
		layout := editor.tab_layout()
		left := f64(editor.editor_left())
		pane_width := editor.editor_right() - editor.editor_left()
		theme := editor.theme
		editor.window.fill_rect(editorplatform.Rect{ x: left, width: pane_width, height: tab_bar_height }, theme.panel)!
		editor.window.fill_rect(editorplatform.Rect{ x: left, y: tab_bar_height - 1, width: pane_width, height: 1 }, theme.border)!
		editor.draw_tab_bar_buttons(left, pane_width)!
		editor.window.push_clip(editorplatform.Rect{ x: left + layout.start, width: fmax(1, layout.arrows_x - layout.start), height: tab_bar_height })!
		for index in layout.first .. layout.first + layout.count {
			x := left + editor.tab_left(layout, index)
			width := editor.tab_slot_width(layout, index)
			active := index == editor.active_tab
			if active {
				editor.window.fill_rect(editorplatform.Rect{ x: x, width: width, height: tab_bar_height }, theme.background)!
			}
			// Zed borders the active tab on both sides, the tabs before it on the
			// left and the tabs after it on the right. The first tab has no left border.
			if index > 0 && index <= editor.active_tab {
				editor.window.fill_rect(editorplatform.Rect{ x: x, width: 1, height: tab_bar_height }, theme.border)!
			}
			if index >= editor.active_tab {
				editor.window.fill_rect(editorplatform.Rect{ x: x + width - 1, width: 1, height: tab_bar_height }, theme.border)!
			}
			document := &editor.tabs[index].document
			warning := document.disk_status() != .current
			if warning || editor.tab_dirty(index) {
				color := if warning { theme.warning_color } else { theme.accent }
				// Zed's 6-point dot sits half a point above the tab's middle.
				editor.window.fill_ellipse(editorplatform.Rect{ x: x + 8, y: $if macos { 12.5 } $else { 13.0 }, width: 6, height: 6 },
					color)!
			}
			title := editor.tab_title(index)
			defer { drop_owned(title) }
			color := if active { theme.foreground } else { theme.muted }
			editor.window.push_clip(editorplatform.Rect{ x: x, width: fmax(1, width - tab_close_right - 3), height: tab_bar_height })!
			mut label_left := x + tab_label_left
			if editor.tabs[index].project_search {
				editor.window.draw_ui_icon(.magnifying_glass, label_left, tab_bar_icon_top, tab_bar_icon_size, theme.muted)!
				label_left += tab_icon_width
			}
			if editor.tabs[index].preview {
				editor.window.draw_ui_italic_text(&title, label_left, tab_label_top, tab_label_size, color)!
			} else {
				editor.window.draw_ui_text(&title, label_left, tab_label_top, tab_label_size, color)!
			}
			editor.window.pop_clip()!
			if index == editor.hovered_tab {
				editor.window.draw_ui_icon(.close, x + width - tab_close_right, tab_bar_icon_top, tab_bar_icon_size, theme.muted)!
			}
		}
		editor.window.pop_clip()!
		if layout.overflow {
			previous := if editor.tab_drag.moved { layout.first > 0 } else { editor.active_tab > 0 }
			next := if editor.tab_drag.moved { layout.first + layout.count < editor.tabs.len } else { editor.active_tab + 1 < editor.tabs.len }
			previous_mark := '‹'
			next_mark := '›'
			list_mark := '▾'
			editor.window.draw_ui_text(&previous_mark, left + layout.arrows_x + 9, 8, 16,
				if editor.tab_drag.scroll_direction < 0 { theme.accent } else if previous { theme.foreground } else { theme.muted })!
			editor.window.draw_ui_text(&next_mark, left + layout.arrows_x + tab_control_width + 9, 8, 16,
				if editor.tab_drag.scroll_direction > 0 { theme.accent } else if next { theme.foreground } else { theme.muted })!
			editor.window.draw_ui_text(&list_mark, left + layout.arrows_x + 2 * tab_control_width + 9, 8, 16, theme.foreground)!
		}
		if editor.tab_drag.boundary >= 0 {
			boundary := editor.tab_drag.boundary
			x := if boundary < layout.first + layout.count {
				left + editor.tab_left(layout, boundary)
			} else {
				left + editor.tab_left(layout, layout.first + layout.count - 1) + editor.tab_slot_width(layout, layout.first + layout.count - 1)
			}
			editor.window.fill_rect(editorplatform.Rect{ x: fmax(left, x - 1), y: 3,
				width: 2, height: tab_bar_height - 6 }, theme.accent)!
		}
	}
}

fn (mut editor Editor) draw_tab_bar_buttons(left f64, pane_width int) ! {
	// The drawing primitives below are macOS-only.
	$if macos {
		theme := editor.theme
		back := if editor.navigation_back.len > 0 { theme.foreground } else { theme.icon_disabled }
		forward := if editor.navigation_forward.len > 0 { theme.foreground } else { theme.icon_disabled }
		editor.draw_icon_button(.arrow_left, left + tab_bar_icon_inset, tab_bar_icon_top, tab_bar_icon_size, back,
			editor.navigation_back.len > 0)!
		editor.draw_icon_button(.arrow_right, left + tab_bar_icon_inset + tab_bar_button_pitch, tab_bar_icon_top,
			tab_bar_icon_size, forward, editor.navigation_forward.len > 0)!
		editor.window.fill_rect(editorplatform.Rect{ x: left + tab_bar_start_width - 1, width: 1, height: tab_bar_height }, theme.border)!
		if editor.tab_bar_end_width() == 0 { return }
		end := left + pane_width - editor.tab_bar_end_width()
		editor.window.fill_rect(editorplatform.Rect{ x: end, width: 1, height: tab_bar_height }, theme.border)!
		zoom := if editor.pane_zoomed { editorplatform.UiIcon.minimize } else { editorplatform.UiIcon.maximize }
		for slot, icon in [editorplatform.UiIcon.plus, .split, zoom] {
			editor.draw_icon_button(icon, end + 1 + tab_bar_icon_inset + slot * tab_bar_button_pitch, tab_bar_icon_top,
				tab_bar_icon_size, theme.foreground, true)!
		}
	}
}
