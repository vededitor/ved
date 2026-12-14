// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform

// Zed's project panel has 26-point rows; its root folder takes the first row.
const project_row_height = $if macos { 26 } $else { 24 }
const project_rows_top = $if macos { project_row_height } $else { tab_bar_height }
const project_refresh_width = 32
const project_resize_handle_width = 5

struct ProjectResize implements Copy {
	start_x     f64
	start_width int
}

struct ProjectSidebar implements Owned {
mut:
	tree     editorapp.ProjectTree
	rows     []ProjectRow
	rows_revision ?u64
	unfolded_folders map[string]bool
	creation_parent ?int
	visible  bool
	focused  bool
	selected int
	// The entry Zed marks: the revealed or opened file, shown with the
	// selected background. Clicking a folder clears it, and moving the
	// selection keeps it.
	marked   string
	scroll   int
	scroll_x f64
	horizontal_extent ?f64
	hover ?ProjectHover
	// The pointer's last position over the panel. As in Zed, the row under it
	// stays highlighted through clicks and changes to the rows.
	pointer ?ProjectPointer
	expansion editorapp.ProjectExpansion
	changes []ProjectChange
	applied_changes int
}

fn (mut editor Editor) open_project(root string) ! {
	if root != editor.project.tree.root {
		tree := editorapp.open_project_tree(root)!
		editor.project = ProjectSidebar{ tree: tree }
		editor.rebuild_project_rows()
		editor.reveal_activated_project_file()
	}
	editor.project.visible = true
	editor.focus_project()
	editor.status = ''
	editor.changed()
}

fn (mut editor Editor) toggle_project() {
	editor.pane_zoomed = false
	if editor.project.tree.root.len == 0 {
		editor.begin_prompt(.open, ''.to_owned())
		return
	}
	if editor.project.focused {
		editor.project.visible = false
		editor.project.focused = false
	} else {
		editor.project.visible = true
		editor.focus_project()
		editor.reveal_project_selection()
	}
	editor.changed()
}

fn (mut editor Editor) reveal_active_file_in_project() ! {
	editor.reveal_tab_file_in_project(editor.active_tab)!
}

fn (mut editor Editor) reveal_tab_file_in_project(tab int) ! {
	if editor.project.tree.root.len == 0 { return error('Open a project folder first.') }
	path := editor.tabs[tab].document.path.clone()
	defer { drop_owned(path) }
	if path.len == 0 { return error('Open or save a file to reveal it in the project.') }
	index := editor.project.tree.reveal_file(&path) or {
		editor.rebuild_project_rows()
		return err
	}
	editor.project.visible = true
	editor.project.selected = index
	editor.project.marked = editor.project.tree.entries[index].path.clone()
	editor.rebuild_project_rows()
	editor.focus_project()
	editor.reveal_project_selection()
}

fn (mut editor Editor) reveal_activated_project_file() {
	$if macos {
		if editor.search_view_active() {
			editor.project_search.revealed = ''
			editor.reveal_search_match_file()
			return
		}
	}
	if editor.project.tree.root.len == 0 || !editor.document().has_saved_file() { return }
	path := editor.document().path.clone()
	defer { drop_owned(path) }
	editor.reveal_project_file(&path)
}

// reveal_project_file selects and reveals a file in the project panel, as
// Zed's auto-reveal does for the active item.
fn (mut editor Editor) reveal_project_file(path &string) {
	if editor.project.tree.root.len == 0 { return }
	index := editor.project.tree.reveal_activated_file(path) or {
		editor.rebuild_project_rows()
		return
	}
	editor.project.selected = index
	editor.project.marked = editor.project.tree.entries[index].path.clone()
	editor.rebuild_project_rows()
	editor.reveal_project_selection()
}

fn (mut editor Editor) copy_path(relative bool) ! {
	path := if editor.project.focused {
		editor.project_entry_path(editor.project.selected)
	} else {
		editor.tabs[editor.active_tab].document.path.clone()
	}
	defer { drop_owned(path) }
	if path.len == 0 {
		return error(if editor.project.focused {
			'Select a file or folder in the project sidebar first.'
		} else {
			'Open or save a file to copy its path.'
		})
	}
	editor.copy_target_path(&path, relative)!
}

fn (mut editor Editor) copy_target_path(path &string, relative bool) ! {
	if relative {
		if editor.project.tree.root.len == 0 { return error('Open a project folder first.') }
		relative_path := editor.project.tree.relative_path(path) or { return error('This path is outside the project folder.') }
		defer { drop_owned(relative_path) }
		editor.copy_path_text(&relative_path, true)!
	} else {
		editor.copy_path_text(path, false)!
	}
}

