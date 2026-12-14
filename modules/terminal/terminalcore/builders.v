// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

// A BuildTask is moved to the executor. Native signal-mask capture occurs on
// the foreground thread, before the task is run on a background worker.
pub struct BuildTask {
mut:
	host          Host
	mode          TerminalMode
	options       BuildOptions
	signal_mask   u64
	initial_error ?string
}

// Translated terminal.rs:L1106:C047
// Headless hosts (e.g. the eval CLI) have no controlling TTY, so PTY
// Translated terminal.rs:L1107:C048
// allocation / acquiring a controlling terminal fails with `ENOTTY`.
// Translated terminal.rs:L1108:C049
// When set, run the command as a plain subprocess instead.
// Translated terminal.rs:L1129:C050
// Remove SHLVL so the spawned shell initializes it to 1, matching
// Translated terminal.rs:L1130:C051
// the behavior of standalone terminal emulators like iTerm2/Kitty/Alacritty.
// Translated terminal.rs:L1133:C052
// If the parent environment doesn't have a locale set
// Translated terminal.rs:L1134:C053
// (As is the case when launched from a .app on MacOS),
// Translated terminal.rs:L1135:C054
// and the Project doesn't have a locale set, then
// Translated terminal.rs:L1136:C055
// set a fallback for our child environment to use.
// Translated terminal.rs:L1197:C056
// Note: when remoting, this shell_kind will scrutinize `ssh` or
// Translated terminal.rs:L1198:C057
// `wsl.exe` as a shell and fall back to posix or powershell based on
// Translated terminal.rs:L1199:C058
// the compilation target. This is fine right now due to the restricted
// Translated terminal.rs:L1200:C059
// way we use the return value, but would become incorrect if we
// Translated terminal.rs:L1201:C060
// supported remoting into windows.
// Translated terminal.rs:L1205:C061
// Tasks like `cargo build --all` may produce a lot of output, ergo allow maximum scrolling.
// Translated terminal.rs:L1206:C062
// After the task finishes, we do not allow appending to that terminal, so small tasks output should not
// Translated terminal.rs:L1207:C063
// cause excessive memory usage over time.
// Translated terminal.rs:L1216:C064
// Spawn a task so the Alacritty EventLoop (or the subprocess reader) can communicate with us
// Translated terminal.rs:L1217:C065
// TODO: Remove with a bounded sender which can be dispatched on &self
// Translated terminal.rs:L1219:C066
// Set up the terminal...
// Translated terminal.rs:L1228:C067
// When `no_pty` is set (headless hosts), run the task as a plain
// Translated terminal.rs:L1229:C068
// subprocess and pump its piped output into the same emulator the
// Translated terminal.rs:L1230:C069
// PTY path would feed.
// Translated terminal.rs:L1271:C070
// We pass in the foreground thread's signal mask to the child process via pty_options,
// Translated terminal.rs:L1272:C071
// so terminal construction can run on a background thread without breaking Ctrl-C and other signals
// Translated terminal.rs:L1273:C072
// otherwise the terminal would inherit the background executor's signal mask which blocks
// Translated terminal.rs:L1274:C073
// some terminal signals
// Translated terminal.rs:L1281:C074
// Setup the pty...
// Translated terminal.rs:L1297:C075
// And connect them together
// Translated terminal.rs:L1322:C076
// Should never get this high.
// Translated terminal.rs:L1387:C077
// Simulate enter key press
// Translated terminal.rs:L1388:C078
// NOTE(PowerShell): using `\r\n` will put PowerShell in a continuation mode (infamous >> character)
// Translated terminal.rs:L1389:C079
// and generally mess up the rendering.
// Translated terminal.rs:L1392:C080
// In order to clear the screen at this point, we have two options:
// Translated terminal.rs:L1393:C081
// 1. We can send a shell-specific command such as "clear" or "cls"
// Translated terminal.rs:L1394:C082
// 2. We can "echo" a marker message that we will then catch when handling a Wakeup event
// Translated terminal.rs:L1395:C083
//    and clear the screen using `terminal.clear()` method
// Translated terminal.rs:L1396:C084
// We cannot issue a `terminal.clear()` command at this point as alacritty is evented
// Translated terminal.rs:L1397:C085
// and while we have sent the activation script to the pty, it will be executed asynchronously.
// Translated terminal.rs:L1398:C086
// Therefore, we somehow need to wait for the activation script to finish executing before we
// Translated terminal.rs:L1399:C087
// can proceed with clearing the screen.
// Translated terminal.rs:L1401:C088
// Simulate enter key press
pub fn TerminalBuilder.new(host Host, mode TerminalMode, options BuildOptions) BuildTask {
	mut signal_mask := u64(0)
	mut initial_error := ?string(none)
	if !options.windows {
		r := host.call(NativeRequest{ op: .capture_signal_mask }) or {
			return BuildTask{ host: host, mode: mode, options: options, initial_error: 'failed to capture terminal child signal mask: ${err}' }
		}
		signal_mask = r.value
	}
	return BuildTask{ host: host, mode: mode, options: options, signal_mask: signal_mask, initial_error: initial_error }
}

