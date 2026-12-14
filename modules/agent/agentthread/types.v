// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

// All JSON payloads cross this module as lossless encoded JSON. Decode only at
// the point that needs its shape. Owned strings avoid aliased serde_json trees.
pub const tool_canceled_message = 'Tool canceled by user'
pub const tool_call_interrupted_by_follow_up_message = 'Permission denied: user sent a follow-up message instead of approving the tool call.'
pub const follow_up_permission_denied_option_id = 'follow_up_permission_denied'
pub const max_tool_name_length = 64
pub const max_subagent_depth = u8(1)
pub const min_compaction_context_window = u64(80000)
pub const compaction_retained_user_messages_byte_budget = 80000
pub const max_retry_attempts = u8(4)
pub const base_retry_delay_ms = u64(5000)

pub enum Role {
	user
	assistant
	system
}

pub enum MessageKind {
	user
	agent
	resume
	compaction
}

pub enum ContentKind {
	text
	mention
	image
	thinking
	redacted_thinking
	tool_use
	tool_result
}

pub enum MentionKind {
	file
	pasted_image
	directory
	symbol
	selection
	thread
	rule
	fetch
	diagnostics
	terminal_selection
	git_diff
	merge_conflict
	skill
}

pub enum CompactionKind {
	summary
	provider_native
}

pub enum ModelState {
	ready
	unresolved
	unset
}

pub enum CompletionIntent {
	user_prompt
	tool_results
	thread_summarization
	thread_context_summarization
	subagent
}

pub enum StopReason {
	end_turn
	tool_use
	max_tokens
	refusal
	cancelled
}

pub enum CompactionStatus {
	in_progress
	completed
	failed
	canceled
}

pub enum ToolStatus {
	pending
	in_progress
	completed
	failed
}

pub enum RetryKind {
	exponential_backoff
	fixed_delay
}

pub enum ErrorKind {
	other
	local
	provider_rejection
	rate_limit
	server_error
	max_tokens
	refusal
	prompt_too_large
	overloaded
	unavailable
	api_read_response
	http_send
	deserialize_response
	no_api_key
	serialize_request
	build_request_body
	stream_ended_unexpectedly
	data_retention_consent_required
	model_unavailable
}

pub struct PromptId implements IClone {
pub:
	value string
}

pub struct NoModelConfiguredError {}

pub fn (e NoModelConfiguredError) str() string { return 'no language model configured' }

pub struct LineRange {
pub:
	start u32
	end   u32
}

pub struct MentionUri implements IClone {
pub mut:
	kind       MentionKind
	abs_path   string
	line_range ?LineRange
	uri        string
	link       string
	url        string
	base_ref   string
	file_path  string
	name       string
	source     string
}

pub struct ModelImage implements IClone {
pub mut:
	source     string
	mime_type  string = 'image/png'
	byte_count int
}

pub struct UserMessageContent implements IClone {
pub mut:
	kind  ContentKind
	text  string
	uri   MentionUri
	image ModelImage
}

pub struct UserMessage implements IClone {
pub mut:
	id      string
	content []UserMessageContent
}

pub struct ToolUse implements IClone {
pub mut:
	id                string
	name              string
	input_json        string = 'null'
	invalid_json      bool
	is_input_complete bool = true
	raw_input         string
	thought_signature ?string
}

pub struct ToolResultPart implements IClone {
pub mut:
	kind  ContentKind
	text  string
	image ModelImage
}

pub struct ToolResult implements IClone {
pub mut:
	tool_use_id string
	tool_name   string
	is_error    bool
	content     []ToolResultPart
	output_json ?string
}

pub struct AgentMessageContent implements IClone {
pub mut:
	kind      ContentKind
	text      string
	signature ?string
	tool_use  ToolUse
}

pub struct AgentMessage implements IClone {
pub mut:
	content           []AgentMessageContent
	tool_results      []ToolResult
	reasoning_details ?string
}

pub struct CompactionInfo implements IClone {
pub mut:
	kind     CompactionKind
	summary  string
	provider string
	items    []string
}

