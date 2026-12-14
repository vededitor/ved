// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import sync.stdatomic

__global next_init_marker_id = u64(1)

// Translated terminal.rs:L2061:C133
// To test:
// Translated terminal.rs:L2062:C134
// - Activate match on terminal (scrolling and selection)
// Translated terminal.rs:L2063:C135
// - Editor search snapping behavior
pub fn (mut t Terminal) activate_match(index int) {
	if index < 0 || index >= t.matches.len { return }
	r := t.matches[index]
	t.set_selection(Selection.simple_range(r))
	if t.vi_mode {
		t.events << InternalEvent{ kind: .move_vi_cursor_to_point, point: r.end() }
	} else {
		t.events << InternalEvent{ kind: .scroll_to_point, point: r.start() }
	}
}

pub fn (mut t Terminal) select_matches(matches &[]Range) {
	mut selected := []Range{}
	for i in 0 .. t.matches.len {
		candidate := t.matches[i]
		for j in 0 .. matches.len {
			if candidate == matches[j] {
				selected << candidate
				break
			}
		}
	}
	for r in selected { t.set_selection(Selection.simple_range(r)) }
}

pub fn (mut t Terminal) select_all() {
	r := t.host.call(NativeRequest{ op: .full_content_range, id: t.term.id }) or { panic(err) }
	t.set_selection(Selection.simple_range(r.range))
}

pub fn (mut t Terminal) set_selection(s ?Selection) {
	t.events << InternalEvent{ kind: .set_selection, selection: s }
}

pub fn (mut t Terminal) copy(keep_selection ?bool) {
	t.events << InternalEvent{ kind: .copy, keep_selection: keep_selection }
}

pub fn (mut t Terminal) clear() { t.events << InternalEvent{ kind: .clear } }

pub fn (mut t Terminal) shrink_to_used() {
	t.host.effect(NativeRequest{ op: .shrink_to_used, id: t.term.id })
}

pub fn (mut t Terminal) scroll_line_up() { t.scroll_up_by(1) }

pub fn (mut t Terminal) scroll_up_by(lines int) {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .delta, amount: lines } }
}

pub fn (mut t Terminal) scroll_line_down() { t.scroll_down_by(1) }

pub fn (mut t Terminal) scroll_down_by(lines int) {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .delta, amount: -lines } }
}

pub fn (mut t Terminal) scroll_page_up() {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .page_up } }
}

pub fn (mut t Terminal) scroll_page_down() {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .page_down } }
}

pub fn (mut t Terminal) scroll_to_top() {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .top } }
}

pub fn (mut t Terminal) scroll_to_bottom() {
	t.events << InternalEvent{ kind: .scroll, scroll: Scroll{ kind: .bottom } }
}

pub fn (t &Terminal) scrolled_to_top() bool { return t.last_content.scrolled_to_top }

pub fn (t &Terminal) scrolled_to_bottom() bool { return t.last_content.scrolled_to_bottom }

// Translated terminal.rs:L2159:C136
// Resize the terminal and the PTY.
// Translated terminal.rs:L2166:C137
// Avoid spamming PTY resizes on pixel-level size changes (e.g. while dragging edges),
// Translated terminal.rs:L2167:C138
// since those can generate excessive SIGWINCH/reflows and cause visible flicker.
pub fn (mut t Terminal) set_size(bounds TerminalBounds) {
	new_bounds := normalize_terminal_bounds(bounds)
	old := t.last_content.terminal_bounds
	t.last_content.terminal_bounds = new_bounds
	// Pixel-only changes must not cause SIGWINCH or repeated grid reflow.
	if old.num_lines() == new_bounds.num_lines() && old.num_columns() == new_bounds.num_columns() && old.cell_width == new_bounds.cell_width && old.line_height == new_bounds.line_height {
		return
	}
	if t.events.len > 0 && t.events[t.events.len - 1].kind == .resize {
		t.events[t.events.len - 1].bounds = new_bounds
	} else {
		t.events << InternalEvent{ kind: .resize, bounds: new_bounds }
	}
}

