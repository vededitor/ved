// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

import sync.arc

// These typed leaf calls stand in for unported Alacritty, VTE, GPUI, process,
// channel, executor, settings, theme and sibling mapping APIs. An absent adapter
// reports an error; it never pretends that a native operation succeeded.
pub enum NativeKind {
	capture_signal_mask system_shell resolve_path shell_clear_command
	new_term new_regexes new_output_parser parse_output parse_ansi
	open_pty process_info_from_pty spawn_event_loop create_event_channel
	create_completion_channel send_completion receive_completion receive_ready
	new_marker_id lock_term unlock_term snapshot total_lines screen_lines used_lines
	history_size display_offset cursor_line cursor_blinking palette_color resize clear_saved_screen
	scroll_display scroll_to_point set_selection update_selection selection_text
	full_content_range shrink_to_used toggle_vi_mode vi_motion vi_goto_point
	update_vi_cursor_for_scroll update_selection_to_vi_cursor find_hyperlink
	content_text last_non_empty_lines search_matches apply_config
	pty_write pty_resize pty_shutdown process_snapshot process_title_changed
	kill_current_process kill_child_process terminate_child_process delayed_kill
	spawn_subprocess pipe_read child_status child_kill release_child
	new_subprocess_reader next_backend_batch yield_executor
	read_clipboard write_clipboard read_primary write_primary
	format_clipboard format_color format_text_area format_exit_status
	key_escape grid_point_and_side mouse_button_report mouse_moved_report scroll_report alt_scroll
	percent_decode append_text open_url emit notify log_error
	begin_subscription wait_completion register_actions
}
pub struct NativeResource implements Owned, Drop {
pub:
	id u64
	release fn (u64) = missing_release
}
pub struct NativeHandle implements Owned, IClone {
pub:
	id u64
	core arc.Arc[NativeResource]
}
fn missing_release(_ u64) {}
pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	$if !ownership ? { $compile_error('zedterminal requires V -ownership') }
	return NativeHandle{id: id, core: arc.new(NativeResource{id: id, release: release})}
}
pub fn (h &NativeHandle) clone() NativeHandle { return NativeHandle{id: h.id, core: h.core.clone()} }
pub fn (mut r NativeResource) drop() { r.release(r.id) }

pub enum AnsiKind { input linefeed carriage_return tab foreground background reset ignored }
pub struct AnsiEvent implements Copy {
pub:
	kind AnsiKind
	character rune
	count int
	color Color
}
pub struct NativeCall implements Owned {
pub:
	kind NativeKind
	handles []NativeHandle
	text string
	strings []string
	bytes []u8
	env map[string]string
	directory ?string
	bounds TerminalBounds
	config Config
	generation u64
	id u64
	index int
	count int
	delay_ms i64
	flag bool
	selection ?Selection
	point Point
	side SelectionSide
	scroll Scroll
	motion ViMotion
	position PixelPoint
	modifiers Modifiers
	button MouseButton
	pressed_button ?MouseButton
	mouse_modes Modes
	scroll_event ScrollEvent
	rgb Rgb
	status ?ExitStatus
	event []Event
	content []Content
}
pub struct NativeReply implements Owned {
pub:
	handles []NativeHandle
	text ?string
	strings []string
	bytes []u8
	byte_chunks [][]u8
	number int
	id u64
	flag bool
	point Point
	side SelectionSide
	selection_range ?Range
	colors []Rgb
	contents []Content
	links []HyperlinkMatch
	processes []ProcessInfo
	ranges []Range
	ansi []AnsiEvent
	status ?ExitStatus
	backend_events []BackendEvent
	closed bool
	error_text ?string
}
fn missing_native(call NativeCall) !NativeReply { return error('missing terminal native adapter: ' + call.kind.str()) }
pub struct Host implements Owned, IClone {
pub:
	call fn (NativeCall) !NativeReply = missing_native
	settings Settings
	platform Platform
	headless bool
	parent_has_lang bool = true
	app_version string
	theme [269]Hsla
}
fn (h &Host) effect(call NativeCall) ! { _ = h.call(call)! }
fn (h &Host) emit(event Event) ! { h.effect(NativeCall{kind: .emit, event: [event]})! }
fn (h &Host) notify() ! { h.effect(NativeCall{kind: .notify})! }
fn one_handle(reply NativeReply) !NativeHandle {
	if reply.handles.len != 1 { return error('terminal native adapter must return one owned handle') }
	return reply.handles[0].clone()
}
fn two_handles(reply NativeReply) ![]NativeHandle {
	if reply.handles.len != 2 { return error('terminal channel adapter must return paired handles') }
	return reply.handles.clone()
}
fn (t &Terminal) call(kind NativeKind) !NativeReply {
	return t.host.call(NativeCall{kind: kind, handles: [t.term.clone()]})
}
fn (t &Terminal) emit(kind EventKind) ! { t.host.emit(Event{kind: kind})! }
fn (t &Terminal) native_effect(call NativeCall) ! { t.host.effect(call)! }
fn (t &Terminal) refresh_content() !Content {
	reply := t.host.call(NativeCall{kind: .snapshot, handles: [t.term.clone()], content: [t.content.clone()]})!
	if reply.contents.len != 1 { return error('terminal snapshot adapter must return one content') }
	return reply.contents[0].clone()
}
fn (t &Terminal) selection_text() !OptionalText { reply := t.call(.selection_text)!; return OptionalText{value: reply.text} }
fn (t &Terminal) point_and_side(position PixelPoint) !(Point, SelectionSide) {
	reply := t.host.call(NativeCall{kind: .grid_point_and_side, position: position, bounds: t.content.terminal_bounds, count: t.content.display_offset})!
	return reply.point, reply.side
}
fn (t &Terminal) grid_point(position PixelPoint) !Point {
	p, _ := t.point_and_side(position)!
	return p
}
fn (t &Terminal) process_snapshot() ![]ProcessInfo {
	if t.terminal_type != .pty || t.process_info.len == 0 { return []ProcessInfo{} }
	return t.host.call(NativeCall{kind: .process_snapshot, handles: t.process_info.clone()})!.processes
}
fn copy_option_string(value ?string) ?string { if s := value { return s.clone() }; return none }

pub fn (h &Host) clone() Host { return Host{call: h.call, settings: h.settings, platform: h.platform, headless: h.headless, parent_has_lang: h.parent_has_lang, app_version: h.app_version.clone(), theme: h.theme} }
