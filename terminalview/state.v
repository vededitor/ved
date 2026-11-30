// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

import sync.arc
import encoding.utf8

pub fn viewport_line_for_point(point Point, display_offset u64) ?u64 {
	offset := if display_offset > 2147483647 { i64(2147483647) } else { i64(display_offset) }
	line := if i64(point.line) + offset > 2147483647 {
		i64(2147483647)
	} else {
		i64(point.line) + offset
	}
	if line < 0 { return none }
	return u64(line)
}

pub fn content_mode_is_scrollable(mode &ContentMode) bool { return mode.kind == .scrollable }

pub fn initialize(mut host Host) ! {
	host_effect(HostCall{ kind: .init_terminal_panel }, mut host)!
	host_effect(HostCall{ kind: .register_serializable_item, texts: ['Terminal'] }, mut host)!
	host.detached_subscriptions << reply_handle(host.call(HostCall{ kind: .observe_new_workspaces })!)!
}

pub fn observed_workspace(workspace &NativeHandle, mut host Host) ! {
	host_effect(HostCall{ kind: .register_deploy, handles: [clone_native(workspace)] }, mut host)!
}

pub fn new_view(terminal NativeHandle, workspace WeakNative, workspace_id ?u64, project WeakNative, mut host Host) !ViewRef {
	id := host.next_view_id
	host.next_view_id++
	view := ViewRef{ id: id, core: arc.new(ViewCore{ state: ViewStorage{} }) }
	state := terminal_view_new(&view, terminal, workspace, workspace_id, project, mut host)!
	mut core := view.core.get()
	lock core.state {
		core.state.values << state
	}
	return view
}

pub fn terminal_view_new(entity &ViewRef, terminal NativeHandle, workspace WeakNative, workspace_id ?u64, project WeakNative, mut host Host) !TerminalView {
	identity := [downgrade_view(entity)]
	terminal_subscriptions := subscribe_for_terminal_events(&terminal, &workspace, &identity, mut host)!
	focus_handle := reply_handle(host.call(HostCall{ kind: .create_focus })!)!
	focus_in := reply_handle(host.call(HostCall{ kind: .subscribe_focus_in, handles: [clone_native(&focus_handle)], view: identity.clone() })!)!
	focus_out := reply_handle(host.call(HostCall{ kind: .subscribe_focus_out, handles: [clone_native(&focus_handle)], view: identity.clone() })!)!
	scroll := reply_handle(host.call(HostCall{ kind: .create_scroll, handles: [clone_native(&terminal)] })!)!
	blink_manager := reply_handle(host.call(HostCall{ kind: .create_blink, count: cursor_blink_interval_ms, blink_predicate: blink_allowed })!)!
	observe_blink := reply_handle(host.call(HostCall{ kind: .observe_blink, handles: [clone_native(&blink_manager)], view: identity.clone() })!)!
	observe_settings := reply_handle(host.call(HostCall{ kind: .observe_settings, view: identity.clone() })!)!
	return TerminalView{
		terminal:               clone_native(&terminal)
		workspace:              clone_weak_native(&workspace)
		project:                clone_weak_native(&project)
		focus_handle:           focus_handle
		blink_manager:          blink_manager
		cursor_shape:           host.settings.cursor_shape
		workspace_id:           workspace_id
		show_breadcrumbs:       host.settings.show_breadcrumbs
		self_handle:            identity
		scroll_handle:          [ScrollHandle{ native: scroll, cell: arc.new(ScrollCell{ state: ScrollData{} }) }]
		terminal_subscriptions: terminal_subscriptions
		subscriptions:          [
			focus_in,
			focus_out,
			observe_blink,
			observe_settings,
		]
	}
}

pub fn subscribe_for_terminal_events(terminal &NativeHandle, workspace &WeakNative, identity &[]WeakView, mut host Host) ![]NativeHandle {
	observe := reply_handle(host.call(HostCall{ kind: .observe_terminal, handles: [clone_native(terminal)], view: identity.clone() })!)!
	events := reply_handle(host.call(HostCall{ kind: .subscribe_terminal, handles: [clone_native(terminal)], weak_handles: [clone_weak_native(workspace)], view: identity.clone() })!)!
	return [observe, events]
}

pub fn blink_allowed(host &Host) bool { return host.settings.blinking != .off }

