// SPDX-License-Identifier: GPL-3.0-or-later
module editormouse

fn issue(mut editor Editor, action Action, position_map &PositionMap) {
	editor.services.execute(action, position_map)
}

fn select(mut editor Editor, phase SelectPhase, position_map &PositionMap) {
	issue(mut editor, Action{ kind: .select, select: phase }, position_map)
}

fn new_timer(editor &Editor, kind TimerKind, cursor CursorKey, delay u64, cx &Context) TimerContinuation {
	return TimerContinuation{ editor: editor.identity.downgrade(), kind: kind, cursor: cursor, due_ms: cx.now_ms + delay }
}

pub fn mouse_moved(mut editor Editor, event &MouseMoveEvent, position_map &PositionMap, split_side ?SplitSide, mut window Window, mut cx Context) {
	text_hovered := position_map.text_hitbox.is_hovered(&window)
	gutter_hovered := position_map.gutter_hitbox.is_hovered(&window)
	issue(mut editor, Action{ kind: .set_gutter_hovered, flag: gutter_hovered }, position_map)
	point := position_map.geometry.point_for_position(event.position)
	valid := point.nearest_valid
	if editor.diff_review_drag {
		issue(mut editor, Action{ kind: .update_diff_review_drag, row: valid.row }, position_map)
	}
	mut hovered_hunk := ?u32(none)
	for control in position_map.diff_hunk_controls {
		if control.bounds.contains(event.position) {
			hovered_hunk = control.row
			break
		}
	}
	if hovered_hunk == none && text_hovered {
		for hunk in position_map.display_hunks {
			if hunk.unfolded && hunk.display_rows.start <= valid.row && valid.row < hunk.display_rows.end {
				hovered_hunk = hunk.display_rows.start
				break
			}
		}
	}
	if hovered_hunk != editor.hovered_diff_hunk_row {
		editor.hovered_diff_hunk_row = hovered_hunk
		cx.notify()
	}
	mut keyboard_grace := false
	mut over_popover := false
	if popover := editor.blame_popover {
		keyboard_grace = popover.keyboard_grace
		if bounds := popover.bounds { over_popover = bounds.contains(event.position) }
	}
	mut showed_blame := false
	if text_hovered {
		if blame := position_map.inline_blame {
			if blame.bounds.contains(event.position) || over_popover {
				issue(mut editor, Action{ kind: .show_blame_popover, buffer_id: blame.buffer_id, text: blame.entry.clone(), mouse: event.position }, position_map)
				showed_blame = true
			}
		}
	}
	if !showed_blame && !keyboard_grace {
		issue(mut editor, Action{ kind: .hide_blame_popover }, position_map)
	}
	show_review := editor.show_diff_review_button && cx.diff_review_feature && !editor.ai_disabled
	mut indicator := ?DiffIndicator(none)
	if gutter_hovered && show_review {
		visible := if old := editor.diff_indicator { old.active } else { false }
		if !visible && editor.diff_indicator_task == none {
			task := new_timer(&editor, .diff_indicator, CursorKey{}, 200, &cx)
			editor.diff_indicator_task = editor.services.schedule(task)
		}
		anchor := position_map.geometry.display_point_to_anchor(valid, .left)
		indicator = DiffIndicator{ start: anchor, end: anchor, active: visible }
	} else {
		editor.diff_indicator_task = none
	}
	if indicator != editor.diff_indicator {
		editor.diff_indicator = indicator
		cx.notify()
	}
	on_review_row := if current := indicator {
		current.active && position_map.geometry.anchor_to_display(current.start).row == valid.row
	} else {
		false
	}
	mut gutter := ?GutterIndicator(none)
	if gutter_hovered && !on_review_row && split_side != ?SplitSide(SplitSide.left) {
		anchor := position_map.geometry.display_point_to_anchor(valid, .left)
		if position_map.geometry.has_worktree_file(anchor) {
			visible := if old := editor.gutter_indicator { old.active } else { false }
			if !visible && editor.gutter_indicator_task == none {
				task := new_timer(&editor, .gutter_indicator, CursorKey{}, 200, &cx)
				editor.gutter_indicator_task = editor.services.schedule(task)
			}
			gutter = GutterIndicator{ row: valid.row, active: visible }
		} else {
			editor.gutter_indicator_task = none
		}
	} else if editor.mouse_context_menu.is_some() {
		editor.gutter_indicator_task = none
		gutter = editor.gutter_indicator
	} else {
		editor.gutter_indicator_task = none
	}
	if gutter != editor.gutter_indicator {
		editor.gutter_indicator = gutter
		cx.notify()
	}
	if text_hovered {
		hint := position_map.geometry.inlay_hint_glyph_for_position(event.position)
		issue(mut editor, Action{ kind: .update_hovered_link, point: point, hint: copy_optional_hint(&hint), mouse: event.position, has_mouse: true, modifiers: event.modifiers }, position_map)
		if hint == none && point.valid {
			anchor := position_map.geometry.display_point_to_anchor(valid, .left)
			issue(mut editor, Action{ kind: .hover_at, anchor: anchor, mouse: event.position, has_mouse: true }, position_map)
			update_visible_cursor(mut editor, valid, position_map, mut window, mut cx)
		} else {
			issue(mut editor, Action{ kind: .update_inlay_link, hint: hint, mouse: event.position, has_mouse: true, secondary: event.modifiers.secondary, shift: event.modifiers.shift }, position_map)
		}
	} else {
		issue(mut editor, Action{ kind: .hide_hovered_link }, position_map)
		issue(mut editor, Action{ kind: .hover_at, mouse: event.position, has_mouse: true }, position_map)
	}
}

