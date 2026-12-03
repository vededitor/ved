// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import net.urllib
import encoding.utf8

// Translated terminal.rs:L1626:C107
// Minimum pointer movement before a left click begins a selection. This keeps
// Translated terminal.rs:L1627:C108
// a click that jitters by a pixel or two (such as the window-focusing click)
// Translated terminal.rs:L1628:C109
// from starting a selection and, with `copy_on_select` enabled, clobbering the
// Translated terminal.rs:L1629:C110
// clipboard. Mirrors the drag threshold used by gpui's `div` element.
pub fn (mut t Terminal) process_pty_event(event PtyEvent, c &UiContext) {
	if !t.output_events || event.generation == t.output_generation {
		t.process_event(event.event, c)
	} else {
		drop_owned(event)
	}
}

// Translated terminal.rs:L1646:C111
// ignore default shell program title change as windows always sends those events
// Translated terminal.rs:L1647:C112
// and it would end up showing the shell executable path in breadcrumbs
// Translated terminal.rs:L1671:C113
// The terminal only supports pasting strings, not images.
// Translated terminal.rs:L1691:C114
// NOOP, Handled in render
// Translated terminal.rs:L1702:C115
// It's important that the color request is processed here to retain relative order
// Translated terminal.rs:L1703:C116
// with other PTY writes. Otherwise applications might witness out-of-order
// Translated terminal.rs:L1704:C117
// responses to requests. For example: An application sending `OSC 11 ; ? ST`
// Translated terminal.rs:L1705:C118
// (color request) followed by `CSI c` (request device attributes) would receive
// Translated terminal.rs:L1706:C119
// the response to `CSI c` first.
// Translated terminal.rs:L1707:C120
// Instead of locking, we could store the colors in `self.last_content`. But then
// Translated terminal.rs:L1708:C121
// we might respond with out of date value if a "set color" sequence is immediately
// Translated terminal.rs:L1709:C122
// followed by a color request sequence.
pub fn (mut t Terminal) process_event(event BackendEvent, c &UiContext) {
	defer { drop_owned(event) }
	match event.kind {
		.title {
			if t.is_shell_program(&event.text) { return }
			t.breadcrumb_text = event.text.clone()
			t.host.emit(Event{ kind: .breadcrumbs_changed })
		}
		.reset_title {
			t.breadcrumb_text = ''
			t.host.emit(Event{ kind: .breadcrumbs_changed })
		}
		.clipboard_store {
			t.host.effect(NativeRequest{ op: .clipboard_write, text: event.text.clone() })
		}
		.clipboard_load {
			clipboard := t.host.call(NativeRequest{ op: .clipboard_read }) or { panic(err) }
			formatted := t.host.call(NativeRequest{ op: .format_clipboard, id: event.formatter_handle_id(), text: clipboard.optional_text or { '' } }) or { panic(err) }
			t.write_to_pty(formatted.text.bytes())
		}
		.pty_write { t.write_to_pty(event.text.bytes()) }
		.text_area_size_request {
			r := t.host.call(NativeRequest{ op: .format_bounds, id: event.formatter_handle_id(), bounds: t.last_content.terminal_bounds }) or { panic(err) }
			t.write_to_pty(r.text.bytes())
		}
		.cursor_blinking_change {
			blinking := (t.host.call(NativeRequest{ op: .cursor_blinking, id: t.term.id }) or { panic(err) }).boolean
			t.host.emit(Event{ kind: .blink_changed, boolean: blinking })
		}
		.bell { t.host.emit(Event{ kind: .bell }) }
		.exit { t.register_task_finished(none, c) }
		.mouse_cursor_dirty {}
		.wakeup {
			t.detect_init_command_startup_marker()
			t.host.emit(Event{ kind: .wakeup })
			if info := t.process_info_owner() {
				defer { drop_owned(info) }
				t.host.effect(NativeRequest{ op: .refresh_process_title, id: info.id })
			}
		}
		.color_request {
			// Preserve request order with PTY writes, including OSC colors followed by
			// device-attribute queries. Read the live palette, never a stale snapshot.
			palette := t.host.call(NativeRequest{ op: .palette_color, id: t.term.id, number: event.index }) or { panic(err) }
			color := palette.rgb or { hsla_rgb(get_color_at_index(event.index, &c.theme)) }
			r := t.host.call(NativeRequest{ op: .format_color, id: event.formatter_handle_id(), rgb: color }) or { panic(err) }
			t.write_to_pty(r.text.bytes())
		}
		.child_exit { t.register_task_finished(event.exit_status, c) }
	}
}

