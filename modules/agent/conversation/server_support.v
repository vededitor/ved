// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import rand

@[heap]
pub struct MessageEditor {
pub mut:
	focus_handle     string
	placeholder      string
	selections       []AgentContextSelection
	dragged_files    []string
	draft            []acpthread.AcpContentBlock
	read_only        bool
	text             string
	tracked_buffers  []string
	version          u64
	cursor_offset    int
	buffer_id        string
	singleton_buffer bool = true
}

pub struct MessageQueue implements IClone {
pub mut:
	paused                    bool
	first_editor_focus_handle string
	entries                   []QueuedMessageEntry
	next_id                   u64
	processing_state          QueueProcessingState
	fast_track                bool
}

pub struct ListState implements IClone {
pub mut:
	follow_tail          bool = true
	count                int
	overscan_px          f32  = 2048.0
	align_top            bool = true
	scroll_position      ?acpthread.ListOffset
	focusable_items      []?string
	pending_measurements []int
}

pub struct SessionCapabilities implements IClone {
pub mut:
	description_format  string
	prompt_capabilities acpthread.AcpPromptCapabilities
	available_commands  []acpthread.AcpAvailableCommand
	available_skills    []AvailableSkill
}

pub fn (capabilities &SessionCapabilities) has_slash_completions() bool {
	return capabilities.available_commands.len > 0 || capabilities.available_skills.len > 0
}

@[heap]
pub struct ThreadView {
pub mut:
	thread_id                               string
	session_id                              string
	thread                                  &acpthread.AcpThread = &acpthread.AcpThread{}
	conversation                            &Conversation        = &Conversation{}
	focus_handle                            string
	activation_focus                        string
	entry_view_state_id                     string
	thread_error                            ?ThreadError
	thread_retry_status                     ?acpthread.RetryStatus
	current_submission                      ?u64
	editing_message                         ?int
	editing_editor                          ?&MessageEditor
	message_editor                          &MessageEditor = &MessageEditor{}
	message_queue                           MessageQueue
	list_state                              ListState
	session_capabilities                    SessionCapabilities
	can_edit_user_messages                  map[int]bool
	queued_send_after_stop_result           bool
	new_server_version_available            ?string
	snapshot_recovery_value                 ?ThreadRecovery
	config_options_view                     bool
	mode_selector                           bool
	model_selector                          bool
	profile_selector                        bool
	agent_display_name                      string
	agent_id                                string
	agent_icon                              string
	agent_icon_from_external_svg            ?string
	resumed_without_history                 bool
	code_span_resolver                      AgentCodeSpanResolver
	initial_content                         ?AgentInitialContent
	subscriptions                           []string
	active_model_name                       ?string
	parent_session_id                       ?string
	workspace                               string
	project_id                              string
	server_view_id                          string
	core                                    ThreadCoreState
	controls                                ThreadControlsState
	entry_state                             ThreadEntryState
	entry_view_state                        EntryViewState
	turn_fields                             TurnFields
	thread_feedback                         ThreadFeedbackState
	elicitation_form_states                 map[string]ElicitationFormState
	thread_error_markdown                   ?&acpthread.Markdown
	thread_search_bar                       ?ThreadSearchBar
	thread_search_visible                   bool
	expanded_tool_call_raw_inputs           map[string]bool
	collapsed_sandbox_authorization_details map[string]bool
	collapsed_sandbox_network_details       map[string]bool
	acknowledged_confusable_warnings        map[string]bool
	discarded_partial_edits                 map[string]bool
	edits_expanded                          bool
	plan_expanded                           bool
	queue_expanded                          bool
	editor_expanded                         bool
	should_be_following                     bool
	is_loading_contents                     bool
	token_limit_callout_dismissed           bool
	last_token_limit_telemetry              ?acpthread.TokenUsageRatio
	show_external_source_prompt_warning     bool
	show_codex_windows_warning              bool
	multi_root_callout_dismissed            bool
	generating_indicator_in_list            bool
	hovered_edited_file_buttons             ?int
}

// Operations on external editor, queue and renderer entities remain visible
// host effects. Translated ThreadView methods call source-local logic directly.
pub fn (view &ThreadView) operation(kind string, payload map[string]string, mut cx ViewContext) {
	cx.effect(HostEffect{ kind: kind, session_id: view.session_id.clone(), payload: payload })
}

pub fn (view &ThreadView) item_measurement_ready(index int, cx &ViewContext) bool {
	if index < 0 || index >= view.thread.entries.len { return true }
	return !view.thread.entries[index].has_pending_markdown_render(&cx.acp)
}

pub fn (mut view ThreadView) complete_initial_entry_sync(entry_view_state_id string, index int, focus_handle ?string, mut cx ViewContext) ! {
	if entry_view_state_id != view.entry_view_state_id || index < 0 || index >= view.list_state.focusable_items.len {
		return error('Initial entry synchronization completion is stale')
	}
	view.list_state.focusable_items[index] = focus_handle
	view.operation('list_state.splice_focusable', {
		'index': index.str()
		'count': '1'
	}, mut cx)
}

fn new_view_task(kind string) ViewTask {
	return ViewTask{ id: rand.uuid_v4(), kind: kind }
}

fn connection_effect(connection &AgentConnection, kind string, session_id string, payload map[string]string, mut cx ViewContext) {
	mut values := payload.clone()
	values['connection_id'] = connection.id.clone()
	cx.effect(HostEffect{ kind: kind, session_id: session_id, payload: values })
}

pub fn (mut task SessionCloseTask) complete_session(session_id string, failure ?string) ! {
	if session_id !in task.remaining {
		return error('Session close completion is stale or duplicated')
	}
	task.remaining = task.remaining.filter(it != session_id)
	if message := failure {
		task.failures << SessionFailure{ session_id: session_id.clone(), message: message.clone() }
	}
	if task.remaining.len == 0 {
		task.task.pending = false
		if task.failures.len > 0 {
			task.task.error = SessionCloseErrors{ failures: task.failures.clone() }.str()
		}
	}
}

pub fn complete_session_close(task_id string, session_id string, failure ?string, mut cx ViewContext) ! {
	mut task := cx.session_close_tasks[task_id] or { return error('Session close task was released or already completed') }
	task.complete_session(session_id, failure)!
	if !task.task.pending {
		if message := task.task.error { cx.log_error(message.clone()) }
		cx.session_close_tasks.delete(task_id)
	}
}