// Translated terminal.rs:L2183:C139
// Write the Input payload to the PTY, if applicable.
// Translated terminal.rs:L2184:C140
// (This is a no-op for display-only terminals.)
pub fn (t &Terminal) write_to_pty(input []u8) {
	if t.pty_sender != none {
		t.host.effect(NativeRequest{ op: .pty_write, id: t.pty_sender.id, bytes: input })
	}
}

pub fn (mut t Terminal) input(input []u8) {
	t.keyboard_input_sent = true
	t.complete_init_command_startup_handshake()
	t.write_input(input)
}

// Translated terminal.rs:L2211:C141
// Sends a shell-level marker command and returns a task that completes when
// Translated terminal.rs:L2212:C142
// the marker appears in terminal output. Already complete for non-PTY
// Translated terminal.rs:L2213:C143
// terminals or those whose child has exited.
// Translated terminal.rs:L2214:C144
// Source comment separator retained.
// Translated terminal.rs:L2215:C145
// Call at most once per terminal: a second handshake drops the previous
// Translated terminal.rs:L2216:C146
// the owning completion sender, which would write the init command twice.
pub fn (mut t Terminal) start_init_command_startup_handshake() PendingCompletion {
	if !t.is_pty() || t.child_exited != none { return PendingCompletion{ ready: true } }
	assert t.init_command_startup_tx == none
	sender, receiver := completion_channel()
	id := stdatomic.fetch_add_u64(&next_init_marker_id, 1)
	t.init_command_startup_marker = init_command_startup_marker(id)
	t.init_command_startup_tx = sender
	kind := (t.host.call(NativeRequest{ op: .shell_kind, text: t.template.shell.program.clone(), boolean: t.path_style == .windows }) or { panic(err) }).shell_kind
	command := init_command_startup_marker_command(kind, id)
	t.write_to_pty((command + '\r').bytes())
	return PendingCompletion{ receiver: receiver }
}

pub fn (mut t Terminal) detect_init_command_startup_marker() {
	marker := t.startup_marker() or { return }
	lines := t.last_n_non_empty_lines(marker_search_lines)
	for line in lines {
		if line.contains(marker) {
			t.complete_init_command_startup_handshake()
			return
		}
	}
}

pub fn (mut t Terminal) complete_init_command_startup_handshake() {
	t.init_command_startup_marker = none
	if sender := t.init_command_startup_tx {
		defer { drop_owned(sender) }
		sender.try_send(none)
	}
	t.init_command_startup_tx = none
}

// Translated terminal.rs:L2273:C147
// Write a programmatically-generated command to the PTY as if it had been
// Translated terminal.rs:L2274:C148
// typed, without marking the terminal as having received user keyboard
// Translated terminal.rs:L2275:C149
// input.
pub fn (mut t Terminal) write_init_command(input []u8) { t.write_input(input) }

pub fn (t &Terminal) is_pty() bool { return t.terminal_type == .pty }

// Translated terminal.rs:L2289:C150
// Ends the handshake even if the marker was never seen (timeout
// Translated terminal.rs:L2290:C151
// fallback), so detection stops scanning on every wakeup.
pub fn (mut t Terminal) write_init_command_after_startup(input []u8) bool {
	t.complete_init_command_startup_handshake()
	if t.keyboard_input_sent || t.child_exited != none { return false }
	t.clear_for_init_command()
	t.write_init_command(input)
	return true
}

pub fn (mut t Terminal) clear_for_init_command() {
	t.host.effect(NativeRequest{ op: .clear_saved_screen, id: t.term.id })
	t.last_content = t.snapshot()
	t.reset_cwd_history()
	t.host.emit(Event{ kind: .wakeup })
}

pub fn (mut t Terminal) write_input(input []u8) {
	if !t.is_remote_terminal && u8(13) in input {
		metrics := t.metrics()
		t.pending_cwd_boundary = scrollback_position(metrics.cursor_line, metrics.history_size)
	}
	t.scroll_to_bottom()
	t.set_selection(none)
	t.write_to_pty(input)
}

