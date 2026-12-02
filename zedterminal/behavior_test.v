// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -gc none -enable-globals
module zedterminal

__global (
	test_write_mode int
	test_writes int
	test_completion_sent int
	test_release_count int
	test_emit_count int
	test_shutdown_count int
	test_notify_count int
	test_handle_id u64
)

fn fixture_release(_ u64) { test_release_count++ }
fn fixture_native(call NativeCall) !NativeReply {
	match call.kind {
		.create_event_channel, .create_completion_channel {
			test_handle_id += 2
			return NativeReply{handles: [native_handle(test_handle_id-1, fixture_release), native_handle(test_handle_id, fixture_release)]}
		}
		.new_term, .new_regexes, .new_output_parser, .begin_subscription, .capture_signal_mask {
			test_handle_id++
			return NativeReply{handles: [native_handle(test_handle_id, fixture_release)]}
		}
		.new_marker_id { return NativeReply{id: 77} }
		.format_exit_status { return NativeReply{text: 'exit status: 0'} }
		.pty_write {
			test_writes++
			text := call.bytes.bytestr()
			if test_write_mode == 1 { assert text == '\x1b[200~ab[31mcd\x1b[201~' }
			if test_write_mode == 2 { assert text == 'a\rb\rc\rd' }
			if test_write_mode == 3 { assert !text.contains('__zed_init_command_ready_77__'); assert text.ends_with('\r') }
			if test_write_mode == 4 { assert test_completion_sent == 1; assert text == 'key' }
			return NativeReply{}
		}
		.send_completion { test_completion_sent++; return NativeReply{} }
		.emit { test_emit_count++; return NativeReply{} }
		.notify { test_notify_count++; return NativeReply{} }
		.pty_shutdown { test_shutdown_count++; return NativeReply{} }
		.terminate_child_process, .delayed_kill, .lock_term, .unlock_term { return NativeReply{} }
		.cursor_line { return NativeReply{number: 2} }
		.history_size { return NativeReply{number: 10} }
		.process_snapshot { return NativeReply{processes: [ProcessInfo{cwd: '/current', name: 'zsh', argv: ['zsh']}]} }
		.grid_point_and_side {
			return NativeReply{point: Point{line: int(call.position.y / call.bounds.line_height)-call.count, column: int(call.position.x / call.bounds.cell_width)}, side: .left}
		}
		.snapshot { return NativeReply{contents: [Content{cells: [IndexedCell{point: Point{}, cell: Cell{character: `x`}}]}]} }
		.last_non_empty_lines { return NativeReply{strings: ['__zed_init_command_ready_77__']} }
		else { return error('unexpected native test call: ' + call.kind.str()) }
	}
}
fn fixture_host() Host { return Host{call: fixture_native, app_version: 'test'} }
fn make_display() Terminal {
	host := fixture_host()
	builder := new_display_only(.block, false, 100, 1, false, &host) or { panic(err) }
	return builder.terminal
}
fn test_ansi_handler_spans_and_carriage_returns() {
	mut styled := StyledAnsiTextHandler{}
	styled.terminal_attribute(AnsiEvent{kind: .foreground, color: Color{kind: .named, index: 1}})
	for c in 'red'.runes() { styled.input(c) }
	styled.terminal_attribute(AnsiEvent{kind: .background, color: Color{kind: .named, index: 4}})
	for c in 'blue-bg'.runes() { styled.input(c) }
	styled.terminal_attribute(AnsiEvent{kind: .reset})
	for c in 'plain'.runes() { styled.input(c) }
	parsed := finish_styled(styled)
	assert parsed.text == 'redblue-bgplain'
	assert parsed.foreground_spans.len == 3
	assert parsed.foreground_spans[0].start == 0 && parsed.foreground_spans[0].end == 0
	assert parsed.foreground_spans[1].end == 10
	assert parsed.background_spans[0].end == 3
	assert parsed.background_spans[2].start == 10
	mut plain := PlainAnsiTextHandler{}
	for c in '10%'.runes() { plain.input(c) }
	plain.carriage_return()
	for c in '100%'.runes() { plain.input(c) }
	plain.linefeed()
	plain.put_tab(2)
	assert plain.text == '100%\n\t\t'
}
fn test_line_ending_conversion_preserves_state_across_pipe_chunks() {
	mut previous := false
	a := 'a\r'.bytes()
	b := '\nb\nc\r'.bytes()
	c := '\n'.bytes()
	assert convert_lf_to_crlf(&a, mut previous) == a
	assert previous
	assert convert_lf_to_crlf(&b, mut previous).bytestr() == '\nb\r\nc\r'
	assert previous
	assert convert_lf_to_crlf(&c, mut previous).bytestr() == '\n'
	assert !previous
}
fn test_paste_modes_and_handshake_order() {
	test_writes = 0
	test_completion_sent = 0
	test_shutdown_count = 0
	mut t := make_display()
	t.terminal_type = .pty
	t.pty_resources << native_handle(1001, fixture_release)
	t.process_info << native_handle(1002, fixture_release)
	t.content.mode = bracketed_paste
	test_write_mode = 1
	text := 'ab\x1b[31mcd'
	t.paste(&text) or { panic(err) }
	t.content.mode = empty_modes()
	test_write_mode = 2
	normal := 'a\r\nb\nc\rd'
	t.paste(&normal) or { panic(err) }
	assert t.pending_cwd_boundary == ?int(12)
	test_write_mode = 3
	waiter := t.start_init_command_startup_handshake() or { panic(err) }
	assert waiter.len == 1
	test_write_mode = 4
	t.input('key'.bytes()) or { panic(err) }
	assert test_completion_sent == 1
	assert t.init_command_startup_marker == none
	assert t.keyboard_input_sent
	assert test_writes == 4
	t.release_pty_resources() or { panic(err) }
	t.release_pty_resources() or { panic(err) }
	assert test_shutdown_count == 1
}
fn test_selection_jitter_and_resize_coalescing() {
	mut t := make_display()
	t.content.terminal_bounds = TerminalBounds{cell_width: 5, line_height: 5, bounds: Bounds{width: 100, height: 40}}
	down := MouseEvent{position: PixelPoint{x: 10, y: 10}, button: .left, click_count: 1}
	t.mouse_down(down, .local_selection) or { panic(err) }
	assert !t.selection_started()
	jitter := MouseEvent{position: PixelPoint{x: 11, y: 11}, button: .left}
	t.mouse_drag(jitter, Bounds{width: 100, height: 40}, .local_selection) or { panic(err) }
	assert !t.selection_started()
	drag := MouseEvent{position: PixelPoint{x: 20, y: 10}, button: .left}
	t.mouse_drag(drag, Bounds{width: 100, height: 40}, .local_selection) or { panic(err) }
	assert t.selection_started()
	t.events.clear()
	t.set_size(TerminalBounds{cell_width: 5, line_height: 5, bounds: Bounds{width: 101, height: 40}})
	assert t.events.len == 0
	t.set_size(TerminalBounds{cell_width: 5, line_height: 5, bounds: Bounds{width: 110, height: 40}})
	t.set_size(TerminalBounds{cell_width: 5, line_height: 5, bounds: Bounds{width: 120, height: 40}})
	assert t.events.len == 1
	assert t.events[0].bounds.width() == 120
}
fn test_cwd_history_and_cap_fallback() {
	mut t := make_display()
	t.terminal_type = .pty
	t.process_info << native_handle(2010, fixture_release)
	t.pending_cwd_boundary = 3
	t.record_cwd_change('/old') or { panic(err) }
	t.pending_cwd_boundary = 15
	t.record_cwd_change('/new') or { panic(err) }
	old := t.cwd_at_line(-5, 10) or { panic(err) }
	newer := t.cwd_at_line(6, 10) or { panic(err) }
	assert old.value == ?string('/old')
	assert newer.value == ?string('/new')
	fallback := t.cwd_at_line(-10, 100) or { panic(err) }
	assert fallback.value == ?string('/current')
	t.is_remote_terminal = true
	remote := t.working_directory() or { panic(err) }
	assert remote.value == none
}
fn share_extra() {
	cell := Cell{extra: [native_handle(10000, fixture_release)]}
	other := cell.clone()
	assert cell.extra[0].core.strong_count() == 2
	assert other.extra[0].id == 10000
}
fn test_cell_clone_shares_native_extra_and_releases_once() {
	test_release_count = 0
	share_extra()
	assert test_release_count == 1
}
fn test_palette_bounds_and_command_names() {
	assert rgb_for_index(16) == Rgb{}
	assert rgb_for_index(231) == Rgb{r: 5, g: 5, b: 5}
	bounds := TerminalBounds{line_height: 7.3, cell_width: 4.2, bounds: Bounds{height: f32(7.3)*f32(11), width: f32(4.2)*f32(17)}}
	assert bounds.num_lines() == 11
	assert bounds.num_columns() == 17
	valid := ' Node.EXE '
	invalid := '/usr/bin/node'
	assert normalize_path_command_name(&valid) == ?string('node')
	assert normalize_path_command_name(&invalid) == none
	args := ['node', '/packages/claude-cli/bin/index.js']
	assert foreground_process_command_from_argv(&args) == ?string('claude')
}

