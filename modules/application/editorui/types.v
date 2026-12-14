// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete integration over the translated text buffer, not another counted
// upstream Rust source translation.
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import time

pub const default_editor_font_size = $if macos { 15.0 } $else { 16.0 }

// Wheel scrolling can temporarily take the caret out of view.
struct SearchFieldScroll {
mut:
	query f64
	replacement f64
	manual bool
}

// Keep the pressed field and selection anchor while scrolling its viewport.
struct SearchInputDrag implements Copy {
	input editorplatform.Rect
	replace bool
	mode MouseSelectionMode
	origin editorapp.SelectionRange
	scroll f64
	first int
	direction int
	next_tick i64
	x f64
	y f64
}

pub enum PromptKind {
	none
	open
	new_project_file
	new_project_folder
	rename_project_entry
	move_project_entry
	project_menu
	tab_menu
	document_menu
	// The toolbar's Selection Controls and Editor Controls menus.
	selections_menu
	editor_controls_menu
	command_palette
	tab_picker
	tab_switcher
	closed_tab_picker
	recent_file_picker
	bookmark_picker
	file_symbol_picker
	language_selector
	bookmark_label
	file_picker
	project_search
	save_as
	find
	go_to_line
	replace_query
	replace_value
	confirm_discard
	confirm_overwrite
	confirm_reload
	confirm_clear_navigation_history
	line_ending
}

enum PendingAction {
	none
	close_tab
	close_other_tabs
	close_tabs_to_right
	close_tabs_to_left
	close_all_tabs
	quit
	save_all
}

enum PasteMode {
	text
	file_marks
	above_line
	match_indentation
}

struct SavedSearchOrigin implements Owned {
	tab_id      u64
mut:
	path        string
	checkpoint editorapp.HistoryCheckpoint
}

struct Tab implements Owned {
mut:
	navigation_id     u64
	last_activation   u64
	preview           bool
	saved_search      SavedSearchOrigin
	// macOS's project search tab, whose document stays empty.
	project_search    bool
	document          editorapp.Document
	highlights        editorapp.SyntaxHighlights
	search_query      string
	// Zed's search is case-insensitive until Match Case is on.
	search_options    editorapp.SearchOptions = editorapp.SearchOptions{ ignore_case: true }
	search_highlights editorapp.SearchHighlights
	// The language chosen in Zed's language selector, or '' for the path's.
	language_name     string
	// Toggle Search Selection: whether it is on, and the ranges it searched
	// last, which it searches again when turned on without a selection.
	replacement       string
	scroll_row        int
	scroll_column     int
	scroll_x          f64
	preferred_x       f64 = -1
	soft_wrap         bool
	hide_line_numbers bool
	relative_numbers  bool
	caret_at_wrap_end bool
	wrap              WrapCache
	// Zed's scroll manager: the scrollbar shows after a scroll and, with
	// overlay scrollers, hides one second later.
	scrollbar_shown   bool = true
	scrollbar_hide_at i64
	// The width of the longest line, for Zed's horizontal scrollbar, and the
	// revision it was measured at.
	longest_width     f64
	longest_revision  u32
	longest_ready     bool
	// Zed resolves the active indent guide only after the caret leaves the
	// first row, where its state starts.
	active_guide_ready bool
	// Zed refreshes bracket highlights when the selection changes, which
	// opening a file at its start does not do. The selection at the first
	// frame is kept until then.
	brackets_ready    bool
	first_selection   ?editorapp.SelectionRange
	// Zed looks up the outline symbols in the breadcrumbs only when the
	// selection changes or the buffer is edited, and a file it has just
	// opened is not parsed yet.
	symbols_ready     bool
	// The buffer's revision when the tab's first frame drew.
	opened_revision   u32
	// Scrolling to the opening location happens before the first frame and,
	// as in Zed's editor setup, does not count as a scroll.
	drawn             bool
}