pub fn terminal_view_focus_handle(view &TerminalView) NativeHandle {
	return clone_native(&view.focus_handle)
}

pub fn terminal_view_entity(view &TerminalView) NativeHandle { return clone_native(&view.terminal) }

pub fn terminal_view_terminal(view &TerminalView) NativeHandle {
	return clone_native(&view.terminal)
}

pub fn terminal_view_set_embedded_mode(mut view TerminalView, max_lines ?u64, mut host Host) ! {
	view.mode = TerminalMode{ kind: .embedded, max_lines_when_unfocused: max_lines }
	notify(view, mut host)!
}

pub fn terminal_view_set_background_corner_radii(mut view TerminalView, radii ?Corners, mut host Host) ! {
	view.background_corner_radii = radii
	notify(view, mut host)!
}

pub fn terminal_view_set_content_top_padding(mut view TerminalView, padding f32, mut host Host) ! {
	view.content_top_padding = padding
	notify(view, mut host)!
}

pub fn terminal_view_content_background_corner_radii(view &TerminalView, mode &ContentMode, host &Host) Corners {
	mut radii := view.background_corner_radii or { Corners{} }
	if content_mode_is_scrollable(mode) && scrollbar_visibility(host) != .never {
		radii.top_right = 0
		radii.bottom_right = 0
	}
	return radii
}

pub fn terminal_view_is_read_only(view &TerminalView) bool { return view.read_only }

pub fn terminal_view_with_read_only(view TerminalView, read_only bool) TerminalView {
	mut result := view
	result.read_only = read_only
	return result
}

pub fn terminal_view_mouse_input_mode(view &TerminalView) MouseInputMode {
	return if view.read_only {
		MouseInputMode.local_selection
	} else {
		MouseInputMode.report_to_terminal
	}
}

pub fn terminal_view_set_show_workspace_actions(mut view TerminalView, show bool, mut host Host) ! {
	view.show_workspace_actions = show
	notify(view, mut host)!
}

pub fn terminal_view_shows_workspace_actions(view &TerminalView) bool {
	return view.show_workspace_actions or { view.mode.kind != .embedded }
}

pub fn terminal_view_content_mode(view &TerminalView, mut host Host) !ContentMode {
	if view.mode.kind == .standalone { return ContentMode{ kind: .scrollable } }
	terminal := host.read_terminal(&view.terminal)!
	if terminal.total_lines > max_embedded_lines { return ContentMode{ kind: .scrollable } }
	mut displayed := min_u64(terminal.used_lines, terminal.total_lines)
	if view.focus_handle.id != host.focused {
		if maximum := view.mode.max_lines_when_unfocused { displayed = min_u64(displayed, maximum) }
	}
	return ContentMode{ kind: .inline_content, displayed_lines: displayed, total_lines: terminal.total_lines }
}

pub fn terminal_view_set_marked_text(mut view TerminalView, text string, mut host Host) ! {
	if view.read_only { return }
	if text.len == 0 {
		terminal_view_clear_marked_text(mut view, mut host)!
		return
	}
	view.ime_state = [text]
	notify(view, mut host)!
}

pub fn terminal_view_marked_text_range(view &TerminalView) ?IndexRange {
	if view.ime_state.len == 0 { return none }
	mut length := u64(0)
	for rune_value in view.ime_state[0].runes() {
		length += if rune_value > 0xffff { u64(2) } else { u64(1) }
	}
	return IndexRange{ end: length }
}

pub fn terminal_view_clear_marked_text(mut view TerminalView, mut host Host) ! {
	if view.ime_state.len > 0 {
		view.ime_state.clear()
		notify(view, mut host)!
	}
}

pub fn terminal_view_commit_text(view &TerminalView, text string, mut host Host) ! {
	if !view.read_only && text.len > 0 {
		terminal_effect(view, TerminalCall{ kind: .input, bytes: text.bytes() }, mut host)!
	}
}

pub fn terminal_view_terminal_bounds(view &TerminalView, mut host Host) !TerminalBounds {
	terminal := host.read_terminal(&view.terminal)!
	return terminal.bounds
}

pub fn terminal_view_has_bell(view &TerminalView) bool { return view.has_bell }

pub fn terminal_view_custom_title(view &TerminalView) []string { return view.custom_title.clone() }