fn (mut editor Editor) copy_path_text(path &string, relative bool) ! {
	editor.window.set_clipboard(path)!
	editor.report(if relative { 'Copied relative path.' } else { 'Copied path.' })
}

fn (mut editor Editor) copy_file_location(at_caret bool) ! {
	document := &editor.tabs[editor.active_tab].document
	if document.path.len == 0 { return error('Open or save a file to copy its location.') }
	path := editor.project.tree.relative_path(&document.path) or { document.path.clone() }
	defer { drop_owned(path) }
	location := if at_caret { document.caret_location_label(&path) } else { document.file_location_label(&path) }
	defer { drop_owned(location) }
	editor.window.set_clipboard(&location)!
	editor.report(if document.has_other_selections() {
		kind := if at_caret { 'caret' } else { 'file' }
		'Copied ${document.selection_count()} ${kind} locations.'
	} else if at_caret { 'Copied caret location.' } else { 'Copied file location.' })
}

fn (mut editor Editor) copy_local_file_link(at_caret bool) ! {
	document := &editor.tabs[editor.active_tab].document
	link := if at_caret { document.caret_location_url()! } else { document.file_location_url()! }
	defer { drop_owned(link) }
	editor.window.set_clipboard(&link)!
	editor.report(if document.has_other_selections() {
		'Copied ${document.selection_count()} local file links.'
	} else { 'Copied local file link.' })
}

fn (mut editor Editor) copy_file_name(without_extension bool) ! {
	active := editor.active_tab
	if editor.tabs[active].document.path.len == 0 {
		return error('Open or save a file to copy its name.')
	}
	name := editor.tab_title(active)
	defer { drop_owned(name) }
	dot := if without_extension { name.last_index_u8(`.`) } else { -1 }
	if dot > 0 {
		stem := name[..dot]
		defer { drop_owned(stem) }
		editor.window.set_clipboard(&stem)!
	} else {
		editor.window.set_clipboard(&name)!
	}
	editor.report('Copied file name.')
}

fn (mut editor Editor) focus_project() {
	editor.cancel_tab_drag()
	if !editor.project.focused {
		editor.tabs[editor.active_tab].document.break_undo_group()
		editor.cancel_paste()
	}
	editor.project.focused = true
	editor.mouse_selection = MouseSelection{}
	editor.needs_redraw = true
}

// focus_document moves keyboard focus from the project panel to the document.
pub fn (mut editor Editor) focus_document() {
	if editor.project.focused {
		editor.project.focused = false
		editor.changed()
	}
}

fn (editor &Editor) project_width() int {
	if !editor.project.visible || editor.pane_zoomed { return 0 }
	if preferred := editor.project_preferred_width { return editor.clamp_project_width(preferred) }
	default_width := $if macos { 240 } $else { 236 }
	return imin(default_width, editor.width * 2 / 5)
}

fn (editor &Editor) clamp_project_width(width int) int {
	minimum := imin(120, editor.width * 2 / 5)
	return imax(minimum, imin(width, editor.width * 3 / 5))
}

fn (mut editor Editor) start_project_resize(x f64) bool {
	// Keep the resize hit target on the project side of the divider.
	on_handle := $if macos { x < editor.project_left() + project_resize_handle_width } $else {
		x >= editor.editor_left() - project_resize_handle_width
	}
	if !on_handle { return false }
	editor.project_resize = ProjectResize{ start_x: x, start_width: editor.project_width() }
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) resize_project_sidebar(x f64, drag ProjectResize) {
	delta := $if macos { drag.start_x - x } $else { x - drag.start_x }
	width := editor.clamp_project_width(drag.start_width + int(delta))
	if width == editor.project_width() { return }
	editor.project_preferred_width = width
	editor.changed()
}

fn (mut editor Editor) end_project_resize() {
	if editor.project_resize == none { return }
	editor.project_resize = none
	editor.needs_redraw = true
}

fn (editor &Editor) project_left() int {
	$if macos {
		return editor.editor_right()
	} $else {
		return 0
	}
}

fn (editor &Editor) editor_left() int {
	$if macos {
		return 0
	} $else {
		return editor.project_width()
	}
}

fn (editor &Editor) editor_right() int {
	$if macos {
		return editor.width - editor.project_width()
	} $else {
		return editor.width
	}
}

