// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

pub fn (t &Terminal) write_to_pty(input []u8) ! {
	if t.terminal_type == .pty && t.pty_resources.len > 0 { t.native_effect(NativeCall{kind: .pty_write, handles: t.pty_resources.clone(), bytes: input})! }
}
pub fn (mut t Terminal) input(input []u8) ! {
	t.keyboard_input_sent = true
	t.complete_init_command_startup_handshake()!
	t.write_input(input)!
}
pub fn (mut t Terminal) start_init_command_startup_handshake() ![]NativeHandle {
	if !t.is_pty() || t.child_exited != none { return []NativeHandle{} }
	assert t.init_command_startup_tx.len == 0
	channel := two_handles(t.host.call(NativeCall{kind: .create_completion_channel, count: 1})!)!
	marker := t.host.call(NativeCall{kind: .new_marker_id})!
	t.init_command_startup_marker = init_command_startup_marker(marker.id)
	t.init_command_startup_tx = [channel[0].clone()]
	command := init_command_startup_marker_command(t.template.shell.shell_kind, marker.id)
	mut bytes := command.bytes()
	bytes << u8(13)
	t.write_to_pty(bytes)!
	// Receiver ownership represents the pending task; closure/drop also completes it.
	return [channel[1].clone()]
}
pub fn (mut t Terminal) detect_init_command_startup_marker() ! {
	if marker := t.init_command_startup_marker {
		lines := t.last_n_non_empty_lines(64)!
		for line in lines {
			if line.contains(marker) { t.complete_init_command_startup_handshake()!; return }
		}
	}
}
pub fn (mut t Terminal) complete_init_command_startup_handshake() ! {
	t.init_command_startup_marker = none
	if t.init_command_startup_tx.len > 0 {
		sender := t.init_command_startup_tx.pop()
		// Sending to a full or closed one-shot channel is deliberately harmless.
		t.native_effect(NativeCall{kind: .send_completion, handles: [sender]}) or {}
	}
}
pub fn (mut t Terminal) write_init_command(input []u8) ! { t.write_input(input)! }
pub fn (t &Terminal) is_pty() bool { return t.terminal_type == .pty }
pub fn (mut t Terminal) write_init_command_after_startup(input []u8) !bool {
	// Timeout completion stops marker scans even if no marker ever arrived.
	t.complete_init_command_startup_handshake()!
	if t.keyboard_input_sent || t.child_exited != none { return false }
	t.clear_for_init_command()!
	t.write_init_command(input)!
	return true
}
pub fn (mut t Terminal) clear_for_init_command() ! {
	t.native_effect(NativeCall{kind: .clear_saved_screen, handles: [t.term.clone()]})!
	t.content = t.refresh_content()!
	t.reset_cwd_history()!
	t.emit(.wakeup)!
}
pub fn (mut t Terminal) write_input(input []u8) ! {
	if !t.is_remote_terminal && u8(13) in input {
		line := t.call(.cursor_line)!
		history := t.call(.history_size)!
		t.pending_cwd_boundary = scrollback_position(line.number, history.number)
	}
	t.scroll_to_bottom()
	t.set_selection(none)
	t.write_to_pty(input)!
}
pub fn (mut t Terminal) toggle_vi_mode() { t.events << InternalEvent{kind: .toggle_vi_mode} }
pub fn (mut t Terminal) vi_motion(key &Keystroke) {
	if !t.vi_enabled { return }
	text := if key.modifiers.shift { key.key.to_upper() } else { key.key.clone() }
	mut motion := ?ViMotion(none)
	match text {
		'h', 'left' { motion = .left }
		'j', 'down' { motion = .down }
		'k', 'up' { motion = .up }
		'l', 'right' { motion = .right }
		'w' { motion = .word_right }
		'b' { if !key.modifiers.control { motion = .word_left } }
		'e' { motion = .word_right_end }
		'%' { motion = .bracket }
		'$' { motion = .last }
		'0' { motion = .first }
		'^' { motion = .first_occupied }
		'H' { motion = .high }
		'M' { motion = .middle }
		'L' { motion = .low }
		'{' { motion = .paragraph_up }
		'}' { motion = .paragraph_down }
		else {}
	}
	if value := motion {
		cursor := t.content.cursor.point
		position := PixelPoint{x: f32(cursor.column)*t.content.terminal_bounds.cell_width, y: f32(cursor.line)*t.content.terminal_bounds.line_height}
		t.events << InternalEvent{kind: .update_selection, position: position}
		t.events << InternalEvent{kind: .vi_motion, motion: value}
		return
	}
	mut scroll := ?Scroll(none)
	match text {
		'g' { scroll = Scroll{kind: .top} }
		'G' { scroll = Scroll{kind: .bottom} }
		'b' { if key.modifiers.control { scroll = Scroll{kind: .page_up} } }
		'f' { if key.modifiers.control { scroll = Scroll{kind: .page_down} } }
		'd' { if key.modifiers.control { scroll = Scroll{kind: .delta, delta: -int(t.content.terminal_bounds.line_height)/2} } }
		'u' { if key.modifiers.control { scroll = Scroll{kind: .delta, delta: int(t.content.terminal_bounds.line_height)/2} } }
		else {}
	}
	if value := scroll { t.events << InternalEvent{kind: .scroll, scroll: value}; return }
	match text {
		'v' { t.set_selection(new_selection(.simple, t.content.cursor.point, .right)) }
		'V' { t.set_selection(new_selection(.lines, t.content.cursor.point, .right)) }
		'escape' { t.set_selection(none) }
		'y' { t.copy(false) }
		'i' { t.scroll_to_bottom(); t.toggle_vi_mode() }
		else {}
	}
}
pub fn (mut t Terminal) try_keystroke(key &Keystroke, option_as_meta bool) !bool {
	if t.vi_enabled { t.vi_motion(key); return true }
	reply := t.host.call(NativeCall{kind: .key_escape, text: key.key.clone(), modifiers: key.modifiers, mouse_modes: t.content.mode, flag: option_as_meta})!
	if !reply.flag { return false }
	t.input(reply.bytes)!
	return true
}
pub fn (mut t Terminal) try_modifiers_change(modifiers Modifiers, mode MouseInputMode, window WindowState) ! {
	t.schedule_find_hyperlink(modifiers, window.mouse_position, mode, window.now_ms)!
}
pub fn (mut t Terminal) paste(text &string) ! {
	paste := if t.content.mode.contains(bracketed_paste) { '\x1b[200~' + text.replace('\x1b', '') + '\x1b[201~' } else { text.replace('\r\n', '\r').replace('\n', '\r') }
	t.input(paste.bytes())!
}
pub fn (t &Terminal) focus_in() ! { if t.content.mode.contains(focus_in_out) { t.write_to_pty('\x1b[I'.bytes())! } }
pub fn (mut t Terminal) focus_out() ! { if t.content.mode.contains(focus_in_out) { t.write_to_pty('\x1b[O'.bytes())! } }
