// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete integration over the translated text buffer, not another counted
// upstream Rust source translation.
module editorui

import editorapp
import editorplatform
import time

pub enum PromptKind {
	none
	open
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
}

enum PendingAction {
	none
	close_tab
	quit
}

struct Tab implements Owned {
mut:
	document     editorapp.Document
	highlights   editorapp.SyntaxHighlights
	search_query string
	replacement  string
	scroll_row   int
	scroll_x     f64
	preferred_x  f64 = -1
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
	active_tab        int
	project           ProjectSidebar
	file_picker       FilePicker
	project_search    ProjectTextSearch
	pending           PendingAction
	next_quit_tab     int
	prompt_text       string
	prompt_cursor     int
	prompt_selected   bool
	pending_save_path string
	paste_waiting     bool
	paste_valid       bool
	paste_target      PromptKind
	width             int
	height            int
	font_size         f64 = 16
	line_height       f64 = 24
	dragging          bool
	focused           bool = true
	caret_visible     bool = true
	needs_redraw      bool = true
	follow_cursor     bool = true
	last_blink        i64
}

pub fn new_editor(document editorapp.Document, window editorplatform.Window, width int, height int) !Editor {
	$if !ownership ? {
		$compile_error('The desktop editor requires V -ownership')
	}
	mut editor := Editor{ tabs: [Tab{ document: document }], window: window, width: width, height: height }
	editor.update_metrics()!
	editor.last_blink = time.sys_mono_now() / 1_000_000
	return editor
}

pub fn (mut editor Editor) run() ! {
	editor.frame()!
	for editor.running {
		event := editor.window.poll(if editor.project_search_pending() { 5 } else { 30 })!
		editor.handle_event(&event)!
		now := time.sys_mono_now() / 1_000_000
		if now - editor.last_blink >= 500 {
			editor.last_blink = now
			editor.caret_visible = !editor.caret_visible
			editor.needs_redraw = true
		}
		if editor.running && editor.needs_redraw { editor.frame()! }
	}
}