fn (editor &Editor) project_rows() int {
	return imax(1, (editor.height - status_bar_height - project_rows_top) / project_row_height)
}

fn (mut editor Editor) scroll_project(rows int) {
	count := editor.project.rows.len + if editor.project.creation_parent != none { 1 } else { 0 }
	last := imax(0, count - editor.project_rows())
	editor.project.scroll = imax(0, imin(last, editor.project.scroll + rows))
	editor.needs_redraw = true
}

fn (mut editor Editor) reveal_project_selection() {
	editor.project.selected = imax(0, imin(editor.project.tree.entries.len - 1, editor.project.selected))
	selected := editor.project_visible_row(editor.project.selected)
	if selected < editor.project.scroll {
		editor.project.scroll = selected
	} else if selected >= editor.project.scroll + editor.project_rows() {
		editor.project.scroll = selected - editor.project_rows() + 1
	}
	editor.scroll_project(0)
	for editor.project.scroll > 0 {
		sticky := editor.project_sticky_rows()
		if selected >= editor.project.scroll + sticky.count { break }
		editor.project.scroll = imax(0, imin(editor.project.scroll - 1, selected - sticky.count))
	}
}

fn (mut editor Editor) refresh_project() {
	editor.cancel_project_expansion()
	editor.project.tree.refresh() or {
		editor.report(err.msg())
		return
	}
	editor.project.selected = 0
	editor.project.scroll = 0
	editor.project.scroll_x = 0
	editor.rebuild_project_rows()
	editor.status = ''
	editor.needs_redraw = true
}

struct ProjectView implements Owned {
	selected int
	top_entry int
	selected_path string
	top_path string
	reveal bool
}

fn (editor &Editor) project_view() ProjectView {
	selected := editor.project.selected
	top := editor.project.scroll
	selected_row := editor.project_visible_row(selected)
	top_entry := if top < editor.project.rows.len { editor.project.rows[top].first } else { 0 }
	return ProjectView{
		selected: selected
		top_entry: top_entry
		selected_path: editor.project_entry_path(selected)
		top_path: editor.project_entry_path(top_entry)
		reveal: selected_row >= top && selected_row < top + editor.project_rows()
	}
}

fn (mut editor Editor) restore_project_view(view &ProjectView) {
	editor.project.selected = editor.project_row_for_path(&view.selected_path, view.selected)
	editor.rebuild_project_rows()
	editor.project.scroll = editor.project_visible_row(editor.project_row_for_path(&view.top_path, view.top_entry))
	if view.reveal {
		editor.reveal_project_selection()
	} else {
		editor.scroll_project(0)
	}
}

fn (mut editor Editor) check_project_changes() {
	if !editor.project.visible { return }
	view := editor.project_view()
	defer { drop_owned(view) }
	if editor.project.tree.check_disk() { editor.restore_project_view(&view) }
}

fn (editor &Editor) project_entry_path(index int) string {
	return if index < editor.project.tree.entries.len {
		editor.project.tree.entries[index].path.clone()
	} else {
		''.to_owned()
	}
}

fn (editor &Editor) project_row_for_path(path &string, fallback int) int {
	mut ancestor := -1
	mut ancestor_length := 0
	for index in 0 .. editor.project.tree.entries.len {
		entry := &editor.project.tree.entries[index]
		if entry.path == *path { return index }
		// If a selected path disappeared, keep its closest visible parent.
		length := entry.path.len
		if entry.folder && length > ancestor_length && length < path.len
			&& (*path)[length] == `/` && path.starts_with(entry.path) {
			ancestor = index
			ancestor_length = length
		}
	}
	return if ancestor >= 0 { ancestor } else { imax(0, imin(fallback, editor.project.tree.entries.len - 1)) }
}

fn (editor &Editor) project_contains(x f64, y f64) bool {
	left := editor.project_left()
	return x >= left && x < left + editor.project_width() && y >= 0 && y < editor.height - status_bar_height
}

fn (editor &Editor) project_row_at(y f64) ?ProjectRowHit {
	if y < project_rows_top { return none }
	slot := int(y - project_rows_top) / project_row_height
	if slot >= editor.project_rows() || editor.project.scroll + slot >= editor.project.rows.len { return none }
	return editor.project_row_in_slot(slot, editor.project_sticky_rows())
}

