module main

import modules.terminal.terminalcore as tc

struct Mock {
mut:
	next_id       u64 = 10
	active        map[u64]tc.NativeKind
	releases      map[u64]int
	host_releases int
	writes        [][]u8
	effects       []string
	emitted       []tc.Event
	output        string
	clipboard     string
	primary       string
	cwd           string         = '/work/current'
	argv          []string       = ['node', '/usr/lib/tool-cli/bin/index.js']
	metrics       tc.TermMetrics = tc.TermMetrics{ total_lines: 110, screen_lines: 10, used_lines: 8, history_size: 100, cursor_line: 4, display_offset: 0 }
	content       tc.Content
	hyperlink     ?tc.HyperlinkMatch
	selected      ?string
	clock         u64
	pty_events    []tc.PtyEvent
	pipe_reads    map[u64][][]u8
	cancelled     map[u64]bool
	status        ?tc.ExitStatus
	status_ready  bool
	fail_spawn    bool
}

__global (
	mock Mock
	jobs []tc.BackgroundTask
)

fn allocate(kind tc.NativeKind) u64 {
	mock.next_id++
	mock.active[mock.next_id] = kind
	return mock.next_id
}

fn release_runtime(_ u64) { mock.host_releases++ }

fn schedule(_ u64, work tc.BackgroundTask) { jobs << work }