// One owner joins the tabs and window. Native callbacks never retain a pointer
// to Editor; committed text and snapshots cross the boundary as owned values.
pub struct Editor implements Owned {
pub mut:
	window   editorplatform.Window
	running  bool = true
	status   string
	prompt   PromptKind
mut:
	tabs              []Tab
	closed_tabs       []ClosedFileTab
	recent_files      []string
	active_tab        int
	tab_activation_clock u64
	last_tab_id       u64
	navigation_back   []NavigationLocation
	navigation_forward []NavigationLocation
	tab_drag          TabDrag
	// Label-based tab widths on macOS, measured before layout.
	tab_widths        []f64
	hovered_tab       int = -1
	gutter_hovered    bool
	// The pointer in workspace coordinates, or -1 outside the window.
	pointer_x         f64 = -1
	pointer_y         f64 = -1
	// The button under a resting pointer and whether its tooltip shows.
	button_tooltip    string
	button_tooltip_since i64
	button_tooltip_shown bool
	// Zoom hides the project panel, as Zed's pane zoom hides its docks.
	pane_zoomed       bool
	text_drag         TextDrag
	document_drag_scroll DocumentDragScroll
	scrollbar_drag    ?ScrollbarDrag
	project           ProjectSidebar
	project_copy_source editorapp.ProjectCopySource
	project_cut_pending bool
	project_duplicates []editorapp.ProjectDuplicate
	follow_project_duplicate ?int
	project_copy_error string
	project_copy_error_bounds ?editorplatform.Rect
	project_preferred_width ?int
	project_resize    ?ProjectResize
	context_menu      ContextMenu
	commands          FuzzyPicker
	tab_picker        FuzzyPicker
	tab_switcher      TabSwitcher
	bookmark_picker   BookmarkPicker
	file_symbol_picker FileSymbolPicker
	language_picker    FuzzyPicker
	file_picker       FilePicker
	project_search    ProjectTextSearch
	// The Python toolchain the status bar shows, by project root.
	python_toolchains map[string]string
	// The columns Alt+Cmd+Up and Down keep adding selections at.
	vertical_goal     ?editorapp.SelectionRange
	// The other occurrences of a single selection's text, in the whole
	// buffer, for the scrollbar.
	occurrences       SelectionOccurrences
	project_search_options editorapp.SearchOptions = editorapp.SearchOptions{ ignore_case: true }
	pending           PendingAction
	next_close_tab    int
	tab_to_keep       int
	tab_after_close   int
	save_all          SaveAll
	prompt_text       string
	prompt_cursor     int
	prompt_selection_end int
	// Byte offsets are ordered even when the caret is at the left edge.
	prompt_selection_start int
	// The search bar's query while a shortcut closes the bar to run.
	search_bar_handoff string
	// When Cmd+K started a two-keystroke binding, in monotonic nanoseconds,
	// or 0.
	pending_chord_at i64
	// Zed's Selection Menu setting, off: the toolbar hides its button.
	selection_menu_hidden bool
	// Visible rows in each search input, from one to four.
	search_query_rows int = 1
	search_replacement_rows int = 1
	// Zed's buffer search history, and its project search histories of the
	// query, include and exclude fields, which outlive the search tab.
	search_history        QueryHistory = QueryHistory{ limit: 50, replace_if_contains: true }
	search_history_cursor QueryHistoryCursor
	project_query_history   QueryHistory = QueryHistory{ limit: 500 }
	project_include_history QueryHistory = QueryHistory{ limit: 500 }
	project_exclude_history QueryHistory = QueryHistory{ limit: 500 }
	// The search bar's replace row, whether it has the keyboard, and the
	// text of the search bar's field that does not.
	search_replace    bool
	search_in_replace bool
	search_bar_other  string
	search_input_drag ?SearchInputDrag
	search_field_scroll SearchFieldScroll
	search_preferred_x f64 = -1
	project_name_feedback ProjectNameFeedback
	project_name_feedback_bounds ?editorplatform.Rect
	line_prompt_frame ?editorplatform.Rect
	line_prompt_dragging bool
	line_prompt_invalid bool
	line_history        QueryHistory
	line_history_cursor QueryHistoryCursor
	line_draft_selection LineDraftSelection
	line_undo            []LinePromptEdit
	line_redo            []LinePromptEdit
	line_digit_edit      LineDigitEdit
	native_file_confirmation bool
	pending_save_path string
	pending_save_stamp editorapp.DiskStamp
	paste_waiting     bool
	paste_valid       bool
	paste_target      PromptKind
	paste_mode        PasteMode
	width             int
	height            int
	theme             EditorTheme
	font_size         f64 = default_editor_font_size
	line_height       f64 = 24
	text_top_padding  f64
	text_ascent       f64
	digits            editorplatform.DigitMetrics = editorplatform.DigitMetrics{ width: 7.32, advance: 9, descent: 4.125, em_width: 7.38 }
	mouse_selection   MouseSelection
	focused           bool = true
	caret_visible     bool = true
	needs_redraw      bool = true
	follow_cursor     bool = true
	last_blink        i64
	last_disk_check   i64
}