pub fn (task BuildTask) run() !TerminalBuilder {
	defer { drop_owned(task.host) }
	defer { drop_owned(task.options) }
	if failure := task.initial_error { return error(failure) }
	options := task.options.clone()
	mut env := options.env.clone()
	// The child shell starts SHLVL at one; preserve caller-provided LANG.
	env.delete('SHLVL')
	if !options.parent_lang_present && 'LANG' !in env { env['LANG'] = 'en_US.UTF-8' }
	insert_zed_terminal_env(mut env, &options.version)
	mut params := ?ShellParams(none)
	match options.shell.kind {
		.system {
			if options.windows {
				r := task.host.call(NativeRequest{ op: .windows_system_shell })!
				params = ShellParams.new(r.text, []string{}, none)
			}
		}
		.program { params = ShellParams.new(options.shell.program.clone(), []string{}, none) }
		.with_arguments {
			params = ShellParams.new(options.shell.program.clone(), options.shell.args.clone(), clone_optional(options.shell.title_override))
		}
	}
	kind_reply := task.host.call(NativeRequest{ op: .shell_kind, text: options.shell.program.clone(), boolean: options.windows })!
	shell_kind := kind_reply.shell_kind
	config := TermConfig{
		scrolling_history: if task.mode.kind == .task {
			max_scroll_history_lines
		} else {
			int_min(options.max_scroll_history_lines or { default_scroll_history_lines }, max_scroll_history_lines)
		}
		cursor_shape:      options.cursor_shape
	}
	receiver_reply := task.host.call(NativeRequest{ op: .new_events })!
	receiver := new_handle(receiver_reply.id, .receiver, &task.host)
	defer { drop_owned(receiver) }
	term_reply := task.host.call(NativeRequest{ op: .new_term, config: config.clone(), bounds: TerminalBounds.default(), second_id: receiver.id, alternate_scroll: options.alternate_scroll })!
	term := new_handle(term_reply.id, .term, &task.host)
	defer { drop_owned(term) }
	mut shell_program := ?string(none)
	mut title_override := ?string(none)
	mut program := string('')
	mut shell_args := []string{}
	has_params := params != none
	if p := params {
		program = p.program.clone()
		shell_args = p.args.clone()
		title_override = clone_optional(p.title_override)
		if options.windows {
			shell_program = TerminalBuilder.resolve_path(&task.host, &p.program) or { p.program.clone() }
		}
	}
	mut pty_sender := ?NativeHandle(none)
	mut process_info := ?NativeHandle(none)
	mut subprocess := ?SubprocessHandle(none)
	if options.headless.is_enabled() {
		if !has_params { program = (task.host.call(NativeRequest{ op: .system_shell })!).text }
		subprocess = spawn_task_subprocess(&task.host, program.clone(), shell_args.clone(), env.clone(), clone_optional(options.working_directory), &term, &receiver) or {
			return error(TerminalError{
				directory:      clone_optional(options.working_directory)
				program:        if has_params {
					?string(program.clone())
				} else {
					none
				}
				args:           shell_args.clone()
				title_override: clone_optional(title_override)
				source:         err.msg()
			}.str())
		}
	} else {
		pty := task.host.call(NativeRequest{ op: .open_pty, text: program.clone(), strings: shell_args.clone(), env: env.clone(), working_directory: clone_optional(options.working_directory), bounds: TerminalBounds.default(), signal_mask: task.signal_mask, shell_kind: shell_kind, id: options.window_id }) or {
			return error(TerminalError{
				directory:      clone_optional(options.working_directory)
				program:        if has_params {
					?string(program.clone())
				} else {
					none
				}
				args:           shell_args.clone()
				title_override: clone_optional(title_override)
				source:         err.msg()
			}.str())
		}
		sender := new_handle(pty.id, .pty_sender, &task.host)
		defer { drop_owned(sender) }
		info_reply := task.host.call(NativeRequest{ op: .new_process_info, id: sender.id })!
		info := new_handle(info_reply.id, .process_info, &task.host)
		defer { drop_owned(info) }
		task.host.call(NativeRequest{ op: .spawn_event_loop, id: sender.id, second_id: term.id, third_id: receiver.id }) or { return err }
		process_info = info.clone()
		pty_sender = sender.clone()
	}
	mut cwd_history := []CwdHistoryEntry{}
	if !options.is_remote_terminal {
		if directory := options.working_directory {
			cwd_history << CwdHistoryEntry{ scrollback_position: -2147483647 - 1, working_directory: directory.clone() }
		}
	}
	no_task := task.mode.kind != .task
	mut terminal := Terminal{
		host:               task.host.clone()
		terminal_type:      if options.headless.enabled { .display_only } else { .pty }
		term:               term.clone()
		pty_sender:         pty_sender
		process_info:       process_info
		subprocess:         subprocess
		completion_tx:      task.mode.completion_tx
		task_state:         task.mode.task_state
		term_config:        config
		title_override:     title_override
		last_content:       Content.default()
		is_remote_terminal: options.is_remote_terminal
		shell_program:      shell_program
		activation_script:  options.activation_script.clone()
		path_style:         options.path_style
		cwd_history:        cwd_history
		template:           CopyTemplate{ shell: options.shell.clone(), env: env, cursor_shape: options.cursor_shape, alternate_scroll: options.alternate_scroll, max_scroll_history_lines: options.max_scroll_history_lines, path_hyperlink_regexes: options.path_hyperlink_regexes.clone(), path_hyperlink_timeout_ms: options.path_hyperlink_timeout_ms, window_id: options.window_id }
	}
	if no_task && options.activation_script.len > 0 {
		for i in 0 .. options.activation_script.len {
			terminal.write_to_pty(options.activation_script[i].bytes())
			terminal.write_to_pty([u8(13)])
		}
		clear := terminal.host.call(NativeRequest{ op: .clear_screen_command, shell_kind: shell_kind })!
		terminal.write_to_pty(clear.text.bytes())
		terminal.write_to_pty([u8(13)])
	}
	return TerminalBuilder{ terminal: terminal, events_rx: receiver.clone() }
}

