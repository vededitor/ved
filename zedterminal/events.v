// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

pub fn (mut t Terminal) process_pty_event(event BackendEvent) ! {
	if t.output_events_tx.len == 0 || event.generation == t.output_generation { t.process_event(event)! }
}
pub fn (mut t Terminal) process_event(event BackendEvent) ! {
	match event.kind {
		.title {
			if t.host.platform == .windows {
				if shell := t.shell_program { if shell == event.text { return } }
			}
			t.breadcrumb_text = event.text
			t.emit(.breadcrumbs_changed)!
		}
		.reset_title { t.breadcrumb_text = ''; t.emit(.breadcrumbs_changed)! }
		.clipboard_store { t.native_effect(NativeCall{kind: .write_clipboard, text: event.text})! }
		.clipboard_load {
			reply := t.host.call(NativeCall{kind: .read_clipboard})!
			text := reply.text or { '' }
			formatted := t.host.call(NativeCall{kind: .format_clipboard, handles: event.formatter, text: text.clone()})!
			t.write_to_pty(formatted.bytes)!
		}
		.pty_write { t.write_to_pty(event.text.bytes())! }
		.text_area_size_request {
			reply := t.host.call(NativeCall{kind: .format_text_area, handles: event.formatter, bounds: t.content.terminal_bounds})!
			t.write_to_pty(reply.bytes)!
		}
		.cursor_blinking_change { reply := t.call(.cursor_blinking)!; t.host.emit(Event{kind: .blink_changed, blinking: reply.flag})! }
		.bell { t.emit(.bell)! }
		.exit { t.register_task_finished(none)! }
		.mouse_cursor_dirty {}
		.wakeup {
			t.detect_init_command_startup_marker()!
			t.emit(.wakeup)!
			if t.terminal_type == .pty { t.native_effect(NativeCall{kind: .process_title_changed, handles: t.process_info.clone()})! }
		}
		.color_request {
			// Keep color replies in the same ordered queue as every other PTY response.
			palette := t.host.call(NativeCall{kind: .palette_color, handles: [t.term.clone()], index: event.index})!
			rgb := if palette.colors.len > 0 { palette.colors[0] } else { hsla_rgb(get_color_at_index(event.index, &t.host)) }
			formatted := t.host.call(NativeCall{kind: .format_color, handles: event.formatter, rgb: rgb})!
			t.write_to_pty(formatted.bytes)!
		}
		.child_exit { t.register_task_finished(event.exit_status)! }
	}
}
pub fn (t &Terminal) selection_started() bool { return t.selection_phase == .selecting }
fn (t &Terminal) write_primary_selection() ! {
	if t.host.platform in [.unix, .freebsd] {
		text := t.selection_text()!
		if value := text.value { t.native_effect(NativeCall{kind: .write_primary, text: value.clone()})! }
	}
}
fn (mut t Terminal) process_terminal_event(event InternalEvent, mode MouseInputMode, window WindowState) ! {
	match event.kind {
		.resize {
			bounds := normalize_terminal_bounds(event.bounds)
			columns_changed := t.content.terminal_bounds.num_columns() != bounds.num_columns()
			t.content.terminal_bounds = bounds
			if t.pty_resources.len > 0 { t.native_effect(NativeCall{kind: .pty_resize, handles: t.pty_resources.clone(), bounds: bounds})! }
			t.native_effect(NativeCall{kind: .resize, handles: [t.term.clone()], bounds: bounds})!
			if columns_changed { t.reset_cwd_history()! }
			if t.matches.len > 0 { t.emit(.wakeup)! }
		}
		.clear {
			t.native_effect(NativeCall{kind: .clear_saved_screen, handles: [t.term.clone()]})!
			t.reset_cwd_history()!
			t.emit(.wakeup)!
		}
		.scroll {
			t.native_effect(NativeCall{kind: .scroll_display, handles: [t.term.clone()], scroll: event.scroll})!
			t.refresh_hovered_word(mode, window)!
			if t.vi_enabled {
				t.native_effect(NativeCall{kind: .update_vi_cursor_for_scroll, handles: [t.term.clone()], scroll: event.scroll})!
				reply := t.call(.update_selection_to_vi_cursor)!
				if reply.flag {
					t.write_primary_selection()!
					t.selection_head = reply.point
					t.emit(.selections_changed)!
				}
			}
		}
		.set_selection {
			t.native_effect(NativeCall{kind: .set_selection, handles: [t.term.clone()], selection: event.selection})!
			t.write_primary_selection()!
			if selection := event.selection { t.selection_head = selection.head }
			t.emit(.selections_changed)!
		}
		.update_selection {
			offset := t.call(.display_offset)!
			reply := t.host.call(NativeCall{kind: .grid_point_and_side, handles: [t.term.clone()], position: event.position, bounds: t.content.terminal_bounds, count: offset.number})!
			updated := t.host.call(NativeCall{kind: .update_selection, handles: [t.term.clone()], point: reply.point, side: reply.side})!
			if updated.flag { t.write_primary_selection()!; t.selection_head = reply.point; t.emit(.selections_changed)! }
		}
		.copy {
			text := t.selection_text()!
			if value := text.value {
				t.native_effect(NativeCall{kind: .write_clipboard, text: value.clone()})!
				if !(event.keep_selection or { t.host.settings.keep_selection_on_copy }) { t.set_selection(none) }
			}
		}
		.scroll_to_point { t.native_effect(NativeCall{kind: .scroll_to_point, handles: [t.term.clone()], point: event.point})!; t.refresh_hovered_word(mode, window)! }
		.move_vi_cursor_to_point { t.native_effect(NativeCall{kind: .vi_goto_point, handles: [t.term.clone()], point: event.point})!; t.refresh_hovered_word(mode, window)! }
		.toggle_vi_mode { t.vi_enabled = !t.vi_enabled; t.native_effect(NativeCall{kind: .toggle_vi_mode, handles: [t.term.clone()]})! }
		.vi_motion { t.native_effect(NativeCall{kind: .vi_motion, handles: [t.term.clone()], motion: event.motion})! }
		.find_hyperlink {
			offset := t.call(.display_offset)!
			projection := t.host.call(NativeCall{kind: .grid_point_and_side, position: event.position, bounds: t.content.terminal_bounds, count: offset.number})!
			point := projection.point
			found := t.find_hyperlink_at_point(point)!
			if found.len > 0 { history := t.call(.history_size)!; t.process_hyperlink(found[0].clone(), event.open, history.number)! }
			else { t.clear_hyperlink()! }
		}
		.process_hyperlink {
			if event.hyperlinks.len > 0 { history := t.call(.history_size)!; t.process_hyperlink(event.hyperlinks[0].clone(), event.open, history.number)! }
		}
	}
}
pub fn (mut t Terminal) process_hyperlink(link HyperlinkMatch, open bool, history int) ! {
	cwd := t.cwd_at_line(link.range.start.line, history)!
	mut target := NavigationTarget{}
	if link.is_url && !link.text.starts_with('file://') {
		target = NavigationTarget{kind: .url, text: link.text.clone()}
	} else {
		mut path := link.text.clone()
		if link.is_url && path.starts_with('file://') {
			path = path[7..].clone()
			if reply := t.host.call(NativeCall{kind: .percent_decode, text: path.clone()}) {
				if decoded := reply.text { path = decoded.clone() }
			}
		}
		target = NavigationTarget{kind: .path_like, text: path, working_directory: cwd.value}
	}
	if open { t.content.last_hovered_word.clear(); t.host.emit(Event{kind: .open, targets: [target]})! }
	else { t.update_selected_word(link.range, link.text, target)! }
}
pub fn (mut t Terminal) clear_hyperlink() ! {
	if t.content.last_hovered_word.len > 0 { t.content.last_hovered_word.clear(); t.host.emit(Event{kind: .new_navigation_target})! }
}
pub fn (t &Terminal) find_hyperlink_at_point(point Point) ![]HyperlinkMatch {
	mut handles := [t.term.clone()]
	handles << t.hyperlink_regex_searches.clone()
	reply := t.host.call(NativeCall{kind: .find_hyperlink, handles: handles, point: point, flag: t.path_windows})!
	return reply.links
}
fn (mut t Terminal) update_selected_word(range Range, word string, target NavigationTarget) ! {
	if t.content.last_hovered_word.len > 0 {
		if t.content.last_hovered_word[0].word == word && t.content.last_hovered_word[0].word_match == range { return }
	}
	id := t.next_link_id()
	t.content.last_hovered_word = [HoveredWord{word: word, word_match: range, id: id}]
	t.host.emit(Event{kind: .new_navigation_target, targets: [target]})!
	t.host.notify()!
}
pub fn (mut t Terminal) next_link_id() u64 { id := t.link_id; t.link_id = if id == u64(0xffffffffffffffff) { u64(0) } else { id+1 }; return id }
pub fn (t &Terminal) last_content() &Content { return &t.content }
pub fn (mut t Terminal) set_cursor_shape(shape CursorShape) ! {
	t.term_config.cursor_shape = shape
	t.native_effect(NativeCall{kind: .apply_config, handles: [t.term.clone()], config: t.term_config})!
}
pub fn (mut t Terminal) write_output(bytes &[]u8) ! {
	mut previous := false
	converted := convert_lf_to_crlf(bytes, mut previous)
	if t.output_processor.len == 0 { t.output_processor << one_handle(t.host.call(NativeCall{kind: .new_output_parser})!)! }
	t.native_effect(NativeCall{kind: .parse_output, handles: [t.term.clone(), t.output_processor[0].clone()], bytes: converted})!
	t.detect_init_command_startup_marker()!
	t.emit(.wakeup)!
}
pub fn (mut t Terminal) replace_display_output(bytes &[]u8) ! {
	if t.terminal_type != .display_only || t.subprocess.len != 0 { return error('cannot replace output of a process-backed terminal') }
	if t.output_events_tx.len == 0 { return error('display-only terminal has no output event channel') }
	if t.output_generation == u64(0xffffffffffffffff) { return error('display output generation exhausted') }
	generation := t.output_generation + 1
	bounds := t.content.terminal_bounds
	term := one_handle(t.host.call(NativeCall{kind: .new_term, handles: t.output_events_tx.clone(), config: t.term_config, bounds: bounds, flag: t.template.alternate_scroll, generation: generation})!)!
	t.output_generation = generation
	t.term = term
	t.output_processor.clear()
	// A new grid already has the latest requested dimensions; older resizes truncate it.
	t.events.clear()
	t.content = Content{terminal_bounds: bounds}
	t.last_mouse = none
	t.mouse_down_position = none
	t.matches.clear()
	t.selection_head = none
	t.breadcrumb_text = ''
	t.scroll_px = 0
	t.link_id = 0
	t.selection_phase = .ended
	t.hyperlink_regex_searches = [one_handle(t.host.call(NativeCall{kind: .new_regexes, strings: t.template.path_hyperlink_regexes.clone(), delay_ms: t.template.path_hyperlink_timeout_ms})!)!]
	t.vi_enabled = false
	t.last_hyperlink_search_position = none
	t.mouse_down_hyperlink.clear()
	t.cwd_history.clear()
	t.pending_cwd_boundary = none
	t.write_output(bytes)!
	reply := t.call(.cursor_blinking)!
	t.host.emit(Event{kind: .blink_changed, blinking: reply.flag})!
	t.emit(.breadcrumbs_changed)!
	t.emit(.new_navigation_target)!
	t.emit(.output_replaced)!
}
pub fn (t &Terminal) total_lines() !int { return t.call(.total_lines)!.number }
pub fn (t &Terminal) viewport_lines() !int { return t.call(.screen_lines)!.number }
pub fn (t &Terminal) used_lines() !int { return t.call(.used_lines)!.number }
pub fn (mut t Terminal) activate_match(index int) {
	if index < 0 || index >= t.matches.len { return }
	r := t.matches[index]
	t.set_selection(simple_range(r))
	if t.vi_enabled { t.events << InternalEvent{kind: .move_vi_cursor_to_point, point: r.end} }
	else { t.events << InternalEvent{kind: .scroll_to_point, point: r.start} }
}
pub fn (mut t Terminal) select_matches(matches &[]Range) {
	mut selected := []Range{}
	for r in t.matches { if r in matches { selected << r } }
	for r in selected { t.set_selection(simple_range(r)) }
}
pub fn (mut t Terminal) select_all() ! {
	reply := t.call(.full_content_range)!
	if r := reply.selection_range { t.set_selection(simple_range(r)) }
}
pub fn (mut t Terminal) set_selection(selection ?Selection) { t.events << InternalEvent{kind: .set_selection, selection: selection} }
pub fn (mut t Terminal) copy(keep ?bool) { t.events << InternalEvent{kind: .copy, keep_selection: keep} }
pub fn (mut t Terminal) clear() { t.events << InternalEvent{kind: .clear} }
pub fn (mut t Terminal) shrink_to_used() ! { _ = t.call(.shrink_to_used)! }
pub fn (mut t Terminal) scroll_line_up() { t.scroll_up_by(1) }
pub fn (mut t Terminal) scroll_up_by(lines int) { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .delta, delta: lines}} }
pub fn (mut t Terminal) scroll_line_down() { t.scroll_down_by(1) }
pub fn (mut t Terminal) scroll_down_by(lines int) { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .delta, delta: -lines}} }
pub fn (mut t Terminal) scroll_page_up() { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .page_up}} }
pub fn (mut t Terminal) scroll_page_down() { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .page_down}} }
pub fn (mut t Terminal) scroll_to_top() { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .top}} }
pub fn (mut t Terminal) scroll_to_bottom() { t.events << InternalEvent{kind: .scroll, scroll: Scroll{kind: .bottom}} }
pub fn (t &Terminal) scrolled_to_top() bool { return t.content.scrolled_to_top }
pub fn (t &Terminal) scrolled_to_bottom() bool { return t.content.scrolled_to_bottom }
pub fn (mut t Terminal) set_size(bounds TerminalBounds) {
	new_bounds := normalize_terminal_bounds(bounds)
	old := t.content.terminal_bounds
	t.content.terminal_bounds = new_bounds
	if old.num_lines() == new_bounds.num_lines() && old.num_columns() == new_bounds.num_columns() && old.cell_width == new_bounds.cell_width && old.line_height == new_bounds.line_height { return }
	event := InternalEvent{kind: .resize, bounds: new_bounds}
	if t.events.len > 0 && t.events[t.events.len-1].kind == .resize { t.events[t.events.len-1] = event }
	else { t.events << event }
}
pub fn (mut t Terminal) sync(mode MouseInputMode, window WindowState) ! {
	// Lock is owned for this scope; every local event runs in its original order.
	t.native_effect(NativeCall{kind: .lock_term, handles: [t.term.clone()]})!
	defer { t.native_effect(NativeCall{kind: .unlock_term, handles: [t.term.clone()]}) or {} }
	for t.events.len > 0 { event := t.events.pop_left(); t.process_terminal_event(event, mode, window)! }
	t.content = t.refresh_content()!
	if t.content.grid_lines_change == .changed {
		assert t.content.last_hovered_word.len == 0
		t.refresh_hovered_word(mode, window)!
		if t.events.len > 0 { t.emit(.wakeup)! }
	}
}
pub fn (t &Terminal) with_renderable_cells[R](callback fn (&[]IndexedCell) R) !R {
	t.native_effect(NativeCall{kind: .lock_term, handles: [t.term.clone()]})!
	defer { t.native_effect(NativeCall{kind: .unlock_term, handles: [t.term.clone()]}) or {} }
	snapshot := t.refresh_content()!
	return callback(&snapshot.cells)
}
pub fn (t &Terminal) get_content() !string { reply := t.call(.content_text)!; return reply.text or { '' } }
pub fn (t &Terminal) last_n_non_empty_lines(n int) ![]string {
	return t.host.call(NativeCall{kind: .last_non_empty_lines, handles: [t.term.clone()], count: n})!.strings
}
pub fn (t &Terminal) find_matches(search Search) ![]Range {
	// A cloned term handle retains the shared grid until the host finishes its background search.
	return t.host.call(NativeCall{kind: .search_matches, handles: [t.term.clone(), search.native]})!.ranges
}