fn call(_ u64, r &tc.NativeRequest) !tc.NativeReply {
	match r.op {
		.release_resource {
			assert r.id in mock.active
			mock.releases[r.id] = mock.releases[r.id] + 1
			assert mock.releases[r.id] == 1
			mock.active.delete(r.id)
		}
		.new_events { return tc.NativeReply{ id: allocate(.receiver) } }
		.new_term {
			mock.content = tc.Content{ terminal_bounds: r.bounds }
			return tc.NativeReply{ id: allocate(.term) }
		}
		.new_parser { return tc.NativeReply{ id: allocate(.parser) } }
		.lock_term { return tc.NativeReply{ id: allocate(.term_guard) } }
		.term_metrics { return tc.NativeReply{ metrics: mock.metrics } }
		.make_content {
			mut content := r.previous.clone()
			content.total_lines = mock.metrics.total_lines
			content.display_offset = mock.metrics.display_offset
			content.screen_lines = mock.metrics.screen_lines
			return tc.NativeReply{ content: content }
		}
		.content_text { return tc.NativeReply{ text: mock.output.clone() } }
		.last_non_empty_lines {
			return tc.NativeReply{ strings: mock.output.split('\n').filter(it.len > 0) }
		}
		.parse_output { mock.output += r.bytes.bytestr() }
		.append_text_to_term { mock.output += r.strings.join('\r\n') }
		.clear_saved_screen {
			mock.output = ''
			mock.effects << 'clear'
		}
		.cursor_blinking { return tc.NativeReply{ boolean: true } }
		.palette_color { return tc.NativeReply{} }
		.capture_signal_mask { return tc.NativeReply{ value: 77 } }
		.shell_kind {
			return tc.NativeReply{
				shell_kind: if r.boolean {
					.powershell
				} else {
					.posix
				}
			}
		}
		.system_shell { return tc.NativeReply{ text: '/bin/sh' } }
		.windows_system_shell { return tc.NativeReply{ text: 'powershell.exe' } }
		.clear_screen_command { return tc.NativeReply{ text: 'clear' } }
		.open_pty {
			if mock.fail_spawn { return error('mock spawn failure') }
			assert 'SHLVL' !in r.env
			assert r.env['TERM_PROGRAM'] == 'zed'
			return tc.NativeReply{ id: allocate(.pty_sender) }
		}
		.new_process_info { return tc.NativeReply{ id: allocate(.process_info) } }
		.current_process {
			return tc.NativeReply{ process: tc.ProcessInfo{ pid: 42, cwd: mock.cwd.clone(), name: 'node', argv: mock.argv.clone() } }
		}
		.pid { return tc.NativeReply{ ready: true, number: 42 } }
		.pty_write { mock.writes << r.bytes.clone() }
		.pty_shutdown { mock.effects << 'shutdown' }
		.terminate_child_process { mock.effects << 'terminate' }
		.kill_child_process {
			assert r.id in mock.active
			mock.effects << 'kill_child'
		}
		.kill_current_process { mock.effects << 'kill_current' }
		.kill_subprocess {
			assert r.id in mock.active
			mock.effects << 'kill_subprocess'
		}
		.close_child { mock.effects << 'close_child' }
		.new_task_token { return tc.NativeReply{ id: allocate(.task) } }
		.cancel_task { mock.cancelled[r.id] = true }
		.task_cancelled { return tc.NativeReply{ boolean: mock.cancelled[r.id] } }
		.spawn_subprocess {
			child := allocate(.subprocess)
			out := allocate(.pipe)
			err := allocate(.pipe)
			mock.pipe_reads[out] = ['out\n'.bytes(), []u8{}]
			mock.pipe_reads[err] = ['err\r'.bytes(), '\n'.bytes(), []u8{}]
			return tc.NativeReply{ id: child, second_id: out, third_id: err }
		}
		.read_pipe {
			mut chunks := mock.pipe_reads[r.id].clone()
			if chunks.len == 0 { return tc.NativeReply{ ready: false } }
			bytes := chunks.pop_left()
			mock.pipe_reads[r.id] = chunks
			return tc.NativeReply{ ready: true, bytes: bytes }
		}
		.try_child_status {
			return tc.NativeReply{ ready: mock.status_ready, exit_status: mock.status }
		}
		.send_pty_event { mock.pty_events << r.pty_event.clone() }
		.now_ms {
			mock.clock++
			return tc.NativeReply{ value: mock.clock }
		}
		.poll_event {
			if mock.pty_events.len > 0 {
				return tc.NativeReply{ event: mock.pty_events.pop_left() }
			}
		}
		.clipboard_read { return tc.NativeReply{ optional_text: mock.clipboard.clone() } }
		.clipboard_write { mock.clipboard = r.text.clone() }
		.primary_read { return tc.NativeReply{ ready: true, optional_text: mock.primary.clone() } }
		.primary_write { mock.primary = r.text.clone() }
		.selection_text { return tc.NativeReply{ optional_text: mock.selected } }
		.emit { mock.emitted << r.event.clone() }
		.format_clipboard { return tc.NativeReply{ text: 'clipboard:' + r.text } }
		.format_color { return tc.NativeReply{ text: 'color:${r.rgb.r},${r.rgb.g},${r.rgb.b}' } }
		.format_bounds { return tc.NativeReply{ text: 'bounds:${r.bounds.num_columns()}' } }
		.find_from_terminal_point { return tc.NativeReply{ hyperlink: mock.hyperlink } }
		.to_esc_str {
			if r.keystroke.key == 'enter' { return tc.NativeReply{ optional_text: '\r' } }
		}
		.full_content_range {
			return tc.NativeReply{ range: tc.Range.new(tc.Point.new(-100, 0), tc.Point.new(9, 9)) }
		}
		.update_selection { return tc.NativeReply{ boolean: true } }
		.renderable_cells {
			return tc.NativeReply{ cells: [tc.IndexedCell{ point: tc.Point.new(0, 0), cell: tc.Cell{ character: `A` } }] }
		}
		.search_matches {
			return tc.NativeReply{ ranges: [tc.Range.new(tc.Point.new(1, 1), tc.Point.new(1, 4))] }
		}
		.open_url { mock.effects << 'open:' + r.text }
		.resolve_windows_path { return tc.NativeReply{ text: r.text.clone() } }
		else {}
	}
	return tc.NativeReply{}
}

fn host() tc.Host {
	callbacks := unsafe { tc.static_host_callbacks(call, schedule, release_runtime) }
	return tc.new_host(1, callbacks)
}

fn options() tc.BuildOptions {
	return tc.BuildOptions{
		version:           '1.0'.to_owned()
		env:               {
			'SHLVL': '7'
		}
		shell:             tc.Shell{ kind: .program, program: 'sh' }
		working_directory: '/initial'
	}
}