pub struct Message implements IClone {
pub mut:
	kind       MessageKind
	user       UserMessage
	agent      AgentMessage
	compaction CompactionInfo
}

pub struct RequestContent implements IClone {
pub mut:
	kind        ContentKind
	text        string
	signature   ?string
	image       ModelImage
	tool_use    ToolUse
	tool_result ToolResult
}

pub struct RequestMessage implements IClone {
pub mut:
	role              Role
	content           []RequestContent
	cache             bool
	reasoning_details ?string
}

pub struct RequestTool implements IClone {
pub mut:
	name                     string
	description              string
	input_schema             string = '{}'
	supports_input_streaming bool
}

pub struct CompletionRequest implements IClone {
pub mut:
	thread_id           ?string
	prompt_id           ?string
	intent              CompletionIntent
	messages            []RequestMessage
	tools               []RequestTool
	tool_choice         string
	temperature         ?f32
	thinking_enabled    bool
	thinking_effort     ?string
	speed               ?string
	stop                []string
	cache_configuration string
	compact_at_tokens   ?u64
	max_output_tokens   ?u64
}

pub struct TokenUsage {
pub mut:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

pub struct DisplayTokenUsage {
pub:
	max_tokens        u64
	max_output_tokens u64
	used_tokens       u64
	input_tokens      u64
	output_tokens     u64
}

pub struct ModelSelection implements IClone {
pub mut:
	provider        string
	model           string
	enable_thinking bool
	effort          ?string
	speed           ?string
}

pub struct LanguageModel implements IClone {
pub mut:
	provider                     string
	id                           string
	name                         string
	telemetry_id                 string
	supports_images              bool = true
	supports_thinking            bool
	supports_disabling_thinking  bool = true
	disabling_thinking_by_effort map[string]bool
	supports_tools               bool = true
	supports_tool_choice_none    bool = true
	supported_speeds             []string
	max_tokens                   u64
	max_input_tokens             u64
	max_total_tokens             u64
	max_output_tokens            u64
	default_temperature          ?f32
	refusal_fallback_model_id    ?string
	compaction_strategy          string = 'summary'
	tool_schema_format           string
	cache_configuration          string
}

pub struct ThreadModel implements IClone {
pub mut:
	state     ModelState = .unset
	ready     LanguageModel
	selection ModelSelection
}

pub struct DbLanguageModel implements IClone {
pub:
	provider string
	model    string
}

pub struct SubagentOutcome {
pub:
	entry_count int
	stop_reason StopReason
}

pub struct SubagentContext implements IClone {
pub mut:
	parent_thread_id string
	depth            u8
	outcomes         []SubagentOutcome
}

pub struct PromptCapabilities {
pub:
	image            bool = true
	embedded_context bool = true
}

pub struct ScrollPosition {
pub:
	item_ix        int
	offset_in_item f32
}

pub struct ContentBlock implements IClone {
pub mut:
	kind          string = 'text'
	text          string
	name          string
	uri           string
	data          string
	mime_type     string
	resource_kind string = 'text'
	mention       ?MentionUri
}

pub struct Profile implements IClone {
pub mut:
	id                         string
	name                       string
	default_model              ?ModelSelection
	tools                      map[string]bool
	context_servers            map[string][]string
	enable_all_context_servers bool
	unmodified_default         bool
}

pub struct AgentSettings implements IClone {
pub mut:
	temperature_overrides       []ModelTemperature
	default_profile             string = 'write'
	default_model               ?ModelSelection
	raw_user_default_model      ?ModelSelection
	subagent_model              ?ModelSelection
	favorite_models             []ModelSelection
	profiles                    map[string]Profile
	auto_generate_thread_titles bool = true
	auto_compact                bool = true
	auto_compact_threshold      AutoCompactThreshold
	disabled_tools              []string
	max_model_requests          ?int
}

pub struct ModelTemperature implements IClone {
pub:
	provider    string
	model       string
	temperature f32
}

pub struct ProjectSnapshot implements IClone {
pub mut:
	worktree_snapshots []string
	timestamp          i64
}

pub struct ProjectState implements IClone {
pub mut:
	id                         u64
	context_id                 u64
	context_server_registry_id u64
	user_store_id              u64
	action_log_id              u64
	templates_id               u64
	environment_id             u64
	restricted                 bool
	is_local                   bool = true
	sandbox_enabled            bool
	sandbox_available          bool
	baseline_writable_paths    []string
	git_paths                  []string
	context                    string
	system_prompt              string
	initial_snapshot           ?ProjectSnapshot
	snapshot_ready             bool
}

pub struct ToolSpec implements IClone {
pub mut:
	name                     string
	description              string
	kind                     string = 'other'
	initial_title            string
	input_schema             string = '{}'
	supports_input_streaming bool
	supported_providers      []string
	allow_in_restricted_mode bool = true
	context_server           string
	handler_id               u64
	registered_name          string
}

pub struct CompletionError implements IClone {
pub mut:
	kind           ErrorKind
	message        string
	retry_delays   []u64
	retry_after_ms ?u64
	tokens         ?u64
	category       string
	transient      bool
}

pub struct RetryStrategy {
pub:
	kind     RetryKind
	delay_ms u64
	attempts u8
}

pub struct RetryStatus implements IClone {
pub:
	last_error    string
	attempt       int
	max_attempts  int
	started_at    i64
	duration_ms   u64
	fallback_name ?string
}

pub enum CompletionEventKind {
	text
	thinking
	redacted_thinking
	tool_use
	tool_use_json_parse_error
	usage_update
	stop
	started
	queued
	reasoning_details
	input_transformations
	start_message
	compaction
}

pub struct CompletionEvent implements IClone {
pub mut:
	kind        CompletionEventKind
	text        string
	signature   ?string
	tool_use    ToolUse
	usage       TokenUsage
	stop_reason StopReason
	json        string
	provider    string
	items       []string
	error       ?CompletionError
}

pub struct ToolCallUpdate implements IClone {
pub mut:
	tool_call_id string
	title        ?string
	name         ?string
	kind         ?string
	status       ?ToolStatus
	raw_input    ?string
	raw_output   ?string
	content      []ToolResultPart
}

pub enum ThreadEventKind {
	user_message
	agent_text
	agent_thinking
	tool_call_update
	authorization_resolved
	permission
	retry
	context_compaction
	context_compaction_update
	stop
	error
}

pub struct ThreadEvent implements IClone {
pub mut:
	kind              ThreadEventKind
	user_message      UserMessage
	text              string
	tool_update       ToolCallUpdate
	tool_call_id      string
	outcome           ?SelectedPermissionOutcome
	permission        ?PermissionEvent
	retry             RetryStatus
	compaction_id     string
	compaction_status ?CompactionStatus
	stop_reason       StopReason
}

pub struct ThreadEventStream implements IClone {
pub:
	id u64
}

pub struct EventQueue implements IClone {
pub mut:
	events            []ThreadEvent
	active_compaction ?string
	closed            bool
}

pub enum EffectKind {
	snapshot
	stream_completion
	cancel_stream
	release_callback
	cancel_tool
	retry_timer
	run_tool
	replay_tool
	schema_for_model
	tool_description
	tool_title
	project_context
	system_prompt
	generate_title
	generate_summary
	write_settings
	propagate_settings
	cancel_subagent
	tool_telemetry
	completion_telemetry
	compaction_telemetry
	persist_thread
	notify
	token_usage_updated
	model_changed
	title_updated
	cancellation_requested
	create_terminal
	create_subagent
	resume_subagent
	create_sibling_thread
	list_available_agents
}

pub struct HostEffect implements IClone {
pub mut:
	id                   u64
	kind                 EffectKind
	thread_id            string
	prompt_id            string
	generation           u64
	stream_id            u64
	target               string
	text                 string
	json                 string
	model                LanguageModel
	request              CompletionRequest
	tool                 ToolSpec
	tool_use             ToolUse
	tool_call_id         string
	input_channel        u64
	input_type           string
	permission_stream_id u64
	owning_message_ix    int
	user_message_id      ?string
	parent_thread_id     ?string
	attempt              int
	duration_ms          u64
	usage                ?DisplayTokenUsage
	settings             AgentSettings
	settings_patch       ?SettingsPatch
	optional_value       ?string
	permission_settings  []PermissionSetting
}

pub struct ToolInputPayload implements IClone {
pub mut:
	json         string
	is_final     bool
	invalid_json bool
}

pub struct ToolInputChannel implements IClone {
pub mut:
	queue              []ToolInputPayload
	closed             bool
	has_received_final bool
}

pub struct ThreadRuntime implements Owned {
pub mut:
	permissions                 PermissionRuntime
	tool_dependencies           ToolDependencies   = MissingToolDependencies{}
	prompt_dependencies         PromptDependencies = MissingPromptDependencies{}
	local_date                  string
	user_agents_md              ?string
	is_linux                    bool
	is_windows                  bool
	shell                       string
	settings                    AgentSettings
	project                     ProjectState
	settings_sandbox            SandboxGrantSnapshot
	models                      []LanguageModel
	default_model               ?LanguageModel
	authenticated_default_model ?LanguageModel
	compaction_model            ?LanguageModel
	title_prompt                string = default_thread_title_prompt()
	detailed_summary_prompt     string = default_thread_detailed_summary_prompt()
	compaction_prompt           string = default_thread_compaction_prompt()
	tools                       []ToolSpec
	create_thread_feature       bool
	rename_tool_feature         bool
	lsp_tool_feature            bool
	sandbox_feature             bool
	plan                        ?string
	now_ms                      i64
	retry_jitter_factor         f64 = 1
	next_id                     u64 = 1
	event_queues                map[u64]EventQueue
	input_channels              map[u64]ToolInputChannel
	effects                     []HostEffect
	title_tasks                 map[u64]TitleTask
	completed_tasks             map[u64]bool
	save_results                map[u64]SaveTask
	snapshot_save_waiters       map[u64][]u64
	alive_threads               map[string]u64
	strong_leases               map[string]int
	cancellations               map[u64]bool
	errors                      []string
}

pub struct CompactionTelemetry implements IClone {
pub mut:
	thread_id              string
	parent_thread_id       ?string
	model                  string
	model_provider         string
	trigger                string
	strategy               string
	tokens_before          ?u64
	max_tokens             u64
	threshold_tokens       u64
	started_at             i64
	retries                int
	prompt_id              string
	compaction_model       string
	thinking_effort        ?string
	auto_compact_enabled   bool
	auto_compact_threshold string
}

pub enum TurnPhase {
	start
	compacting
	requesting
	streaming
	waiting_tools
	retrying
	canceling
	done
}

pub struct RunningTurn implements IClone {
pub mut:
	prompt_id               string
	stream                  ThreadEventStream
	tools                   []ToolSpec
	cancellation_id         u64
	task_id                 u64
	phase                   TurnPhase
	attempt                 u8
	intent                  CompletionIntent
	user_message_id         ?string
	refusal_fallback_model  ?LanguageModel
	streaming_tool_inputs   map[string]u64
	pending_tools           []u64
	early_tool_results      []PendingToolResult
	error                   ?CompletionError
	refusal_error           ?CompletionError
	stream_finished         bool
	stream_effect_id        u64
	stream_released         bool
	retry_timer_id          u64
	retry_compaction        bool
	had_tools               bool
	original_message_ix     int
	manual_compaction       bool
	compaction_id           string
	compaction_summary      string
	compaction_insertion_ix int
	compaction_marker_id    string
}

pub struct PendingToolResult implements IClone {
pub:
	owning_message_ix int
	result            ToolResult
}

pub struct ToolOperation implements IClone {
pub mut:
	id                   u64
	prompt_id            string
	user_message_id      ?string
	generation           u64
	stream               ThreadEventStream
	permission_stream_id u64
	owning_message_ix    int
	tool_use_id          string
	tool_name            string
	input_channel        u64
	supports_images      bool
	ready                bool
	delivered            bool
	completion_sequence  u64
	result               ToolResult
}

pub struct ToolEventResult {
pub:
	task_id ?u64
}

pub struct TitleTask implements IClone {
pub mut:
	id          u64
	title       string
	generation  u64
	callback_id u64
	done        bool
	has_value   bool
	failure     ?string
	summary     bool
}

pub struct SaveTask implements IClone {
pub mut:
	id       u64
	snapshot DbThread
	done     bool
}

pub struct StreamingSaveKey implements IClone {
pub mut:
	message_count                               int
	retained_history_revision                   int
	title                                       ?string
	summary                                     ?string
	model                                       ?DbLanguageModel
	profile_id                                  string
	speed                                       ?string
	thinking_enabled                            bool
	thinking_effort                             ?string
	thread_only                                 bool
	profile_downgraded_for_restricted_workspace bool
	sandboxed_terminal_temp_dir                 ?string
	sandbox_grants                              SandboxGrantSnapshot
}

pub struct DbThread implements IClone {
pub mut:
	title                                       string
	messages                                    []Message
	updated_at                                  i64
	detailed_summary                            ?string
	initial_project_snapshot                    ?ProjectSnapshot
	cumulative_token_usage                      TokenUsage
	request_token_usage                         map[string]TokenUsage
	model                                       ?DbLanguageModel
	profile                                     ?string
	subagent_context                            ?SubagentContext
	speed                                       ?string
	thinking_enabled                            bool
	thinking_effort                             ?string
	thread_only                                 bool
	profile_downgraded_for_restricted_workspace bool
	draft_prompt                                ?[]ContentBlock
	ui_scroll_position                          ?ScrollPosition
	sandboxed_terminal_temp_dir                 ?string
	sandbox_grants                              SandboxGrantSnapshot
}

pub struct Thread implements Owned {
pub mut:
	thread_id                                   string
	prompt_id                                   PromptId
	updated_at                                  i64
	title_value                                 ?string
	pending_title_generation                    ?TitleTask
	title_generation_error_value                ?string
	pending_summary_generation                  ?TitleTask
	summary_value                               ?string
	messages                                    []Message
	retained_history_revision                   int
	user_store                                  u64
	running_turn                                ?RunningTurn
	detached_turns                              []RunningTurn
	end_turn_at_next_boundary_value             bool
	pending_message_value                       ?AgentMessage
	tools                                       []ToolSpec
	request_token_usage                         map[string]TokenUsage
	context_usage                               ?TokenUsage
	cumulative_usage                            TokenUsage
	current_request_token_usage                 TokenUsage
	pending_compaction_telemetry                ?CompactionTelemetry
	initial_project_snapshot                    ?ProjectSnapshot
	initial_snapshot_ready                      bool
	initial_snapshot_task                       u64
	context_server_registry                     u64
	profile_id                                  string
	profile_downgraded_for_restricted_workspace bool
	project_context_id                          u64
	templates                                   u64
	selected_model                              ThreadModel
	summarization_model_value                   ?LanguageModel
	thinking_enabled_value                      bool
	thinking_effort_value                       ?string
	speed_value                                 ?string
	thread_only                                 bool
	prompt_capabilities_value                   PromptCapabilities
	project_id                                  u64
	action_log_id                               u64
	subagent_context                            ?SubagentContext
	draft_prompt_value                          ?[]ContentBlock
	scroll_position                             ?ScrollPosition
	running_subagents                           []string
	inherits_parent_model_settings              bool = true
	sandboxed_terminal_temp_dir_value           ?string
	sandbox_grants_id                           u64
	generation                                  u64 = 1
	save_tasks                                  []SaveTask
	tool_operations                             []ToolOperation
}

pub enum AutoCompactThresholdKind {
	percentage
	tokens_used
	tokens_remaining
}

pub struct AutoCompactThreshold {
pub:
	kind       AutoCompactThresholdKind
	percentage f64 = 0.9
	tokens     u64
}
