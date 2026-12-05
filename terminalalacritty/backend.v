// SPDX-License-Identifier: GPL-3.0-or-later
module terminalalacritty

import sync.arc

pub fn process_id_from_unix_pty(pty &Pty) ProcessIdGetter {
	return ProcessIdGetter{ descriptor: pty.raw_fd, child_id: pty.child_id }
}

pub fn process_id_from_windows_pty(pty &Pty, api &NativeApi) ProcessIdGetter {
	pid := pty.watcher_pid or { api.process_id(pty.watcher_handle) }
	// The native API contract returns the live child's nonzero process ID.
	assert pid != 0
	return ProcessIdGetter{ descriptor: i32(pty.watcher_handle), child_id: pid }
}

pub fn (sender &PtySender) notify(input []u8) { sender.api.notify_input(&sender.notifier, input) }

pub fn (sender &PtySender) resize(bounds TerminalBounds) {
	sender.api.send_message(&sender.notifier, PtyMessage{ kind: .resize, window_size: window_size_from_terminal_bounds(bounds) }) or {
		sender.api.log_error('failed to resize alacritty pty: ${err.msg()}')
	}
}

pub fn (sender &PtySender) shutdown() {
	sender.api.send_message(&sender.notifier, PtyMessage{ kind: .shutdown }) or {
		sender.api.log_debug('failed to shut down alacritty pty loop: ${err.msg()}')
	}
}

fn float_dimension(value f32) u16 {
	if value != value || value <= 0 { return 0 }
	if value >= 65535 { return 65535 }
	return u16(value)
}

pub fn window_size_from_terminal_bounds(bounds TerminalBounds) WindowSize {
	return WindowSize{ num_lines: u16(bounds.line_count), num_cols: u16(bounds.column_count), cell_width: float_dimension(bounds.cell_width), cell_height: float_dimension(bounds.line_height) }
}

pub fn display_only_term_config(scrolling_history u64, cursor_shape SettingsCursorShape, api &NativeApi) TermConfig {
	mut config := api.config_defaults()
	config.scrolling_history = scrolling_history
	config.default_cursor_style = alacritty_cursor_style(cursor_shape)
	config.semantic_escape_chars = api.semantic_escape_chars() + '─'
	config.osc52 = .disabled
	return config
}

pub fn pty_term_config(scrolling_history u64, cursor_shape SettingsCursorShape, api &NativeApi) TermConfig {
	mut config := api.config_defaults()
	config.scrolling_history = scrolling_history
	config.default_cursor_style = alacritty_cursor_style(cursor_shape)
	config.semantic_escape_chars = api.semantic_escape_chars() + '─'
	return config
}

pub fn set_default_cursor_style(mut config TermConfig, shape SettingsCursorShape) {
	config.default_cursor_style = alacritty_cursor_style(shape)
}

pub fn apply_config(term &TermLock, config &TermConfig, api &NativeApi) {
	state := term.state.get()
	lock state.value {
		api.set_options(mut state.value, config.clone())
	}
}

pub fn current_child_signal_mask(api &NativeApi) !NativeHandle { return api.signal_mask()! }

pub fn pty_options(shell []Shell, working_directory ?string, environment []EnvironmentVariable, child_signal_mask []NativeHandle, escape_args bool) PtyOptions {
	assert shell.len <= 1 && child_signal_mask.len <= 1
	mut env := map[string]string{}
	for variable in environment { env[variable.key.clone()] = variable.value.clone() }
	return PtyOptions{ shell: shell, working_directory: working_directory, drain_on_exit: true, env: env, child_signal_mask: child_signal_mask, escape_args: escape_args }
}

pub fn open_pty(options &PtyOptions, bounds TerminalBounds, window_id u64, api &NativeApi) !Pty {
	return api.open_pty(options, window_size_from_terminal_bounds(bounds), window_id)!
}

pub fn new_term(config &TermConfig, bounds TerminalBounds, events_tx EventSender, alternate_scroll AlternateScroll, generation u64, api &NativeApi) TermLock {
	mut term := api.term_new(config.clone(), bounds, ZedListener{ sender: events_tx, generation: generation })
	if alternate_scroll == .off { api.unset_alternate_scroll(mut term) }
	return TermLock{ state: arc.new(TermState{ value: term }) }
}

pub fn spawn_event_loop(term TermLock, events_tx EventSender, pty Pty, drain_on_exit bool, api NativeApi) !PtySender {
	event_loop := api.new_event_loop(term, ZedListener{ sender: events_tx, generation: 0 }, pty, drain_on_exit, false) or { return error('failed to create event loop: ${err.msg()}') }
	notifier := api.event_loop_channel(&event_loop)
	api.event_loop_spawn(event_loop)
	return PtySender{ notifier: notifier, api: api }
}

