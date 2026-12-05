// SPDX-License-Identifier: GPL-3.0-or-later
module editormouse

import math

pub fn scale_vertical_mouse_autoscroll_delta(delta f64) f64 {
	return math.min(math.pow(delta, 1.2) / 100, 3)
}

pub fn scale_horizontal_mouse_autoscroll_delta(delta f64) f64 { return math.pow(delta, 1.2) / 300 }

pub fn mouse_dragged(mut editor Editor, event &MouseMoveEvent, position_map &PositionMap, mut window Window, mut cx Context) {
	if editor.autoscroll_requested || (!editor.pending_selection && editor.selection_drag.kind == .none) {
		return
	}
	point := position_map.geometry.point_for_position(event.position)
	bounds := position_map.text_hitbox.bounds
	margin := math.min(position_map.line_height, bounds.size.y / 3)
	top := bounds.origin.y + margin
	bottom := bounds.origin.y + bounds.size.y - margin
	mut dx := f64(0)
	mut dy := f64(0)
	if event.position.y < top {
		dy = -scale_vertical_mouse_autoscroll_delta(top - event.position.y)
	}
	if event.position.y > bottom {
		dy = scale_vertical_mouse_autoscroll_delta(event.position.y - bottom)
	}
	em_width := window.text_metrics.em_width(&editor.font_style) or { editor.font_style.size }
	space := editor.settings.horizontal_scroll_margin * em_width
	left := bounds.origin.x + space
	right := bounds.origin.x + bounds.size.x - space
	if event.position.x < left {
		dx = -scale_horizontal_mouse_autoscroll_delta(left - event.position.x)
	}
	if event.position.x > right {
		dx = scale_horizontal_mouse_autoscroll_delta(event.position.x - right)
	}
	delta := Point{ x: dx, y: dy }
	if !editor.pending_selection {
		anchor := position_map.geometry.display_point_to_anchor(point.nearest_valid, .left)
		if editor.selection_drag.kind == .dragging {
			old := editor.selection_drag.drop_cursor
			editor.selection_drag.drop_cursor = Selection{ id: old.id, start: anchor, end: anchor, reversed: old.reversed }
			editor.selection_drag.hide_drop_cursor = !position_map.text_hitbox.is_hovered(&window)
			issue(mut editor, Action{ kind: .apply_scroll_delta, delta: delta }, position_map)
			cx.notify()
		} else if editor.selection_drag.kind == .ready {
			if cx.now_ms - editor.selection_drag.down_time_ms >= editor.settings.drag_delay_ms {
				selection := editor.selection_drag.selection
				id := editor.next_selection_id
				editor.next_selection_id++
				editor.selection_drag = DragState{ kind: .dragging, selection: selection, drop_cursor: Selection{ id: id, start: anchor, end: anchor } }
				issue(mut editor, Action{ kind: .apply_scroll_delta, delta: delta }, position_map)
				cx.notify()
			} else {
				click_point := position_map.geometry.point_for_position(editor.selection_drag.click_position)
				editor.selection_drag = DragState{}
				select(mut editor, SelectPhase{ kind: .begin, position: click_point.nearest_valid, click_count: 1 }, position_map)
				select(mut editor, SelectPhase{ kind: .update, position: point.nearest_valid, goal_column: point.exact_unclipped.column, scroll_delta: delta }, position_map)
			}
		}
	} else {
		select(mut editor, SelectPhase{ kind: .update, position: point.nearest_valid, goal_column: point.exact_unclipped.column, scroll_delta: delta }, position_map)
	}
}
