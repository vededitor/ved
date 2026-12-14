// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Owning V snapshots replace Rust Arc-held message vectors. IDs identify live
// entities; explicit completion records retain asynchronous work independently
// of any particular observer of its result.
pub struct StreamingSaveKey implements IClone {
pub mut:
	id              string
	message_count   int
	last_message_id string
	revision        u64
}

pub struct ThreadMessage implements IClone {
pub mut:
	id      string
	role    Role
	content []ContentBlock
}

pub struct ThreadEntry implements IClone {
pub mut:
	kind         string
	message_id   string
	content      []ContentBlock
	text         string
	thinking     bool
	indented     bool
	tool_call_id string
	payload      map[string]string
}

pub struct TokenUsage implements IClone {
pub mut:
	input_tokens   u64
	output_tokens  u64
	cached_tokens  u64
	context_window u64
}

pub struct ThreadState implements IClone {
pub mut:
	id                        string
	session_id                string
	entity_id                 u64
	project_id                u64
	parent_thread_id          ?string
	title                     ?string
	model                     ?LanguageModel
	summarization_model       ?LanguageModel
	model_selection           ?LanguageModelSelection
	thinking_enabled          bool
	thinking_effort           ?string
	speed                     ?string
	thread_only               bool
	is_subagent               bool
	depth                     int
	auto_compaction_enabled   bool = true
	turn_complete             bool = true
	latest_token_ratio        int
	latest_token_usage        ?TokenUsage
	draft_prompt              ?[]ContentBlock
	ui_scroll_position        ?f64
	streaming                 bool
	streaming_save_key        StreamingSaveKey
	messages                  []ThreadMessage
	entries                   []ThreadEntry
	running_subagents         []string
	subagent_ids              []string
	subagent_outcomes         []SubagentOutcome
	subagent_partial_output   string
	action_log_id             u64
	prompt_capabilities_id    u64
	default_tools             bool
	skill_resolver_project_id u64
	rewind_target             string
	preparation_generation    u64
	cancellation_requested    bool
}

pub struct AcpThreadState implements IClone {
pub mut:
	entity_id             u64
	session_id            string
	parent_session_id     ?string
	project_id            u64
	live                  bool = true
	retained_by_tasks     int
	release_requested     bool
	title                 ?string
	is_subagent           bool
	subagent_title        ?string
	can_cancel            bool
	draft_prompt          ?[]ContentBlock
	draft_prompt_revision int
	ui_scroll_position    ?f64
	latest_token_usage    ?TokenUsage
	entries               []ThreadEntry
	entry_count           int
	available_commands    []AvailableCommand
	subagent_ids          []string
	subagent_outcomes     []SubagentOutcome
	state                 string = 'idle'
	stop_reason           string
	errors                []string
	local_action_revision u64
	permissions           map[u64]PendingAuthorization
	elicitations          map[u64]PendingElicitation
}

// Holds both the internal Thread and the ACP thread for a session.
pub struct Session implements IClone {
pub mut:
	// The internal thread processes model messages.
	thread ThreadState
	// A live flag and entity ID preserve the Rust weak ACP entity lifetime.
	acp_thread           AcpThreadState
	execution            ?NativeExecution
	pending_cancellation u64
	project_id           u64
	// The latest snapshot replaces previous pending work. A single worker
	// drains it, coalescing a burst of notifications into one database write.
	pending_save               ?PendingThreadSave
	last_streaming_save_key    ?StreamingSaveKey
	last_draft_prompt_revision ?int
	save_wake                  u64
	save_worker                u64
	subscriptions              []string
}

pub struct PendingSession implements IClone {
pub mut:
	task        TaskHandle
	load_task   TaskHandle
	project_id  u64
	replay_task ?TaskHandle
}

pub enum NativeCancellation {
	interrupted_by_follow_up
	cancelled
}

pub enum ExecutionPhase {
	preparing
	running
	draining
	completed
}

pub struct NativeExecution implements IClone {
pub mut:
	driver_id           u64
	message_id          string
	retry_action        ?NativeRetryAction
	cancellation        ?NativeCancellation
	cancellation_sender bool = true
	completion          TaskHandle
	operation_task      ?TaskHandle
	phase               ExecutionPhase
}

pub struct Submission implements IClone {
pub mut:
	receipt    TaskHandle
	completion TaskHandle
}

pub struct PendingSubmission implements IClone {
pub mut:
	id                      u64
	session_id              string
	content                 ?[]ContentBlock
	cancellation_generation u64
	receipt                 TaskHandle
	completion              TaskHandle
	waiting_on              ?u64
}

pub struct DbThread implements IClone {
pub mut:
	thread       ThreadState
	folder_paths []string
}

pub struct ThreadStore implements IClone {
pub mut:
	id           u64
	threads      map[string]DbThread
	reload_count u64
}

// Building a snapshot clones owned messages, so background serialization does
// not race foreground mutation of the live thread.
pub struct PendingThreadSave implements IClone {
pub mut:
	id                 string
	folder_paths       []string
	db_thread          DbThread
	serialization_task u64
}

pub enum SavePhase {
	waiting
	serializing
	writing
	closed
}

pub struct SaveWorker implements IClone {
pub mut:
	id               u64
	session_id       string
	pending          ?PendingThreadSave
	in_flight        ?PendingThreadSave
	request_id       u64
	phase            SavePhase
	wake_generation  u64
	wake_consumed    u64
	closed           bool
	detached         bool
	database_request u64
}

