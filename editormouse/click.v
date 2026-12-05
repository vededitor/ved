// SPDX-License-Identifier: GPL-3.0-or-later
module editormouse

import math

// Rust's optional display glyph and resolved hint identifiers are value data.
// Copy their complete metadata before a consuming imported call or action.
fn copy_hint(glyph &HintGlyph) HintGlyph {
	mut buffer_id := ?u64(none)
	if id := glyph.buffer_id { buffer_id = id }
	return HintGlyph{
		buffer_id: buffer_id
		hint_id:   glyph.hint_id
		position:  Anchor{
			buffer_id: glyph.position.buffer_id
			offset:    glyph.position.offset
			row:       glyph.position.row
			column:    glyph.position.column
		}
		offset:    glyph.offset
	}
}

fn copy_optional_hint(hint ?&HintGlyph) ?HintGlyph {
	if glyph := hint { return copy_hint(glyph) }
	return none
}

fn float_row(value f64) u32 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= f64(u32(0xffffffff)) { return u32(0xffffffff) }
	return u32(value)
}

pub fn mouse_left_down(mut editor Editor, event &MouseDownEvent, position_map &PositionMap, lines &LineNumbers, mut window Window, mut cx Context) {
	if window.default_prevented { return }
	point := position_map.geometry.point_for_position(event.position)
	mut clicks := event.click_count
	mut modifiers := event.modifiers
	for hunk in position_map.display_hunks {
		if hunk.unfolded {
			if hitbox := hunk.hitbox {
				if hitbox.is_hovered(&window) {
					issue(mut editor, Action{ kind: .toggle_diff_hunk, row_range: hunk.buffer_rows }, position_map)
					cx.notify()
					return
				}
			}
		}
	}
	text_hovered := position_map.text_hitbox.is_hovered(&window)
	if position_map.gutter_hitbox.is_hovered(&window) {
		clicks = 3
	} else if !text_hovered {
		return
	}
	hint := if text_hovered {
		position_map.geometry.inlay_hint_glyph_for_position(event.position)
	} else {
		?HintGlyph(none)
	}
	if !event.modifiers.modified() && editor.services.inlay_command_contains(position_map, copy_optional_hint(&hint)) {
		cx.stop_propagation()
		return
	}
	double_selects := editor.singleton || editor.settings.double_click_in_multibuffer == .select
	if clicks == 2 && double_selects && !modifiers.modified() {
		if glyph := hint {
			if _ := glyph.buffer_id {
				resolved := editor.services.hint_is_resolved(copy_hint(&glyph))
				accepting := editor.services.apply_hint_edits(glyph)
				if accepting && resolved {
					cx.stop_propagation()
					return
				}
			}
		}
	}
	if editor.settings.drag_enabled && clicks == 1 && !modifiers.shift && editor.services.selection_intersects(position_map, point, editor.newest_selection) {
		editor.selection_drag = DragState{ kind: .ready, selection: editor.newest_selection, click_position: event.position, down_time_ms: cx.now_ms }
		cx.stop_propagation()
		return
	}
	if clicks == 2 && !editor.singleton && editor.settings.double_click_in_multibuffer == .open {
		if modifiers.alt {
			modifiers.alt = false
		} else {
			row := float_row((event.position.y - position_map.gutter_hitbox.bounds.origin.y) / position_map.line_height + position_map.scroll_position.y)
			buffer_row := position_map.geometry.display_to_buffer_row(row)
			issue(mut editor, Action{ kind: .open_excerpts, row: buffer_row, line_offset: row - float_row(position_map.scroll_position.y) }, position_map)
			return
		}
	}
	if !editor.singleton {
		row := float_row((event.position.y - position_map.gutter_hitbox.bounds.origin.y) / position_map.line_height + position_map.scroll_position.y)
		buffer_row := position_map.geometry.display_to_buffer_row(row)
		mut on_number := false
		for bounds in lines.segments[buffer_row] {
			if bounds.contains(event.position) {
				on_number = true
				break
			}
		}
		if on_number {
			issue(mut editor, Action{ kind: .open_excerpts, row: buffer_row, line_offset: row - float_row(position_map.scroll_position.y), flag: modifiers.alt }, position_map)
			cx.stop_propagation()
			return
		}
	}
	position := point.nearest_valid
	if mode := editor.services.columnar_mode(modifiers) {
		select(mut editor, SelectPhase{ kind: .begin_columnar, position: position, reset: mode == .from_mouse, mode: mode, goal_column: point.exact_unclipped.column }, position_map)
	} else if modifiers.shift && !modifiers.control && !modifiers.alt && !modifiers.secondary {
		select(mut editor, SelectPhase{ kind: .extend, position: position, click_count: clicks }, position_map)
	} else {
		add := editor.services.add_selection(modifiers)
		select(mut editor, SelectPhase{ kind: .begin, position: position, add: add, click_count: clicks }, position_map)
	}
	cx.stop_propagation()
}