pub fn terminal_view_set_custom_title(mut view TerminalView, labels []string, mut host Host) ! {
	defer { drop_owned(labels) }
	mut next := []string{}
	if labels.len > 0 && unicode_trim(&labels[0]).len > 0 { next << labels[0].clone() }
	if view.custom_title == next { return }
	view.custom_title = next
	view.needs_serialize = true
	emit_item(view, .update_tab, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_mark_needs_serialize(mut view TerminalView, mut host Host) ! {
	view.needs_serialize = true
	emit_item(view, .update_tab, mut host)!
}

pub fn terminal_view_clear_bell(mut view TerminalView, mut host Host) ! {
	view.has_bell = false
	emit_terminal(view, .wakeup, mut host)!
}

pub fn scrollbar_visibility(host &Host) ScrollbarVisibility {
	return host.settings.scrollbar_show or { host.settings.editor_scrollbar_show }
}

pub fn terminal_view_settings_changed(mut view TerminalView, mut host Host) ! {
	changed := view.show_breadcrumbs != host.settings.show_breadcrumbs
	view.show_breadcrumbs = host.settings.show_breadcrumbs
	if view.cursor_shape != host.settings.cursor_shape {
		view.cursor_shape = host.settings.cursor_shape
		terminal_effect(view, TerminalCall{ kind: .set_cursor_shape, cursor_shape: view.cursor_shape }, mut host)!
	}
	blink_effect(view, if should_blink(view, host) {
		HostOpKind.blink_enable
	} else {
		HostOpKind.blink_disable
	}, mut host)!
	if changed { emit_item(view, .update_breadcrumbs, mut host)! }
	notify(view, mut host)!
}

fn should_blink(view &TerminalView, host &Host) bool {
	return match host.settings.blinking {
		.off { false }
		.on { true }
		.terminal_controlled { view.blinking_terminal_enabled }
	}
}

pub fn terminal_view_should_show_cursor(view &TerminalView, focused bool, mut host Host) !bool {
	if view.mode.kind == .embedded && !focused { return false }
	if !focused { return true }
	if terminal_view_is_alt_screen(view, mut host)! { return true }
	if host.settings.blinking == .off || (host.settings.blinking == .terminal_controlled && !view.blinking_terminal_enabled) {
		return true
	}
	reply := host.call(HostCall{ kind: .blink_visible, handles: [clone_native(&view.blink_manager)] })!
	return reply.flag
}

pub fn terminal_view_pause_cursor_blinking(view &TerminalView, mut host Host) ! {
	blink_effect(view, .blink_pause, mut host)!
}

pub fn terminal_view_focus_in(view &TerminalView, mut host Host) ! {
	terminal_effect(view, TerminalCall{ kind: .set_cursor_shape, cursor_shape: view.cursor_shape }, mut host)!
	if !view.read_only { terminal_effect(view, TerminalCall{ kind: .focus_in }, mut host)! }
	if should_blink(view, host) { blink_effect(view, .blink_enable, mut host)! }
	host_effect(HostCall{ kind: .invalidate_character_coordinates }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_focus_out(view &TerminalView, mut host Host) ! {
	blink_effect(view, .blink_disable, mut host)!
	if !view.read_only { terminal_effect(view, TerminalCall{ kind: .focus_out }, mut host)! }
	terminal_effect(view, TerminalCall{ kind: .set_cursor_shape, cursor_shape: .hollow }, mut host)!
	notify(view, mut host)!
}

pub fn terminal_view_set_terminal(mut view TerminalView, terminal NativeHandle, mut host Host) ! {
	view.terminal_subscriptions = subscribe_for_terminal_events(&terminal, &view.workspace, &view.self_handle, mut host)!
	view.previous_cwd.clear()
	view.terminal = terminal
}

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn saturating_sub(a u64, b u64) u64 { return if a < b { 0 } else { a - b } }

fn point_cmp(a Point, b Point) int {
	if a.line < b.line { return -1 }
	if a.line > b.line { return 1 }
	if a.column < b.column { return -1 }
	if a.column > b.column { return 1 }
	return 0
}

fn range_contains(range TerminalRange, point Point) bool {
	return point_cmp(point, range.start) >= 0 && point_cmp(point, range.end) <= 0
}

fn unicode_trim(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	for first < last && utf8.is_space(runes[first]) { first++ }
	for last > first && utf8.is_space(runes[last - 1]) { last-- }
	return runes[first..last].string()
}