pub fn new_editor(document editorapp.Document, window editorplatform.Window, width int, height int) !Editor {
	$if !ownership ? {
		$compile_error('The desktop editor requires V -ownership')
	}
	mut editor := Editor{ tabs: [Tab{ document: document }], window: window, width: width, height: height - title_bar_band }
	editor.window.set_editor_fonts()!
	editor.set_font_size(default_editor_font_size)!
	editor.note_tab_activation()
	editor.remember_recent_file(editor.active_tab)
	editor.last_blink = time.sys_mono_now() / 1_000_000
	editor.last_disk_check = editor.last_blink
	return editor
}

pub fn (mut editor Editor) run() ! {
	editor.frame()!
	for editor.running {
		editor.run_step()!
	}
}

// Process one editor event or resume an already queued modal. Each confirmed
// tab close may queue another confirmation for the next step.
pub fn (mut editor Editor) run_step() ! {
	if !editor.native_file_confirmation {
		event := editor.window.poll(if editor.project_search_pending()
			|| (editor.prompt == .none && editor.project_expansion_pending()) {
			5
		} else {
			30
		})!
		editor.handle_event(&event)!
	}
	if editor.running && editor.native_file_confirmation {
		if editor.needs_redraw { editor.frame()! }
		editor.present_file_confirmation()
	}
	if editor.running { editor.advance_project_duplicates() }
	now := time.sys_mono_now() / 1_000_000
	if now - editor.last_disk_check >= 500 {
		editor.last_disk_check = now
		editor.check_disk_changes()
	}
	if editor.project.tree.poll_git_status(now, editor.running && editor.project.visible) {
		editor.refresh_search_ignores()
		editor.needs_redraw = true
	}
	if editor.running && editor.prompt == .none { editor.advance_project_expansion() }
	if now - editor.last_blink >= 500 {
		editor.last_blink = now
		editor.caret_visible = !editor.caret_visible
		editor.needs_redraw = true
	}
	editor.advance_tooltips(now)
	editor.advance_scrollbar_hide(now)
	if editor.running && editor.needs_redraw && !editor.native_file_confirmation {
		editor.frame()!
	}
}

pub fn (editor &Editor) row_height() f64 {
	return editor.line_height
}

