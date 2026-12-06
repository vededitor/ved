// SPDX-License-Identifier: GPL-3.0-or-later
// Native file/search prompts. A failed operation preserves the document and
// the pending unsaved-change decision until the user explicitly resolves it.
module editorui

import editorapp
import editorplatform
import os

fn (mut editor Editor) begin_prompt(kind PromptKind, text string) {
	editor.cancel_paste()
	editor.prompt = kind
	editor.prompt_text = text
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selected = editor.prompt_text.len > 0
	editor.needs_redraw = true
}

fn (mut editor Editor) request_action(action PendingAction) {
	editor.cancel_paste()
	editor.pending = action
	if editor.document.is_dirty() {
		editor.prompt = .confirm_discard
		editor.needs_redraw = true
		return
	}
	editor.finish_pending()
}

fn (mut editor Editor) finish_pending() {
	editor.cancel_paste()
	action := editor.pending
	editor.pending = .none
	editor.prompt = .none
	match action {
		.none {}
		.close { editor.running = false }
		.open { editor.begin_prompt(.open, ''.to_owned()) }
		.new_document {
			editor.document = editorapp.new_untitled()
			editor.scroll_row = 0
			editor.scroll_x = 0
			editor.search_query = ''
			editor.changed()
		}
	}
}

fn (mut editor Editor) save_document() {
	if editor.document.path.len == 0 {
		editor.begin_prompt(.save_as, ''.to_owned())
		return
	}
	editor.document.save() or {
		editor.report(err.msg())
		return
	}
	editor.report('Saved ' + editor.document.path)
	if editor.pending != .none { editor.finish_pending() }
}

fn (mut editor Editor) prompt_insert(text string) {
	// Paths and search fields are single-line. Clipboard contents are not
	// silently changed into a different path or a multiline query.
	if text.contains('\n') || text.contains('\r') || text.contains('\x00') {
		editor.report('This field accepts one line of text.')
		return
	}
	if editor.prompt_selected {
		editor.prompt_text = text
		editor.prompt_cursor = editor.prompt_text.len
		editor.prompt_selected = false
	} else {
		offset := editor.prompt_cursor
		editor.prompt_text = editor.prompt_text[..offset] + text + editor.prompt_text[offset..]
		editor.prompt_cursor = offset + text.len
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) prompt_key(event &editorplatform.Event, control bool, _ bool) ! {
	key := lower_key(event.key)
	if key == editorplatform.key_escape {
		editor.prompt = .none
		editor.pending = .none
		editor.pending_save_path = ''
		editor.status = ''
		editor.changed()
		return
	}
	if editor.prompt == .confirm_overwrite {
		match key {
			121 { editor.save_as_prompt(editor.pending_save_path.clone()) }
			110 {
				editor.begin_prompt(.save_as, editor.pending_save_path.clone())
				editor.pending_save_path = ''
			}
			else {}
		}
		return
	}
	if editor.prompt == .confirm_discard {
		match key {
			115 { editor.save_document() }
			100 { editor.finish_pending() }
			99 {
				editor.prompt = .none
				editor.pending = .none
				editor.changed()
			}
			else {}
		}
		return
	}
	if control {
		match key {
			97 {
				editor.prompt_selected = true
				editor.needs_redraw = true
				return
			}
			118 {
				editor.request_paste()
				return
			}
			99, 120 {
				if editor.prompt_selected {
					text := editor.prompt_text.clone()
					editor.window.set_clipboard(&text) or {
						editor.report(err.msg())
						return
					}
					if key == 120 {
						editor.prompt_text = ''
						editor.prompt_cursor = 0
						editor.prompt_selected = false
					}
				}
				editor.needs_redraw = true
				return
			}
			else {}
		}
	}
	match key {
		editorplatform.key_enter { editor.submit_prompt(control) }
		editorplatform.key_home {
			editor.prompt_cursor = 0
			editor.prompt_selected = false
		}
		editorplatform.key_end {
			editor.prompt_cursor = editor.prompt_text.len
			editor.prompt_selected = false
		}
		editorplatform.key_left, editorplatform.key_right {
			text := editor.prompt_text.clone()
			direction := if key == editorplatform.key_left { -1 } else { 1 }
			editor.prompt_cursor = editor.window.cluster_boundary(&text, editor.prompt_cursor, direction)!
			editor.prompt_selected = false
		}
		editorplatform.key_backspace, editorplatform.key_delete {
			if editor.prompt_selected {
				editor.prompt_text = ''
				editor.prompt_cursor = 0
				editor.prompt_selected = false
			} else {
				text := editor.prompt_text.clone()
				direction := if key == editorplatform.key_backspace { -1 } else { 1 }
				other := editor.window.cluster_boundary(&text, editor.prompt_cursor, direction)!
				start := imin(other, editor.prompt_cursor)
				end := imax(other, editor.prompt_cursor)
				editor.prompt_text = text[..start] + text[end..]
				editor.prompt_cursor = start
			}
		}
		else {
			if !control && event.text.len > 0 { editor.prompt_insert(event.text.clone()) }
		}
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) submit_prompt(all bool) {
	text := editor.prompt_text.clone()
	match editor.prompt {
		.open {
			if text.len == 0 {
				editor.report('Enter a file path.')
				return
			}
			document := editorapp.open_document(text) or {
				editor.report(err.msg())
				return
			}
			editor.document = document
			editor.prompt = .none
			editor.scroll_row = 0
			editor.scroll_x = 0
			editor.search_query = ''
			editor.status = ''
		}
		.save_as {
			if text.len == 0 {
				editor.report('Enter a file path.')
				return
			}
			target := os.abs_path(text)
			if (target != editor.document.path || !editor.document.has_saved_file()) && os.exists(target) && !os.is_link(target) {
				editor.pending_save_path = target
				editor.prompt = .confirm_overwrite
				editor.needs_redraw = true
				return
			}
			editor.save_as_prompt(target)
		}
		.find {
			editor.search_query = text
			editor.prompt = .none
			if editor.search_query.len > 0 { editor.search(false) }
		}
		.replace_query {
			if text.len == 0 {
				editor.report('Enter text to find.')
				return
			}
			editor.search_query = text
			editor.begin_prompt(.replace_value, editor.replacement.clone())
		}
		.replace_value {
			editor.replacement = text
			query := editor.search_query.clone()
			replacement := editor.replacement.clone()
			if all {
				count := editor.document.replace_all(&query, &replacement) or {
					editor.report(err.msg())
					return
				}
				editor.report('Replaced ' + count.str() + ' occurrence(s).')
			} else {
				replaced := editor.document.replace_next(&query, &replacement) or {
					editor.report(err.msg())
					return
				}
				editor.report(if replaced {
					'Replaced one occurrence. Enter replaces the next.'
				} else {
					'No matching text.'
				})
			}
		}
		else {}
	}
	editor.preferred_x = -1
	editor.changed()
}

fn (mut editor Editor) save_as_prompt(path string) {
	// Re-enter the path prompt on an error while retaining a pending close/new
	// decision. Only a successful atomic save may complete that decision.
	editor.prompt = .save_as
	editor.pending_save_path = ''
	editor.document.save_as(path) or {
		editor.report(err.msg())
		return
	}
	editor.prompt = .none
	editor.report('Saved ' + editor.document.path)
	if editor.pending != .none { editor.finish_pending() }
}