// The caller's foreground executor invokes this pump after a channel wakeup.
// First event is immediate. Subsequent events use the original 4ms batching,
// >100-event cap, wakeup coalescing and yield order.
pub fn (mut t Terminal) poll_event_loop(c &UiContext) ! {
	receiver := t.receiver_owner() or { return }
	defer { drop_owned(receiver) }
	first := t.host.call(NativeRequest{ op: .poll_event, id: receiver.id })!
	if event := first.event { t.process_pty_event(event.clone(), c) } else { return }
	for {
		started := (t.host.call(NativeRequest{ op: .now_ms })!).value
		mut events := []PtyEvent{}
		mut wakeup := ?u64(none)
		for {
			now := (t.host.call(NativeRequest{ op: .now_ms })!).value
			if now - started >= 4 { break }
			next := t.host.call(NativeRequest{ op: .poll_event, id: receiver.id, timeout_ms: 4 - (now - started) })!
			if event := next.event {
				if event.event.kind == .wakeup {
					wakeup = event.generation
				} else {
					events << event.clone()
				}
				if events.len > 100 { break }
			} else {
				break
			}
		}
		if events.len == 0 && wakeup == none {
			t.host.effect(NativeRequest{ op: .yield_executor })
			break
		}
		if generation := wakeup {
			t.process_pty_event(PtyEvent{ event: BackendEvent{ kind: .wakeup }, generation: generation }, c)
		}
		for events.len > 0 {
			event := events.pop_left()
			t.process_pty_event(event, c)
		}
		t.host.effect(NativeRequest{ op: .yield_executor })
	}
}

pub fn (t &Terminal) selection_started() bool { return t.selection_phase == .selecting }

// Translated terminal.rs:L1754:C123
// If there are matches we need to emit a wake up event to
// Translated terminal.rs:L1755:C124
// invalidate the matches and recalculate their locations
// Translated terminal.rs:L1756:C125
// in the new terminal layout
// Translated terminal.rs:L1874:C126
// history_size must be read here since process_hyperlink cannot lock term
// Translated terminal.rs:L1875:C127
// (sync() already holds the lock when dispatching events)
pub fn (mut t Terminal) process_terminal_event(e &InternalEvent, mode MouseInputMode, c &UiContext) {
	match e.kind {
		.resize {
			bounds := normalize_terminal_bounds(e.bounds)
			columns_changed := t.last_content.terminal_bounds.num_columns() != bounds.num_columns()
			t.last_content.terminal_bounds = bounds
			if sender := t.pty_sender_owner() {
				defer { drop_owned(sender) }
				t.host.effect(NativeRequest{ op: .pty_resize, id: sender.id, bounds: bounds })
			}
			t.host.effect(NativeRequest{ op: .resize, id: t.term.id, bounds: bounds })
			if columns_changed { t.reset_cwd_history() }
			if t.matches.len > 0 { t.host.emit(Event{ kind: .wakeup }) }
		}
		.clear {
			t.host.effect(NativeRequest{ op: .clear_saved_screen, id: t.term.id })
			t.reset_cwd_history()
			t.host.emit(Event{ kind: .wakeup })
		}
		.scroll {
			t.host.effect(NativeRequest{ op: .scroll_display, id: t.term.id, scroll: e.scroll })
			t.refresh_hovered_word(mode, c)
			if t.vi_mode {
				t.host.effect(NativeRequest{ op: .update_vi_cursor_for_scroll, id: t.term.id, scroll: e.scroll })
				reply := t.host.call(NativeRequest{ op: .update_selection_to_vi_cursor, id: t.term.id }) or { panic(err) }
				if head := reply.selection_head {
					t.write_primary(c)
					t.selection_head = head
					t.host.emit(Event{ kind: .selections_changed })
				}
			}
		}
		.set_selection {
			t.host.effect(NativeRequest{ op: .set_selection, id: t.term.id, selection: e.selection })
			t.write_primary(c)
			if selection := e.selection { t.selection_head = selection.head }
			t.host.emit(Event{ kind: .selections_changed })
		}
		.update_selection {
			metrics := t.metrics()
			reply := t.host.call(NativeRequest{ op: .grid_point_and_side, position: e.position, bounds: t.last_content.terminal_bounds, number: metrics.display_offset }) or { panic(err) }
			updated := t.host.call(NativeRequest{ op: .update_selection, id: t.term.id, point: reply.point, side: reply.side }) or { panic(err) }
			if updated.boolean {
				t.write_primary(c)
				t.selection_head = reply.point
				t.host.emit(Event{ kind: .selections_changed })
			}
		}
		.copy {
			if text := t.selection_text() {
				t.host.effect(NativeRequest{ op: .clipboard_write, text: text })
				if !(e.keep_selection or { c.settings.keep_selection_on_copy }) {
					t.events << InternalEvent{ kind: .set_selection }
				}
			}
		}
		.scroll_to_point {
			t.host.effect(NativeRequest{ op: .scroll_to_point, id: t.term.id, point: e.point })
			t.refresh_hovered_word(mode, c)
		}
		.move_vi_cursor_to_point {
			t.host.effect(NativeRequest{ op: .vi_goto_point, id: t.term.id, point: e.point })
			t.refresh_hovered_word(mode, c)
		}
		.toggle_vi_mode {
			t.vi_mode = !t.vi_mode
			t.host.effect(NativeRequest{ op: .toggle_vi_mode, id: t.term.id })
		}
		.vi_motion {
			t.host.effect(NativeRequest{ op: .vi_motion, id: t.term.id, motion: e.motion })
		}
		.find_hyperlink {
			metrics := t.metrics()
			point := (t.host.call(NativeRequest{ op: .grid_point, position: e.position, bounds: t.last_content.terminal_bounds, number: metrics.display_offset }) or { panic(err) }).point
			if link := t.find_hyperlink_at_point(point) {
				t.process_hyperlink(link, e.open, metrics.history_size, c)
			} else {
				t.clear_hyperlink()
			}
		}
		.process_hyperlink {
			if link := e.hyperlink {
				t.process_hyperlink(link.clone(), e.open, t.metrics().history_size, c)
			}
		}
	}
}

