// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import sync.arc

// These operations are exclusively dependencies of terminal.rs: the Alacritty
// grid, native PTY/process APIs, GUI clipboard/events, timers and key mappings.
// Event sequencing, terminal state, gestures, CWD history and shutdown stay in V.
pub enum NativeOp {
	release_resource
	new_term
	new_events
	new_parser
	parse_output
	lock_term
	term_metrics
	make_content
	content_text
	last_non_empty_lines
	renderable_cells
	cursor_blinking
	palette_color
	apply_config
	clear_saved_screen
	resize
	scroll_display
	scroll_to_point
	set_selection
	update_selection
	selection_text
	toggle_vi_mode
	update_vi_cursor_for_scroll
	update_selection_to_vi_cursor
	vi_goto_point
	vi_motion
	find_from_terminal_point
	full_content_range
	shrink_to_used
	search_matches
	append_text_to_term
	capture_signal_mask
	system_shell
	windows_system_shell
	shell_kind
	clear_screen_command
	open_pty
	spawn_event_loop
	pty_write
	pty_resize
	pty_shutdown
	new_process_info
	current_process
	pid
	pid_getter
	refresh_process_title
	kill_current_process
	kill_child_process
	terminate_child_process
	spawn_subprocess
	read_pipe
	try_child_status
	kill_subprocess
	send_pty_event
	close_child
	new_task_token
	cancel_task
	task_cancelled
	poll_event
	now_ms
	yield_executor
	sleep_ms
	clipboard_read
	clipboard_write
	primary_read
	primary_write
	emit
	notify
	open_url
	format_clipboard
	format_color
	format_bounds
	to_esc_str
	grid_point
	grid_point_and_side
	mouse_moved_report
	mouse_button_report
	scroll_report
	alt_scroll
	resolve_windows_path
	register_actions
	log_warning
}

pub struct NativeRequest implements IClone {
pub:
	op                NativeOp
	id                u64
	second_id         u64
	third_id          u64
	kind              NativeKind
	text              string
	strings           []string
	env               map[string]string
	bytes             []u8
	generation        u64
	number            int
	count             int
	boolean           bool
	bounds            TerminalBounds
	config            TermConfig
	alternate_scroll  AlternateScroll
	point             Point
	side              SelectionSide
	selection         ?Selection
	scroll            Scroll
	motion            ViMotion
	position          PixelPoint
	modifiers         Modifiers
	mode              Modes
	button            ?MouseButton
	keystroke         Keystroke
	scroll_event      ScrollEvent
	search            Search
	path_style        PathStyle
	regexes           []string
	timeout_ms        u64
	event             Event
	pty_event         PtyEvent
	previous          Content
	rgb               Rgb
	working_directory ?string
	signal_mask       u64
	shell_kind        ShellKind
}

pub struct TermMetrics {
pub:
	total_lines    int
	screen_lines   int
	used_lines     int
	history_size   int
	cursor_line    int
	display_offset int
}

pub struct NativeReply implements IClone {
pub mut:
	id             u64
	second_id      u64
	third_id       u64
	ids            []u64
	text           string
	optional_text  ?string
	strings        []string
	bytes          []u8
	reports        [][]u8
	boolean        bool
	ready          bool
	number         int
	value          u64
	metrics        TermMetrics
	content        Content
	cells          []IndexedCell
	point          Point
	side           SelectionSide
	selection_head ?Point
	range          Range
	ranges         []Range
	hyperlink      ?HyperlinkMatch
	process        ?ProcessInfo
	exit_status    ?ExitStatus
	event          ?PtyEvent
	rgb            ?Rgb
	shell_kind     ShellKind
}

pub struct Search implements IClone {
pub:
	expression     string
	case_sensitive bool
}

// Rust's native callbacks are 'static. V currently cannot prove that a
// returned function value has no borrowed captures; constructing this wrapper
// is the explicit foreign-code boundary. Use static named trampolines only.
pub struct StaticHostCallbacks {
	call     fn (u64, &NativeRequest) !NativeReply = missing_call
	schedule fn (u64, BackgroundTask)              = missing_schedule
	release  fn (u64) = ignore_release
}

