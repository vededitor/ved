// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import encoding.utf8
import json2

pub type ThreadErrorInput = ExternalError | ThreadError

pub struct TurnFields implements IClone {
pub mut:
	turn_generation              u64
	turn_started_at              ?i64
	last_turn_duration           ?i64
	last_turn_tokens             ?u64
	turn_tokens                  ?u64
	reported_activity_generation ?u64
	next_tick_ms                 i64
	timer_active                 bool
}

pub enum ThreadMessageEditorEventKind {
	send
	send_immediately
	cancel
	focus
	lost_focus
	slash_autocomplete_opened
	local_command_invoked
	input_attempted
	edited
}

pub enum PromptLocalCommand {
	thumbs_up
	thumbs_down
}

pub enum ThreadInputAttemptKind {
	text
	paste
}

pub struct ThreadInputAttempt implements IClone {
pub mut:
	kind         ThreadInputAttemptKind
	text         string
	clipboard_id string
}

pub struct ThreadMessageEditorEvent implements IClone {
pub mut:
	kind          ThreadMessageEditorEventKind
	command       PromptLocalCommand
	attempt       ?ThreadInputAttempt
	cursor_offset ?int
}

pub enum ThreadEntryEventKind {
	new_diff
	new_terminal
	terminal_moved_to_background
	message_editor
	open_diff_location
}

pub struct ThreadEntryEvent implements IClone {
pub mut:
	kind         ThreadEntryEventKind
	entry_index  int
	tool_call_id string
	editor       &MessageEditor = &MessageEditor{}
	editor_event ThreadMessageEditorEvent
	path         string
	position     acpthread.Point
	split        bool
}

pub enum ThreadTitleEditorEvent {
	buffer_edited
	blurred
	other
}

pub struct TitleEditorVersion implements IClone {
pub mut:
	buffer_id string
	version   u64
}

pub struct QueuedMessageEntry implements IClone {
pub mut:
	id              u64
	content         []acpthread.AcpContentBlock
	tracked_buffers []string
	steer           bool
	editor          &MessageEditor = &MessageEditor{}
	subscription    string
}

pub enum QueuedMessageDispatchSource {
	automatic
	manual
}

pub struct ThreadResolvedContents implements IClone {
pub mut:
	content         []acpthread.AcpContentBlock
	tracked_buffers []string
}

// A task carries a separate ready flag because a completed absent result must
// not be mistaken for a host operation which has not supplied a response yet.
pub struct ThreadContentTask implements IClone {
pub mut:
	id      u64
	ready   bool
	result  ?ThreadResolvedContents
	failure ?string
}

pub struct ThreadContentRequest implements IClone {
pub mut:
	task               ThreadContentTask
	session_id         string
	editor             &MessageEditor = &MessageEditor{}
	expand_directories bool
}

pub struct ThreadCoreHostResult implements IClone {
pub mut:
	is_editor bool
	editor_id string
	entity_id string
	path      string
}

pub struct ThreadCoreHostRequest implements IClone {
pub mut:
	id         u64
	session_id string
	kind       string
	window_id  string
	complete   bool
	failure    ?string
	result     ThreadCoreHostResult
}

pub struct ThreadCoreContext {
pub mut:
	contents                  map[u64]ThreadContentRequest
	host_requests             map[u64]ThreadCoreHostRequest
	detached_host_flows       map[u64]ThreadCoreFlow
	acp_completions           map[u64]acpthread.Task
	submission_completions    map[string]acpthread.SubmissionCompletion
	metadata_store_available  bool = true
	serialization_throttle_ms i64  = 200
	expand_edit_card          bool
	expand_terminal_card      bool
	deferred_auth             []DeferredThreadAuthentication
}

pub enum ThreadCoreFlowKind {
	send
	command
	queue
	save_queue
	interrupt
	regenerate
	dispatch_queue
	cancellation
	open_diff
	open_edited_buffer
	retry
	task_log
}

pub enum ThreadCoreFlowStage {
	contents
	cancellation
	rewind
	submission
	host
}