fn count_cells(cells &[]IndexedCell) int { return cells.len }
fn test_render_callback_preserves_return_value() {
	t := make_display()
	count := t.with_renderable_cells[int](count_cells) or { panic(err) }
	assert count == 1
}

fn retain_then_release_terminal() {
	terminal := make_display()
	assert terminal.content.cells.len == 0
}
fn test_custom_terminal_drop_releases_inferred_owned_fields() {
	test_release_count = 0
	retain_then_release_terminal()
	// event sender, event receiver, Alacritty grid and regex set.
	assert test_release_count == 4
}

fn test_backend_debug_retains_rust_variant_spelling() {
	host := fixture_host()
	wakeup := BackendEvent{kind: .wakeup}
	wakeup_text := wakeup.debug_text(&host) or { panic(err) }
	assert wakeup_text == 'Wakeup'
	child := BackendEvent{kind: .child_exit, exit_status: ExitStatus{code: 0}}
	child_text := child.debug_text(&host) or { panic(err) }
	assert child_text == 'ChildExit(exit status: 0)'
	title := BackendEvent{kind: .title, text: 'shell'.clone()}
	copied := title.clone()
	assert title.text == copied.text
	title_text := copied.debug_text(&host) or { panic(err) }
	assert title_text == 'Title(shell)'
}
