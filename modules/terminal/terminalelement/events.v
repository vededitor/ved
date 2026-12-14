// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

pub fn register_mouse_listeners(element &TerminalElement, hitbox &Native, content_mode ContentMode, mouse_mode MouseInputMode) {
	window := snapshot(&element.host, .window, 0, element.focus.id, hitbox.id)
	bind(&element.host, Callback{ kind: .left_down, host: clone_host(&element.host), terminal: [clone_native(&element.terminal)], view: [clone_native(&element.terminal_view)], focus: [clone_native(&element.focus)], mouse_mode: mouse_mode })
	bind(&element.host, Callback{ kind: .mouse_move, host: clone_host(&element.host), terminal: [clone_native(&element.terminal)], view: [clone_native(&element.terminal_view)], focus: [clone_native(&element.focus)], hitbox: [clone_native(hitbox)], hitbox_bounds: window.window.hitbox_bounds, mouse_mode: mouse_mode })
	for button in [MouseButton.left, .middle, .right] {
		bind(&element.host, Callback{ kind: .mouse_up, button: button, host: clone_host(&element.host), terminal: [clone_native(&element.terminal)], focus: [clone_native(&element.focus)], mouse_mode: mouse_mode })
	}
	for button in [MouseButton.middle, .right] {
		bind(&element.host, Callback{ kind: .other_down, button: button, host: clone_host(&element.host), terminal: [clone_native(&element.terminal)], focus: [clone_native(&element.focus)], mouse_mode: mouse_mode })
	}
	if content_mode.kind == .scrollable {
		bind(&element.host, Callback{ kind: .scroll, host: clone_host(&element.host), weak_view: [downgrade_native(&element.terminal_view)], mouse_mode: mouse_mode })
	}
}

pub fn dispatch_callback(callback &Callback, event MouseEvent) {
	match callback.kind {
		.left_down { dispatch_left_down(callback, event) }
		.mouse_move { dispatch_mouse_move(callback, event) }
		.mouse_up { dispatch_mouse_up(callback, event) }
		.other_down { dispatch_other_down(callback, event) }
		.scroll { dispatch_scroll(callback, event) }
		.modifiers { dispatch_modifiers(callback, event) }
	}
}

fn dispatch_left_down(callback &Callback, event MouseEvent) {
	call(&callback.host, Command{ op: .focus, target: callback.focus[0].id })
	view := snapshot(&callback.host, .view, callback.view[0].id, 0, 0)
	mut adjusted := event
	if pixels_cmp(view.view.scroll_top, 0) > 0 { adjusted.position.y += view.view.scroll_top }
	call(&callback.host, Command{ op: .mouse_down, target: callback.terminal[0].id, mouse: adjusted, mouse_mode: callback.mouse_mode })
	call(&callback.host, Command{ op: .notify, target: callback.terminal[0].id })
}

fn dispatch_mouse_move(callback &Callback, event MouseEvent) {
	if event.phase != .bubble { return }
	window := snapshot(&callback.host, .window, 0, callback.focus[0].id, callback.hitbox[0].id)
	if event.pressed_button != none && !window.window.active_drag && window.window.focus_focused {
		view := snapshot(&callback.host, .view, callback.view[0].id, 0, 0)
		terminal := snapshot(&callback.host, .terminal, callback.terminal[0].id, 0, 0)
		if terminal.terminal.selection_started || window.window.hitbox_hovered {
			mut adjusted := event
			if pixels_cmp(view.view.scroll_top, 0) > 0 {
				adjusted.position.y += view.view.scroll_top
			}
			call(&callback.host, Command{ op: .mouse_drag, target: callback.terminal[0].id, mouse: adjusted, mouse_mode: callback.mouse_mode, bounds: callback.hitbox_bounds })
			call(&callback.host, Command{ op: .notify, target: callback.terminal[0].id })
		}
	}
	if window.window.hitbox_hovered {
		call(&callback.host, Command{ op: .mouse_move, target: callback.terminal[0].id, mouse: event, mouse_mode: callback.mouse_mode })
	}
}

