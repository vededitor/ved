// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import math

pub fn (mut t Terminal) mouse_changed(point Point, side SelectionSide) bool {
	if old := t.last_mouse {
		if old.point == point && old.side == side { return false }
	}
	t.last_mouse = MouseCell{ point: point, side: side }
	return true
}

pub fn (t &Terminal) mouse_mode(shift bool, mode MouseInputMode) bool {
	return mode == .report_to_terminal && t.last_content.mode.intersects(mode_mouse) && !shift
}

pub fn (t &Terminal) can_open_links(shift bool, mode MouseInputMode, c &UiContext) bool {
	return c.settings.open_links_in_mouse_mode || !t.mouse_mode(shift, mode)
}

// Translated terminal.rs:L2565:C157
// A ctrl/cmd press on a link suppressed its button-press report in
// Translated terminal.rs:L2566:C158
// `mouse_down`. Since the app never saw the press, we must swallow
// Translated terminal.rs:L2567:C159
// the whole gesture rather than forward later motion/release
// Translated terminal.rs:L2568:C160
// reports, which would be a press-less (malformed) sequence.
// Translated terminal.rs:L2569:C161
// `mouse_up` resolves it: release on the same link opens it,
// Translated terminal.rs:L2570:C162
// otherwise the gesture is dropped.
// Translated terminal.rs:L2591:C163
// A drag that did not start on a link belongs to the app, so
// Translated terminal.rs:L2592:C164
// releasing over a link will not open it.
pub fn (mut t Terminal) mouse_move(e MouseEvent, mode MouseInputMode, c &UiContext) {
	position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
	if t.mouse_mode(e.modifiers.shift, mode) {
		// A link gesture suppressed its press; suppress motion and release too so
		// the app never receives malformed press-less reports.
		if t.mouse_down_hyperlink == none {
			point, side := t.grid_point_and_side(position)
			if t.mouse_changed(point, side) {
				r := t.host.call(NativeRequest{ op: .mouse_moved_report, point: point, button: e.pressed_button, modifiers: e.modifiers, mode: t.last_content.mode }) or { panic(err) }
				if r.ready { t.write_to_pty(r.bytes) }
			}
		}
		mut on_pressed_link := false
		if link := t.pressed_link_snapshot() {
			on_pressed_link = link.range.contains(t.grid_point(position))
		}
		if e.pressed_button != none && !on_pressed_link {
			t.clear_hyperlink()
			t.host.notify()
			return
		}
	}
	t.schedule_find_hyperlink(e.modifiers, e.position, mode, c)
	t.host.notify()
}

// Translated terminal.rs:L2627:C165
// Throttle hyperlink searches to avoid excessive processing
// Translated terminal.rs:L2632:C166
// Only search if mouse moved significantly or enough time passed
pub fn (mut t Terminal) schedule_find_hyperlink(modifiers Modifiers, position PixelPoint, mode MouseInputMode, c &UiContext) {
	if t.selection_phase == .selecting || !secondary(modifiers, c) || !t.last_content.terminal_bounds.bounds.contains(position) || !t.can_open_links(modifiers.shift, mode, c) {
		t.clear_hyperlink()
		return
	}
	if last := t.last_hyperlink_search_position {
		distance := math.abs(position.x - last.x) + math.abs(position.y - last.y) > 5
		elapsed := c.now_ms - t.last_mouse_move_time > 100
		if !distance && !elapsed { return }
	}
	t.last_mouse_move_time = c.now_ms
	t.last_hyperlink_search_position = position
	t.events << InternalEvent{ kind: .find_hyperlink, position: relative_point(position, t.last_content.terminal_bounds.bounds.origin) }
	t.host.notify()
}

pub fn (mut t Terminal) select_word_at_event_position(e MouseEvent) {
	position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
	point, side := t.grid_point_and_side(position)
	t.set_selection(Selection.new(.semantic, point, side))
}

