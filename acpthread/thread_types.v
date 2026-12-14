// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from acp_thread.rs:3845-3907,3987-4126.
module acpthread

import json2

@[heap]
pub struct AcpThread {
pub mut:
	session_info      AgentSessionInfo
	parent_session_id ?string
	// Child sessions this session owns, such as subagents, in registration order.
	subagent_order []string
	subagents      map[string]&AcpThread
	// Set when this session is an ACP subagent announced by its parent.
	subagent_association ?SubagentAssociation
	provisional_title    ?string
	entries              []AgentThreadEntry
	// Notices stay with the live session, but never enter conversation history or exports.
	notices                []NoticeEntry
	next_notice_id         int
	elicitations           ElicitationStore
	permission_requests    map[string]PermissionRequest
	permission_order       []string
	plans                  map[string]Plan
	visible_plan           ?string
	plan_change_count      u64
	project                Project
	action_log             ActionLog
	shared_buffers         map[string]BufferSnapshot
	turn_id                u32
	running_turn           ?RunningTurn
	pending_turns          map[u32]RunningTurn
	connection             AgentConnection
	submissions            SessionSubmissions
	activity               SessionActivity
	received_session_state bool
	// Each idle state a subagent reported, with how many entries it had then. The
	// subagent reports one state for all its work, so this shows an earlier
	// message's outcome after it has received later ones.
	// Source rationale (acp_thread.rs:3871-3873):
	// Each idle state a subagent reported, with how many entries it had then. The subagent
	// reports one state for all its work, so this is what shows the outcome of an earlier
	// message to it after it has received later ones.
	subagent_outcomes           []SubagentOutcome
	reported_usage              ?ReportedTokenUsage
	token_usage                 ?TokenUsage
	usage_meta                  ?Metadata
	cost                        ?SessionCost
	prompt_capabilities         AcpPromptCapabilities
	available_commands          []AcpAvailableCommand
	observe_prompt_capabilities Task
	idle_sleep_subscriptions    []Task
	terminals                   map[string]&Terminal
	pending_terminal_output     map[string][][]u8
	pending_terminal_exit       map[string]AcpTerminalExitStatus
	had_error                   bool
	local_execution_error       ?string
	// The user's unsent prompt text, persisted for restoration on reload.
	// Source rationale (acp_thread.rs:3888-3888):
	// The user's unsent prompt text, persisted so it can be restored when reloading the thread.
	draft_prompt ?[]AcpContentBlock
	// Lets observers detect draft changes without comparing prompts.
	draft_prompt_revision int
	// Initial thread-view scroll position, set during session registration.
	// Source rationale (acp_thread.rs:3892-3892):
	// The initial scroll position for the thread view, set during session registration.
	ui_scroll_position ?ListOffset
	// A cursor over retained source lets the UI reveal text gradually without
	// creating a second authoritative text store.
	// Source rationale (acp_thread.rs:3894-3895):
	// A cursor over retained source, rather than a second text store, lets the UI
	// reveal text gradually without changing the authoritative message.
	streaming_text_buffer  ?StreamingTextBuffer
	idle_sleep_prevention  IdleSleepPrevention
	pending_close_receipts []u64
}

pub struct NoticeEntry implements IClone {
pub mut:
	id     int
	notice AcpNotice
}

pub struct SubagentOutcome implements IClone {
pub mut:
	entry_count int
	state       AcpStateUpdate
}

pub struct RunningTurn implements IClone {
pub mut:
	id                u32
	first_entry_index int
	send_task         Task
	submission_id     u64
	cancellation      Task
	request           TurnRequest
}

pub enum IdleSleepPreventionKind {
	inactive
	acquiring
	active
	failed
}

pub struct IdleSleepPrevention implements IClone {
pub mut:
	kind     IdleSleepPreventionKind
	task     Task
	guard_id u64
}

pub struct ReportedTokenUsage {
pub mut:
	activity_generation u64
	input_tokens        u64
	output_tokens       u64
}

pub enum OutputTokensUpdateKind {
	unchanged
	legacy_add
	snapshot
}

pub struct OutputTokensUpdate {
pub mut:
	kind OutputTokensUpdateKind
	// Preserve additive presentation for legacy/native usage notifications.
	activity_generation u64
	output_tokens       u64
}

pub enum AcpThreadEventKind {
	status_changed
	// Source rationale (acp_thread.rs:4020-4021):
	// The parent's title, description, or capabilities for this subagent changed. Views that
	// read them from the parent's side, such as its subagent card, observe this event.
	subagent_association_updated
	// Source rationale (acp_thread.rs:4023-4024):
	// Idle confirmed after unconfirmed or unknown activity, without completing
	// foreground work.
	activity_confirmed_idle
	submission_updated
	prompt_updated
	new_entry
	title_updated
	notices_updated
	token_usage_updated
	entry_updated
	entries_removed
	tool_authorization_requested
	tool_authorization_received
	elicitation_requested
	elicitation_responded
	retry
	// Source rationale (acp_thread.rs:4040-4040):
	// A child session was registered; read it with [`AcpThread.subagent`].
	subagent_spawned
	stopped
	error
	connection_lost
	load_error
	prompt_capabilities_updated
	refusal
	available_commands_updated
	mode_updated
	config_options_updated
	working_directories_updated
}

// The parent's subagent title/description/capabilities event is observed by views
// reading its side of the association. Confirmed-idle is distinct from completing
// foreground work. ElicitationResponded means leaving Pending, not delivery.
pub struct AcpThreadEvent implements IClone {
pub mut:
	kind          AcpThreadEventKind
	index         int
	end_index     int
	id            string
	submission_id u64
	output_tokens OutputTokensUpdate
	retry_status  RetryStatus
	// Child registration can be read with AcpThread.subagent.
	activity_generation u64
	activity_duration   ?i64
	stop_reason         ?AcpStopReason
	stop_error_message  ?string
	stop_error_code     ?string
	load_error          LoadError
	commands            []AcpAvailableCommand
	config_options      []json2.Any
}

pub enum ThreadStatus {
	unconfirmed
	idle
	generating
}

pub enum LoadErrorKind {
	unsupported
	failed_to_install
	exited
	other
}

pub struct LoadError implements IClone {
pub mut:
	kind            LoadErrorKind
	command         string
	current_version string
	minimum_version string
	message         string
	status          string
	stderr          ?string
}

pub fn (e &LoadError) str() string {
	return match e.kind {
		.unsupported {
			'version ${e.current_version} from ${e.command} is not supported (need at least ${e.minimum_version})'
		}
		.failed_to_install { 'Failed to install: ${e.message}' }
		.exited { 'Server exited with status ${e.status}' }
		.other { e.message.clone() }
	}
}

pub fn (e &LoadError) msg() string { return e.str() }

pub fn (_ &LoadError) code() int { return 0 }

pub fn action_log_telemetry_from_thread(t &AcpThread) ActionLogTelemetry {
	return ActionLogTelemetry{ agent_telemetry_id: t.connection.telemetry_id.clone(), session_id: t.session_info.session_id.clone() }
}
