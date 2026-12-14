// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_show_character_palette(view &TerminalView, mut host Host) ! {
	if view.read_only { return }
	if terminal_view_is_alt_screen(view, mut host)! {
		terminal_effect(view, TerminalCall{ kind: .try_keystroke, keystrokes: [Keystroke{ key: 'space', ctrl: true, cmd: true }], option_as_meta: host.settings.option_as_meta }, mut host)!
	} else {
		host_effect(HostCall{ kind: .show_character_palette }, mut host)!
	}
}

pub fn terminal_view_select_all(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .select_all }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_rerun_override(task_id string) Rerun {
	return Rerun{ task_id: [task_id], allow_concurrent_runs: true, use_new_terminal: false, reevaluate_context: false }
}

pub fn terminal_view_rerun_task(view &TerminalView, mut host Host) ! {
	if view.read_only { return }
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len > 0 {
		dispatch_rerun(terminal_rerun_override(terminal.task[0].spawned_task.id.clone()), mut host)!
	} else {
		dispatch_rerun(Rerun{}, mut host)!
	}
}

fn dispatch_rerun(action Rerun, mut host Host) ! {
	host_effect(HostCall{ kind: .dispatch_action, texts: ['task::Rerun'], rerun: [action] }, mut host)!
}

pub fn terminal_view_clear(mut view TerminalView, mut host Host) ! {
	if view.read_only { return }
	view.scroll_top = 0
	terminal_effect(view, TerminalCall{ kind: .clear }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_copy(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .copy }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_editor_copy(view &TerminalView, mut host Host) ! {
	terminal_view_copy(view, mut host)!
}

pub fn terminal_view_paste(view &TerminalView, mut host Host) ! {
	if view.read_only { return }
	clipboard := host.clipboard()!
	if clipboard.entries.len > 0 {
		if clipboard.entries[0].kind == .image && clipboard.entries[0].bytes.len > 0 {
			terminal_view_forward_ctrl_v(view, mut host)!
			return
		}
		if clipboard.entries[0].kind == .external_paths {
			terminal_view_add_paths_to_terminal(view, &clipboard.entries[0].paths, mut host)!
			return
		}
	}
	if clipboard.text.len > 0 {
		terminal_effect(view, TerminalCall{ kind: .paste, text: clipboard.text[0].clone() }, mut host)!
	}
}

pub fn terminal_view_editor_paste(view &TerminalView, mut host Host) ! {
	terminal_view_paste(view, mut host)!
}

pub fn terminal_view_paste_text(view &TerminalView, mut host Host) ! {
	if view.read_only { return }
	clipboard := host.clipboard()!
	if clipboard.text.len > 0 {
		terminal_effect(view, TerminalCall{ kind: .paste, text: clipboard.text[0].clone() }, mut host)!
	}
}

pub fn terminal_view_forward_ctrl_v(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .input, bytes: [u8(0x16)] }, mut host)!
}

pub fn terminal_view_add_paths_to_terminal(view &TerminalView, paths &[]NativePath, mut host Host) ! {
	if view.read_only { return }
	mut text := ''
	for path in paths {
		quoted := host.call(HostCall{ kind: .quote_path, paths: [clone_path(path)] })!
		if quoted.texts.len > 0 { text += ' ' + quoted.texts[0] }
	}
	text += ' '
	focus(&view.focus_handle, mut host)!
	terminal_effect(view, TerminalCall{ kind: .paste, text: text }, mut host)!
}

pub fn terminal_view_send_text(mut view TerminalView, text string, mut host Host) ! {
	if view.read_only { return }
	terminal_view_clear_bell(mut view, mut host)!
	blink_effect(view, .blink_pause, mut host)!
	terminal_effect(view, TerminalCall{ kind: .input, bytes: text.bytes() }, mut host)!
}

pub fn terminal_view_send_keystroke(mut view TerminalView, sequence string, mut host Host) ! {
	parsed := host.call(HostCall{ kind: .parse_keystroke, texts: [sequence], count: u64(host.platform) }) or {
		log_error(err.msg(), mut host)
		return
	}
	if parsed.keystrokes.len == 0 { return }
	terminal_view_clear_bell(mut view, mut host)!
	blink_effect(view, .blink_pause, mut host)!
	terminal_view_process_keystroke(view, &parsed.keystrokes[0], mut host)!
}

pub fn terminal_view_process_keystroke(view &TerminalView, key &Keystroke, mut host Host) !bool {
	terminal := host.read_terminal(&view.terminal)!
	if view.read_only && !terminal.vi_mode_enabled { return false }
	reply := host.terminal_call(&view.terminal, TerminalCall{ kind: .try_keystroke, keystrokes: [clone_keystroke(key)], option_as_meta: host.settings.option_as_meta })!
	if reply.handled && reply.vi_mode_enabled { notify(view, mut host)! }
	return reply.handled
}

pub fn terminal_view_key_down(mut view TerminalView, event &KeyDownEvent, mut host Host) ! {
	terminal_view_clear_bell(mut view, mut host)!
	terminal_view_pause_cursor_blinking(view, mut host)!
	if event.prefer_character_input && event.keystroke.key_char.len > 0 {
		terminal := host.read_terminal(&view.terminal)!
		if !terminal.vi_mode_enabled { return }
	}
	if terminal_view_process_keystroke(view, &event.keystroke, mut host)! {
		host_effect(HostCall{ kind: .stop_propagation }, mut host)!
	}
}

pub fn terminal_view_dispatch_context(view &TerminalView, mut host Host) !KeyContext {
	terminal := host.read_terminal(&view.terminal)!
	mut context := KeyContext{ defaults: host.platform, tags: ['Terminal'] }
	if terminal.vi_mode_enabled { context.tags << 'vi_mode' }
	mode := terminal.mode
	context.values['screen'] = if mode.has(.alt_screen) { 'alt' } else { 'normal' }
	if mode.has(.app_cursor) { context.tags << 'DECCKM' }
	context.tags << if mode.has(.app_keypad) { 'DECPAM' } else { 'DECPNM' }
	if mode.has(.show_cursor) { context.tags << 'DECTCEM' }
	if mode.has(.line_wrap) { context.tags << 'DECAWM' }
	if mode.has(.origin) { context.tags << 'DECOM' }
	if mode.has(.insert) { context.tags << 'IRM' }
	if mode.has(.line_feed_new_line) { context.tags << 'LNM' }
	if mode.has(.focus_in_out) { context.tags << 'report_focus' }
	if mode.has(.alternate_scroll) { context.tags << 'alternate_scroll' }
	if mode.has(.bracketed_paste) { context.tags << 'bracketed_paste' }
	if mode.has(.mouse_report_click) || mode.has(.mouse_drag) || mode.has(.mouse_motion) {
		context.tags << 'any_mouse_reporting'
	}
	context.values['mouse_reporting'] = if mode.has(.mouse_report_click) {
		'click'
	} else if mode.has(.mouse_drag) {
		'drag'
	} else if mode.has(.mouse_motion) {
		'motion'
	} else {
		'off'
	}
	context.values['mouse_format'] = if mode.has(.sgr_mouse) {
		'sgr'
	} else if mode.has(.utf8_mouse) {
		'utf8'
	} else {
		'normal'
	}
	if terminal.selection != none { context.tags << 'selection' }
	return context
}