fn pty(mode tc.TerminalMode) !tc.Terminal {
	build := tc.TerminalBuilder.new(host(), mode, options())
	builder := build.run()!
	return builder.subscribe()
}

fn display() !tc.Terminal {
	builder := tc.TerminalBuilder.new_display_only(host(), options())!
	return builder.subscribe()
}

fn run_jobs(now u64) {
	count := jobs.len
	for _ in 0 .. count {
		mut job := jobs.pop_left()
		ready := job.poll(now) or { panic(err) }
		if !ready { jobs << job } else { drop_owned(job) }
	}
}

fn pure_checks() {
	input := '\x1b[31mred\x1b[44mblue-bg\x1b[0mplain'.bytes()
	parsed := tc.parse_ansi_text(&input)
	assert parsed.text == 'redblue-bgplain'
	assert parsed.foreground_spans.len == 3
	assert parsed.foreground_spans[0].start == 0 && parsed.foreground_spans[0].end == 0
	assert parsed.foreground_spans[1].end == 10
	plain := 'progress 10%\rprogress 100%\n\x1b]0;title\x07café'.bytes()
	assert tc.strip_ansi_text(&plain) == 'progress 100%\ncafé'
	mut carry := tc.LfState{}
	first := 'a\r'.bytes()
	second := '\nb\n'.bytes()
	assert tc.convert_lf_to_crlf(&first, mut carry) == first
	assert tc.convert_lf_to_crlf(&second, mut carry) == '\nb\r\n'.bytes()
	unicode_name := '\u00a0NODE.EXE\u3000'
	assert (tc.normalize_path_command_name(&unicode_name) or { panic('missing expected value') }) == 'node'
	invalid := 'K'
	assert tc.normalize_path_command_name(&invalid) == none
	command_args := ['node', '--inspect', '/opt/my-tool-cli/bin/index.js']
	assert (tc.foreground_process_command_from_argv(&command_args) or { panic('missing expected value') }) == 'my-tool'
	assert tc.scrollback_position(200, 2147483640) == 2147483647
	assert tc.scrollback_position(-10, 3) == -7
	bounds := tc.TerminalBounds.new(19.2, 8.5, tc.Bounds{ width: 85, height: 192 })
	assert bounds.num_lines() == 10 && bounds.num_columns() == 10
	assert tc.content_index_for_mouse(tc.PixelPoint{ x: -50, y: 999 }, &bounds) == 90
	r, g, b := tc.rgb_for_index(231)
	assert r == 5 && g == 5 && b == 5
	theme := tc.Theme{}
	gray := tc.get_color_at_index(232, &theme)
	assert gray.s == 0
	for kind in [tc.ShellKind.posix, .powershell, .pwsh, .cmd, .nushell, .fish] {
		marker := tc.init_command_startup_marker(53)
		command := tc.init_command_startup_marker_command(kind, 53)
		assert !command.contains(marker)
	}
}

fn check_mouse_reports(mut terminal tc.Terminal) {
	terminal.last_content.terminal_bounds = tc.TerminalBounds.default()
	terminal.last_content.mode = tc.mode_mouse_motion.bitor(tc.mode_sgr_mouse)
	before := mock.writes.len
	position := tc.PixelPoint{x: 11, y: 6}
	context := tc.UiContext{}
	terminal.mouse_down(tc.MouseEvent{position: position}, .report_to_terminal, &context)
	terminal.mouse_move(tc.MouseEvent{position: position, pressed_button: .left}, .report_to_terminal, &context)
	terminal.mouse_up(tc.MouseEvent{position: position}, .report_to_terminal, &context)
	terminal.scroll_wheel(tc.ScrollEvent{position: position, touch_phase: .moved, delta_y: -2, delta_is_lines: true}, 3, .report_to_terminal)
	assert mock.writes.len == before + 5
	for i, expected in ['0;3;2M', '32;3;2M', '0;3;2m', '65;3;2M', '65;3;2M'] {
		assert mock.writes[before + i] == ('\x1b[<' + expected).bytes()
	}
	terminal.last_content.mode = tc.mode_alt_screen.bitor(tc.mode_alternate_scroll)
	terminal.scroll_wheel(tc.ScrollEvent{touch_phase: .moved, delta_y: 1, delta_is_lines: true}, 2, .report_to_terminal)
	assert mock.writes.len == before + 6
	assert mock.writes.last() == '\x1bOA\x1bOA'.bytes()
}