fn (mut editor Editor) project_entry_at(x f64, y f64) ?int {
	hit := editor.project_row_at(y) or { return none }
	if editor.project.scroll_x > 0 {
		limit := editor.project_horizontal_limit() or { return none }
		editor.project.scroll_x = fmin(editor.project.scroll_x, limit)
	}
	return editor.project_component_at(editor.project.rows[hit.index], x)
}

fn (mut editor Editor) click_project(event &editorplatform.Event) {
	x, y, modifiers := event.x, event.y, event.modifiers
	editor.focus_project()
	if y < project_rows_top {
		$if !macos {
			if x >= editor.project_left() + editor.project_width() - project_refresh_width { editor.refresh_project() }
		}
		return
	}
	hit := editor.project_row_at(y) or { return }
	if hit.sticky {
		editor.project.scroll = hit.index - hit.slot
		editor.scroll_project(0)
		return
	}
	$if macos {
		if modifiers & editorplatform.mod_alt != 0 {
			if parent := editor.project_guide_at(hit.index, x, y) {
				// The root row cannot be collapsed.
				if parent < 0 { return }
				editor.select_project_row(parent)
				editor.toggle_project_folder(editor.project.selected)
				return
			}
		}
	}
	if index := editor.project_entry_at(x, y) {
		editor.project.selected = index
		preview := $if macos { event.click_count == 1 } $else { false }
		editor.activate_project_entry(modifiers & editorplatform.mod_alt != 0, preview)
	}
}

fn (mut editor Editor) activate_project_entry(recursive bool, preview bool) {
	index := editor.project.selected
	if index >= editor.project.tree.entries.len { return }
	editor.status = ''
	if editor.project.tree.entries[index].folder {
		editor.project.marked = ''
		row := editor.project.rows[editor.project_visible_row(index)]
		if recursive {
			editor.change_project_branch(row.last, !editor.project.tree.entries[row.last].expanded)
		} else {
			editor.toggle_project_folder(row.last)
		}
		return
	}
	path := editorapp.document_path(&editor.project.tree.entries[index].path) or {
		editor.report(err.msg())
		return
	}
	if preview {
		editor.open_file_preview(path, none) or {
			editor.report(err.msg())
			return
		}
		editor.focus_project()
	} else {
		editor.open_file(path, false, none) or { editor.report(err.msg()) }
	}
}

fn (mut editor Editor) toggle_project_folder(index int) {
	editor.cancel_project_expansion()
	editor.project.tree.toggle(index) or {
		editor.report(err.msg())
		return
	}
	editor.rebuild_project_rows()
	editor.reveal_project_selection()
}

fn (mut editor Editor) project_key(key u64, modifiers u32) {
	match key {
		editorplatform.key_escape {
			editor.cancel_project_expansion()
			editor.focus_document()
		}
		editorplatform.key_f2 { editor.begin_project_move(false) }
		editorplatform.key_f5 { editor.refresh_project() }
		editorplatform.key_enter {
			$if macos {
				if modifiers == 0 { editor.begin_project_move(false) }
			} $else {
				editor.activate_project_entry(false, false)
			}
		}
		` ` {
			$if macos {
				if modifiers == 0 { editor.activate_project_entry(false, true) }
			}
		}
		editorplatform.key_up { editor.move_project_selection(-1) }
		editorplatform.key_down { editor.move_project_selection(1) }
		editorplatform.key_page_up { editor.move_project_selection(-editor.project_rows()) }
		editorplatform.key_page_down { editor.move_project_selection(editor.project_rows()) }
		editorplatform.key_home { editor.select_project_row(0) }
		editorplatform.key_end { editor.select_project_row(editor.project.rows.len - 1) }
		editorplatform.key_left { editor.select_project_parent() }
		editorplatform.key_right { editor.select_project_child() }
		else { return }
	}
	if editor.project.focused { editor.reveal_project_selection() }
}

fn (mut editor Editor) select_project_parent() {
	index := editor.project.selected
	if index >= editor.project.tree.entries.len { return }
	row := editor.project.rows[editor.project_visible_row(index)]
	if index > row.first {
		editor.project.selected--
		return
	}
	if editor.project.tree.entries[row.last].expanded {
		editor.toggle_project_folder(row.last)
		return
	}
	depth := editor.project.tree.entries[index].depth
	for previous := index - 1; previous >= 0; previous-- {
		if editor.project.tree.entries[previous].depth < depth {
			editor.project.selected = previous
			return
		}
	}
}

