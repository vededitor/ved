// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

pub struct BuildOptions implements Owned {
pub:
	working_directory ?string
	template CopyTemplate
	is_remote_terminal bool
	path_windows bool
	activation_script []string
}
pub fn interactive() TerminalMode { return TerminalMode{kind: .interactive} }
pub fn interactive_with_completion(sender NativeHandle) TerminalMode {
	return TerminalMode{kind: .interactive_with_completion, completion_tx: [sender]}
}
pub fn task_mode(spawned_task SpawnInTerminal, host &Host) !TerminalMode {
	channel := two_handles(host.call(NativeCall{kind: .create_completion_channel, count: 1})!)!
	return TerminalMode{kind: .task, completion_tx: [channel[0].clone()], task: [TaskState{completion_rx: channel[1].clone(), spawned_task: spawned_task}]}
}
pub fn new_display_only(cursor_shape CursorShape, alternate bool, history ?int, window_id u64, path_windows bool, host &Host) !TerminalBuilder {
	return new_display_only_with_bounds(cursor_shape, alternate, history, window_id, path_windows, default_bounds(), host)
}
pub fn new_display_only_with_bounds(cursor_shape CursorShape, alternate bool, history ?int, window_id u64, path_windows bool, bounds TerminalBounds, host &Host) !TerminalBuilder {
	normalized := normalize_terminal_bounds(bounds)
	config := Config{scrolling_history: min_int(history or { default_scroll_history_lines }, max_scroll_history_lines), cursor_shape: cursor_shape, display_only: true}
	channel := two_handles(host.call(NativeCall{kind: .create_event_channel})!)!
	term := one_handle(host.call(NativeCall{kind: .new_term, config: config, bounds: normalized, handles: [channel[0].clone()], flag: alternate})!)!
	regexes := one_handle(host.call(NativeCall{kind: .new_regexes})!)!
	terminal := Terminal{
		terminal_type: .display_only
		term: term
		term_config: config
		output_events_tx: [channel[0].clone()]
		content: Content{terminal_bounds: normalized}
		hyperlink_regex_searches: [regexes]
		template: CopyTemplate{cursor_shape: cursor_shape, alternate_scroll: alternate, max_scroll_history_lines: history, window_id: window_id}
		path_windows: path_windows
		host: host.clone()
	}
	return TerminalBuilder{terminal: terminal, events_rx: channel[1].clone()}
}
pub struct ShellParams implements Owned {
pub:
	program string
	args []string
	title_override ?string
}
pub fn new_shell_params(program string, args []string, title_override ?string) ShellParams {
	return ShellParams{program: program, args: args, title_override: title_override}
}
fn shell_params(shell &Shell, host &Host) ![]ShellParams {
	match shell.kind {
		.system {
			if host.platform != .windows { return []ShellParams{} }
			reply := host.call(NativeCall{kind: .system_shell, flag: true})!
			program := reply.text or { return error('Windows system shell adapter returned no program') }
			return [new_shell_params(program.clone(), []string{}, none)]
		}
		.program { return [new_shell_params(shell.program.clone(), []string{}, none)] }
		.with_arguments { return [new_shell_params(shell.program.clone(), shell.args.clone(), copy_option_string(shell.title_override))] }
	}
}
pub fn resolve_path(path &string, host &Host) !string {
	// SearchPathW owns its UTF-16 buffer in the native leaf. The path policy lives here.
	expanded := if path.starts_with('\\\\?\\') || (!path.contains('/') && !path.contains('\\')) { path.clone() } else { '\\\\?\\' + path }
	reply := host.call(NativeCall{kind: .resolve_path, text: expanded})!
	return reply.text or { return error('SearchPathW returned no UTF-8 result') }
}
pub fn new_terminal(options BuildOptions, mode TerminalMode, host &Host) !TerminalBuilder {
	mut signal_mask := []NativeHandle{}
	if host.platform != .windows {
		signal_mask << one_handle(host.call(NativeCall{kind: .capture_signal_mask})!)!
	}
	mut env := options.template.env.clone()
	// Standalone terminal emulators let the child initialize SHLVL to one.
	env.delete('SHLVL')
	if !host.parent_has_lang && 'LANG' !in env { env['LANG'] = 'en_US.UTF-8' }
	insert_zed_terminal_env(mut env, &host.app_version)
	params := shell_params(&options.template.shell, host)!
	mut title_override := ?string(none)
	mut shell_program := ?string(none)
	mut program := ''
	mut args := []string{}
	if params.len > 0 {
		program = params[0].program.clone()
		args = params[0].args.clone()
		title_override = copy_option_string(params[0].title_override)
		if host.platform == .windows {
			shell_program = resolve_path(&program, host) or { program.clone() }
		}
	}
	has_task := mode.kind == .task
	config := Config{scrolling_history: if has_task { max_scroll_history_lines } else { min_int(options.template.max_scroll_history_lines or { default_scroll_history_lines }, max_scroll_history_lines) }, cursor_shape: options.template.cursor_shape}
	channel := two_handles(host.call(NativeCall{kind: .create_event_channel})!)!
	term := one_handle(host.call(NativeCall{kind: .new_term, handles: [channel[0].clone()], config: config, bounds: default_bounds(), flag: options.template.alternate_scroll})!)!
	mut subprocess := []SubprocessHandle{}
	mut resources := []NativeHandle{}
	mut info := []NativeHandle{}
	mut terminal_type := TerminalType.pty
	if host.headless {
		if params.len == 0 {
			reply := host.call(NativeCall{kind: .system_shell})!
			program = reply.text or { return error('system shell adapter returned no program') }
		}
		subprocess << spawn_task_subprocess(program.clone(), args.clone(), env.clone(), copy_option_string(options.working_directory), term.clone(), channel[0].clone(), host) or {
			context := TerminalError{directory: copy_option_string(options.working_directory), program: if params.len > 0 { ?string(params[0].program.clone()) } else { none }, args: args.clone(), title_override: copy_option_string(title_override), source: err.msg()}
			return error(context.message())
		}
		terminal_type = .display_only
	} else {
		pty := one_handle(host.call(NativeCall{kind: .open_pty, handles: signal_mask, text: program.clone(), strings: args.clone(), env: env.clone(), directory: copy_option_string(options.working_directory), bounds: default_bounds(), id: options.template.window_id, index: int(options.template.shell.shell_kind)})!) or {
			context := TerminalError{directory: copy_option_string(options.working_directory), program: if params.len > 0 { ?string(params[0].program.clone()) } else { none }, args: args.clone(), title_override: copy_option_string(title_override), source: err.msg()}
			return error(context.message())
		}
		info << one_handle(host.call(NativeCall{kind: .process_info_from_pty, handles: [pty.clone()]})!)!
		resources << one_handle(host.call(NativeCall{kind: .spawn_event_loop, handles: [term.clone(), channel[0].clone(), pty]})!)!
	}
	regexes := one_handle(host.call(NativeCall{kind: .new_regexes, strings: options.template.path_hyperlink_regexes.clone(), delay_ms: options.template.path_hyperlink_timeout_ms})!)!
	mut cwd_history := []CwdHistoryEntry{}
	if !options.is_remote_terminal {
		if directory := options.working_directory { cwd_history << CwdHistoryEntry{scrollback_position: -2147483647-1, working_directory: directory.clone()} }
	}
	template := CopyTemplate{shell: options.template.shell.clone(), env: env, cursor_shape: options.template.cursor_shape, alternate_scroll: options.template.alternate_scroll, max_scroll_history_lines: options.template.max_scroll_history_lines, path_hyperlink_regexes: options.template.path_hyperlink_regexes.clone(), path_hyperlink_timeout_ms: options.template.path_hyperlink_timeout_ms, window_id: options.template.window_id}
	terminal := Terminal{
		terminal_type: terminal_type
		subprocess: subprocess
		completion_tx: mode.completion_tx
		task_state: mode.task
		term: term
		pty_resources: resources
		process_info: info
		term_config: config
		title_override: title_override
		hyperlink_regex_searches: [regexes]
		is_remote_terminal: options.is_remote_terminal
		shell_program: shell_program
		template: template
		activation_script: options.activation_script.clone()
		path_windows: options.path_windows
		cwd_history: cwd_history
		host: host.clone()
	}
	if options.activation_script.len > 0 && !has_task {
		for script in options.activation_script {
			terminal.write_to_pty(script.bytes())!
			// PowerShell treats CRLF as continuation input; Enter is a single CR.
			terminal.write_to_pty([u8(13)])!
		}
		clear := host.call(NativeCall{kind: .shell_clear_command, index: int(options.template.shell.shell_kind)})!
		command := clear.text or { return error('shell clear-command adapter returned no command') }
		terminal.write_to_pty(command.bytes())!
		terminal.write_to_pty([u8(13)])!
	}
	return TerminalBuilder{terminal: terminal, events_rx: channel[1].clone()}
}
pub fn subscribe(input TerminalBuilder) !Terminal {
	mut builder := input
	handle := one_handle(builder.terminal.host.call(NativeCall{kind: .begin_subscription, handles: [builder.events_rx.clone()], delay_ms: 4, count: 101})!)!
	builder.terminal.event_loop_task << handle
	// The native subscription owns only wakeup delivery. process_backend_batch
	// implements first-event latency, wakeup coalescing, ordering and generation checks.
	return builder.terminal
}
pub fn (mut t Terminal) process_backend_batch(events []BackendEvent) ! {
	mut batch := events
	if batch.len == 0 { return }
	first := batch.pop_left()
	t.process_pty_event(first)!
	for batch.len > 0 {
		mut wakeup := ?u64(none)
		mut pending := []BackendEvent{}
		for batch.len > 0 && pending.len <= 100 {
			event := batch.pop_left()
			if event.kind == .wakeup { wakeup = event.generation } else { pending << event }
		}
		if generation := wakeup { t.process_pty_event(BackendEvent{kind: .wakeup, generation: generation})! }
		for pending.len > 0 { event := pending.pop_left(); t.process_pty_event(event)! }
		t.native_effect(NativeCall{kind: .yield_executor})!
	}
}
pub fn (t &Terminal) clone_builder(cwd ?string) !TerminalBuilder {
	current := t.working_directory()!
	directory := if value := current.value { ?string(value.clone()) } else { copy_option_string(cwd) }
	return new_terminal(BuildOptions{working_directory: directory, template: t.template.clone(), is_remote_terminal: t.is_remote_terminal, path_windows: t.path_windows, activation_script: t.activation_script.clone()}, interactive(), &t.host)
}

// Rust's actions! macro becomes a closed Action enum plus explicit host registration.
pub fn register_actions(host &Host) ! {
	host.effect(NativeCall{kind: .register_actions, text: 'terminal', strings: [
		'Clear', 'Copy', 'Paste', 'PasteText', 'ShowCharacterPalette',
		'ScrollLineUp', 'ScrollLineDown', 'ScrollPageUp', 'ScrollPageDown',
		'ScrollToTop', 'ScrollToBottom', 'ToggleViMode', 'SelectAll',
	]})!
}