fn menu_placement(menu &MouseContextMenu, position_map &PositionMap, visible RowRange, content_origin Point) ?MenuPlacement {
	start := position_map.geometry.display_to_pixel(DisplayPoint{ row: visible.start })?
	end := position_map.geometry.display_to_pixel(DisplayPoint{ row: visible.end })?
	mut source_included := true
	mut position := menu.position.screen
	if menu.position.kind == .pinned_to_editor {
		source := position_map.geometry.anchor_to_display(menu.position.source)
		source_point := position_map.geometry.anchor_to_pixel(menu.position.source)?
		position = Point{ x: content_origin.x + source_point.x + menu.position.offset.x, y: content_origin.y + source_point.y + menu.position.offset.y }
		source_included = visible.start <= source.row && source.row <= visible.end
	}
	position_included := start.y <= position.y && position.y <= end.y
	if !source_included && !position_included { return none }
	return MenuPlacement{ position: position }
}

pub fn layout_mouse_context_menu(mut editor Editor, position_map &PositionMap, visible RowRange, content_origin Point) ?Element {
	if menu := editor.mouse_context_menu.as_ref() {
		if placement := menu_placement(menu, position_map, visible, content_origin) {
			return editor.services.prepaint_menu(menu.menu.clone(), placement)
		}
	}
	return none
}

pub fn update_visible_cursor(mut editor Editor, point DisplayPoint, position_map &PositionMap, mut window Window, mut cx Context) {
	if !editor.has_collaboration_hub { return }
	start_column := if point.column > 0 { point.column - 1 } else { u32(0) }
	line_len := position_map.geometry.line_len(point.row)
	end_column := if point.column + 1 < line_len { point.column + 1 } else { line_len }
	start := position_map.geometry.clip_point(DisplayPoint{ row: point.row, column: start_column }, .left)
	end := position_map.geometry.clip_point(DisplayPoint{ row: point.row, column: end_column }, .right)
	start_anchor := position_map.geometry.display_point_to_anchor(start, .left)
	end_anchor := position_map.geometry.display_point_to_anchor(end, .right)
	if remote := position_map.geometry.remote_selection(start_anchor, end_anchor) {
		key := CursorKey{ replica_id: remote.replica_id, selection_id: remote.selection.id }
		task := new_timer(&editor, .cursor_expiry, key, 2000, &cx)
		editor.hovered_cursors[key.map_key()] = editor.services.schedule(task)
		cx.notify()
	}
}