fn (mut editor Editor) select_project_child() {
	index := editor.project.selected
	if index >= editor.project.tree.entries.len || !editor.project.tree.entries[index].folder { return }
	row := editor.project.rows[editor.project_visible_row(index)]
	if index < row.last {
		editor.project.selected++
	} else if !editor.project.tree.entries[index].expanded {
		editor.toggle_project_folder(index)
	} else if index + 1 < editor.project.tree.entries.len
		&& editor.project.tree.entries[index + 1].depth > editor.project.tree.entries[index].depth {
		editor.project.selected++
	}
}

fn (mut editor Editor) draw_project() ! {
	editor.project_name_feedback_bounds = none
	width := editor.project_width()
	if width <= 0 { return }
	left := editor.project_left()
	border_x := $if macos { left } $else { width - 1 }
	height := f64(editor.height - status_bar_height)
	if height <= 0 { return }
	editor.window.fill_rect(editorplatform.Rect{ x: left, width: width, height: height }, editor.theme.panel)!
	// The root row scrolls with the others, so clamp the offset first.
	limit := editor.project_horizontal_limit()!
	editor.project.scroll_x = fmin(editor.project.scroll_x, limit)
	$if macos {
		// Zed shows the project root as the first row, with an open folder.
		editor.window.push_clip(editorplatform.Rect{ x: left + 1, width: imax(1, width - 1), height: project_rows_top })!
		title := editor.project.tree.title.clone()
		root := ProjectRow{ depth: -1 }
		if editor.project_root_targeted() {
			// Zed selects the root for its menu.
			editor.draw_outline(editorplatform.Rect{ x: left + 1, y: 0, width: width - 1, height: project_rows_top }, 2,
				editor.theme.panel_focused_border)!
		}
		editor.window.draw_project_icon(&title, true, true, editor.project_icon_x(root),
			(project_row_height - 16) / 2, editor.theme.muted)!
		editor.window.draw_ui_text(&title, editor.project_label_x(root), project_label_top, project_label_size,
			editor.theme.muted)!
		editor.window.pop_clip()!
	} $else {
		editor.window.push_clip(editorplatform.Rect{ x: left, width: imax(1, width - project_refresh_width), height: project_rows_top })!
		title := editor.project.tree.title.clone()
		editor.window.draw_ui_text(&title, left + 12, 10, 13, editor.theme.foreground)!
		editor.window.pop_clip()!
		refresh := '↻'
		if width >= project_refresh_width {
			editor.window.draw_ui_text(&refresh, left + width - project_refresh_width + 8, 8, 16, editor.theme.muted)!
		}
	}
	border := if editor.project_resize != none { editor.theme.accent } else { editor.theme.border }
	editor.window.fill_rect(editorplatform.Rect{ x: border_x, width: 1, height: height }, border)!
	if height <= project_rows_top { return }
	rows_left := $if macos { left + 1 } $else { left }
	editor.window.push_clip(editorplatform.Rect{ x: rows_left, y: project_rows_top, width: width - 1, height: height - project_rows_top })!
	if editor.project.tree.entries.len == 0 && editor.project.creation_parent == none {
		empty := if editor.project.tree.available() { 'No files to display' } else { 'Project folder unavailable' }
		editor.window.draw_ui_text(&empty, left + 12, project_rows_top + 8, 13, editor.theme.muted)!
	}
	sticky := editor.project_sticky_rows()
	creation_slot := if parent := editor.project.creation_parent {
		editor.project_creation_slot(parent, sticky)
	} else {
		-1
	}
	creation_count := if creation_slot >= 0 { 1 } else { 0 }
	visible := imin(editor.project.rows.len - editor.project.scroll + creation_count, editor.project_rows())
	active_guide := $if macos { editor.active_project_guide() } $else { -1 }
	hovered_guide := if hover := editor.project.hover { hover.guide } else { -1 }
	mut editing_row := ?int(none)
	for slot in 0 .. visible {
		y := project_rows_top + slot * project_row_height
		if slot == creation_slot {
			editor.window.fill_rect(editorplatform.Rect{ x: rows_left, y: y, width: width - 1, height: project_row_height }, editor.theme.selection)!
			if parent := editor.project.creation_parent {
				editor.draw_project_creation(parent, y)!
				editing_row = y
			}
			continue
		}
		row_slot := if creation_slot >= 0 && slot > creation_slot { slot - 1 } else { slot }
		hit := editor.project_row_in_slot(row_slot, sticky)
		index := hit.index
		row := editor.project.rows[index]
		entry := &editor.project.tree.entries[row.last]
		x := editor.project_icon_x(row)
		open := entry.path == editor.tabs[editor.active_tab].document.path
		holds_selection := editor.project.selected >= row.first && editor.project.selected <= row.last
		marked := $if macos { editor.project_row_marked(row) } $else { false }
		selected := $if macos {
			marked
		} $else {
			holds_selection && ((editor.project.focused && creation_slot < 0) || open)
		}
		hovered := $if macos {
			editor.project_pointer_row() == index
		} $else {
			if hover := editor.project.hover { hover.row == index } else { false }
		}
		if selected || hovered || hit.sticky {
			color := if selected {
				editor.theme.selection
			} else if hit.sticky {
				if hovered { editor.theme.project_sticky_hover } else { editor.theme.project_sticky }
			} else {
				editor.theme.project_hover
			}
			editor.window.fill_rect(editorplatform.Rect{ x: rows_left, y: y, width: width - 1, height: project_row_height }, color)!
		}
		$if macos {
			if holds_selection && editor.project.focused && creation_slot < 0 && !hit.sticky
				&& !editor.project_root_targeted() {
				// Zed outlines the selected entry of the focused panel.
				editor.draw_outline(editorplatform.Rect{ x: rows_left, y: y, width: width - 1, height: project_row_height },
					2, editor.theme.panel_focused_border)!
			}
			if hit.sticky {
				editor.draw_sticky_project_guides(row, y)!
			} else {
				editor.draw_project_guides(index, active_guide, hovered_guide)!
			}
			editor.window.draw_project_icon(&entry.name, entry.folder, entry.expanded, x,
				y + (project_row_height - 16) / 2, editor.theme.muted)!
		} $else {
			if entry.folder {
				mark := if entry.expanded { '▾' } else { '▸' }
				editor.window.draw_ui_text(&mark, x, y + 3, 13, editor.theme.muted)!
			}
		}
		if holds_selection && !hit.sticky && editor.is_inline_project_rename() {
			editor.draw_project_edit_field(row, y)!
			editing_row = y
		} else {
			highlighted := $if macos { selected } $else { open }
			editor.draw_project_label(row, y, editor.project_label_color(&entry.path, highlighted))!
		}
	}
	if sticky.count > 0 {
		y := project_rows_top + sticky.count * project_row_height
		editor.window.fill_rect(editorplatform.Rect{ x: rows_left, y: y, width: width - 1, height: 2 }, rgba(0x00000019))!
	}
	if y := editing_row {
		if editor.project_name_feedback != .none { editor.draw_project_name_feedback(y)! }
	}
	editor.window.pop_clip()!
	editor.draw_scrollbar(editor.project_horizontal_scrollbar(limit), .project_horizontal)!
}