pub enum ExecutionOperation {
	create_thread
	add_default_tools
	add_skill_tool
	connect_database
	load_thread
	serialize_thread
	save_thread
	thread_summary
	replay_thread
	get_mcp_prompt
	read_skill_body
	render_skill_envelope
	send_existing
	resume_thread
	compact_thread
	prepare_local_turn
	cancel_thread
	request_permission
	permission_response
	drop_permission_response
	request_elicitation
	elicitation_response
	submit_receipt
	subscribe_thread
	set_thread_title
	finish_local_turn
	set_session_state
	report_execution_error
}

pub struct ExecutionRequest implements IClone {
pub mut:
	id           u64
	operation    ExecutionOperation
	agent_id     u64
	project_id   u64
	session_id   string
	message_id   string
	text         string
	paths        []string
	content      []ContentBlock
	arguments    map[string]string
	db_thread    ?DbThread
	skill        ?Skill
	tool_call_id string
	payload      map[string]string
	options      []PermissionOption
}

pub struct McpPromptMessage implements IClone {
pub mut:
	role    Role
	content McpMessageContent
}

pub struct ExecutionResponse implements IClone {
pub mut:
	request_id      u64
	error           ?string
	text            string
	db_thread       ?DbThread
	prompt_messages []McpPromptMessage
	receipt_outcome ?ReceiptDeliveryOutcome
}

pub enum ReceiptDeliveryOutcome {
	accepted
	cancelled
}

// Only APIs owned by other Rust modules are adapters. Source-local logic is
// performed by this module's state transitions before and after every request.
pub struct ExecutionHost implements IClone {
pub mut:
	requests                   []ExecutionRequest
	responses                  map[u64]ExecutionResponse
	database_ready             bool
	database_error             ?string
	database_threads           map[string]DbThread
	database_auto_complete     bool
	auto_serialize             bool = true
	acp_errors                 map[string]string
	dropped_response_receivers map[u64]bool
	closed_response_senders    []u64
	// This optional adapter registers and settles native receipts in memory.
	// Otherwise ACP supplies its own submission result through the typed gate.
	auto_submit_receipts bool
}

pub enum ContinuationKind {
	load
	open
	summary
	mcp_prompt
	skill_body
	skill_envelope
	quit_flush
	title_update
}

pub struct ExecutionContinuation implements IClone {
pub mut:
	id               u64
	kind             ContinuationKind
	task             TaskHandle
	dependency       u64
	request_id       u64
	session_id       string
	project_id       u64
	message_id       string
	content          []ContentBlock
	skill            ?Skill
	summary_retained bool
	saves            []PendingThreadSave
	pending_requests []u64
	stage            string
	path_style       string
}

pub struct CompletionWait implements IClone {
pub mut:
	task             TaskHandle
	receipt          TaskHandle
	completion       TaskHandle
	session_id       string
	content          []ContentBlock
	receipt_observed bool
	delivery_request u64
}

pub struct ExecutionState implements IClone {
pub mut:
	submissions      map[u64]PendingSubmission
	submission_order []u64
	continuations    map[u64]ExecutionContinuation
	streams          map[u64]ExecutionStream
	save_workers     map[string]SaveWorker
	loaded_threads   map[u64]ThreadState
	completion_waits map[u64]CompletionWait
	deferred_titles  []DeferredTitle
	polling          bool
	released_drivers map[u64]ReleasedExecution
}

pub struct DeferredTitle implements IClone {
pub mut:
	session_id       string
	thread_entity_id u64
	acp_entity_id    u64
}

pub struct ReleasedExecution implements IClone {
pub mut:
	completion     TaskHandle
	operation_task ?TaskHandle
	model_started  bool
}

pub enum ThreadEventKind {
	user_message
	agent_text
	agent_thinking
	tool_call_authorization
	tool_call_authorization_resolved
	elicitation
	tool_call_update
	retry
	context_compaction
	context_compaction_update
	stop
	stream_error
}

pub struct PermissionOption implements IClone {
pub mut:
	id   string
	kind string
	name string
}

pub struct ThreadEvent implements IClone {
pub mut:
	kind                   ThreadEventKind
	message_id             string
	content                []ContentBlock
	text                   string
	tool_call_id           string
	request_id             u64
	options                []PermissionOption
	authorization_kind     string
	outcome                string
	schema                 string
	payload                map[string]string
	stop_reason            string
	error                  ?string
	refusal_fallback_model bool
}

pub struct ExecutionStream implements IClone {
pub mut:
	id            u64
	task          TaskHandle
	session_id    string
	acp_entity_id u64
	connection    bool
	events        []ThreadEvent
	closed        bool
	finished      bool
}

pub struct PendingAuthorization implements IClone {
pub mut:
	id           u64
	response_id  u64
	tool_call_id string
	options      []PermissionOption
	kind         string
}

pub struct PendingElicitation implements IClone {
pub mut:
	id           u64
	response_id  u64
	tool_call_id string
	message      string
	schema       string
}

pub fn (mut cx NativeContext) execution_request(input ExecutionRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.request(HostRequest{
		id:         id
		agent_id:   request.agent_id
		project_id: request.project_id
		session_id: request.session_id.clone()
		kind:       'execution.${request.operation}'
		text:       request.text.clone()
		paths:      request.paths.clone()
		content:    request.content.clone()
		payload:    request.payload.clone()
	})
	cx.execution_host.requests << request.clone()
	return id
}

pub fn (mut cx NativeContext) deliver_execution_response(response ExecutionResponse) {
	cx.execution_host.responses[response.request_id] = response.clone()
}