pub fn resize(mut term Term, bounds TerminalBounds, api &NativeApi) { api.resize(mut term, bounds) }

pub fn display_offset(term &Term) u64 { return term.grid.display_offset }

pub fn history_size(term &Term) u64 { return term.history_size }

pub fn cursor_line(term &Term) int { return term.grid.cursor.line }

pub fn cursor_blinking(term &Term) bool { return term.cursor_style.blinking }

/// A color set by the running program (OSC 4/10/11), if any.
pub fn palette_color(term &Term, index int) ?Rgb { return term.colors[index] or { none } }

pub fn renderable_cells['a](term &'a Term) RenderableCells['a] { return new_renderable_cells(term) }

pub fn new_output_parser(api NativeApi) OutputParser {
	return OutputParser{ native: api.parser_new(), api: api }
}

pub fn (mut parser OutputParser) advance(mut term Term, bytes &[]u8) {
	parser.api.parser_advance(&parser.native, mut term, bytes)
}

pub fn scroll_display(mut term Term, scroll Scroll, api &NativeApi) {
	api.scroll_display(mut term, scroll.to_alacritty())
}

pub fn set_selection(mut term Term, selection &[]Selection, api &NativeApi) {
	assert selection.len <= 1
	term.selection = if selection.len == 1 {
		[selection[0].to_alacritty(api)]
	} else {
		[]AlacSelection{}
	}
}

pub fn update_selection(mut term Term, point Point, side SelectionSide, api &NativeApi) bool {
	if term.selection.len == 0 { return false }
	mut selection := term.selection.pop()
	api.selection_update(mut selection, point.to_alacritty(), side.to_alacritty())
	term.selection = [selection]
	return true
}

pub fn selection_text(term &Term, api &NativeApi) ?string { return api.selection_text(term) }

pub fn scroll_to_point(mut term Term, point Point, api &NativeApi) {
	api.scroll_to_point(mut term, point.to_alacritty())
}

pub fn vi_goto_point(mut term Term, point Point, api &NativeApi) {
	api.vi_goto_point(mut term, point.to_alacritty())
}

pub fn toggle_vi_mode(mut term Term, api &NativeApi) { api.toggle_vi_mode(mut term) }

pub fn vi_motion(mut term Term, motion ViMotion, api &NativeApi) {
	api.vi_motion(mut term, motion.to_alacritty())
}

pub fn alacritty_cursor_style(shape SettingsCursorShape) CursorStyle {
	return CursorStyle{ shape: alacritty_cursor_shape(shape), blinking: false }
}

pub fn alacritty_cursor_shape(shape SettingsCursorShape) AlacCursorShape {
	return match shape {
		.block { .block }
		.underline { .underline }
		.bar { .beam }
		.hollow { .hollow_block }
	}
}

/// Note: this is supposed to be for the back buffer's length,
/// but we exclusively use it to resize the terminal, which does not
/// use this method. We still have to implement it for the trait though,
/// hence, this comment.
pub fn (bounds &TerminalBounds) total_lines() u64 { return bounds.screen_lines() }

pub fn (bounds &TerminalBounds) screen_lines() u64 { return bounds.line_count }

pub fn (bounds &TerminalBounds) columns() u64 { return bounds.column_count }

pub fn (formatter &SizeFormat) format(bounds TerminalBounds) string {
	return formatter.native.format(window_size_from_terminal_bounds(bounds))
}

pub fn event_from_alacritty(event AlacEvent) TerminalBackendEvent {
	match event.kind {
		.mouse_cursor_dirty, .reset_title, .cursor_blinking_change, .wakeup, .bell, .exit {
			return TerminalBackendEvent{ kind: event.kind }
		}
		.title, .clipboard_store, .pty_write {
			return TerminalBackendEvent{ kind: event.kind, text: event.text }
		}
		.clipboard_load {
			return TerminalBackendEvent{ kind: .clipboard_load, clipboard_format: event.clipboard_format }
		}
		.color_request {
			return TerminalBackendEvent{ kind: .color_request, index: event.index, color_format: event.color_format }
		}
		.text_area_size_request {
			assert event.size_format.len == 1
			return size_request_event(event.size_format)
		}
		.child_exit { return TerminalBackendEvent{ kind: .child_exit, status: event.status } }
	}
}

pub fn (listener &ZedListener) send_event(event AlacEvent) {
	listener.sender.send(PtyEvent{ event: event_from_alacritty(event), generation: listener.generation }) or {}
}

fn size_request_event(formats []AlacSizeFormat) TerminalBackendEvent {
	return TerminalBackendEvent{ kind: .text_area_size_request, size_format: [arc.new(SizeFormat{ native: formats[0] })] }
}