fn (mut editor Editor) update_metrics() ! {
	probe := 'Mg'
	metrics := editor.window.measure_text(&probe, editor.font_size)!
	if metrics.height <= 0 { return error('Invalid font line height.') }
	editor.line_height = metrics.height + 4
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn imin(a int, b int) int { return if a < b { a } else { b } }

fn fmax(a f64, b f64) f64 { return if a > b { a } else { b } }

fn fmin(a f64, b f64) f64 { return if a < b { a } else { b } }

fn (editor &Editor) visible_rows() int {
	return imax(1, int((f64(editor.height) - 82) / editor.line_height))
}

fn (mut editor Editor) changed() {
	editor.needs_redraw = true
	editor.follow_cursor = true
	editor.caret_visible = true
	editor.last_blink = time.sys_mono_now() / 1_000_000
}

fn (mut editor Editor) report(message string) {
	editor.status = message
	editor.needs_redraw = true
}

// Event delivery is serialized. The native boundary copies a clipboard reply
// before releasing its reusable event storage.
pub fn (mut editor Editor) handle_event(event &editorplatform.Event) ! {
	active := editor.active_tab
	match event.kind {
		.none {
			if editor.prompt == .file_picker { editor.advance_file_picker() }
			if editor.prompt == .project_search { editor.advance_project_search() }
		}
		.close { editor.request_quit() }
		.expose { editor.needs_redraw = true }
		.resize {
			if event.width > 0 && event.height > 0 {
				editor.width = event.width
				editor.height = event.height
				editor.window.resize(event.width, event.height)!
				editor.scroll_project(0)
				editor.changed()
			}
		}
		.focus {
			editor.focused = event.focused
			editor.dragging = false
			editor.changed()
		}
		.key_down { editor.key_down(event)! }
		.input_error {
			if event.clipboard_reply {
				editor.paste_waiting = false
				editor.paste_valid = false
			}
			editor.report(event.text.clone())
		}
		.clipboard {
			accepted := editor.paste_waiting && editor.paste_valid && editor.prompt == editor.paste_target
			editor.paste_waiting = false
			editor.paste_valid = false
			if !accepted { return }
			if editor.prompt in [.open, .file_picker, .project_search, .save_as, .find, .go_to_line, .replace_query, .replace_value] {
				editor.prompt_insert(event.text.clone())
			} else if editor.prompt == .none && !editor.project.focused {
				editor.tabs[active].document.break_undo_group()
				editor.tabs[active].document.insert(event.text.clone()) or {
					editor.report(err.msg())
					return
				}
				editor.tabs[active].document.break_undo_group()
				editor.tabs[active].preferred_x = -1
				editor.changed()
			}
		}
		.mouse_down {
			editor.cancel_paste()
			if editor.prompt == .file_picker && event.button == 1 {
				editor.click_file_picker(event.x, event.y)
				return
			}
			if editor.prompt == .project_search && event.button == 1 {
				editor.click_project_match(event.x, event.y)
				return
			}
			if editor.prompt == .none && event.button == 1 && event.x >= 0
				&& event.x < editor.project_width() && event.y >= 0 && event.y < editor.height - 27 {
				editor.click_project(event.x, event.y)
				return
			}
			if editor.prompt == .none && event.button == 1 && event.y >= 0 && event.y < tab_bar_height {
				editor.focus_document()
				editor.click_tab_bar(event.x - editor.project_width())
				return
			}
			if editor.prompt == .none && event.button == 1 && event.y >= 48 && event.y < editor.height - 28 {
				editor.focus_document()
				offset := editor.offset_at_pixel(event.x, event.y)!
				editor.tabs[active].document.set_cursor(offset, event.modifiers & editorplatform.mod_shift != 0)
				editor.dragging = true
				editor.tabs[active].preferred_x = -1
				editor.changed()
			}
		}
		.mouse_up {
			if event.button == 1 { editor.dragging = false }
		}
		.mouse_move {
			if editor.dragging && editor.prompt == .none {
				editor.cancel_paste()
				if event.y < 48 { editor.tabs[active].scroll_row = imax(0, editor.tabs[active].scroll_row - 1) }
				if event.y >= editor.height - 28 {
					editor.tabs[active].scroll_row = imin(editor.tabs[active].document.line_count() - 1, editor.tabs[active].scroll_row + 1)
				}
				offset := editor.offset_at_pixel(event.x, event.y)!
				editor.tabs[active].document.set_cursor(offset, true)
				editor.changed()
			}
		}
		.scroll {
			if editor.prompt in [.file_picker, .project_search] {
				editor.move_prompt_result(int(event.wheel_y * 3))
				return
			}
			if editor.prompt == .none && event.x >= 0 && event.x < editor.project_width()
				&& event.y >= 0 && event.y < editor.height - 27 {
				editor.scroll_project(int(event.wheel_y * 3))
				return
			}
			editor.tabs[active].scroll_row = imax(0, imin(editor.tabs[active].document.line_count() - 1, editor.tabs[active].scroll_row + int(event.wheel_y * 3)))
			editor.tabs[active].scroll_x = fmax(0, editor.tabs[active].scroll_x + event.wheel_x * 40)
			editor.needs_redraw = true
			editor.follow_cursor = false
		}
	}
}

// Clipboard delivery is asynchronous. Keep at most one request outstanding;
// navigation, edits or a context switch invalidate its destination. A canceled
// reply is drained before another request can be issued, so an old reply can
// never acquire a newer document or prompt as its destination.
fn (mut editor Editor) cancel_paste() {
	editor.paste_valid = false
}

fn (mut editor Editor) request_paste() {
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
}

fn (mut editor Editor) offset_at_pixel(x f64, y f64) !int {
	active := editor.active_tab
	row := imax(0, imin(editor.tabs[active].document.line_count() - 1, editor.tabs[active].scroll_row + int(fmax(0, y - 48) / editor.line_height)))
	line := editor.tabs[active].document.line(row)
	index := editor.window.hit_test(&line, editor.font_size, fmax(0, x - editor.project_width() - 64 + editor.tabs[active].scroll_x))!
	return editor.tabs[active].document.line_start(row) + index
}

fn (mut editor Editor) ensure_visible() ! {
	active := editor.active_tab
	position := editor.tabs[active].document.position(editor.tabs[active].document.cursor)
	if position.row < editor.tabs[active].scroll_row { editor.tabs[active].scroll_row = position.row }
	if position.row >= editor.tabs[active].scroll_row + editor.visible_rows() {
		editor.tabs[active].scroll_row = position.row - editor.visible_rows() + 1
	}
	line := editor.tabs[active].document.line(position.row)
	x := editor.window.caret_x(&line, editor.font_size, editor.tabs[active].document.cursor - editor.tabs[active].document.line_start(position.row))!
	width := fmax(24, f64(editor.width - editor.project_width()) - 88)
	if x < editor.tabs[active].scroll_x { editor.tabs[active].scroll_x = x }
	if x > editor.tabs[active].scroll_x + width { editor.tabs[active].scroll_x = x - width }
	editor.tabs[active].scroll_row = imax(0, editor.tabs[active].scroll_row)
	editor.tabs[active].scroll_x = fmax(0, editor.tabs[active].scroll_x)
	editor.follow_cursor = false
}