// project_row_marked reports whether a row holds Zed's marked entry.
fn (editor &Editor) project_row_marked(row ProjectRow) bool {
	if editor.project.marked.len == 0 { return false }
	for index in row.first .. row.last + 1 {
		if editor.project.tree.entries[index].path == editor.project.marked { return true }
	}
	return false
}

// draw_outline draws a one-point border inside rect, `right` points wide on
// its right side as Zed's project rows have.
fn (mut editor Editor) draw_outline(rect editorplatform.Rect, right f64, color editorplatform.Color) ! {
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x, y: rect.y, width: rect.width, height: 1 }, color)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x, y: rect.y + rect.height - 1, width: rect.width, height: 1 }, color)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x, y: rect.y, width: 1, height: rect.height }, color)!
	editor.window.fill_rect(editorplatform.Rect{ x: rect.x + rect.width - right, y: rect.y, width: right, height: rect.height }, color)!
}

struct ProjectPointer implements Copy {
	x f64
	y f64
}

// project_pointer_row is the visible row under the pointer, or -1.
fn (editor &Editor) project_pointer_row() int {
	pointer := editor.project.pointer or { return -1 }
	hit := editor.hoverable_project_row(pointer.x, pointer.y) or { return -1 }
	if hit.sticky { return -1 }
	return hit.index
}

// project_root_targeted is whether the project panel's menu acts on the
// root, which Zed selects for it.
fn (editor &Editor) project_root_targeted() bool {
	return $if macos { editor.prompt == .project_menu && editor.context_menu.target < 0 } $else { false }
}

// project_focused reports whether the project panel has the keyboard, for tests.
pub fn (editor &Editor) project_focused() bool { return editor.project.focused }