fn dispatch_mouse_up(callback &Callback, event MouseEvent) {
	window := snapshot(&callback.host, .window, 0, callback.focus[0].id, 0)
	if !window.window.focus_focused { return }
	if callback.button != .left {
		if callback.mouse_mode == .local_selection { return }
		terminal := snapshot(&callback.host, .terminal, callback.terminal[0].id, 0, 0)
		if !terminal.terminal.mouse_mode { return }
	}
	call(&callback.host, Command{ op: .mouse_up, target: callback.terminal[0].id, mouse: event, mouse_mode: callback.mouse_mode })
	call(&callback.host, Command{ op: .notify, target: callback.terminal[0].id })
}

fn dispatch_other_down(callback &Callback, event MouseEvent) {
	if callback.mouse_mode == .local_selection { return }
	if callback.button == .right {
		terminal := snapshot(&callback.host, .terminal, callback.terminal[0].id, 0, 0)
		if !terminal.terminal.mouse_mode { return }
	}
	call(&callback.host, Command{ op: .focus, target: callback.focus[0].id })
	call(&callback.host, Command{ op: .mouse_down, target: callback.terminal[0].id, mouse: event, mouse_mode: callback.mouse_mode })
	call(&callback.host, Command{ op: .notify, target: callback.terminal[0].id })
}

fn dispatch_scroll(callback &Callback, event MouseEvent) {
	view_owner := upgrade_native(&callback.weak_view[0])
	if view_owner.values.len == 0 { return }
	view := snapshot(&callback.host, .view, view_owner.values[0].id, 0, 0)
	if view.view.mode == .standalone || view.view.focused {
		call(&callback.host, Command{ op: .scroll_wheel, target: view_owner.values[0].id, mouse: event })
		call(&callback.host, Command{ op: .notify, target: view_owner.values[0].id })
	}
}

fn dispatch_modifiers(callback &Callback, event MouseEvent) {
	if event.phase != .bubble { return }
	call(&callback.host, Command{ op: .modifiers_changed, target: callback.terminal[0].id, mouse: event, mouse_mode: callback.mouse_mode })
}

pub fn selected_text_range(handler &TerminalInputHandler, ignore_disabled_input bool) ?Utf16Selection {
	view := snapshot(&handler.host, .view, handler.terminal_view.id, 0, 0)
	if view.view.read_only && !ignore_disabled_input { return none }
	return Utf16Selection{ range: Utf16Range{}, reversed: false }
}

pub fn marked_text_range(handler &TerminalInputHandler) ?Utf16Range {
	view := snapshot(&handler.host, .view, handler.terminal_view.id, 0, 0)
	return view.view.marked_range
}

pub fn text_for_range(_ &TerminalInputHandler, _ Utf16Range, _ ?Utf16Range) Texts { return Texts{} }

pub fn replace_text_in_range(handler &TerminalInputHandler, _ ?Utf16Range, text &string) {
	view := snapshot(&handler.host, .view, handler.terminal_view.id, 0, 0)
	if view.view.read_only { return }
	call(&handler.host, Command{ op: .clear_marked, target: handler.terminal_view.id })
	call(&handler.host, Command{ op: .commit_text, target: handler.terminal_view.id, text: text.clone() })
	workspace := upgrade_native(&handler.workspace)
	if workspace.values.len > 0 {
		call(&handler.host, Command{ op: .invalidate_coordinates, target: workspace.values[0].id })
		state := snapshot(&handler.host, .workspace, workspace.values[0].id, 0, 0)
		call(&handler.host, Command{ op: .telemetry_edit, target: workspace.values[0].id, text: 'terminal', boolean: state.remote_project })
	}
}

pub fn replace_and_mark_text_in_range(handler &TerminalInputHandler, _ ?Utf16Range, text &string, _ ?Utf16Range) {
	call(&handler.host, Command{ op: .set_marked, target: handler.terminal_view.id, text: text.clone() })
}

pub fn unmark_text(handler &TerminalInputHandler) {
	call(&handler.host, Command{ op: .clear_marked, target: handler.terminal_view.id })
}

pub fn bounds_for_range(handler &TerminalInputHandler, range Utf16Range) ?Bounds {
	view := snapshot(&handler.host, .view, handler.terminal_view.id, 0, 0)
	mut bounds := handler.cursor_bounds or { return none }
	bounds.origin.x += view.view.terminal_bounds.cell_width * f32(range.start)
	return bounds
}

pub fn apple_press_and_hold_enabled(_ &TerminalInputHandler) bool { return false }

pub fn character_index_for_point(_ &TerminalInputHandler, _ Point) ?u64 { return none }
