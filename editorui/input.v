// SPDX-License-Identifier: GPL-3.0-or-later
// Key routing joins translated buffer operations to actual platform events.
// Optional project services are not reported as successful no-op backends.
module editorui

import editorapp
import editorplatform

fn lower_key(key u64) u64 { return if key >= 65 && key <= 90 { key + 32 } else { key } }

fn (mut editor Editor) key_down(event &editorplatform.Event) ! {
	editor.mouse_selection = MouseSelection{}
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
	if control && alt && !shift && key == `z` {
		editor.toggle_soft_wrap()
		return
	}
	if control && !alt && shift && key == `e` {
		editor.toggle_project()
		return
	}
	if editor.project.focused && (!control || alt) {
		editor.project_key(key)
		return
	}
	if control && !alt && key == editorplatform.key_tab {
		editor.focus_document()
		editor.cycle_tab(shift)
		return
	}
	active := editor.active_tab
	editor.status = ''
	if control || alt || key !in [editorplatform.key_up, editorplatform.key_down, editorplatform.key_page_up,
		editorplatform.key_page_down, editorplatform.key_home, editorplatform.key_end] {
		editor.tabs[active].caret_at_wrap_end = false
	}
	if !editor.project.focused && word_modifier(event.modifiers) && key in [editorplatform.key_left,
		editorplatform.key_right, editorplatform.key_backspace, editorplatform.key_delete] {
		direction := if key in [editorplatform.key_left, editorplatform.key_backspace] { -1 } else { 1 }
		if key in [editorplatform.key_backspace, editorplatform.key_delete] {
			editor.delete_word(direction)!
		} else {
			editor.move_word(direction, shift)!
		}
		editor.changed()
		return
	}
	if alt && !control && key in [editorplatform.key_up, editorplatform.key_down] {
		down := key == editorplatform.key_down
		if shift {
			editor.tabs[active].document.duplicate_lines(down) or { editor.report(err.msg()) }
		} else {
			editor.tabs[active].document.move_lines(down) or { editor.report(err.msg()) }
		}
		editor.tabs[active].preferred_x = -1
		editor.changed()
		return
	}
	if control && !alt {
		match key {
			97 { editor.tabs[active].document.select_all() }
			`/` { editor.tabs[active].document.toggle_line_comment() or { editor.report(err.msg()) } }
			`k` {
				if !shift { return }
				editor.tabs[active].document.delete_lines() or { editor.report(err.msg()) }
			}
			`j` {
				if shift { return }
				editor.tabs[active].document.join_lines() or { editor.report(err.msg()) }
			}
			`\\`, `|` {
				if !shift { return }
				if pair := editor.tabs[active].highlights.matching_brackets(&editor.tabs[active].document) {
					editor.tabs[active].document.set_cursor(pair.target, false)
				} else {
					editor.report('No matching bracket at the caret.')
				}
			}
			99 {
				text := editor.tabs[active].document.selected_text()
				if text.len > 0 {
					editor.window.set_clipboard(&text) or { editor.report(err.msg()) }
				}
			}
			120 {
				text := editor.tabs[active].document.selected_text()
				if text.len > 0 {
					editor.window.set_clipboard(&text) or {
						editor.report(err.msg())
						return
					}
					editor.tabs[active].document.insert(''.to_owned()) or { editor.report(err.msg()) }
				}
			}
			118 { editor.request_paste() }
			122 {
				if shift { editor.tabs[active].document.redo() } else { editor.tabs[active].document.undo() }
			}
			121 { editor.tabs[active].document.redo() }
			115 {
				if shift {
					editor.begin_prompt(.save_as, editor.tabs[active].document.path.clone())
				} else {
					editor.save_document()
				}
			}
			111 { editor.begin_prompt(.open, ''.to_owned()) }
			`r` {
				if shift {
					editor.focus_document()
					editor.request_reload()
				}
				return
			}
			108 {
				if shift {
					editor.open_line_ending_menu()
					return
				}
				cursor := editor.tabs[active].document.position(editor.tabs[active].document.cursor)
				editor.begin_prompt(.go_to_line, '${cursor.row + 1}:${cursor.column + 1}')
				return
			}
			112 {
				editor.begin_file_picker()
				return
			}
			110 {
				editor.add_tab(editorapp.new_untitled())
				return
			}
			113 {
				editor.request_quit()
				return
			}
			119 {
				editor.close_tab(editor.active_tab)
				return
			}
			102 {
				if shift {
					editor.begin_project_search()
					return
				}
				selected_text := editor.tabs[active].document.selected_text()
				initial := if selected_text.len > 0 && !selected_text.contains('\n') {
					selected_text.clone()
				} else {
					editor.tabs[active].search_query.clone()
				}
				editor.begin_prompt(.find, initial)
			}
			104 { editor.begin_prompt(.replace_query, editor.tabs[active].search_query.clone()) }
			103 { editor.search(shift) }
			61, 43 {
				editor.font_size = fmin(36, editor.font_size + 1)
				editor.update_metrics()!
			}
			45 {
				editor.font_size = fmax(10, editor.font_size - 1)
				editor.update_metrics()!
			}
			editorplatform.key_home { editor.tabs[active].document.set_cursor(0, shift) }
			editorplatform.key_end { editor.tabs[active].document.set_cursor(editor.tabs[active].document.len(), shift) }
			else { return }
		}
		editor.focus_document()
		editor.tabs[active].preferred_x = -1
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
		editorplatform.key_home, editorplatform.key_end {
			line := editor.caret_display_line()!
			editor.set_display_caret(line, if key == editorplatform.key_home { line.start } else { line.end }, shift)
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_backspace { editor.delete_cluster(-1)! }
		editorplatform.key_delete { editor.delete_cluster(1)! }
		editorplatform.key_enter {
			editor.tabs[active].document.insert_newline_with_highlights(mut editor.tabs[active].highlights) or {
				editor.report(err.msg())
			}
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_tab {
			if shift {
				editor.tabs[active].document.outdent() or { editor.report(err.msg()) }
			} else {
				editor.tabs[active].document.insert_tab() or { editor.report(err.msg()) }
			}
			editor.tabs[active].preferred_x = -1
		}
		editorplatform.key_escape {
			editor.status = ''
		}
		u64(0xffc0) { editor.search(shift) }
		else {
			// Native text input supplies committed UTF-8, including AltGr input.
			if event.text.len > 0 && !event.text.bytes().any(it < 32 && it != 9 && it != 10 && it != 13) {
				if event.direct_text {
					editor.tabs[active].document.type_text(event.text.clone()) or { editor.report(err.msg()) }
				} else {
					editor.tabs[active].document.insert(event.text.clone()) or { editor.report(err.msg()) }
				}
				editor.tabs[active].preferred_x = -1
			}
		}
	}
	editor.changed()
}

pub fn (mut editor Editor) go_to_location(location editorapp.FileLocation) {
	editor.cancel_paste()
	editor.mouse_selection = MouseSelection{}
	editor.focus_document()
	active := editor.active_tab
	count := editor.tabs[active].document.line_count()
	row := clamped_location_index(location.line, count - 1)
	line_bytes := editor.tabs[active].document.line_end(row) - editor.tabs[active].document.line_start(row)
	column := clamped_location_index(location.column, line_bytes)
	offset := editor.tabs[active].document.offset_at(row, column)
	editor.tabs[active].document.set_cursor(offset, false)
	editor.tabs[active].preferred_x = -1
	editor.tabs[active].caret_at_wrap_end = false
	if editor.tabs[active].soft_wrap {
		editor.center_display_on_caret() or { editor.report(err.msg()) }
	} else {
		editor.tabs[active].scroll_row = imax(0, imin(row - editor.visible_rows() / 2, count - editor.visible_rows()))
	}
	editor.changed()
}

fn clamped_location_index(one_based u32, last int) int {
	index := i64(one_based) - 1
	return if index > i64(last) { last } else { imax(0, int(index)) }
}

fn (mut editor Editor) cluster_target(direction int) !int {
	active := editor.active_tab
	offset := editor.tabs[active].document.cursor
	position := editor.tabs[active].document.position(offset)
	start := editor.tabs[active].document.line_start(position.row)
	end := editor.tabs[active].document.line_end(position.row)
	if direction < 0 && offset == start { return imax(0, offset - 1) }
	if direction > 0 && offset == end { return imin(editor.tabs[active].document.len(), offset + 1) }
	line := editor.tabs[active].document.line(position.row)
	local := editor.window.cluster_boundary(&line, offset - start, direction)!
	return start + local
}

fn (mut editor Editor) move_cluster(direction int, extend bool) ! {
	active := editor.active_tab
	if editor.tabs[active].document.has_selection() && !extend {
		range := editor.tabs[active].document.selection_range()
		editor.tabs[active].document.set_cursor(if direction < 0 { range.start } else { range.end }, false)
	} else {
		target := editor.cluster_target(direction)!
		editor.tabs[active].document.set_cursor(target, extend)
	}
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) delete_cluster(direction int) ! {
	active := editor.active_tab
	if direction < 0 {
		deleted := editor.tabs[active].document.delete_empty_bracket_pair() or {
			editor.report(err.msg())
			return
		}
		if deleted {
			editor.tabs[active].preferred_x = -1
			return
		}
	}
	if editor.tabs[active].document.has_selection() {
		editor.tabs[active].document.insert(''.to_owned()) or { editor.report(err.msg()) }
	} else {
		target := editor.cluster_target(direction)!
		start := imin(target, editor.tabs[active].document.cursor)
		end := imax(target, editor.tabs[active].document.cursor)
		editor.tabs[active].document.replace_range(start, end, ''.to_owned()) or { editor.report(err.msg()) }
	}
	editor.tabs[active].preferred_x = -1
}

fn (mut editor Editor) move_vertical(rows int, extend bool) ! {
	active := editor.active_tab
	caret := editor.caret_display_line()!
	if editor.tabs[active].preferred_x < 0 {
		text := editor.display_text(caret)
		defer { drop_owned(text) }
		column := editor.tabs[active].document.cursor - editor.tabs[active].document.line_start(caret.row)
		editor.tabs[active].preferred_x = editor.window.caret_x(&text, editor.font_size, column - caret.start)!
	}
	line := editor.offset_display_line(caret, rows)!
	text := editor.display_text(line)
	defer { drop_owned(text) }
	column := editor.window.hit_test(&text, editor.font_size, editor.tabs[active].preferred_x)!
	editor.set_display_caret(line, line.start + column, extend)
}

fn (mut editor Editor) search(backwards bool) {
	active := editor.active_tab
	if editor.tabs[active].search_query.len == 0 {
		editor.begin_prompt(.find, ''.to_owned())
		return
	}
	query := editor.tabs[active].search_query.clone()
	if !editor.tabs[active].document.find_next(&query, backwards, editor.tabs[active].search_options) {
		editor.report('No matches for "' + query + '".')
	}
}