pub fn (mut t Terminal) toggle_vi_mode() { t.events << InternalEvent{ kind: .toggle_vi_mode } }

pub fn (mut t Terminal) vi_motion(key &Keystroke) {
	if !t.vi_mode { return }
	name := if key.modifiers.shift { key.key.to_upper() } else { key.key.clone() }
	mut motion := ?ViMotion(none)
	match name {
		'h', 'left' { motion = .left }
		'j', 'down' { motion = .down }
		'k', 'up' { motion = .up }
		'l', 'right' { motion = .right }
		'w' { motion = .word_right }
		'b' {
			if !key.modifiers.control { motion = .word_left }
		}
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
	if m := motion {
		cursor := t.last_content.cursor.point
		b := t.last_content.terminal_bounds
		t.events << InternalEvent{ kind: .update_selection, position: PixelPoint{ x: f32(cursor.column) * b.cell_width, y: f32(cursor.line) * b.line_height } }
		t.events << InternalEvent{ kind: .vi_motion, motion: m }
		return
	}
	mut scroll := ?Scroll(none)
	match name {
		'g' { scroll = Scroll{ kind: .top } }
		'G' { scroll = Scroll{ kind: .bottom } }
		'b' {
			if key.modifiers.control { scroll = Scroll{ kind: .page_up } }
		}
		'f' {
			if key.modifiers.control { scroll = Scroll{ kind: .page_down } }
		}
		'd' {
			if key.modifiers.control {
				scroll = Scroll{ kind: .delta, amount: -int(t.last_content.terminal_bounds.line_height) / 2 }
			}
		}
		'u' {
			if key.modifiers.control {
				scroll = Scroll{ kind: .delta, amount: int(t.last_content.terminal_bounds.line_height) / 2 }
			}
		}
		else {}
	}
	if s := scroll {
		t.events << InternalEvent{ kind: .scroll, scroll: s }
		return
	}
	match name {
		'v' { t.set_selection(Selection.new(.simple, t.last_content.cursor.point, .right)) }
		'V' { t.set_selection(Selection.new(.lines, t.last_content.cursor.point, .right)) }
		'escape' { t.set_selection(none) }
		'y' { t.copy(false) }
		'i' {
			t.scroll_to_bottom()
			t.toggle_vi_mode()
		}
		else {}
	}
}

// Translated terminal.rs:L2453:C152
// Keep default terminal behavior
pub fn (mut t Terminal) try_keystroke(key &Keystroke, option_as_meta bool) bool {
	if t.vi_mode {
		t.vi_motion(key)
		return true
	}
	r := t.host.call(NativeRequest{ op: .to_esc_str, keystroke: key.clone(), mode: t.last_content.mode, boolean: option_as_meta }) or { panic(err) }
	if text := r.optional_text {
		t.input(text.bytes())
		return true
	}
	return false
}

pub fn (mut t Terminal) try_modifiers_change(modifiers Modifiers, mode MouseInputMode, c &UiContext) {
	t.schedule_find_hyperlink(modifiers, c.mouse_position, mode, c)
}

// Translated terminal.rs:L2476:C153
// Paste text into the terminal
pub fn (mut t Terminal) paste(text &string) {
	pasted := if t.last_content.mode.contains(mode_bracketed_paste) {
		'\x1b[200~' + text.replace('\x1b', '') + '\x1b[201~'
	} else {
		text.replace('\r\n', '\r').replace('\n', '\r')
	}
	t.input(pasted.bytes())
}

pub fn (t &Terminal) focus_in() {
	if t.last_content.mode.contains(mode_focus_in_out) { t.write_to_pty('\x1b[I'.bytes()) }
}

pub fn (t &Terminal) focus_out() {
	if t.last_content.mode.contains(mode_focus_in_out) { t.write_to_pty('\x1b[O'.bytes()) }
}

pub fn (t &Terminal) vi_mode_enabled() bool { return t.vi_mode }