pub fn TerminalBuilder.new_display_only(host Host, options BuildOptions) !TerminalBuilder {
	return TerminalBuilder.new_display_only_with_bounds(host, options, TerminalBounds.default())
}

pub fn TerminalBuilder.new_display_only_with_bounds(host Host, options BuildOptions, bounds TerminalBounds) !TerminalBuilder {
	defer { drop_owned(host) }
	b := normalize_terminal_bounds(bounds)
	config := TermConfig{ scrolling_history: int_min(options.max_scroll_history_lines or { default_scroll_history_lines }, max_scroll_history_lines), cursor_shape: options.cursor_shape, display_only: true }
	events := host.call(NativeRequest{ op: .new_events })!
	receiver := new_handle(events.id, .receiver, &host)
	defer { drop_owned(receiver) }
	term := host.call(NativeRequest{ op: .new_term, config: config.clone(), bounds: b, second_id: receiver.id, alternate_scroll: options.alternate_scroll })!
	return TerminalBuilder{ terminal: Terminal{ host: host.clone(), terminal_type: .display_only, term: new_handle(term.id, .term, &host), term_config: config, output_events: true, last_content: Content{ terminal_bounds: b }, path_style: options.path_style, template: CopyTemplate{ cursor_shape: options.cursor_shape, alternate_scroll: options.alternate_scroll, max_scroll_history_lines: options.max_scroll_history_lines, window_id: options.window_id } }, events_rx: receiver.clone() }
}