@[unsafe]
pub fn static_host_callbacks(call fn (u64, &NativeRequest) !NativeReply, schedule fn (u64, BackgroundTask), release fn (u64)) StaticHostCallbacks {
	return StaticHostCallbacks{ call: call, schedule: schedule, release: release }
}

// The runtime id identifies native storage owned until the final Host/resource
// clone drops. Callback arguments borrow; scheduled BackgroundTasks move.
pub fn new_host(id u64, callbacks StaticHostCallbacks) Host {
	$if !ownership ? {
		$compile_error('terminalcore requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, call: callbacks.call, schedule: callbacks.schedule, release: callbacks.release }) }
}

pub fn missing_host() Host { return new_host(0, StaticHostCallbacks{}) }

fn missing_call(_ u64, r &NativeRequest) !NativeReply {
	return error('missing terminalcore dependency adapter: ${r.op}')
}

fn ignore_release(_ u64) {}

fn missing_schedule(_ u64, _ BackgroundTask) { panic('missing terminalcore background executor') }

pub fn (h &Host) detach(task BackgroundTask) {
	c := h.core.get()
	c.schedule(c.id, task)
}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.release(h.id) }

fn (h &Host) call(r NativeRequest) !NativeReply {
	defer { drop_owned(r) }
	c := h.core.get()
	return c.call(c.id, &r)
}

fn (h &Host) effect(r NativeRequest) {
	reply := h.call(r) or { panic(err) }
	drop_owned(reply)
}

fn (h &Host) emit(event Event) { h.effect(NativeRequest{ op: .emit, event: event }) }

fn (h &Host) notify() { h.effect(NativeRequest{ op: .notify }) }

fn (h &Host) warn(text string) {
	h.call(NativeRequest{ op: .log_warning, text: text }) or { eprintln(err) }
}

fn new_handle(id u64, kind NativeKind, h &Host) NativeHandle {
	assert id != 0
	return NativeHandle{ id: id, kind: kind, core: arc.new(NativeResource{ id: id, kind: kind, host: h.clone() }) }
}

pub fn (h &NativeHandle) clone() NativeHandle {
	return NativeHandle{ id: h.id, kind: h.kind, core: h.core.clone() }
}

pub fn (h &NativeHandle) downgrade() WeakNativeHandle {
	return WeakNativeHandle{ id: h.id, kind: h.kind, core: h.core.downgrade() }
}

pub fn (h &NativeHandle) strong_count() u64 { return h.core.strong_count() }

pub fn (h &WeakNativeHandle) upgrade() ?NativeHandle {
	if c := h.core.upgrade() { return NativeHandle{ id: h.id, kind: h.kind, core: c } }
	return none
}

@[markused]
pub fn (mut h NativeHandle) drop() { h.core.drop() }

@[markused]
pub fn (mut h WeakNativeHandle) drop() { h.core.drop() }

@[markused]
fn (mut r NativeResource) drop() {
	r.host.call(NativeRequest{ op: .release_resource, id: r.id, kind: r.kind }) or { eprintln(err) }
	r.host.drop()
}

fn (h &NativeHandle) call(r NativeRequest) !NativeReply { return h.core.get().host.call(r) }

fn (h &NativeHandle) effect(r NativeRequest) { h.core.get().host.effect(r) }

fn (t &Terminal) metrics() TermMetrics {
	return (t.host.call(NativeRequest{ op: .term_metrics, id: t.term.id }) or { panic(err) }).metrics
}

fn (t &Terminal) snapshot() Content {
	return (t.host.call(NativeRequest{ op: .make_content, id: t.term.id, previous: t.last_content.clone() }) or { panic(err) }).content
}

fn (t &Terminal) selection_text() ?string {
	return (t.host.call(NativeRequest{ op: .selection_text, id: t.term.id }) or { panic(err) }).optional_text
}

fn (t &Terminal) grid_point(position PixelPoint) Point {
	return (t.host.call(NativeRequest{ op: .grid_point, position: position, bounds: t.last_content.terminal_bounds, number: t.last_content.display_offset }) or { panic(err) }).point
}

fn (t &Terminal) grid_point_and_side(position PixelPoint) (Point, SelectionSide) {
	r := t.host.call(NativeRequest{ op: .grid_point_and_side, position: position, bounds: t.last_content.terminal_bounds, number: t.last_content.display_offset }) or { panic(err) }
	return r.point, r.side
}

fn secondary(m Modifiers, c &UiContext) bool { return if c.macos { m.platform } else { m.control } }

fn (t &Terminal) write_primary(c &UiContext) {
	if c.primary_selection {
		if text := t.selection_text() {
			t.host.effect(NativeRequest{ op: .primary_write, text: text })
		}
	}
}

fn clone_optional[T](value ?T) ?T {
	if v := value { return v.clone() }
	return none
}

fn (t &Terminal) output_parser_id() ?u64 {
	if t.output_parser != none { return t.output_parser.id }
	return none
}

// The host transfers one newly allocated formatter resource into V. Its Arc
// owner follows BackendEvent clones and survives until formatting completes.
@[unsafe]
pub fn adopt_formatter(id u64, host Host) NativeHandle {
	defer { drop_owned(host) }
	return new_handle(id, .formatter, &host)
}

fn (event &BackendEvent) formatter_handle_id() u64 {
	if event.formatter != none { return event.formatter.id }
	panic('missing terminalcore formatter dependency')
}

// Optional owners are read through immutable receivers, then cloned explicitly.
// This prevents a mutable-field option binding from consuming persistent state.
fn (t &Terminal) process_info_owner() ?NativeHandle {
	if t.process_info != none { return t.process_info.clone() }
	return none
}

fn (t &Terminal) receiver_owner() ?NativeHandle {
	if t.events_receiver != none { return t.events_receiver.clone() }
	return none
}

fn (t &Terminal) pressed_link_snapshot() ?HyperlinkMatch {
	if value := t.mouse_down_hyperlink { return value.clone() }
	return none
}

fn (t &Terminal) send_completion(status ?ExitStatus) {
	if value := t.completion_tx { value.try_send(status) }
}

fn (t &Terminal) kill_subprocess_child() {
	if t.subprocess != none { t.subprocess.kill() }
}

fn (work &BackgroundTask) token_owner() ?NativeHandle {
	if work.token != none { return work.token.clone() }
	return none
}

fn (work &BackgroundTask) events_owner() ?NativeHandle {
	if work.events != none { return work.events.clone() }
	return none
}

fn (work &BackgroundTask) term_owner() ?NativeHandle {
	if work.term != none { return work.term.clone() }
	return none
}

fn (work &BackgroundTask) pipe_owner(stdout bool) ?NativeHandle {
	if stdout {
		if work.stdout != none { return work.stdout.clone() }
	} else {
		if work.stderr != none { return work.stderr.clone() }
	}
	return none
}

fn (work &BackgroundTask) parser_owner(stdout bool) ?NativeHandle {
	if stdout {
		if work.stdout_parser != none { return work.stdout_parser.clone() }
	} else {
		if work.stderr_parser != none { return work.stderr_parser.clone() }
	}
	return none
}

fn (t &Terminal) pty_sender_owner() ?NativeHandle {
	if t.pty_sender != none { return t.pty_sender.clone() }
	return none
}

fn (t &Terminal) is_shell_program(text &string) bool {
	if value := t.shell_program { return value == *text }
	return false
}

fn (t &Terminal) startup_marker() ?string {
	if value := t.init_command_startup_marker { return value.clone() }
	return none
}

fn (t &Terminal) cell_hyperlink_uri(index int) ?string {
	if index < 0 || index >= t.last_content.cells.len { return none }
	if link := t.last_content.cells[index].cell.hyperlink { return link.uri.clone() }
	return none
}
