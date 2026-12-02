// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

import math

pub fn (mut t Terminal) mouse_changed(point Point, side SelectionSide) bool {
	if old := t.last_mouse { if old.point == point && old.side == side { return false } }
	t.last_mouse = SelectionAnchor{point: point, side: side}
	return true
}
pub fn (t &Terminal) mouse_mode(shift bool, mode MouseInputMode) bool { return mode == .report_to_terminal && t.content.mode.intersects(mouse_modes) && !shift }
pub fn (t &Terminal) can_open_links(shift bool, mode MouseInputMode) bool { return t.host.settings.open_links_in_mouse_mode || !t.mouse_mode(shift, mode) }
pub fn (mut t Terminal) mouse_move(e MouseEvent, mode MouseInputMode, now_ms i64) ! {
	position := e.position.minus(t.content.terminal_bounds.bounds.origin)
	if t.mouse_mode(e.modifiers.shift, mode) {
		// Suppressed hyperlink presses own the entire gesture; forwarding a later
		// motion or release would produce a malformed press-less sequence.
		if t.mouse_down_hyperlink.len == 0 {
			point, side := t.point_and_side(position)!
			if t.mouse_changed(point, side) {
				reply := t.host.call(NativeCall{kind: .mouse_moved_report, point: point, pressed_button: e.pressed_button, modifiers: e.modifiers, mouse_modes: t.content.mode})!
				if reply.flag { t.write_to_pty(reply.bytes)! }
			}
		}
		if e.pressed_button != none {
			point := t.grid_point(position)!
			if t.mouse_down_hyperlink.len == 0 || !t.mouse_down_hyperlink[0].range.contains(point) {
				t.clear_hyperlink()!
				t.host.notify()!
				return
			}
		}
	}
	t.schedule_find_hyperlink(e.modifiers, e.position, mode, now_ms)!
	t.host.notify()!
}
pub fn (mut t Terminal) schedule_find_hyperlink(modifiers Modifiers, position PixelPoint, mode MouseInputMode, now_ms i64) ! {
	if t.selection_phase == .selecting || !modifiers.secondary || !t.content.terminal_bounds.bounds.contains(position) || !t.can_open_links(modifiers.shift, mode) {
		t.clear_hyperlink()!
		return
	}
	if last := t.last_hyperlink_search_position {
		distance := math.abs(f64(position.x-last.x)) + math.abs(f64(position.y-last.y))
		if distance <= 5 && now_ms-t.last_mouse_move_time <= 100 { return }
	}
	t.last_mouse_move_time = now_ms
	t.last_hyperlink_search_position = position
	t.events << InternalEvent{kind: .find_hyperlink, position: position.minus(t.content.terminal_bounds.bounds.origin)}
	t.host.notify()!
}
pub fn (mut t Terminal) select_word_at_event_position(e MouseEvent) ! {
	point, side := t.point_and_side(e.position.minus(t.content.terminal_bounds.bounds.origin))!
	t.set_selection(new_selection(.semantic, point, side))
}
pub fn (mut t Terminal) mouse_drag(e MouseEvent, region Bounds, mode MouseInputMode) ! {
	position := e.position.minus(t.content.terminal_bounds.bounds.origin)
	if t.mouse_mode(e.modifiers.shift, mode) { return }
	if t.mouse_down_hyperlink.len > 0 {
		point := t.grid_point(position)!
		if t.mouse_down_hyperlink[0].range.contains(point) { return }
		t.mouse_down_hyperlink.clear()
	}
	if t.selection_phase != .selecting {
		if down := t.mouse_down_position {
			delta := e.position.minus(down)
			if math.sqrt(f64(delta.x*delta.x+delta.y*delta.y)) <= selection_drag_threshold { return }
		}
	}
	t.selection_phase = .selecting
	// Update the selection before enqueueing the follow-up autoscroll.
	t.events << InternalEvent{kind: .update_selection, position: position}
	if !t.content.mode.contains(alt_screen) {
		lines := t.drag_line_delta(e, region) or { return }
		t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .delta, delta: lines}}
	}
	t.host.notify()!
}
pub fn (t &Terminal) drag_line_delta(e MouseEvent, region Bounds) ?int {
	top := region.origin.y
	bottom := region.origin.y+region.height
	mut lines := 0
	if e.position.y < top {
		lines = int(math.ceil(math.pow(f64(top-e.position.y), 1.1)/f64(t.content.terminal_bounds.line_height)))
	} else if e.position.y > bottom {
		lines = int(math.floor(-math.pow(f64(e.position.y-bottom), 1.1)/f64(t.content.terminal_bounds.line_height)))
	} else { return none }
	return clamp_int(lines, -3, 3)
}
pub fn (mut t Terminal) mouse_down(e MouseEvent, mode MouseInputMode) ! {
	position := e.position.minus(t.content.terminal_bounds.bounds.origin)
	point := t.grid_point(position)!
	if e.button == .left && e.modifiers.secondary && t.can_open_links(e.modifiers.shift, mode) {
		t.mouse_down_hyperlink = t.find_hyperlink_at_point(point)!
		if t.mouse_down_hyperlink.len > 0 { return }
	}
	if t.mouse_mode(e.modifiers.shift, mode) {
		reply := t.host.call(NativeCall{kind: .mouse_button_report, point: point, button: e.button, modifiers: e.modifiers, flag: true, mouse_modes: t.content.mode})!
		if reply.flag { t.write_to_pty(reply.bytes)! }
		return
	}
	match e.button {
		.left {
			t.mouse_down_position = e.position
			selected_point, side := t.point_and_side(position)!
			if e.click_count == 0 { return }
			kind := match e.click_count { 1 { SelectionType.simple } 2 { SelectionType.semantic } 3 { SelectionType.lines } else { return } }
			if kind == .simple && e.modifiers.shift {
				if t.content.selection != none { t.events << InternalEvent{kind: .update_selection, position: position} }
				else { t.set_selection(new_selection(.simple, selected_point, side)) }
				return
			}
			t.set_selection(new_selection(kind, selected_point, side))
		}
		.middle {
			if t.host.platform in [.unix, .freebsd] && mode == .report_to_terminal {
				reply := t.host.call(NativeCall{kind: .read_primary})!
				if text := reply.text { t.paste(&text)! }
			}
		}
		else {}
	}
}
fn (mut t Terminal) end_mouse_gesture() { t.selection_phase = .ended; t.last_mouse = none; t.mouse_down_position = none }
pub fn (mut t Terminal) mouse_up(e MouseEvent, mode MouseInputMode) ! {
	position := e.position.minus(t.content.terminal_bounds.bounds.origin)
	if t.mouse_down_hyperlink.len > 0 {
		down := t.mouse_down_hyperlink.pop()
		point := t.grid_point(position)!
		up := t.find_hyperlink_at_point(point)!
		if up.len > 0 && up[0].text == down.text && up[0].is_url == down.is_url && up[0].range == down.range {
			t.events << InternalEvent{kind: .process_hyperlink, hyperlinks: [down], open: true}
			t.end_mouse_gesture()
			return
		}
		if t.mouse_mode(e.modifiers.shift, mode) { t.end_mouse_gesture(); return }
	}
	if t.mouse_mode(e.modifiers.shift, mode) {
		point := t.grid_point(position)!
		reply := t.host.call(NativeCall{kind: .mouse_button_report, point: point, button: e.button, modifiers: e.modifiers, mouse_modes: t.content.mode})!
		if reply.flag { t.write_to_pty(reply.bytes)! }
	} else {
		if e.button == .left && t.host.settings.copy_on_select { t.copy(true) }
		if t.selection_phase == .ended {
			index := content_index_for_mouse(position, t.content.terminal_bounds)
			if index >= 0 && index < t.content.cells.len && t.content.cells[index].cell.hyperlinks.len > 0 {
				link := &t.content.cells[index].cell.hyperlinks[0]
				t.native_effect(NativeCall{kind: .open_url, text: link.uri.get().clone()})!
			} else if e.modifiers.secondary { t.events << InternalEvent{kind: .find_hyperlink, position: position, open: true} }
		}
	}
	t.end_mouse_gesture()
}
pub fn (mut t Terminal) determine_scroll_lines(e ScrollEvent, multiplier f32) ?int {
	line_height := t.content.terminal_bounds.line_height
	match e.touch_phase {
		.started { t.scroll_px = 0; return none }
		.moved {
			old := int(t.scroll_px/line_height)
			delta := if e.delta_is_lines { e.delta.y*line_height } else { e.delta.y }
			t.scroll_px += delta*multiplier
			new_offset := int(t.scroll_px/line_height)
			// Reset at viewport edges so reversing direction responds promptly.
			t.scroll_px = f32(math.fmod(f64(t.scroll_px), f64(t.content.terminal_bounds.height())))
			return new_offset-old
		}
		.ended, .cancelled { return none }
	}
}
pub fn (mut t Terminal) scroll_wheel(e ScrollEvent, multiplier f32, mode MouseInputMode) ! {
	reporting := t.mouse_mode(e.shift, mode)
	lines := t.determine_scroll_lines(e, if reporting { f32(1) } else { multiplier }) or { return }
	if lines == 0 { return }
	if reporting {
		point := t.grid_point(e.position.minus(t.content.terminal_bounds.bounds.origin))!
		reply := t.host.call(NativeCall{kind: .scroll_report, point: point, count: lines, scroll_event: e, mouse_modes: t.content.mode})!
		for chunk in reply.byte_chunks { t.write_to_pty(chunk.clone())! }
	} else if mode == .report_to_terminal && t.content.mode.contains(alt_screen.bitor(alternate_scroll)) && !e.shift {
		reply := t.host.call(NativeCall{kind: .alt_scroll, count: lines})!
		t.write_to_pty(reply.bytes)!
	} else { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .delta, delta: lines}} }
}
pub fn (mut t Terminal) refresh_hovered_word(mode MouseInputMode, window WindowState) ! { t.schedule_find_hyperlink(window.modifiers, window.mouse_position, mode, window.now_ms)! }