// Translated terminal.rs:L2697:C167
// Ignore tiny pointer movements so that a click that jitters by a
// Translated terminal.rs:L2698:C168
// pixel or two (e.g. the window-focusing click) does not begin a
// Translated terminal.rs:L2699:C169
// selection. Mirrors the drag threshold used by gpui's `div`.
// Translated terminal.rs:L2708:C170
// Alacritty has the same ordering, of first updating the selection
// Translated terminal.rs:L2709:C171
// then scrolling 15ms later
// Translated terminal.rs:L2713:C172
// Doesn't make sense to scroll the alt screen
pub fn (mut t Terminal) mouse_drag(e MouseEvent, region Bounds, mode MouseInputMode, c &UiContext) {
	if t.mouse_mode(e.modifiers.shift, mode) { return }
	position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
	if link := t.pressed_link_snapshot() {
		if link.range.contains(t.grid_point(position)) { return }
		t.mouse_down_hyperlink = none
	}
	if t.selection_phase != .selecting {
		if down := t.mouse_down_position {
			dx := f64(e.position.x - down.x)
			dy := f64(e.position.y - down.y)
			if math.sqrt(dx * dx + dy * dy) <= selection_drag_threshold { return }
		}
	}
	t.selection_phase = .selecting
	// Match Alacritty ordering: selection first, then scrolling.
	t.events << InternalEvent{ kind: .update_selection, position: position }
	if !t.last_content.mode.contains(mode_alt_screen) {
		lines := t.drag_line_delta(e, region) or { return }
		t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .delta, amount: lines } }
	}
	t.host.notify()
}

pub fn (t &Terminal) drag_line_delta(e MouseEvent, region Bounds) ?int {
	top := region.origin.y
	bottom := region.origin.y + region.height
	mut lines := 0
	if e.position.y < top {
		lines = int(math.ceil(math.pow(f64(top - e.position.y), 1.1) / t.last_content.terminal_bounds.line_height))
	} else if e.position.y > bottom {
		lines = int(math.floor(-math.pow(f64(e.position.y - bottom), 1.1) / t.last_content.terminal_bounds.line_height))
	} else {
		return none
	}
	return int_max(-3, int_min(3, lines))
}

// Translated terminal.rs:L2782:C173
// This is a release
// Translated terminal.rs:L2791:C174
// Shift+click extends the existing selection to this point.
// Translated terminal.rs:L2795:C175
// With no selection yet, Shift is the escape hatch for
// Translated terminal.rs:L2796:C176
// selecting text while an app has mouse tracking enabled,
// Translated terminal.rs:L2797:C177
// so anchor a selection here for the drag to extend.
pub fn (mut t Terminal) mouse_down(e MouseEvent, mode MouseInputMode, c &UiContext) {
	position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
	point := t.grid_point(position)
	if e.button == .left && secondary(e.modifiers, c) && t.can_open_links(e.modifiers.shift, mode, c) {
		t.mouse_down_hyperlink = t.find_hyperlink_at_point(point)
		if t.mouse_down_hyperlink != none { return }
	}
	if t.mouse_mode(e.modifiers.shift, mode) {
		r := t.host.call(NativeRequest{ op: .mouse_button_report, point: point, button: e.button, modifiers: e.modifiers, boolean: true, mode: t.last_content.mode }) or { panic(err) }
		if r.ready { t.write_to_pty(r.bytes) }
		return
	}
	match e.button {
		.left {
			t.mouse_down_position = e.position
			p, side := t.grid_point_and_side(position)
			mut selection_kind := ?SelectionType(none)
			match e.click_count {
				0 { return }
				1 { selection_kind = .simple }
				2 { selection_kind = .semantic }
				3 { selection_kind = .lines }
				else {}
			}
			if selection_kind == ?SelectionType(SelectionType.simple) && e.modifiers.shift {
				if t.last_content.selection != none {
					t.events << InternalEvent{ kind: .update_selection, position: position }
				} else {
					t.set_selection(Selection.new(.simple, p, side))
				}
				return
			}
			if kind := selection_kind { t.set_selection(Selection.new(kind, p, side)) }
		}
		.middle {
			if c.primary_selection && mode == .report_to_terminal {
				r := t.host.call(NativeRequest{ op: .primary_read }) or { panic(err) }
				if r.ready {
					text := r.optional_text or { '' }
					t.paste(&text)
				}
			}
		}
		else {}
	}
}

