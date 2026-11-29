// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit stand-ins for modules outside acp_thread.rs. Remote work is queued
// as a pending task; these stubs never report it as successfully completed.
module acpthread

import time

pub struct LanguageRegistry {}

pub enum PathStyle {
	posix
	windows
}

pub fn (style PathStyle) is_windows() bool { return style == .windows }

pub fn (style PathStyle) is_absolute(path string) bool {
	if style == .posix { return path.starts_with('/') }
	return path.starts_with('\\\\') || (path.len > 2 && path[1] == `:` && path[2] in [
		`/`,
		`\\`,
	])
}

pub struct Point {
pub mut:
	row    u32
	column u32
}

pub type Anchor = Point

pub struct Buffer implements IClone {
pub mut:
	id             string
	text           string
	format_on_save bool
}

pub struct BufferSnapshot implements IClone {
pub mut:
	text string
}

pub fn (b &Buffer) snapshot() BufferSnapshot { return BufferSnapshot{ text: b.text.clone() } }

pub fn (b &Buffer) remote_id() string { return b.id.clone() }

pub fn (s &BufferSnapshot) max_point() Point {
	lines := s.text.split('\n')
	return Point{ row: u32(lines.len - 1), column: u32(lines.last().len) }
}

pub fn (s &BufferSnapshot) clip_point(p Point) Point {
	lines := s.text.split('\n')
	row := if p.row >= u32(lines.len) { u32(lines.len - 1) } else { p.row }
	return Point{
		row:    row
		column: if p.row >= u32(lines.len) {
			u32(lines.last().len)
		} else {
			if p.column < u32(lines[int(row)].len) { p.column } else { u32(lines[int(row)].len) }
		}
	}
}

pub fn (s &BufferSnapshot) anchor_before(p Point) Point { return s.clip_point(p) }

pub fn (s &BufferSnapshot) indent_size_for_line(row u32) u32 {
	lines := s.text.split('\n')
	if row >= u32(lines.len) { return 0 }
	mut n := u32(0)
	for c in lines[int(row)] {
		if c !in [` `, `\t`] { break }
		n++
	}
	return n
}

pub fn (s &BufferSnapshot) offset(p Point) int {
	clipped := s.clip_point(p)
	mut index := 0
	mut row := u32(0)
	for index < s.text.len && row < clipped.row {
		if s.text[index] == `\n` { row++ }
		index++
	}
	return if s.text.len < index + int(clipped.column) {
		s.text.len
	} else {
		index + int(clipped.column)
	}
}

pub fn (s &BufferSnapshot) text_for_range(start Point, end Point) string {
	a := s.offset(start)
	b := s.offset(end)
	if b <= a { return '' }
	return s.text[a..b].clone()
}

pub struct AgentLocation implements IClone {
pub mut:
	buffer_id string
	position  Point
}

pub struct Project implements IClone {
pub mut:
	languages      LanguageRegistry
	path_style     PathStyle
	buffers        map[string]Buffer
	agent_location ?AgentLocation
	directory_env  map[string]string
}

pub fn (p &Project) project_path_for_absolute_path(path string) ?string {
	if !p.path_style.is_absolute(path) { return none }
	return path.clone()
}

pub fn (p &Project) open_buffer(path string) !Buffer {
	if b := p.buffers[path] { return b.clone() }
	return error('external project.open_buffer is not connected: ${path}')
}

pub fn (p &Project) open_local_buffer(path string) !Buffer { return p.open_buffer(path) }

pub fn (mut p Project) set_agent_location(location ?AgentLocation, mut cx App) {
	p.agent_location = location
	cx.notify()
}

pub fn (mut p Project) save_buffer(buffer Buffer) ! {
	p.buffers[buffer.id.clone()] = buffer
	return error('external project.save_buffer is not connected')
}

pub fn (mut p Project) format_buffer(_id string) ! {
	return error('external project.format is not connected')
}

pub struct ActionLog implements IClone {
pub mut:
	reads []string
	edits []string
}

pub struct ActionLogTelemetry implements IClone {
pub mut:
	agent_telemetry_id string
	session_id         string
}

pub fn (mut log ActionLog) buffer_read(id string) { log.reads << id }

pub fn (mut log ActionLog) buffer_edited(id string) { log.edits << id }

pub fn (mut log ActionLog) reject_all_edits(_telemetry &ActionLogTelemetry) ! {
	return error('external action_log.reject_all_edits is not connected')
}

pub enum TaskState {
	pending
	ready
	failed
	cancelled
}

pub struct Task implements IClone {
pub mut:
	id            u64
	operation     string
	state         TaskState
	error_message string
}