pub fn mouse_right_down(mut editor Editor, event &MouseDownEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	if position_map.gutter_hitbox.is_hovered(&window) {
		if event.position.x <= position_map.gutter_hitbox.bounds.origin.x + position_map.gutter_hitbox.bounds.size.x - editor.gutter_right_padding && editor.has_project {
			point := position_map.geometry.point_for_position(event.position)
			issue(mut editor, Action{ kind: .gutter_context_menu, row: point.nearest_valid.row, mouse: event.position }, position_map)
		}
		return
	}
	if !position_map.text_hitbox.is_hovered(&window) { return }
	point := position_map.geometry.point_for_position(event.position)
	issue(mut editor, Action{ kind: .deploy_context_menu, position: point.nearest_valid, mouse: event.position }, position_map)
	cx.stop_propagation()
}

pub fn mouse_middle_down(mut editor Editor, event &MouseDownEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	if !position_map.text_hitbox.is_hovered(&window) || window.default_prevented { return }
	point := position_map.geometry.point_for_position(event.position)
	select(mut editor, SelectPhase{ kind: .begin_columnar, position: point.nearest_valid, reset: true, mode: .from_mouse, goal_column: point.exact_unclipped.column }, position_map)
}

pub fn mouse_up(mut editor Editor, event &MouseUpEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	if editor.diff_review_drag {
		issue(mut editor, Action{ kind: .end_diff_review_drag }, position_map)
		cx.stop_propagation()
		return
	}
	end_selection := editor.pending_selection
	pending_nonempty := editor.pending_nonempty_selection
	point := position_map.geometry.point_for_position(event.position)
	if editor.selection_drag.kind == .ready {
		if event.position == editor.selection_drag.click_position {
			select(mut editor, SelectPhase{ kind: .begin, position: point.nearest_valid, click_count: 1 }, position_map)
			editor.selection_drag = DragState{}
			cx.stop_propagation()
			return
		} else {
			assert false, 'drag state can never be in ready state after drag'
		}
	} else if editor.selection_drag.kind == .dragging {
		selection := editor.selection_drag.selection
		if !editor.services.selection_intersects(position_map, point, selection) && position_map.text_hitbox.is_hovered(&window) {
			cut := !((cx.is_macos && event.modifiers.alt) || (!cx.is_macos && event.modifiers.control))
			issue(mut editor, Action{ kind: .move_selection_on_drop, selection: selection, position: point.nearest_valid, flag: cut }, position_map)
		}
		editor.selection_drag = DragState{}
		cx.stop_propagation()
		cx.notify()
		return
	}
	if end_selection { select(mut editor, SelectPhase{ kind: .end }, position_map) }
	if end_selection && pending_nonempty {
		cx.stop_propagation()
	} else if cx.is_primary_selection_platform && event.button == .middle {
		if !position_map.text_hitbox.is_hovered(&window) || editor.read_only { return }
		if editor.settings.middle_click_paste {
			if text := editor.services.read_primary() {
				select(mut editor, SelectPhase{ kind: .begin, position: point.nearest_valid, click_count: 1 }, position_map)
				issue(mut editor, Action{ kind: .insert, text: text }, position_map)
			}
			cx.stop_propagation()
		}
	}
}

pub fn click(mut editor Editor, event &ClickEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	hovered_modifier := editor.services.link_modifier(event.modifiers)
	down_modifier := if event.mouse {
		editor.services.link_modifier(event.down.modifiers)
	} else {
		true
	}
	if !event.mouse || editor.pending_nonempty_selection || !position_map.text_hitbox.is_hovered(&window) || editor.selection_drag.kind == .dragging {
		return
	}
	point := position_map.geometry.point_for_position(event.up.position)
	if event.up.click_count == 1 && !event.down.modifiers.modified() && !event.up.modifiers.modified() {
		down_hint := position_map.geometry.inlay_hint_glyph_for_position(event.down.position)
		up_hint := position_map.geometry.inlay_hint_glyph_for_position(event.up.position)
		if editor.services.activate_inlay_command(position_map, down_hint, up_hint) {
			editor.selection_drag = DragState{}
			cx.stop_propagation()
			return
		}
	}
	if hovered_modifier && down_modifier {
		issue(mut editor, Action{ kind: .click_hovered_link, point: point, modifiers: event.modifiers }, position_map)
		editor.selection_drag = DragState{}
		cx.stop_propagation()
	}
}

pub fn pressure_click(mut editor Editor, event &MousePressureEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	possible := editor.prev_pressure_stage == ?PressureStage(PressureStage.normal) && event.stage == .force
	editor.prev_pressure_stage = event.stage
	if possible && position_map.text_hitbox.is_hovered(&window) {
		issue(mut editor, Action{ kind: .click_hovered_link, point: position_map.geometry.point_for_position(event.position), modifiers: event.modifiers }, position_map)
		editor.selection_drag = DragState{}
		cx.stop_propagation()
	}
}