fn handshake_and_history() ! {
	mut terminal := pty(tc.TerminalMode.interactive())!
	check_mouse_reports(mut terminal)
	terminal.last_content.mode = tc.mode_none
	mut waiter := terminal.start_init_command_startup_handshake()
	assert !waiter.poll().ready
	marker := terminal.init_command_startup_marker or { panic('missing marker') }
	mock.output = 'prefix\n' + marker
	terminal.detect_init_command_startup_marker()
	assert waiter.poll().ready
	assert terminal.init_command_startup_marker == none
	writes_before := mock.writes.len
	assert terminal.write_init_command_after_startup('echo ready\r'.bytes())
	assert mock.writes.len == writes_before + 1
	assert !terminal.keyboard_input_sent
	terminal.record_cwd_change('/next')
	assert (terminal.cwd_at_line(3, 100) or { panic('missing expected value') }) == '/work/current'
	assert (terminal.cwd_at_line(4, 100) or { panic('missing expected value') }) == '/next'
	assert (terminal.cwd_at_line(3, 10000) or { panic('missing expected value') }) == mock.cwd
	terminal.input('x'.bytes())
	assert !terminal.write_init_command_after_startup('must-not-run'.bytes())
	assert (terminal.pid() or { panic('missing expected value') }) == 42
	assert (terminal.foreground_process_command_name() or { panic('missing expected value') }) == 'tool'
	terminal.is_remote_terminal = true
	assert terminal.working_directory() == none
	history_len := terminal.cwd_history.len
	terminal.record_cwd_change('/remote-ignored')
	assert terminal.cwd_history.len == history_len
	assert terminal.cwd_at_line(3, 100) == none
}

fn handshake_cancel_and_timeout() ! {
	{
		mut terminal := pty(tc.TerminalMode.interactive())!
		mut waiter := terminal.start_init_command_startup_handshake()
		terminal.input('keyboard'.bytes())
		assert waiter.poll().ready
		assert terminal.init_command_startup_marker == none
		assert !terminal.write_init_command_after_startup('ignored'.bytes())
	}
	{
		mut terminal := pty(tc.TerminalMode.interactive())!
		mut waiter := terminal.start_init_command_startup_handshake()
		assert !waiter.poll().ready
		before := mock.writes.len
		assert terminal.write_init_command_after_startup('timeout-command'.bytes())
		assert waiter.poll().ready
		assert terminal.init_command_startup_marker == none
		assert mock.writes.len == before + 1
	}
}

fn exit_and_release() ! {
	context := tc.UiContext{}
	mut failed := pty(tc.TerminalMode.interactive())!
	mut startup := failed.start_init_command_startup_handshake()
	assert !startup.poll().ready
	before := mock.emitted.len
	before_writes := mock.writes.len
	failed.register_task_finished(tc.ExitStatus{ code: 127 }, &context)
	assert mock.emitted.len == before
	assert startup.poll().ready
	assert !failed.write_init_command_after_startup('late-command'.bytes())
	assert mock.writes.len == before_writes
	failed.input('exit\r'.bytes())
	failed.register_task_finished(tc.ExitStatus{ code: 1 }, &context)
	assert mock.emitted[mock.emitted.len - 1].kind == .close_terminal
	mut terminal := pty(tc.TerminalMode.task(tc.SpawnInTerminal{ label: 'job', full_label: 'job\nlabel', command_label: 'do\nwork', show_summary: true, show_command: true, hide: .on_success }))!
	mut waiter := terminal.wait_for_completed_task()
	assert !waiter.poll().ready
	terminal.register_task_finished(tc.ExitStatus{ code: 0 }, &context)
	completion := waiter.poll()
	assert completion.ready
	assert (completion.status or { panic('missing exit') }).code == ?int(0)
	assert mock.output.contains('⏵ Task `job\rlabel` finished successfully')
	summary := mock.output.clone()
	terminal.register_task_finished(tc.ExitStatus{ code: 0 }, &context)
	assert mock.output == summary
	output_bytes := 'output'.bytes()
	terminal.write_output(&output_bytes)
	effects := mock.effects.len
	terminal.release_pty_resources()
	terminal.release_pty_resources()
	assert !terminal.has_active_pty_resources() && terminal.output_parser == none
	assert mock.effects[effects..] == ['shutdown', 'terminate']
	assert jobs.len > 0
	run_jobs(0)
	assert mock.effects[effects..] == ['shutdown', 'terminate']
	mut retained := terminal.term.clone()
	weak := retained.downgrade()
	snapshot := terminal.last_content_view()
	terminal.drop()
	assert snapshot.terminal_bounds.num_columns() > 0
	assert native_alive(&weak)
	assert retained.strong_count() == 1
	retained.drop()
	assert !native_alive(&weak)
	run_jobs(100000)
	assert mock.effects[mock.effects.len - 1] == 'kill_child'
}