pub fn ready_task() Task { return Task{ state: .ready } }

pub fn failed_task(message string) Task { return Task{ state: .failed, error_message: message } }

// GPUI dispatch, timers, observers, telemetry and activity guards are adapters.
// A host delivers completion records to the translated AcpThread methods.
pub struct App {
pub mut:
	notifications      int
	events             []AcpThreadEvent
	elicitation_events []ElicitationStoreEvent
	errors             []string
	tasks              []Task
	telemetry          []TelemetryEvent
	next_task_id       u64
	prevent_idle_sleep bool
	acp_beta_enabled   bool
	headless           bool = true
}

pub struct TelemetryEvent implements IClone {
pub mut:
	name               string
	agent_telemetry_id string
	session_id         string
	parent_session_id  ?string
	status             string
}

pub fn (mut cx App) notify() { cx.notifications++ }

pub fn (mut cx App) emit(event AcpThreadEvent) { cx.events << event }

pub fn (mut cx App) emit_elicitation(event ElicitationStoreEvent) { cx.elicitation_events << event }

pub fn (mut cx App) log_error(message string) { cx.errors << message }

pub fn (mut cx App) queue_task(operation string) Task {
	cx.next_task_id++
	task := Task{ id: cx.next_task_id, operation: operation }
	cx.tasks << task.clone()
	return task
}

pub enum AcpStopReason {
	end_turn
	max_tokens
	max_turn_requests
	refusal
	cancelled
	error
	unknown
}

pub enum ForegroundActivity {
	unconfirmed
	unknown
	idle
	running
	requires_action
}

pub fn (a ForegroundActivity) is_active() bool { return a in [.running, .requires_action] }

pub struct AcpUsage {
pub mut:
	input_tokens  u64
	output_tokens u64
}

pub enum BackgroundWorkKind {
	tool_call
	terminal
	other
}

pub struct AcpBackgroundWork implements IClone {
pub mut:
	kind         BackgroundWorkKind
	tool_call_id string
	terminal_id  string
}

pub struct AcpStateUpdate implements IClone {
pub mut:
	phase         ForegroundActivity = .idle
	stop_reason   ?AcpStopReason
	error_message string
	error_code    ?string
	usage         ?AcpUsage
	background    ?[]AcpBackgroundWork
}

// In-memory submission.rs substitute: state is observable; protocol success is
// supplied only by an explicit completion from the external adapter.
pub struct SessionActivity implements IClone {
pub mut:
	state_value             ?AcpStateUpdate = AcpStateUpdate{}
	generation_value        u64
	in_progress_value       bool
	started_at_value        ?i64
	finished_at             ?i64
	first_entry_index_value int
	closed                  bool
}

pub fn (s &SessionActivity) phase() ForegroundActivity {
	if state := s.state_value { return state.phase }
	return if s.in_progress_value { .unknown } else { .unconfirmed }
}

pub fn (mut s SessionActivity) mark_unconfirmed() { s.state_value = none }

pub fn (s &SessionActivity) generation() u64 { return s.generation_value }

pub fn (s &SessionActivity) in_progress() bool { return s.in_progress_value }

pub fn (s &SessionActivity) started_at() ?i64 { return s.started_at_value }

pub fn (s &SessionActivity) duration() ?i64 {
	start := s.started_at_value or { return none }
	end := s.finished_at or { time.now().unix_nano() }
	return end - start
}

pub fn (s &SessionActivity) first_entry_index() int { return s.first_entry_index_value }

pub fn (mut s SessionActivity) update(state AcpStateUpdate, first_index int) {
	active := state.phase.is_active()
	if active && !s.in_progress_value {
		s.generation_value++
		s.first_entry_index_value = first_index
		s.started_at_value = time.now().unix_nano()
		s.finished_at = none
	}
	if state.phase == .idle && s.in_progress_value { s.finished_at = time.now().unix_nano() }
	if state.phase == .idle || active { s.in_progress_value = active }
	s.state_value = state
}

pub fn (mut s SessionActivity) finish_close() {
	if s.in_progress_value { s.finished_at = time.now().unix_nano() }
	s.in_progress_value = false
}

pub fn (s &SessionActivity) ensure_observable() ! {
	if s.closed { return error('Agent connection lost before cancellation was confirmed') }
}

pub fn (mut s SessionActivity) close_observation() { s.closed = true }

pub fn (mut s SessionActivity) wait_for_idle(mut cx App) !Task {
	s.ensure_observable()!
	if s.phase() == .idle { return ready_task() }
	return cx.queue_task('submission.wait_for_reported_idle')
}