// Translated terminal.rs:L1414:C089
// Event loop
// Translated terminal.rs:L1418:C090
// Process the first event immediately for lowered latency
pub fn (b TerminalBuilder) subscribe() Terminal {
	mut terminal := b.terminal
	terminal.events_receiver = b.events_rx
	return terminal
}

pub fn TerminalBuilder.resolve_path(h &Host, path &string) !string {
	normalized := if path.starts_with('\\\\?\\') || (!path.contains('/') && !path.contains('\\')) {
		path.clone()
	} else {
		'\\\\?\\' + *path
	}
	return (h.call(NativeRequest{ op: .resolve_windows_path, text: normalized })!).text
}

pub fn (t &Terminal) clone_builder(options &BuildOptions, cwd ?string) BuildTask {
	directory := t.working_directory() or { cwd or { '' } }
	return TerminalBuilder.new(t.host.clone(), TerminalMode.interactive(), BuildOptions{
		working_directory:         if directory.len > 0 { ?string(directory) } else { none }
		shell:                     t.template.shell.clone()
		env:                       t.template.env.clone()
		cursor_shape:              t.template.cursor_shape
		alternate_scroll:          t.template.alternate_scroll
		max_scroll_history_lines:  t.template.max_scroll_history_lines
		path_hyperlink_regexes:    t.template.path_hyperlink_regexes.clone()
		path_hyperlink_timeout_ms: t.template.path_hyperlink_timeout_ms
		is_remote_terminal:        t.is_remote_terminal
		window_id:                 t.template.window_id
		activation_script:         t.activation_script.clone()
		path_style:                t.path_style
		headless:                  options.headless
		version:                   options.version.clone()
		parent_lang_present:       options.parent_lang_present
		windows:                   options.windows
	})
}

// Translated terminal.rs:L613:C008
// Clears the terminal screen.
// Translated terminal.rs:L615:C009
// Copies selected text to the clipboard.
// Translated terminal.rs:L617:C010
// Pastes from the clipboard.
// Translated terminal.rs:L619:C011
// Pastes the text from the clipboard.
// Translated terminal.rs:L621:C012
// Shows the character palette for special characters.
// Translated terminal.rs:L623:C013
// Scrolls up by one line.
// Translated terminal.rs:L625:C014
// Scrolls down by one line.
// Translated terminal.rs:L627:C015
// Scrolls up by one page.
// Translated terminal.rs:L629:C016
// Scrolls down by one page.
// Translated terminal.rs:L631:C017
// Scrolls to the top of the terminal buffer.
// Translated terminal.rs:L633:C018
// Scrolls to the bottom of the terminal buffer.
// Translated terminal.rs:L635:C019
// Toggles vi mode in the terminal.
// Translated terminal.rs:L637:C020
// Selects all text in the terminal.
pub fn register_actions(h &Host) {
	h.effect(NativeRequest{
		op:      .register_actions
		strings: ['Clear', 'Copy', 'Paste', 'PasteText', 'ShowCharacterPalette', 'ScrollLineUp',
			'ScrollLineDown', 'ScrollPageUp', 'ScrollPageDown', 'ScrollToTop', 'ScrollToBottom',
			'ToggleViMode', 'SelectAll']
	})
}
