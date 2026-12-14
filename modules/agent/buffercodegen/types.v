// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed buffer_codegen.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module buffercodegen

import sync.arc

pub const rewrite_section_tool_name = 'rewrite_section'
pub const failure_message_tool_name = 'failure_message'

// Use this tool when the requested change is unclear or cannot be made within
// the selected rewrite section. The message explains the problem or asks the
// user for clarification; an omitted JSON message has the empty-string default.
// BEGIN adapted buffer_codegen L47-L52
// Use failure_message when the request is unclear, ambiguous, nonsensical,
// or impossible to satisfy by editing only the marked rewrite section. Its
// message explains the limitation or asks the user for clarification.
// END adapted buffer_codegen
pub struct FailureMessageInput implements IClone {
pub:
	message string
}

// Replace the marked rewrite section only when the request can be fulfilled by
// editing that section. An omitted replacement_text has the empty-string default.
// BEGIN adapted buffer_codegen L57-L62
// rewrite_section replaces the text inside <rewrite_this> tags. Call it only
// when the request is understood and can be fulfilled within that section;
// replacement_text owns the new section text and defaults to an empty string.
// END adapted buffer_codegen
pub struct RewriteSectionInput implements IClone {
pub:
	replacement_text string
}

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn text(value string) Text { return Text{ present: true, value: value } }

pub struct Number implements Copy {
pub:
	present bool
	value   u64
}

pub fn number(value u64) Number { return Number{ present: true, value: value } }

pub struct Seconds implements Copy {
pub:
	present bool
	value   f64
}

pub enum Bias {
	left
	right
}

pub enum IndentKind {
	space
	tab
}

pub enum CodegenStatusKind {
	idle
	pending
	done
	error
}

pub enum CodegenEvent {
	finished
	undone
}

pub enum PollKind {
	pending
	item
	done
}

pub enum Role {
	system
	user
}

pub enum OpKind {
	keep
	delete
	insert
}

pub enum StopReason {
	end_turn
	tool_use
	max_tokens
	refusal
	other
}

pub enum EventKind {
	queued
	started
	text
	thinking
	redacted_thinking
	reasoning_details
	input_transformations
	compaction
	start_message
	tool_use
	usage_update
	stop
	tool_use_json_parse_error
	error
}

