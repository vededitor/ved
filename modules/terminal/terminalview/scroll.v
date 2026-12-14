// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_max_scroll_top(view &TerminalView, mut host Host) !f32 {
	terminal := host.read_terminal(&view.terminal)!
	if view.block_below_cursor.len == 0 { return f32(0) }
	block := view.block_below_cursor[0].core.get()
	line := viewport_line_for_point(terminal.cursor, terminal.display_offset) or { 0 }
	lines := saturating_sub(u64(block.height), saturating_sub(terminal.viewport_lines, line + 1))
	return f32(lines) * terminal.bounds.line_height
}

pub fn terminal_view_scroll_wheel(mut view TerminalView, event ScrollEvent, mut host Host) ! {
	if event.secondary && view.mode.kind == .standalone && host.settings.mouse_wheel_zoom {
		host_effect(HostCall{ kind: .adjust_buffer_font_size, scroll: event }, mut host)!
		host_effect(HostCall{ kind: .stop_propagation }, mut host)!
		return
	}
	terminal := host.read_terminal(&view.terminal)!
	if view.block_below_cursor.len > 0 && terminal.display_offset == 0 {
		delta := if event.kind == .lines {
			event.delta.y * terminal.bounds.line_height
		} else {
			event.delta.y
		}
		if delta < 0 || view.scroll_top > 0 {
			view.scroll_top = max_f32(0, min_f32(view.scroll_top - delta, terminal_view_max_scroll_top(view, mut host)!))
			notify(view, mut host)!
			return
		}
	}
	terminal_effect(view, TerminalCall{ kind: .scroll_wheel, scroll: event, multiplier: max_f32(host.settings.scroll_multiplier, 0.01), mouse_mode: terminal_view_mouse_input_mode(view) }, mut host)!
}

pub fn terminal_view_is_alt_screen(view &TerminalView, mut host Host) !bool {
	terminal := host.read_terminal(&view.terminal)!
	return terminal.mode.has(.alt_screen)
}

fn propagate_if_alt(view &TerminalView, mut host Host) !bool {
	if terminal_view_is_alt_screen(view, mut host)! {
		host_effect(HostCall{ kind: .propagate }, mut host)!
		return true
	}
	return false
}

pub fn terminal_view_scroll_line_up(mut view TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	terminal := host.read_terminal(&view.terminal)!
	if view.block_below_cursor.len > 0 && terminal.display_offset == 0 && view.scroll_top > 0 {
		view.scroll_top = max_f32(view.scroll_top - terminal.bounds.line_height, 0)
		return
	}
	terminal_effect(view, TerminalCall{ kind: .scroll_line_up }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_scroll_line_down(mut view TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	terminal := host.read_terminal(&view.terminal)!
	if view.block_below_cursor.len > 0 && terminal.display_offset == 0 {
		maximum := terminal_view_max_scroll_top(view, mut host)!
		if view.scroll_top < maximum {
			view.scroll_top = min_f32(view.scroll_top + terminal.bounds.line_height, maximum)
		}
		return
	}
	terminal_effect(view, TerminalCall{ kind: .scroll_line_down }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_scroll_page_up(mut view TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	if view.scroll_top == 0 {
		terminal_effect(view, TerminalCall{ kind: .scroll_page_up }, mut host)!
	} else {
		terminal := host.read_terminal(&view.terminal)!
		height := terminal.bounds.line_height
		visible_block := u64(view.scroll_top / height)
		viewport := terminal.viewport_lines
		if visible_block >= viewport {
			view.scroll_top = f32(visible_block - viewport) * height
		} else {
			view.scroll_top = 0
			terminal_effect(view, TerminalCall{ kind: .scroll_up_by, count: viewport - visible_block }, mut host)!
		}
	}
	notify(view, mut host)!
}

pub fn terminal_view_scroll_page_down(mut view TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	terminal_effect(view, TerminalCall{ kind: .scroll_page_down }, mut host)!
	terminal := host.read_terminal(&view.terminal)!
	if terminal.display_offset < terminal.viewport_lines {
		view.scroll_top = terminal_view_max_scroll_top(view, mut host)!
	}
	notify(view, mut host)!
}

pub fn terminal_view_scroll_to_top(view &TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	terminal_effect(view, TerminalCall{ kind: .scroll_to_top }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_scroll_to_bottom(mut view TerminalView, mut host Host) ! {
	if propagate_if_alt(view, mut host)! { return }
	terminal_effect(view, TerminalCall{ kind: .scroll_to_bottom }, mut host)!
	if view.block_below_cursor.len > 0 {
		view.scroll_top = terminal_view_max_scroll_top(view, mut host)!
	}
	notify(view, mut host)!
}

pub fn terminal_view_toggle_vi_mode(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .toggle_vi_mode }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_set_block_below_cursor(mut view TerminalView, block BlockProperties, mut host Host) ! {
	view.block_below_cursor = [new_block(block)]
	terminal_view_scroll_to_bottom(mut view, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_clear_block_below_cursor(mut view TerminalView, mut host Host) ! {
	view.block_below_cursor.clear()
	view.scroll_top = 0
	notify(view, mut host)!
}

pub fn set_future_scroll(scroll &ScrollHandle, offset ?u64) {
	mut core := scroll.cell.get()
	lock core.state {
		core.state.future_display_offset = offset
	}
}

fn take_future_scroll(scroll &ScrollHandle) ?u64 {
	mut core := scroll.cell.get()
	lock core.state {
		value := core.state.future_display_offset
		core.state.future_display_offset = none
		return value
	}
}

fn update_scroll(view &TerminalView, mut host Host) ! {
	if view.scroll_handle.len > 0 {
		host_effect(HostCall{
			kind:    .scroll_handle_update
			handles: [
				clone_native(&view.scroll_handle[0].native),
				clone_native(&view.terminal),
			]
		}, mut host)!
	}
}

fn max_f32(a f32, b f32) f32 { return if a > b { a } else { b } }

fn min_f32(a f32, b f32) f32 { return if a < b { a } else { b } }