pub struct ThreadCoreFlow implements IClone {
pub mut:
	id                     u64
	kind                   ThreadCoreFlowKind
	stage                  ThreadCoreFlowStage
	contents               ThreadContentTask
	acp_task               acpthread.Task
	host_request_id        u64
	editor                 &MessageEditor = &MessageEditor{}
	queue_id               u64
	queued_entry           ?QueuedMessageEntry
	command_name           string
	is_native_command      bool
	is_first_message       bool
	clear_editor           bool
	uses_reported_activity bool
	generation             ?u64
	submission_id          u64
	started_at             i64
	model_id               ?string
	mode_id                ?string
	telemetry_id           string
	session_id             string
	parent_session_id      ?string
	side                   string
	should_be_following    bool
	position               acpthread.Point
	path                   string
}

pub struct ThreadFormValidation implements IClone {
pub mut:
	id             u64
	elicitation_id string
	submission     FormSubmission
}

pub struct ThreadPermissionAction implements IClone {
pub mut:
	session_id    ?string
	request_id    ?acpthread.PermissionRequestId
	tool_call_id  string
	option_id     string
	option_kind   string
	index         int
	pattern_index int
}

pub struct ThreadPermissionTarget implements IClone {
pub mut:
	session_id string
	request_id acpthread.PermissionRequestId
}

pub struct ThreadCoreState {
pub mut:
	connection                     &AgentConnection = &AgentConnection{}
	workspace                      string
	workspace_available            bool = true
	project_available              bool = true
	workspace_following            bool
	project_paths                  map[string]string
	profile_tools_empty            map[string]bool
	model_id                       ?string
	mode_id                        ?string
	title_editor                   &MessageEditor = &MessageEditor{}
	title_editor_sync_version      ?TitleEditorVersion
	entry_editors                  map[int]&MessageEditor
	save_deadline                  ?i64
	flows                          map[u64]ThreadCoreFlow
	revealed_unsettled_submissions map[u64]bool
	submission_reveal_deadlines    map[u64]i64
	form_validations               map[u64]ThreadFormValidation
	last_cancel_id                 u64
}

pub fn ready_thread_contents(content []acpthread.AcpContentBlock, tracked_buffers []string) ThreadContentTask {
	return ThreadContentTask{ ready: true, result: ThreadResolvedContents{ content: content, tracked_buffers: tracked_buffers } }
}

pub fn (mut cx ViewContext) complete_thread_contents(id u64, result ?ThreadResolvedContents, failure ?string) ! {
	mut request := cx.thread_core.contents[id] or { return error('unknown editor-content request') }
	if request.task.ready { return error('editor-content request is already complete') }
	if result == none && failure == none {
		return error('editor-content completion requires contents or a failure')
	}
	if result != none && failure != none {
		return error('editor-content completion cannot contain both contents and a failure')
	}
	request.task.ready = true
	request.task.result = result
	request.task.failure = failure
	cx.thread_core.contents[id] = request
}

pub fn (mut cx ViewContext) complete_thread_host_request(id u64, result ThreadCoreHostResult, failure ?string) ! {
	mut request := cx.thread_core.host_requests[id] or { return error('unknown thread host request') }
	if request.complete { return error('thread host request is already complete') }
	request.complete = true
	request.result = result
	request.failure = failure
	if flow := cx.thread_core.detached_host_flows[id] {
		cx.thread_core.detached_host_flows.delete(id)
		cx.thread_core.host_requests.delete(id)
		finish_thread_host_flow(&flow, &request, mut cx)
		return
	}
	cx.thread_core.host_requests[id] = request
}

// The ACP host completes its own translated task before supplying the same
// result here. This resumes the UI observer without settling protocol work twice.
pub fn (mut cx ViewContext) complete_thread_acp_task(task acpthread.Task) ! {
	if task.state == .pending {
		return error('a pending ACP task cannot complete a UI continuation')
	}
	mut observed := false
	for _, view in cx.thread_entries.thread_views {
		for _, flow in view.core.flows {
			if flow.acp_task.id == task.id && flow.stage in [.cancellation, .rewind, .submission] {
				observed = true
				break
			}
		}
		if observed { break }
	}
	if !observed { return error('ACP task has no pending UI observer') }
	if task.id in cx.thread_core.acp_completions {
		return error('ACP task completion already supplied')
	}
	cx.thread_core.acp_completions[task.id] = task.clone()
}

