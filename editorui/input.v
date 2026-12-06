// SPDX-License-Identifier: GPL-3.0-or-later
// Key routing joins translated buffer operations to actual platform events.
// Optional project services are not reported as successful no-op backends.
module editorui

import editorplatform

fn lower_key(key u64) u64 { return if key >= 65 && key <= 90 { key + 32 } else { key } }

fn (mut editor Editor) key_down(event &editorplatform.Event) ! {
	shift := event.modifiers & editorplatform.mod_shift != 0
	control := event.modifiers & (editorplatform.mod_control | editorplatform.mod_super) != 0
	alt := event.modifiers & editorplatform.mod_alt != 0
	key := lower_key(event.key)
	// Saving an existing document does not change a pending paste's target.
	// Save As invalidates it when it opens its prompt, like other context moves.
	if !(control && !alt && key in [u64(118), u64(115)]) { editor.cancel_paste() }
	if editor.prompt != .none {
		editor.prompt_key(event, control && !alt, shift)!
		return
	}
	editor.status = ''
	if control && !alt {
		match key {
			97 { editor.document.select_all() }
			99 {
				text := editor.document.selected_text()
				if text.len > 0 {
					editor.window.set_clipboard(&text) or { editor.report(err.msg()) }
				}
			}
			120 {
				text := editor.document.selected_text()
				if text.len > 0 {
					editor.window.set_clipboard(&text) or {
						editor.report(err.msg())
						return
					}
					editor.document.insert(''.to_owned()) or { editor.report(err.msg()) }
				}
			}
			118 { editor.request_paste() }
			122 {
				if shift { editor.document.redo() } else { editor.document.undo() }
			}
			121 { editor.document.redo() }
			115 {
				if shift {
					editor.begin_prompt(.save_as, editor.document.path.clone())
				} else {
					editor.save_document()
				}
			}
			111 { editor.request_action(.open) }
			110 { editor.request_action(.new_document) }
			113, 119 { editor.request_action(.close) }
			102 {
				selected_text := editor.document.selected_text()
				initial := if selected_text.len > 0 && !selected_text.contains('\n') {
					selected_text.clone()
				} else {
					editor.search_query.clone()
				}
				editor.begin_prompt(.find, initial)
			}
			104 { editor.begin_prompt(.replace_query, editor.search_query.clone()) }
			103 { editor.search(shift) }
			61, 43 {
				editor.font_size = fmin(36, editor.font_size + 1)
				editor.update_metrics()!
			}
			45 {
				editor.font_size = fmax(10, editor.font_size - 1)
				editor.update_metrics()!
			}
			editorplatform.key_home { editor.document.set_cursor(0, shift) }
			editorplatform.key_end { editor.document.set_cursor(editor.document.len(), shift) }
			else {}
		}
		editor.preferred_x = -1
		editor.changed()
		return
	}
	match key {
		editorplatform.key_left { editor.move_cluster(-1, shift)! }
		editorplatform.key_right { editor.move_cluster(1, shift)! }
		editorplatform.key_up { editor.move_vertical(-1, shift)! }
		editorplatform.key_down { editor.move_vertical(1, shift)! }
		editorplatform.key_page_up { editor.move_vertical(-editor.visible_rows(), shift)! }
		editorplatform.key_page_down { editor.move_vertical(editor.visible_rows(), shift)! }
		editorplatform.key_home {
			editor.document.move_home(shift)
			editor.preferred_x = -1
		}
		editorplatform.key_end {
			editor.document.move_end(shift)
			editor.preferred_x = -1
		}
		editorplatform.key_backspace { editor.delete_cluster(-1)! }
		editorplatform.key_delete { editor.delete_cluster(1)! }
		editorplatform.key_enter {
			editor.document.insert_newline() or { editor.report(err.msg()) }
			editor.preferred_x = -1
		}
		editorplatform.key_tab {
			editor.document.insert_tab() or { editor.report(err.msg()) }
			editor.preferred_x = -1
		}
		editorplatform.key_escape {
			editor.status = ''
			editor.dragging = false
		}
		u64(0xffc0) { editor.search(shift) }
		else {
			// XIM supplies committed UTF-8, including AltGr input. A keysym
			// is never converted into an invented text character.
			if event.text.len > 0 && !event.text.bytes().any(it < 32 && it != 9 && it != 10 && it != 13) {
				editor.document.insert(event.text.clone()) or { editor.report(err.msg()) }
				editor.preferred_x = -1
			}
		}
	}
	editor.changed()
}

fn (mut editor Editor) cluster_target(direction int) !int {
	offset := editor.document.cursor
	position := editor.document.position(offset)
	start := editor.document.line_start(position.row)
	end := editor.document.line_end(position.row)
	if direction < 0 && offset == start { return imax(0, offset - 1) }
	if direction > 0 && offset == end { return imin(editor.document.len(), offset + 1) }
	line := editor.document.line(position.row)
	local := editor.window.cluster_boundary(&line, offset - start, direction)!
	return start + local
}

fn (mut editor Editor) move_cluster(direction int, extend bool) ! {
	if editor.document.has_selection() && !extend {
		range := editor.document.selection_range()
		editor.document.set_cursor(if direction < 0 { range.start } else { range.end }, false)
	} else {
		target := editor.cluster_target(direction)!
		editor.document.set_cursor(target, extend)
	}
	editor.preferred_x = -1
}

fn (mut editor Editor) delete_cluster(direction int) ! {
	if editor.document.has_selection() {
		editor.document.insert(''.to_owned()) or { editor.report(err.msg()) }
	} else {
		target := editor.cluster_target(direction)!
		start := imin(target, editor.document.cursor)
		end := imax(target, editor.document.cursor)
		editor.document.replace_range(start, end, ''.to_owned()) or { editor.report(err.msg()) }
	}
	editor.preferred_x = -1
}

fn (mut editor Editor) move_vertical(rows int, extend bool) ! {
	position := editor.document.position(editor.document.cursor)
	if editor.preferred_x < 0 {
		line := editor.document.line(position.row)
		editor.preferred_x = editor.window.caret_x(&line, editor.font_size, editor.document.cursor - editor.document.line_start(position.row))!
	}
	row := imax(0, imin(editor.document.line_count() - 1, position.row + rows))
	line := editor.document.line(row)
	column := editor.window.hit_test(&line, editor.font_size, editor.preferred_x)!
	editor.document.set_cursor(editor.document.line_start(row) + column, extend)
}

fn (mut editor Editor) search(backwards bool) {
	if editor.search_query.len == 0 {
		editor.begin_prompt(.find, ''.to_owned())
		return
	}
	query := editor.search_query.clone()
	if !editor.document.find_next(&query, backwards) {
		editor.report('No matches for "' + query + '".')
	}
}
