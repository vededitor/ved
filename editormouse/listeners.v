// SPDX-License-Identifier: GPL-3.0-or-later
module editormouse

import math
import sync.arc

// The native Window adapter consumes this bundle and registers each dispatch
// method at its corresponding event type/phase. The bundle owns its captures.
pub fn (element &EditorElement) paint_mouse_listeners(layout &EditorLayout) ?MouseListeners {
	if layout.minimap { return none }
	return MouseListeners{ editor: element.editor.clone(), position_map: layout.position_map.clone(), line_numbers: layout.line_numbers.clone(), split_side: element.split_side, scroll: element.paint_scroll_wheel_listener(layout) }
}

pub fn (element &EditorElement) paint_scroll_wheel_listener(layout &EditorLayout) ScrollListener {
	return ScrollListener{ editor: element.editor.clone(), position_map: layout.position_map.clone(), hitbox: layout.hitbox, base_sensitivity: math.max(layout.settings.scroll_sensitivity, 0.01), fast_sensitivity: math.max(layout.settings.fast_scroll_sensitivity, 0.01) }
}

pub fn (mut listeners MouseListeners) mouse_down(mut editor Editor, event &MouseDownEvent, phase DispatchPhase, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	if phase != .bubble { return }
	position_map := listeners.position_map.get()
	match event.button {
		.left {
			editor.pending_mouse_down = *event
			mouse_left_down(mut editor, event, position_map, listeners.line_numbers.get(), mut window, mut cx)
		}
		.right { mouse_right_down(mut editor, event, position_map, mut window, mut cx) }
		.middle { mouse_middle_down(mut editor, event, position_map, mut window, mut cx) }
		.other {}
	}
}

pub fn (mut listeners MouseListeners) mouse_up_capture(mut editor Editor, event &MouseUpEvent, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	if editor.pending_mouse_down != none && listeners.position_map.get().text_hitbox.is_hovered(&window) {
		listeners.captured_mouse_down = editor.pending_mouse_down
		editor.pending_mouse_down = none
		cx.refresh()
	}
}

pub fn (mut listeners MouseListeners) mouse_up_bubble(mut editor Editor, event &MouseUpEvent, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	mouse_up(mut editor, event, listeners.position_map.get(), mut window, mut cx)
}

// Kept separate from mouse_up_bubble, matching the separately registered Rust
// handlers. GPUI decides whether propagation permits the click bubble handler.
pub fn (mut listeners MouseListeners) click_bubble(mut editor Editor, event &MouseUpEvent, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	if down := listeners.captured_mouse_down {
		listeners.captured_mouse_down = none
		click_event := ClickEvent{ down: down, up: *event, modifiers: event.modifiers }
		click(mut editor, &click_event, listeners.position_map.get(), mut window, mut cx)
	}
}

pub fn (listeners &MouseListeners) pressure(mut editor Editor, event &MousePressureEvent, phase DispatchPhase, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	if phase == .bubble {
		pressure_click(mut editor, event, listeners.position_map.get(), mut window, mut cx)
	}
}

pub fn (listeners &MouseListeners) mouse_move(mut editor Editor, event &MouseMoveEvent, phase DispatchPhase, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listeners.editor, &editor.identity)
	if phase != .bubble || editor.hover_focused { return }
	position_map := listeners.position_map.get()
	if event.pressed_button == ?MouseButton(MouseButton.left) || event.pressed_button == ?MouseButton(MouseButton.middle) {
		mouse_dragged(mut editor, event, position_map, mut window, mut cx)
	}
	mouse_moved(mut editor, event, position_map, listeners.split_side, mut window, mut cx)
}

fn coalesce_component(a f64, b f64) f64 {
	if math.is_nan(a) || math.is_nan(b) { return b }
	return if math.copysign(1, a) == math.copysign(1, b) { a + b } else { b }
}

pub fn coalesce_scroll(a ScrollDelta, b ScrollDelta) ScrollDelta {
	if a.kind != b.kind { return b }
	return ScrollDelta{ kind: b.kind, delta: Point{ x: coalesce_component(a.delta.x, b.delta.x), y: coalesce_component(a.delta.y, b.delta.y) } }
}

pub fn (mut listener ScrollListener) scroll(mut editor Editor, event &ScrollEvent, phase DispatchPhase, mut window Window, mut cx Context) {
	assert arc.ptr_eq(&listener.editor, &editor.identity)
	if phase != .bubble || !listener.hitbox.should_handle_scroll(&window) { return }
	listener.delta = coalesce_scroll(listener.delta, event.delta)
	position_map := listener.position_map.get()
	if event.modifiers.secondary && editor.enable_mouse_wheel_zoom && editor.settings.mouse_wheel_zoom {
		issue(mut editor, Action{ kind: .zoom_font, scroll_delta: event.delta }, position_map)
		cx.stop_propagation()
		return
	}
	sensitivity := if event.modifiers.alt {
		listener.fast_sensitivity
	} else {
		listener.base_sensitivity
	}
	delta := if listener.delta.kind == .pixels {
		editor.services.filter_scroll_delta(listener.delta.delta, event.touch_phase)
	} else {
		Point{ x: listener.delta.delta.x * position_map.em_layout_width, y: listener.delta.delta.y * position_map.line_height }
	}
	current := position_map.snapshot_scroll_position
	x := (current.x * position_map.em_layout_width - delta.x * sensitivity) / position_map.em_layout_width
	y := (current.y * position_map.line_height - delta.y * sensitivity) / position_map.line_height
	position := Point{
		x: math.max(0, math.min(x, position_map.scroll_max.x))
		y: if editor.forbid_vertical_scroll {
			current.y
		} else {
			math.max(0, math.min(y, position_map.scroll_max.y))
		}
	}
	if position != current {
		issue(mut editor, Action{ kind: .scroll, delta: position }, position_map)
		cx.stop_propagation()
	}
}

pub fn (continuation TimerContinuation) run(mut editor Editor, mut cx Context) bool {
	if cx.now_ms < continuation.due_ms { return false }
	owner := continuation.editor.upgrade() or { return false }
	if !arc.ptr_eq(&owner, &editor.identity) { return false }
	match continuation.kind {
		.diff_indicator {
			if indicator := editor.diff_indicator {
				editor.diff_indicator = DiffIndicator{ start: indicator.start, end: indicator.end, active: true }
				cx.notify()
			}
		}
		.gutter_indicator {
			if indicator := editor.gutter_indicator {
				editor.gutter_indicator = GutterIndicator{ row: indicator.row, active: true }
				cx.notify()
			}
		}
		.cursor_expiry {
			editor.hovered_cursors.delete(continuation.cursor.map_key())
			cx.notify()
		}
	}
	return true
}