pub fn (mut cx ViewContext) complete_thread_submission(session_id string, id u64, completion acpthread.SubmissionCompletion) ! {
	view := cx.thread_entries.thread_views[session_id] or { return error('submission UI observer was released') }
	mut observed := false
	for _, flow in view.core.flows {
		if flow.stage == .submission && flow.submission_id == id {
			observed = true
			break
		}
	}
	if !observed { return error('submission has no pending UI observer') }
	key := session_id + ':' + id.str()
	if key in cx.thread_core.submission_completions {
		return error('submission completion already supplied')
	}
	cx.thread_core.submission_completions[key] = completion
}

fn (mut cx ViewContext) begin_thread_host_request(session_id string, kind string, payload map[string]string) u64 {
	id := cx.allocate_task_id()
	cx.thread_core.host_requests[id] = ThreadCoreHostRequest{ id: id, session_id: session_id.clone(), kind: kind.clone(), window_id: (payload['window'] or { '' }).clone() }
	cx.effect(HostEffect{ kind: kind, session_id: session_id, task_id: id, payload: payload })
	return id
}

fn thread_task_snapshot(task &acpthread.Task, cx &ViewContext) acpthread.Task {
	if task.state != .pending { return task.clone() }
	if completed := cx.thread_core.acp_completions[task.id] { return completed.clone() }
	for current in cx.acp.tasks {
		if current.id == task.id && current.state != .pending { return current.clone() }
	}
	return task.clone()
}

fn thread_contents_snapshot(task &ThreadContentTask, cx &ViewContext) ThreadContentTask {
	if task.ready { return task.clone() }
	if request := cx.thread_core.contents[task.id] { return request.task.clone() }
	return task.clone()
}

pub fn (editor &MessageEditor) contents_text() string {
	if editor.text != '' { return editor.text.clone() }
	return ThreadView.submission_text_parts(editor.draft.clone(), '\n').join('')
}

pub fn (editor &MessageEditor) is_empty() bool {
	for character in editor.contents_text().runes() {
		if !utf8.is_space(character) { return false }
	}
	return true
}

pub fn (mut editor MessageEditor) set_thread_message(content []acpthread.AcpContentBlock) {
	editor.draft = content
	editor.text = ThreadView.submission_text_parts(editor.draft.clone(), '\n').join('')
	editor.cursor_offset = editor.text.len
	editor.version++
}

pub fn (mut editor MessageEditor) clear_thread_message() {
	editor.draft.clear()
	editor.text = ''
	editor.tracked_buffers.clear()
	editor.cursor_offset = 0
	editor.version++
}

fn thread_content_editable(content &[]acpthread.AcpContentBlock) bool {
	for block in *content { if !thread_block_editable(block) { return false } }
	return true
}

fn thread_truncate(text string, limit int) string {
	runes := text.runes()
	if runes.len <= limit { return text }
	if limit <= 0 { return '…' }
	return runes[..limit].string() + '…'
}

fn (view &ThreadView) emit_thread_telemetry(name string, values map[string]string, mut cx ViewContext) {
	mut payload := values.clone()
	payload['name'] = name.clone()
	payload['agent'] = view.thread.connection.telemetry_id.clone()
	payload[if name in ['Agent Panel Error Shown', 'Agent Token Limit Warning'] {
		'session_id'
	} else {
		'session'
	}] = view.session_id.clone()
	if name != 'Agent Token Limit Warning' {
		if parent := view.parent_session_id { payload['parent_session_id'] = parent.clone() }
	}
	cx.effect(HostEffect{ kind: 'telemetry.event', session_id: view.session_id.clone(), payload: payload })
}