// Translated terminal.rs:L2876:C178
// Hyperlinks
pub fn (mut t Terminal) mouse_up(e MouseEvent, mode MouseInputMode, c &UiContext) {
	position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
	down := clone_optional(t.mouse_down_hyperlink)
	t.mouse_down_hyperlink = none
	if link := down {
		point := t.grid_point(position)
		if up := t.find_hyperlink_at_point(point) {
			if up == link {
				t.events << InternalEvent{ kind: .process_hyperlink, hyperlink: link.clone(), open: true }
				t.reset_mouse_gesture()
				return
			}
		}
		if t.mouse_mode(e.modifiers.shift, mode) {
			t.reset_mouse_gesture()
			return
		}
	}
	if t.mouse_mode(e.modifiers.shift, mode) {
		r := t.host.call(NativeRequest{ op: .mouse_button_report, point: t.grid_point(position), button: e.button, modifiers: e.modifiers, boolean: false, mode: t.last_content.mode }) or { panic(err) }
		if r.ready { t.write_to_pty(r.bytes) }
	} else {
		if e.button == .left && c.settings.copy_on_select { t.copy(true) }
		if t.selection_phase == .ended {
			index := content_index_for_mouse(position, &t.last_content.terminal_bounds)
			mut opened := false
			if index >= 0 && index < t.last_content.cells.len {
				if uri := t.cell_hyperlink_uri(index) {
					t.host.effect(NativeRequest{ op: .open_url, text: uri })
					opened = true
				}
			}
			if !opened && secondary(e.modifiers, c) {
				t.events << InternalEvent{ kind: .find_hyperlink, position: position, open: true }
			}
		}
	}
	t.reset_mouse_gesture()
}

fn (mut t Terminal) reset_mouse_gesture() {
	t.selection_phase = .ended
	t.last_mouse = none
	t.mouse_down_position = none
}

// Translated terminal.rs:L2899:C179
// Scroll the terminal
pub fn (mut t Terminal) scroll_wheel(e ScrollEvent, multiplier f32, mode MouseInputMode) {
	mouse_mode := t.mouse_mode(e.shift, mode)
	effective := if mouse_mode { f32(1) } else { multiplier }
	if lines := t.determine_scroll_lines(e, effective) {
		if lines == 0 { return }
		if mouse_mode {
			position := relative_point(e.position, t.last_content.terminal_bounds.bounds.origin)
			r := t.host.call(NativeRequest{ op: .scroll_report, point: t.grid_point(position), number: lines, scroll_event: e, mode: t.last_content.mode }) or { panic(err) }
			for i in 0 .. r.reports.len { t.write_to_pty(r.reports[i].clone()) }
		} else if mode == .report_to_terminal && t.last_content.mode.contains(mode_alt_screen.bitor(mode_alternate_scroll)) && !e.shift {
			r := t.host.call(NativeRequest{ op: .alt_scroll, number: lines }) or { panic(err) }
			t.write_to_pty(r.bytes)
		} else {
			t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .delta, amount: lines } }
		}
	}
}

pub fn (mut t Terminal) refresh_hovered_word(mode MouseInputMode, c &UiContext) {
	t.schedule_find_hyperlink(c.modifiers, c.mouse_position, mode, c)
}

// Translated terminal.rs:L2947:C180
// Reset scroll state on started
// Translated terminal.rs:L2952:C181
// Calculate the appropriate scroll lines
// Translated terminal.rs:L2960:C182
// Whenever we hit the edges, reset our stored scroll to 0
// Translated terminal.rs:L2961:C183
// so we can respond to changes in direction quickly
// Translated terminal.rs:L2966:C184
// Cancellation does not commit a scroll, same as a plain end.
pub fn (mut t Terminal) determine_scroll_lines(e ScrollEvent, multiplier f32) ?int {
	height := t.last_content.terminal_bounds.line_height
	match e.touch_phase {
		.started {
			t.scroll_px = 0
			return none
		}
		.moved {
			old := int(t.scroll_px / height)
			t.scroll_px += e.delta_y * (if e.delta_is_lines { height } else { f32(1) }) * multiplier
			new := int(t.scroll_px / height)
			t.scroll_px = f32(math.mod(f64(t.scroll_px), f64(t.last_content.terminal_bounds.height())))
			return new - old
		}
		.ended, .cancelled { return none }
	}
}