fn (mut editor Editor) set_font_size(size f64) ! {
	probe := 'Mg'
	metrics := editor.window.measure_text(&probe, size)!
	if metrics.height <= 0 { return error('Invalid font line height.') }
	if size != editor.font_size {
		editor.prepare_reflow()!
		// Pixel offsets belong to the old font size. Wrap caches use the font
		// size as a key and rebuild when each tab is next displayed.
		scale := size / editor.font_size
		for index in 0 .. editor.tabs.len {
			editor.tabs[index].scroll_x *= scale
			editor.tabs[index].preferred_x = -1
			editor.tabs[index].caret_at_wrap_end = false
		}
		for index in 0 .. editor.closed_tabs.len {
			editor.closed_tabs[index].scroll_x *= scale
			editor.closed_tabs[index].caret_at_wrap_end = false
		}
	}
	editor.font_size = size
	editor.line_height = editor_row_height(size, metrics)
	editor.digits = editor.window.editor_digit_metrics(size)!
	$if macos {
		// Like GPUI, center the font's unrounded ascent and descent in the row.
		editor.text_top_padding = fmax(0, (editor.line_height - metrics.ascent - editor.digits.descent) / 2)
		editor.text_ascent = metrics.ascent
	}
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn imin(a int, b int) int { return if a < b { a } else { b } }

fn fmax(a f64, b f64) f64 { return if a > b { a } else { b } }

fn fmin(a f64, b f64) f64 { return if a < b { a } else { b } }

// visible_row_count is how many whole rows the text view shows, for tests.
pub fn (editor &Editor) visible_row_count() int {
	return editor.visible_rows()
}

fn (editor &Editor) visible_rows() int {
	return imax(1, int(editor.text_view_height() / editor.line_height))
}

fn (mut editor Editor) changed() {
	if editor.tabs[editor.active_tab].preview && editor.document().is_dirty() {
		editor.tabs[editor.active_tab].preview = false
	}
	editor.follow_cursor = true
	editor.redraw_with_caret()
}

fn (mut editor Editor) redraw_with_caret() {
	editor.needs_redraw = true
	editor.caret_visible = true
	editor.last_blink = time.sys_mono_now() / 1_000_000
}

fn (mut editor Editor) report(message string) {
	editor.status = message
	editor.needs_redraw = true
}

// in_button_band reports whether y is in a band with icon buttons: the tab
// bar, the toolbar or the status bar.
fn (editor &Editor) in_button_band(y f64) bool {
	return (y >= 0 && y < editor.text_view_top()) || (y >= editor.height - status_bar_height && y < editor.height)
}

// track_pointer redraws when the pointer moves within or out of the bands
// whose buttons show hover backgrounds.
fn (mut editor Editor) track_pointer(x f64, y f64, now_ms i64) {
	if editor.in_button_band(editor.pointer_y) || editor.in_button_band(y) { editor.needs_redraw = true }
	editor.pointer_x = x
	editor.pointer_y = y
	$if macos { editor.track_button_tooltip(now_ms) }
}

// Advance hover delays using the same monotonic clock as pointer events.
pub fn (mut editor Editor) advance_tooltips(now_ms i64) {
	editor.advance_project_hover(now_ms)
	$if macos { editor.advance_button_tooltip(now_ms) }
}

// button_tooltip_text is the tooltip on screen, for tests.
pub fn (editor &Editor) button_tooltip_text() string {
	return if editor.button_tooltip_shown { editor.button_tooltip.clone() } else { ''.to_owned() }
}

// Event delivery is serialized. The native boundary copies a clipboard reply
// before releasing its reusable event storage.
pub fn (mut editor Editor) handle_event(event &editorplatform.Event) ! {
	$if macos {
		if event.kind in [.key_down, .mouse_down, .focus, .resize, .clipboard, .close] {
			editor.search_input_drag = none
			if event.kind != .mouse_down { editor.search_field_scroll.manual = false }
			if event.kind != .key_down { editor.search_preferred_x = -1 }
		}
	}
	// Pointer coordinates are relative to the workspace below the title bar.
	if event.kind in [.mouse_down, .mouse_up, .mouse_move, .scroll] {
		if event.kind == .mouse_down && event.y < title_bar_band {
			editor.press_title_bar(event)
			return
		}
		workspace := editorplatform.Event{
			...*event
			y: event.y - title_bar_band
			timestamp_ms: if event.kind == .mouse_move && event.timestamp_ms == 0 {
				time.sys_mono_now() / 1_000_000
			} else {
				event.timestamp_ms
			}
		}
		editor.handle_workspace_event(&workspace)!
		return
	}
	editor.handle_workspace_event(event)!
}

fn (mut editor Editor) handle_workspace_event(event &editorplatform.Event) ! {
	// Drain canceled replies before they can interrupt a new prompt interaction.
	if event.kind == .clipboard || (event.kind == .input_error && event.clipboard_reply && editor.paste_waiting) {
		accepted := editor.paste_waiting && editor.paste_valid && editor.prompt == editor.paste_target
		editor.paste_waiting = false
		editor.paste_valid = false
		if !accepted { return }
	}
	active := editor.active_tab
	// Check once per input event, after all selections have been edited.
	// Saving and reloading have their own search refresh paths.
	track_edit := event.kind in [.key_down, .clipboard, .mouse_down, .mouse_up]
		&& editor.project_search.searched.len > 0 && editor.prompt != .confirm_reload
		&& !editor.tabs[active].project_search && editor.tabs[active].document.path.len > 0
	tab_id := editor.tabs[active].navigation_id
	revision := editor.tabs[active].document.revision()
	was_dirty := track_edit && editor.tabs[active].document.is_dirty()
	defer {
		if track_edit && active == editor.active_tab && active < editor.tabs.len
			&& editor.tabs[active].navigation_id == tab_id
			&& editor.tabs[active].document.revision() != revision {
			document := &editor.tabs[active].document
			dirty := document.is_dirty()
			editor.recheck_search_tab(active)
			if dirty != was_dirty {
				editor.refresh_search_link_edit(&document.path, dirty)
			} else if dirty && editor.project_search.has_edited_link(&document.path) {
				editor.refresh_search_link(&document.path, active)
			}
			// Coalesce edits between idle events. A single insertion can
			// jump from below the result limit to above it.
			if !editor.project_search_pending() && !editor.project_search.only_open_files()
				&& tab_id !in editor.project_search.edited_tabs {
				editor.project_search.edited_tabs << tab_id
			}
			// A hard-link rescan can queue the old match again. Exclude the
			// draft after all rescans until the new text has been searched.
			if dirty { editor.exclude_pending_search_draft(&document.path) }
		}
	}
	if event.kind in [.mouse_down, .focus, .clipboard] { editor.line_digit_edit = .none }
	$if macos {
		if drag := editor.search_input_drag {
			if event.kind == .mouse_move || (event.kind == .mouse_up && event.button == 1) {
				if event.kind == .mouse_up { editor.search_input_drag = none }
				editor.drag_search_input(drag, event.x, event.y)!
				return
			}
		}
	}
	if editor.line_prompt_dragging {
		if editor.prompt != .go_to_line || event.kind in [.key_down, .mouse_down, .focus, .resize, .clipboard, .close] {
			editor.line_prompt_dragging = false
		} else if event.kind == .mouse_move || (event.kind == .mouse_up && event.button == 1) {
			if event.kind == .mouse_up { editor.line_prompt_dragging = false }
			editor.position_line_prompt(event.x, true)!
			return
		}
	}
	lost_focus := event.kind == .focus && !event.focused
	if event.kind in [.key_down, .mouse_down, .scroll, .close] || lost_focus {
		editor.follow_project_duplicate = none
	}
	if event.kind in [.close, .resize, .focus, .key_down, .mouse_down, .scroll, .mouse_leave] {
		editor.clear_project_hover()
	}
	if event.kind in [.close, .resize, .mouse_leave] || lost_focus { editor.project.pointer = none }
	$if macos {
		// Zed hides a tooltip when a button is pressed or a key typed.
		if event.kind in [.mouse_down, .key_down, .scroll] { editor.hide_button_tooltip() }
		// Tab widths follow their labels, which can change between frames.
		if event.kind in [.mouse_down, .mouse_up] || (event.kind == .mouse_move
			&& (event.y < tab_bar_height || editor.tab_drag.source >= 0)) {
			editor.measure_tabs()
		}
		if event.kind == .mouse_move && editor.focused {
			editor.track_tab_hover(event.x, event.y)
			editor.track_pointer(event.x, event.y, event.timestamp_ms)
			$if macos {
				if editor.is_context_menu() && editor.zed_menu_styled() { editor.hover_zed_context_menu() }
			}
		} else if event.kind == .mouse_leave || lost_focus {
			if editor.hovered_tab >= 0 || editor.gutter_hovered { editor.needs_redraw = true }
			editor.hovered_tab = -1
			editor.gutter_hovered = false
			editor.track_pointer(-1, -1, 0)
		}
	}
	match event.kind {
		.none {
			if editor.prompt == .file_picker { editor.advance_file_picker() }
			editor.advance_project_search()
			$if macos {
				if drag := editor.search_input_drag {
					if drag.direction != 0 && time.sys_mono_now() >= drag.next_tick {
						editor.drag_search_input(drag, drag.x, drag.y)!
					}
				}
			}
			editor.advance_tab_drag_scroll()
			editor.advance_document_drag_scroll()!
		}
		.close {
			editor.document_drag_scroll = DocumentDragScroll{}
			editor.end_project_resize()
			editor.cancel_document_scrollbar_drag()
			editor.cancel_tab_drag()
			editor.cancel_text_drag()
			editor.request_quit()
		}
		.expose { editor.needs_redraw = true }
		.resize {
			if event.width > 0 && event.height > 0 {
				editor.end_project_resize()
				editor.cancel_document_scrollbar_drag()
				editor.cancel_tab_drag()
				editor.cancel_text_drag()
				editor.document_drag_scroll = DocumentDragScroll{}
				editor.prepare_reflow()!
				editor.width = event.width
				editor.height = event.height - title_bar_band
				editor.window.resize(event.width, event.height)!
				editor.scroll_project(0)
				if editor.is_inline_project_rename() { editor.reveal_project_selection() }
				editor.reveal_project_creation()
				editor.redraw_with_caret()
			}
		}
		.focus {
			editor.focused = event.focused
			editor.end_project_resize()
			editor.cancel_document_scrollbar_drag()
			editor.mouse_selection = MouseSelection{}
			editor.cancel_text_drag()
			if !event.focused {
				editor.cancel_paste()
				editor.cancel_tab_drag()
				if editor.is_context_menu() { editor.cancel_prompt() }
				$if macos {
					if editor.prompt == .tab_switcher { editor.dismiss_tab_switcher() }
				}
			}
			// Keep manual scrolling and any pending caret reveal intact.
			editor.redraw_with_caret()
		}
		.key_down { editor.key_down(event)! }
		.key_up {
			$if macos {
				if editor.prompt == .tab_switcher { editor.tab_switcher_modifiers(event.modifiers) }
			}
		}
		.input_error { editor.report(event.text.clone()) }
		.clipboard {
			if editor.paste_mode == .file_marks {
				if editor.prompt == .file_picker {
					editor.paste_file_marks(&event.text) or { editor.report(err.msg()) }
				}
				return
			}
			if editor.prompt == .go_to_line {
				editor.paste_line_address(&event.text)
			} else if event.text.len == 0 {
				// A clipboard with no text must not replace the selection.
				return
			} else if editor.is_picker_prompt() || editor.prompt in [.open, .save_as, .find, .bookmark_label,
				.replace_query, .replace_value, .new_project_file, .new_project_folder, .rename_project_entry,
				.move_project_entry] {
				editor.prompt_insert(event.text.clone())
			} else if editor.prompt == .none && !editor.project.focused {
				editor.paste_document(&event.text) or {
					editor.report(err.msg())
					return
				}
				editor.tabs[active].preferred_x = -1
				editor.tabs[active].caret_at_wrap_end = false
				editor.changed()
			}
		}
		.mouse_down {
			if editor.press_project_copy_error(event) { return }
			editor.document_drag_scroll = DocumentDragScroll{}
			editor.end_project_resize()
			editor.cancel_document_scrollbar_drag()
			editor.cancel_tab_drag()
			editor.cancel_text_drag()
			editor.cancel_paste()
			if event.button == 1 { editor.mouse_selection = MouseSelection{} }
			secondary := is_secondary_click(event)
			if bounds := editor.project_name_feedback_bounds {
				if event.button == 1 && !secondary && contains_point(bounds, event.x, event.y) { return }
			}
			if parent := editor.project.creation_parent {
				if event.button == 1 && !secondary {
					if editor.press_project_creation(parent, event.x, event.y)! { return }
					if editor.prompt_text.len == 0 { editor.cancel_prompt() } else { editor.submit_prompt(false) }
					if editor.prompt != .none { return }
				}
			}
			if editor.is_inline_project_rename() && event.button == 1 && !secondary {
				if editor.press_project_rename(event.x, event.y)! { return }
				editor.submit_prompt(false)
				if editor.prompt != .none { return }
			}
			$if macos {
				if editor.search_view_active() && editor.press_search_view(event)! { return }
			}
			in_document_area := event.x >= editor.editor_left() && event.x < editor.editor_right()
				&& event.y >= editor.text_view_top() && event.y < editor.height - status_bar_height - 1
			$if macos {
				if editor.search_bar_shown() && event.button == 1 && !secondary
					&& editor.press_search_bar(event)! {
					return
				}
			}
			menu_was_open := editor.is_context_menu()
			if menu_was_open {
				if !secondary {
					if event.button == 1 { editor.click_context_menu(event.x, event.y)! }
					return
				}
				editor.cancel_prompt()
			}
			if editor.prompt == .none && secondary {
				if editor.project_contains(event.x, event.y) {
					entry := editor.project_entry_at(event.x, event.y)
					$if macos {
						// Zed unmarks every entry when the clicked one isn't
						// marked, so that the menu doesn't act on them unseen.
						clicked := if index := entry { editor.project.tree.entries[index].path } else { '' }
						if clicked.len == 0 || clicked != editor.project.marked { editor.project.marked = '' }
					}
					editor.open_project_menu(event.x, event.y, entry)
					return
				}
				if event.y >= 0 && event.y < tab_bar_height {
					if index := editor.tab_at(editor.tab_layout(), event.x - editor.editor_left()) {
						editor.open_tab_menu(event.x, event.y, index)
						return
					}
				}
				if in_document_area {
					editor.open_document_menu(event.x, event.y)!
					return
				}
				if menu_was_open { return }
			}
			if editor.prompt == .none && event.button == 2 && event.y >= 0 && event.y < tab_bar_height {
				if index := editor.tab_at(editor.tab_layout(), event.x - editor.editor_left()) {
					editor.close_tab(index)
				}
				return
			}
			$if macos {
				if editor.prompt == .none && event.button == 2 && editor.project_contains(event.x, event.y) {
					if index := editor.project_entry_at(event.x, event.y) {
						if !editor.project.tree.entries[index].folder {
							editor.project.selected = index
							editor.activate_project_entry(false, false)
						}
					}
					return
				}
			}
			if event.button == 1 && editor.prompt == .line_ending {
				editor.click_line_ending_menu(event.x, event.y)
				return
			}
			if editor.prompt == .go_to_line && event.button == 1 && !secondary {
				editor.press_line_prompt(event)!
				return
			}
			if event.button == 1 && editor.prompt == .none && editor.press_status_bar(event.x, event.y)! { return }
			if editor.prompt == .file_picker && event.button == 1 {
				editor.click_file_picker(event.x, event.y)
				return
			}
			if editor.prompt == .command_palette && event.button == 1 {
				editor.click_command_match(event.x, event.y)!
				return
			}
			if editor.is_tab_picker() && event.button == 1 {
				editor.click_tab_match(event.x, event.y)
				return
			}
			if editor.prompt == .bookmark_picker && event.button == 1 {
				editor.click_bookmark_match(event.x, event.y)
				return
			}
			if editor.prompt == .file_symbol_picker && event.button == 1 {
				editor.click_file_symbol(event.x, event.y)
				return
			}
			$if macos {
				if editor.prompt == .language_selector && event.button == 1 {
					editor.click_language_selector(event.x, event.y)
					return
				}
			}
			$if macos {
				if editor.prompt == .tab_switcher && event.button == 1 {
					editor.click_tab_switcher(event.x, event.y)
					return
				}
			}
			if editor.prompt == .project_search && event.button == 1 {
				editor.click_project_match(event.x, event.y)
				return
			}
			if editor.prompt == .none && event.button == 1 && editor.project_contains(event.x, event.y) {
				if editor.start_project_resize(event.x) { return }
				if editor.press_project_scrollbar(event.x, event.y)! { return }
				editor.click_project(event)
				return
			}
			$if macos {
				if editor.prompt == .none && event.button == 1 {
					if button := editor.toolbar_button_at(event.x, event.y) {
						editor.click_toolbar(button)!
						return
					}
				}
			}
			if editor.prompt == .none && event.button == 1 && event.y >= 0 && event.y < tab_bar_height {
				editor.focus_document()
				editor.click_tab_bar(event.x - editor.editor_left(), event.click_count > 1)
				return
			}
			if editor.prompt == .none && event.button == 1 && !secondary
				&& editor.press_document_scrollbar(event.x, event.y)! { return }
			if editor.prompt == .none && event.button == 1 && in_document_area
				&& (editor.press_fold_toggle(event.x, event.y) || editor.press_fold_placeholder(event.x, event.y)) {
				return
			}
			if editor.prompt == .none && event.button == 1 && in_document_area {
				editor.focus_document()
				editor.begin_mouse_selection(event)!
			}
		}
		.mouse_up {
			if event.button == 1 {
				editor.document_drag_scroll = DocumentDragScroll{}
				editor.mouse_selection = MouseSelection{}
				if drag := editor.project_resize {
					editor.resize_project_sidebar(event.x, drag)
					editor.end_project_resize()
				} else if editor.scrollbar_drag != none {
					editor.drag_document_scrollbar(event.x, event.y)!
					editor.cancel_document_scrollbar_drag()
				} else if editor.text_drag.active {
					editor.finish_text_drag(event.x, event.y, event.modifiers)!
				} else {
					editor.finish_tab_drag(event.x - editor.editor_left(), event.y)
				}
			}
		}
		.mouse_move {
			if drag := editor.project_resize {
				editor.resize_project_sidebar(event.x, drag)
			} else if editor.scrollbar_drag != none {
				editor.drag_document_scrollbar(event.x, event.y)!
			} else if editor.prompt == .none && editor.tab_drag.source >= 0 {
				editor.update_tab_drag(event.x - editor.editor_left(), event.y)
			} else if editor.text_drag.active {
				editor.update_text_drag(event.x, event.y, event.modifiers)!
			} else if editor.mouse_selection.mode != .none && editor.prompt == .none {
				editor.schedule_document_drag_scroll(event.x, event.y, event.modifiers)
				editor.update_mouse_selection(event.x, event.y)!
			} else if editor.focused {
				previous_row := editor.project_pointer_row()
				editor.project.pointer = if editor.project_contains(event.x, event.y) {
					ProjectPointer{ x: event.x, y: event.y }
				} else {
					none
				}
				if editor.project_pointer_row() != previous_row { editor.needs_redraw = true }
				editor.track_project_hover(event)
				if contains_point(editor.document_scrollbar_track(), event.x, event.y) { editor.show_scrollbars() }
				editor.track_gutter_hover(event.x, event.y)
			}
			editor.advance_document_drag_scroll()!
		}
		.scroll {
			if editor.is_context_menu() {
				editor.scroll_context_menu(event)
				return
			}
			if editor.prompt in [.line_ending, .go_to_line] || editor.tab_drag.moved
				|| editor.scrollbar_drag != none || editor.project_resize != none { return }
			if (editor.is_inline_project_rename() || editor.project.creation_parent != none)
				&& editor.project_contains(event.x, event.y) { return }
			$if macos {
				if editor.scroll_search_field(event)! { return }
				if editor.search_view_active() && editor.prompt in [.none, .project_search] {
					if editor.project_contains(event.x, event.y) {
						editor.scroll_project(int(event.wheel_y * 3))
						editor.scroll_project_horizontal(event.wheel_x)!
					} else {
						editor.scroll_search_view(event.wheel_y * 3)
					}
					return
				}
			}
			if editor.is_picker_prompt() {
				// Wheel momentum must not replace a missing or pending F5 selection.
				if editor.prompt == .file_picker && editor.file_picker.visible_selection() < 0 { return }
				editor.move_prompt_result(int(event.wheel_y * 3))
				return
			}
			if editor.prompt == .none && editor.project_contains(event.x, event.y) {
				editor.scroll_project(int(event.wheel_y * 3))
				editor.scroll_project_horizontal(event.wheel_x)!
				return
			}
			editor.scroll_display(int(event.wheel_y * 3))!
			editor.scroll_horizontal(event.wheel_x)!
			editor.needs_redraw = true
			editor.follow_cursor = false
		}
		.mouse_leave {}
	}
}

// Clipboard delivery is asynchronous. Keep at most one request outstanding;
// navigation, edits or a context switch invalidate its destination. A canceled
// reply is drained before another request can be issued, so an old reply can
// never acquire a newer document or prompt as its destination.
fn (mut editor Editor) cancel_paste() {
	editor.paste_valid = false
}

fn (mut editor Editor) request_paste(mode PasteMode) {
	if editor.prompt == .none && editor.tabs[editor.active_tab].document.read_only {
		editor.report('The document is read-only.')
		return
	}
	if editor.paste_waiting {
		editor.report('A clipboard request is still pending.')
		return
	}
	editor.window.request_clipboard() or {
		editor.report(err.msg())
		return
	}
	editor.paste_waiting = true
	editor.paste_valid = true
	editor.paste_target = editor.prompt
	editor.paste_mode = mode
}

fn (mut editor Editor) paste_document(text &string) ! {
	active := editor.active_tab
	match editor.paste_mode {
		.file_marks { return error('Open Find File to paste marked paths.') }
		.above_line { editor.tabs[active].document.paste_above_line(text)! }
		.match_indentation { editor.tabs[active].document.paste_with_matching_indentation(text)! }
		.text {
			if editor.tabs[active].document.has_other_selections() {
				editor.paste_at_selections(text)!
				return
			}
			editor.tabs[active].document.break_undo_group()
			editor.tabs[active].document.insert(text.clone())!
			editor.tabs[active].document.break_undo_group()
		}
	}
}

// Before the layout changes, preserve pending navigation or a visible caret.
// If the user scrolled away, keep the document anchored at the current view.
fn (mut editor Editor) prepare_reflow() ! {
	if !editor.follow_cursor { editor.follow_cursor = editor.caret_in_viewport()! }
}

fn (mut editor Editor) caret_in_viewport() !bool {
	caret := editor.caret_display_line()!
	top := editor.first_display_line()!
	if caret.precedes(top) { return false }
	bottom := editor.offset_display_line(top, editor.visible_rows() - 1)!
	if bottom.precedes(caret) { return false }
	if editor.tabs[editor.active_tab].soft_wrap { return true }
	x := editor.jump_caret_x(caret.row, editor.document().cursor)!
	left := editor.tabs[editor.active_tab].scroll_x
	return x >= left && x < left + editor.text_view_width()
}

fn (mut editor Editor) ensure_visible() ! {
	active := editor.active_tab
	caret := editor.caret_display_line()!
	top := editor.first_display_line()!
	if caret.precedes(top) {
		editor.set_display_top(caret)
	} else {
		bottom := editor.offset_display_line(top, editor.visible_rows() - 1)!
		if bottom.precedes(caret) {
			editor.set_display_top(editor.offset_display_line(caret, 1 - editor.visible_rows())!)
		}
	}
	if !editor.tabs[active].soft_wrap {
		line := editor.display_text(caret)
		defer { drop_owned(line) }
		offset := editor.tabs[active].document.cursor - editor.tabs[active].document.line_start(caret.row)
		x := editor.window.caret_x(&line, editor.font_size, offset)!
		editor.tabs[active].scroll_x = editor.horizontal_offset_to_reveal(x)
	}
	editor.follow_cursor = false
}