fn (view &ThreadView) follow_thread_agent(mut cx ViewContext) {
	if view.core.workspace_available {
		view.operation('workspace.follow_agent', {
			'workspace': view.core.workspace.clone()
		}, mut cx)
	}
}

fn thread_block_editable(block &acpthread.AcpContentBlock) bool {
	annotation := match block.kind {
		.text { block.text.annotations }
		.image { block.image.annotations }
		.audio { block.audio.annotations }
		.resource_link {
			if block.resource_link.icons.len > 0 { return false }
			block.resource_link.annotations
		}
		.resource {
			if block.resource.kind !in [.text, .blob] { return false }
			block.resource.annotations
		}
		.other { return false }
	}
	if value := annotation {
		if value is map[string]json2.Any {
			if audience := value['audience'] {
				if audience is []json2.Any {
					for role in audience {
						if role !is string || role.str() !in ['assistant', 'user'] { return false }
					}
				} else if audience !is json2.Null {
					return false
				}
			}
		} else if value !is json2.Null {
			return false
		}
	}
	return true
}

pub struct DeferredThreadAuthentication implements IClone {
pub mut:
	parent_id  string
	connection &AgentConnection = &AgentConnection{}
}

// Run at the host's deferred-callback boundary, after releasing the ThreadView
// and ConversationView event borrows. The captured connection is retained.
pub fn drain_thread_deferred_authentication(mut window Window, mut cx ViewContext) {
	pending := cx.thread_core.deferred_auth.clone()
	cx.thread_core.deferred_auth.clear()
	for request in pending {
		if mut parent := cx.thread_runtime.parents[request.parent_id] {
			parent.handle_auth_required(ExternalError{ auth_required: true }, request.connection, false, mut window, mut cx)
		}
	}
}

// These callbacks operate on the opened workspace item, not on ThreadView.
// Rust's window.spawn closure therefore still runs when its originating view
// has been released. A released view transfers only this captured data.
fn finish_thread_host_flow(flow &ThreadCoreFlow, request &ThreadCoreHostRequest, mut cx ViewContext) {
	if failure := request.failure {
		cx.log_error(failure.clone())
		return
	}
	if flow.kind == .open_edited_buffer {
		cx.effect(HostEffect{ kind: 'agent_diff_pane.move_to_path', session_id: request.session_id.clone(), payload: {
			'pane_id':   request.result.entity_id.clone()
			'buffer_id': flow.path.clone()
			'window':    request.window_id.clone()
		} })
	} else if flow.kind == .open_diff && request.result.is_editor {
		cx.effect(HostEffect{ kind: 'editor.select_point', session_id: request.session_id.clone(), payload: {
			'editor':     request.result.editor_id.clone()
			'row':        flow.position.row.str()
			'column':     flow.position.column.str()
			'autoscroll': 'center'
			'window':     request.window_id.clone()
		} })
	}
}

// Drop UI observers without cancelling ACP protocol-owned send/turn work.
// Turn timers, reveal deadlines and form-validation captures are owned by the
// released view; removing its registry identity stops their callback polling.
pub fn (view &ThreadView) release_thread_core_observers(mut cx ViewContext) {
	for _, flow in view.core.flows {
		if flow.contents.id != 0 { cx.thread_core.contents.delete(flow.contents.id) }
		if flow.acp_task.id != 0 { cx.thread_core.acp_completions.delete(flow.acp_task.id) }
		if flow.stage == .submission {
			cx.thread_core.submission_completions.delete(flow.session_id + ':' + flow.submission_id.str())
		}
		if flow.host_request_id == 0 { continue }
		if request := cx.thread_core.host_requests[flow.host_request_id] {
			if flow.kind in [.open_diff, .open_edited_buffer] {
				if request.complete {
					cx.thread_core.host_requests.delete(flow.host_request_id)
					finish_thread_host_flow(&flow, &request, mut cx)
				} else {
					cx.thread_core.detached_host_flows[flow.host_request_id] = flow.clone()
				}
			} else {
				cx.thread_core.host_requests.delete(flow.host_request_id)
			}
		}
	}
}