pub fn (mut t Terminal) process_hyperlink(link HyperlinkMatch, open bool, history_size int, c &UiContext) {
	previous := clone_optional(t.last_content.last_hovered_word)
	t.last_content.last_hovered_word = none
	directory := t.cwd_at_line(link.range.start().line, history_size)
	mut target := NavigationTarget{}
	if link.is_url && link.text.starts_with('file://') {
		path := link.text[7..]
		candidate := urllib.path_unescape(path.clone()) or { path.clone() }
		decoded := if utf8.validate_str(candidate) { candidate.clone() } else { path.clone() }
		target = NavigationTarget{ kind: .path_like, path: PathLikeTarget{ maybe_path: decoded, working_directory: directory } }
	} else if link.is_url {
		target = NavigationTarget{ kind: .url, url: link.text.clone() }
	} else {
		target = NavigationTarget{ kind: .path_like, path: PathLikeTarget{ maybe_path: link.text.clone(), working_directory: directory } }
	}
	if open {
		t.host.emit(Event{ kind: .open, target: target })
	} else {
		t.update_selected_word(previous, link.range, link.text.clone(), target, c)
	}
}

pub fn (mut t Terminal) clear_hyperlink() {
	if t.has_hovered_word() {
		t.last_content.last_hovered_word = none
		t.host.emit(Event{ kind: .new_navigation_target })
	}
}

pub fn (mut t Terminal) find_hyperlink_at_point(point Point) ?HyperlinkMatch {
	r := t.host.call(NativeRequest{ op: .find_from_terminal_point, id: t.term.id, point: point, regexes: t.template.path_hyperlink_regexes.clone(), timeout_ms: t.template.path_hyperlink_timeout_ms, path_style: t.path_style }) or { panic(err) }
	return r.hyperlink
}

pub fn (mut t Terminal) update_selected_word(previous ?HoveredWord, r Range, word string, target NavigationTarget, _ &UiContext) {
	if old := previous {
		if old.word == word && old.word_match == r {
			t.last_content.last_hovered_word = old.clone()
			return
		}
	}
	id := t.next_link_id()
	t.last_content.last_hovered_word = HoveredWord{ word: word, word_match: r, id: id }
	t.host.emit(Event{ kind: .new_navigation_target, target: target })
	t.host.notify()
}

pub fn (mut t Terminal) next_link_id() u64 {
	id := t.next_link_id_value
	t.next_link_id_value++
	return id
}

pub fn (t &Terminal) last_content_view() Content { return t.last_content.clone() }

pub fn (mut t Terminal) set_cursor_shape(shape SettingsCursorShape) {
	t.term_config.cursor_shape = shape
	t.host.effect(NativeRequest{ op: .apply_config, id: t.term.id, config: t.term_config.clone() })
}

// Translated terminal.rs:L1981:C128
// Normalizes line endings so text captured outside a PTY starts each line at column zero.
// Translated terminal.rs:L1982:C129
// Source comment separator retained.
// Translated terminal.rs:L1983:C130
// Safe for chunked streams: a CRLF split across calls gains a second CR, which has no effect.
pub fn (mut t Terminal) write_output(bytes &[]u8) {
	mut lf := LfState{}
	converted := convert_lf_to_crlf(bytes, mut lf)
	if t.output_parser == none {
		r := t.host.call(NativeRequest{ op: .new_parser }) or { panic(err) }
		t.output_parser = new_handle(r.id, .parser, &t.host)
	}
	if parser_id := t.output_parser_id() {
		t.host.effect(NativeRequest{ op: .parse_output, id: t.term.id, second_id: parser_id, bytes: converted })
	}
	t.detect_init_command_startup_marker()
	t.host.emit(Event{ kind: .wakeup })
}