pub struct CodegenStatus implements IClone {
pub:
	kind    CodegenStatusKind
	message string
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	version   u64
	offset    int
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    int
	column int
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct Indent implements Copy {
pub mut:
	len  int
	kind IndentKind
}

pub struct BufferLocation implements Copy {
pub:
	buffer_id u64
	offset    int
}

pub struct NativeSnapshot implements IClone {
pub:
	id   u64
	text string
}

pub struct Snapshot implements Owned, IClone, Drop {
	lease Resource
pub:
	content string
}

pub struct Language implements IClone {
pub:
	name       Text
	plain_text bool
}

pub struct Edit implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct CharOperation implements IClone {
pub:
	kind  OpKind
	bytes int
	text  string
}

pub struct LineOperation implements Copy {
pub:
	kind  OpKind
	lines int
}

pub struct DiffBatch implements IClone {
pub:
	char_operations []CharOperation
	line_operations []LineOperation
}

pub struct LineChange implements Copy {
pub:
	old_rows OffsetRange
	new_rows OffsetRange
}

pub struct DeletedRows implements Copy {
pub:
	at Anchor
	// Both endpoints are inclusive, as in Rust RangeInclusive<u32>.
	start int
	end   int
}

pub struct Diff implements IClone {
pub mut:
	deleted_row_ranges  []DeletedRows
	inserted_row_ranges []AnchorRange
}

pub fn (diff &Diff) is_empty() bool {
	return diff.deleted_row_ranges.len == 0 && diff.inserted_row_ranges.len == 0
}

pub struct Model implements IClone {
pub:
	id                       string
	provider_id              string
	telemetry_id             string
	supports_streaming_tools bool
	supports_any_tool_choice bool
}

pub struct Settings implements Copy {
pub:
	use_streaming_tools bool
	has_temperature     bool
	temperature         f32
}

pub struct RequestMessage implements IClone {
pub:
	role              Role
	content           []string
	cache             bool
	reasoning_details Text
}

pub struct RequestTool implements IClone {
pub:
	name        string
	description string
	schema      string
	strict      bool
}

pub struct Request implements IClone {
pub mut:
	thread_id         string
	prompt_cache_key  Text
	prompt_id         Text
	intent            string = 'inline_assist'
	tools             []RequestTool
	tool_choice_any   bool
	stop              []string
	has_temperature   bool
	temperature       f32
	messages          []RequestMessage
	thinking_allowed  bool
	thinking_effort   Text
	speed             Text
	compact_at_tokens Number
	max_output_tokens Number
}

pub struct ContextPoll implements IClone {
pub:
	kind PollKind
	// This is LoadedContext.add_to_request_message's ordered content.
	content []string
}

pub struct TokenUsage implements Copy {
pub:
	input_tokens  u64
	output_tokens u64
}

pub struct ToolUse implements IClone {
pub:
	id                string
	name              string
	input_json        string
	is_input_complete bool
}

pub struct CompletionEvent implements IClone {
pub:
	kind             EventKind
	text             string
	tool             ToolUse
	usage            TokenUsage
	stop_reason      StopReason
	stop_detail      string
	tool_name        string
	json_parse_error string
}

pub struct CompletionPoll implements IClone {
pub:
	kind  PollKind
	event CompletionEvent
}

pub struct StreamMetadata implements IClone {
pub:
	message_id Text
	usage      TokenUsage
	has_usage  bool
}

pub struct TextPoll implements IClone {
pub:
	kind  PollKind
	text  string
	error Text
}

pub struct Telemetry implements IClone {
pub:
	name             string
	kind             string
	phase            string
	session_id       string
	model            string
	model_provider   string
	language_name    Text
	message_id       Text
	response_latency Seconds
	error_message    Text
	usage            TokenUsage
}

pub struct AnthropicEvent implements IClone {
pub:
	completion_type string = 'editor'
	event           string = 'response'
	language_name   Text
	message_id      Text
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Owned, Drop {
	id  u64
	api NativeApi
}

pub enum ResourceKind {
	buffer
	old_buffer
	snapshot
	prompt_builder
	context
	stream
	diff
	subscription
}

pub struct Resource implements Owned, IClone, Drop {
	core arc.Arc[ResourceCore]
}

struct ResourceCore implements Owned, Drop {
	host Host
	id   u64
	kind ResourceKind
}

pub struct CodegenAlternative implements Owned, IClone, Drop {
	core arc.Arc[AlternativeCore]
}

pub struct WeakAlternative implements Owned, IClone, Drop {
	core arc.Weak[AlternativeCore]
}

struct AlternativeCore implements Owned, Drop {
	host Host
mut:
	data shared AlternativeState
}

struct AlternativeState implements Drop {
mut:
	buffer                        Resource
	old_buffer                    Resource
	builder                       Resource
	snapshot                      Snapshot
	range                         AnchorRange
	edit_position                 Anchor
	has_edit_position             bool
	last_equal_ranges             []AnchorRange
	transformation_transaction_id Number
	status                        CodegenStatus
	generation                    []Generation
	diff                          Diff
	subscriptions                 []Resource
	active                        bool
	edits                         []Edit
	line_operations               []LineOperation
	elapsed_time                  Seconds
	completion                    Text
	selected_text                 Text
	message_id                    Text
	session_id                    string
	description                   Text
	failure                       Text
	epoch                         u64
	events                        []CodegenEvent
	notifications                 u64
}

pub struct BufferCodegen implements Owned {
mut:
	alternatives           []CodegenAlternative
	active_index           int
	seen_alternatives      map[int]bool
	subscriptions          []Resource
	buffer                 Resource
	range                  AnchorRange
	initial_transaction_id Number
	builder                Resource
	session                string
pub:
	is_insertion bool
}

enum GenerationPhase {
	context
	preamble
	text
	done
}

struct Generation {
mut:
	epoch            u64
	phase            GenerationPhase
	model            Model
	context          Resource
	request          Request
	stream           []Resource
	diff_engine      []Resource
	snapshot         Snapshot
	selected         string
	selection_start  Point
	suggested_indent Indent
	edit_start       int
	use_tools        bool
	strip_spans      bool
	delete_only      bool
	stripper         StripInvalidSpans
	new_text         string
	base_indent      int  = -1
	line_indent      int  = -1
	first_line       bool = true
	completion       string
	started          f64
	request_started  f64
	response_latency Seconds
	message_id       Text
	usage            TokenUsage
	has_usage        bool
	language_name    Text
	rewrite_state    RewriteState
	failure_started  bool
	failure_complete bool
	stream_done      bool
}

struct RewriteState {
mut:
	present           bool
	tool_use_id       string
	chars_read        int
	is_input_complete bool
}

enum ToolOutputKind {
	none
	rewrite
	failure
}

struct ToolOutput implements IClone {
	kind              ToolOutputKind
	text              string
	is_input_complete bool
}

// Rust's pinned Stream is represented by an owned input queue and explicit
// pending/item/done results. No pointer can escape or outlive the filter.
pub struct StripInvalidSpans {
mut:
	queue                  []TextPoll
	stream_done            bool
	buffer                 string
	first_line             bool = true
	line_end               bool
	starts_with_code_block bool
}