fn display_and_gestures() ! {
	mut terminal := display()!
	context := tc.UiContext{ modifiers: tc.Modifiers{ control: true }, now_ms: 200, settings: tc.Settings{ copy_on_select: true } }
	old_bytes := 'old\n'.bytes()
	terminal.write_output(&old_bytes)
	terminal.scroll_line_up()
	new_bytes := 'new\n'.bytes()
	terminal.replace_display_output(&new_bytes)!
	assert terminal.events.len == 0
	assert terminal.with_renderable_cells[int](fn (cells []tc.IndexedCell) int { return cells.len }) == 1
	assert terminal.output_generation == 1
	generation := terminal.output_generation
	count := mock.emitted.len
	terminal.process_pty_event(tc.PtyEvent{ generation: generation - 1, event: tc.BackendEvent{ kind: .bell } }, &context)
	assert mock.emitted.len == count
	terminal.process_pty_event(tc.PtyEvent{ generation: generation, event: tc.BackendEvent{ kind: .bell } }, &context)
	assert mock.emitted.len == count + 1
	terminal.mouse_down(tc.MouseEvent{ position: tc.PixelPoint{ x: 20, y: 20 }, click_count: 1 }, .local_selection, &context)
	terminal.mouse_drag(tc.MouseEvent{ position: tc.PixelPoint{ x: 21, y: 20 } }, tc.Bounds{ width: 100, height: 100 }, .local_selection, &context)
	assert !terminal.selection_started()
	terminal.mouse_drag(tc.MouseEvent{ position: tc.PixelPoint{ x: 24, y: 20 } }, tc.Bounds{ width: 100, height: 100 }, .local_selection, &context)
	assert terminal.selection_started()
	terminal.mouse_up(tc.MouseEvent{ position: tc.PixelPoint{ x: 24, y: 20 } }, .local_selection, &context)
	assert !terminal.selection_started()
	terminal.last_content.mode = tc.mode_mouse
	terminal.events.clear()
	mock.hyperlink = tc.HyperlinkMatch{ text: 'https://example.test', is_url: true, range: tc.Range.new(tc.Point.new(0, 0), tc.Point.new(0, 10)) }
	link_context := tc.UiContext{ settings: tc.Settings{ open_links_in_mouse_mode: true } }
	ctrl := tc.Modifiers{ control: true }
	writes := mock.writes.len
	terminal.mouse_down(tc.MouseEvent{ position: tc.PixelPoint{ x: 5, y: 1 }, modifiers: ctrl, click_count: 1 }, .report_to_terminal, &link_context)
	terminal.mouse_move(tc.MouseEvent{ position: tc.PixelPoint{ x: 6, y: 1 }, modifiers: ctrl, pressed_button: .left }, .report_to_terminal, &link_context)
	terminal.mouse_up(tc.MouseEvent{ position: tc.PixelPoint{ x: 6, y: 1 }, modifiers: ctrl }, .report_to_terminal, &link_context)
	assert mock.writes.len == writes
	assert terminal.events[terminal.events.len - 1].kind == .process_hyperlink
	terminal.sync(.local_selection, &context)
	assert mock.emitted.any(it.kind == .open)
	formatter := unsafe { tc.adopt_formatter(allocate(.formatter), terminal.host.clone()) }
	weak_formatter := formatter.downgrade()
	mock.clipboard = 'formatter-text'
	terminal.process_event(tc.BackendEvent{ kind: .clipboard_load, formatter: formatter }, &context)
	assert !native_alive(&weak_formatter)
	terminal.last_content.mode = tc.mode_bracketed_paste
	paste_text := 'x\x1by\n'
	terminal.paste(&paste_text)
}