// Translated terminal.rs:L1996:C131
// Replaces all display-only output while retaining the terminal entity and its dimensions.
// Translated terminal.rs:L2018:C132
// The new emulator already has the latest requested size; older resizes can truncate it.
pub fn (mut t Terminal) replace_display_output(bytes &[]u8) ! {
	if t.terminal_type != .display_only || t.subprocess != none {
		return error('cannot replace output of a process-backed terminal')
	}
	if !t.output_events { return error('display-only terminal has no output event channel') }
	if t.output_generation == u64(-1) { return error('display output generation exhausted') }
	generation := t.output_generation + 1
	bounds := t.last_content.terminal_bounds
	receiver := t.receiver_owner() or { return error('display-only terminal has no output event channel') }
	defer { drop_owned(receiver) }
	r := t.host.call(NativeRequest{ op: .new_term, config: t.term_config.clone(), bounds: bounds, second_id: receiver.id, generation: generation, alternate_scroll: t.template.alternate_scroll })!
	t.output_generation = generation
	t.term = new_handle(r.id, .term, &t.host)
	t.output_parser = none
	// Pending resizes belong to the old grid and must never truncate replacement.
	t.events.clear()
	t.last_content = Content{ terminal_bounds: bounds }
	t.last_mouse = none
	t.mouse_down_position = none
	t.matches.clear()
	t.selection_head = none
	t.breadcrumb_text = ''
	t.scroll_px = 0
	t.next_link_id_value = 0
	t.selection_phase = .ended
	t.vi_mode = false
	t.last_hyperlink_search_position = none
	t.mouse_down_hyperlink = none
	t.cwd_history.clear()
	t.pending_cwd_boundary = none
	t.write_output(bytes)
	blinking := (t.host.call(NativeRequest{ op: .cursor_blinking, id: t.term.id })!).boolean
	t.host.emit(Event{ kind: .blink_changed, boolean: blinking })
	t.host.emit(Event{ kind: .breadcrumbs_changed })
	t.host.emit(Event{ kind: .new_navigation_target })
	t.host.emit(Event{ kind: .output_replaced })
}

pub fn (t &Terminal) total_lines() int { return t.metrics().total_lines }

pub fn (t &Terminal) viewport_lines() int { return t.metrics().screen_lines }

pub fn (t &Terminal) used_lines() int { return t.metrics().used_lines }

// Translated terminal.rs:L2490:C154
// Note that the ordering of events matters for event processing
// Translated terminal.rs:L2500:C155
// Because refresh_hovered_word() may result
// Translated terminal.rs:L2501:C156
// in new events, but will not trigger a repaint
pub fn (mut t Terminal) sync(mode MouseInputMode, c &UiContext) {
	// Clone the owner before taking the native lock so callbacks may mutate the
	// Terminal without aliasing its resource field. The guard releases at scope exit.
	term := t.term.clone()
	defer { drop_owned(term) }
	locked := t.host.call(NativeRequest{ op: .lock_term, id: term.id }) or { panic(err) }
	guard := new_handle(locked.id, .term_guard, &t.host)
	for t.events.len > 0 {
		event := t.events.pop_left()
		t.process_terminal_event(&event, mode, c)
	}
	t.last_content = t.snapshot()
	if t.last_content.grid_lines_change == .changed {
		assert t.last_content.last_hovered_word == none
		t.refresh_hovered_word(mode, c)
		if t.events.len > 0 { t.host.emit(Event{ kind: .wakeup }) }
	}
	drop_owned(guard)
}

pub fn (t &Terminal) with_renderable_cells[R](callback fn ([]IndexedCell) R) R {
	// Give the callback an owning snapshot. It may retain those cells without
	// borrowing an unlocked native grid or a temporary reply field.
	reply := t.host.call(NativeRequest{ op: .renderable_cells, id: t.term.id }) or { panic(err) }
	return callback(reply.cells)
}

pub fn (t &Terminal) get_content() string {
	return (t.host.call(NativeRequest{ op: .content_text, id: t.term.id }) or { panic(err) }).text
}

pub fn (t &Terminal) last_n_non_empty_lines(n int) []string {
	return (t.host.call(NativeRequest{ op: .last_non_empty_lines, id: t.term.id, count: n }) or { panic(err) }).strings
}

pub fn (t &Terminal) find_matches(search Search) MatchTask {
	return MatchTask{ host: t.host.clone(), term: t.term.clone(), search: search }
}

pub struct MatchTask {
	host   Host
	term   NativeHandle
	search Search
}

pub fn (task &MatchTask) run() ![]Range {
	return (task.host.call(NativeRequest{ op: .search_matches, id: task.term.id, search: task.search.clone() })!).ranges
}

fn (t &Terminal) has_hovered_word() bool { return t.last_content.last_hovered_word != none }