fn subprocess_checks() ! {
	opts := tc.BuildOptions{ ...options(), headless: tc.HeadlessTerminal{ enabled: true } }
	build := tc.TerminalBuilder.new(host(), tc.TerminalMode.task(tc.SpawnInTerminal{}), opts)
	builder := build.run()!
	mut terminal := builder.subscribe()
	assert !terminal.is_pty() && terminal.subprocess != none
	terminal.kill_active_task()
	assert mock.effects[mock.effects.len - 1] == 'kill_subprocess'
	mock.output = ''
	mock.status_ready = false
	run_jobs(0)
	run_jobs(1)
	run_jobs(2)
	assert mock.output.contains('out\r\n')
	assert mock.output.contains('err\r\n')
	assert jobs.len > 0
	mock.status_ready = true
	mock.status = tc.ExitStatus{ code: 9 }
	run_jobs(30)
	assert jobs.len == 0
	terminal.poll_event_loop(&tc.UiContext{})!
	task := terminal.task() or { panic('missing task') }
	assert task.status.kind == .completed && !task.status.success
	terminal.drop()
}

fn main() {
	mock = Mock{}
	pure_checks()
	completion_checks()
	construction_error_checks()
	handshake_and_history() or { panic(err) }
	handshake_cancel_and_timeout() or { panic(err) }
	run_jobs(100000)
	exit_and_release() or { panic(err) }
	run_jobs(100000)
	display_and_gestures() or { panic(err) }
	run_jobs(100000)
	subprocess_checks() or { panic(err) }
	run_jobs(100000)
	assert jobs.len == 0
	assert mock.active.len == 0, '${mock.active}'
	assert mock.host_releases == 8, '${mock.host_releases}'
	println('terminalcore: ANSI, Unicode commands, bounds, handshakes, CWD history, exits, resource release, gestures and subprocess checks passed')
}

fn native_alive(weak &tc.WeakNativeHandle) bool {
	if owner := weak.upgrade() { return owner.strong_count() > 0 }
	return false
}

fn completion_checks() {
	mut sender, receiver := tc.completion_channel()
	mut second_sender := sender.clone()
	assert !receiver.poll().ready
	sender.drop()
	assert !receiver.poll().ready
	assert second_sender.try_send(tc.ExitStatus{ code: 3 })
	assert !second_sender.try_send(tc.ExitStatus{ code: 4 })
	first := receiver.poll()
	assert first.ready && (first.status or { panic('missing queued status') }).code == ?int(3)
	assert second_sender.try_send(tc.ExitStatus{ code: 4 })
	second := receiver.poll()
	assert second.ready && (second.status or { panic('missing second status') }).code == ?int(4)
	assert !receiver.poll().ready
	second_sender.drop()
	closed := receiver.poll()
	assert closed.ready && closed.status == none
	other_sender, mut other_receiver := tc.completion_channel()
	other_receiver.drop()
	assert !other_sender.try_send(none)
}

fn construction_error_checks() {
	active_before := mock.active.len
	mock.fail_spawn = true
	work := tc.TerminalBuilder.new(host(), tc.TerminalMode.interactive(), options())
	if builder := work.run() {
		drop_owned(builder)
		panic('spawn failure was not propagated')
	}
	mock.fail_spawn = false
	assert mock.active.len == active_before
}
