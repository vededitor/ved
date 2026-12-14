// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

pub struct Unit implements Copy {
}

pub struct SessionId implements Copy {
pub:
	value u64
}

pub enum SteppingGranularity {
	statement
	line
	instruction
}

pub enum VariablesFilter {
	indexed
	named
}

pub struct ValueFormat implements Copy {
pub:
	hex ?bool
}

pub struct StackFrameFormat implements Owned, IClone {
pub:
	payload string
}

pub struct EvaluateContext implements Owned, IClone {
pub:
	value string
}

pub struct JsonValue implements Owned, IClone {
pub:
	text string = 'null'
}

pub struct Capabilities implements Copy {
pub:
	supports_step_back                  ?bool
	supports_terminate_threads_request  ?bool
	supports_terminate_request          ?bool
	supports_restart_request            ?bool
	supports_set_variable               ?bool
	supports_restart_frame              ?bool
	supports_modules_request            ?bool
	supports_loaded_sources_request     ?bool
	supports_completions_request        ?bool
	supports_configuration_done_request ?bool
	supports_data_breakpoints           ?bool
	supports_read_memory_request        ?bool
	supports_write_memory_request       ?bool
}

pub struct Variable implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoVariable implements Owned, IClone {
pub:
	payload string
}

pub struct DebugModule implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoModule implements Owned, IClone {
pub:
	payload string
}

pub struct Source implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoSource implements Owned, IClone {
pub:
	payload string
}

pub struct StackFrame implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoStackFrame implements Owned, IClone {
pub:
	payload string
}

pub struct Scope implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoScope implements Owned, IClone {
pub:
	payload string
}

pub struct CompletionItem implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoCompletionItem implements Owned, IClone {
pub:
	payload string
}

pub struct DebugThread implements Owned, IClone {
pub:
	payload string
}

pub struct ProtoThread implements Owned, IClone {
pub:
	payload string
}

pub struct Breakpoint implements Owned, IClone {
pub:
	payload string
}

pub struct StepCommand implements Owned {
pub:
	thread_id     i64
	granularity   ?SteppingGranularity
	single_thread ?bool
}

pub struct NextCommand implements Owned {
pub:
	inner StepCommand
}

pub struct NextArguments implements Owned, IClone {
pub:
	thread_id     i64
	single_thread ?bool
	granularity   ?SteppingGranularity
}

pub struct ProtoNextRequest implements Copy {
pub:
	project_id    u64
	client_id     u64
	thread_id     i64
	single_thread ?bool
	granularity   ?i32
}

pub struct StepInCommand implements Owned {
pub:
	inner StepCommand
}

pub struct StepInArguments implements Owned, IClone {
pub:
	thread_id     i64
	single_thread ?bool
	granularity   ?SteppingGranularity
	target_id     ?u64
}

pub struct ProtoStepInRequest implements Copy {
pub:
	project_id    u64
	client_id     u64
	thread_id     i64
	single_thread ?bool
	granularity   ?i32
	target_id     ?u64
}

pub struct StepOutCommand implements Owned {
pub:
	inner StepCommand
}

pub struct StepOutArguments implements Owned, IClone {
pub:
	thread_id     i64
	single_thread ?bool
	granularity   ?SteppingGranularity
}

pub struct ProtoStepOutRequest implements Copy {
pub:
	project_id    u64
	client_id     u64
	thread_id     i64
	single_thread ?bool
	granularity   ?i32
}

pub struct StepBackCommand implements Owned {
pub:
	inner StepCommand
}

pub struct StepBackArguments implements Owned, IClone {
pub:
	thread_id     i64
	single_thread ?bool
	granularity   ?SteppingGranularity
}

pub struct ProtoStepBackRequest implements Copy {
pub:
	project_id    u64
	client_id     u64
	thread_id     i64
	single_thread ?bool
	granularity   ?i32
}

pub struct ContinueCommand implements Owned {
pub:
	args ContinueArguments
}

pub struct ContinueArguments implements Owned, IClone {
pub:
	thread_id     i64
	single_thread ?bool
}

pub struct ContinueResponse implements Owned, IClone {
pub:
	all_threads_continued ?bool
}

pub struct ProtoContinueRequest implements Owned, IClone {
pub:
	project_id    u64
	client_id     u64
	thread_id     i64
	single_thread ?bool
}

pub struct ProtoContinueResponse implements Owned, IClone {
pub:
	client_id             u64
	all_threads_continued ?bool
}

pub struct PauseCommand implements Owned {
pub:
	thread_id i64
}

pub struct PauseArguments implements Owned, IClone {
pub:
	thread_id i64
}

pub struct ProtoPauseRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
	thread_id  i64
}

pub struct DisconnectCommand implements Owned {
pub:
	restart            ?bool
	terminate_debuggee ?bool
	suspend_debuggee   ?bool
}

pub struct DisconnectArguments implements Owned, IClone {
pub:
	restart            ?bool
	terminate_debuggee ?bool
	suspend_debuggee   ?bool
}

pub struct ProtoDisconnectRequest implements Owned, IClone {
pub:
	project_id         u64
	client_id          u64
	restart            ?bool
	terminate_debuggee ?bool
	suspend_debuggee   ?bool
}

pub struct TerminateThreadsCommand implements Owned {
pub:
	thread_ids ?[]i64
}

pub struct TerminateThreadsArguments implements Owned, IClone {
pub:
	thread_ids ?[]i64
}

pub struct ProtoTerminateThreadsRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
	thread_ids []i64
}

pub struct TerminateCommand implements Owned {
pub:
	restart ?bool
}

pub struct TerminateArguments implements Owned, IClone {
pub:
	restart ?bool
}

pub struct ProtoTerminateRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
	restart    ?bool
}

pub struct RestartCommand implements Owned {
pub:
	raw JsonValue
}

pub struct RestartArguments implements Owned, IClone {
pub:
	raw JsonValue
}

pub struct ProtoRestartRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
	raw_args   []u8
}

pub struct VariablesCommand implements Owned, IClone {
pub:
	variables_reference u64
	filter              ?VariablesFilter
	start               ?u64
	count               ?u64
	format              ?ValueFormat
}

pub struct VariablesArguments implements Owned, IClone {
pub:
	variables_reference u64
	filter              ?VariablesFilter
	start               ?u64
	count               ?u64
	format              ?ValueFormat
}

pub struct VariablesResponse implements Owned, IClone {
pub:
	variables []Variable
}

pub struct ProtoVariablesRequest implements Owned, IClone {
pub:
	project_id          u64
	client_id           u64
	variables_reference u64
	filter              ?i32
	start               ?u64
	count               ?u64
	format              ?ValueFormat
}

pub struct ProtoVariablesResponse implements Owned, IClone {
pub:
	client_id u64
	variables []ProtoVariable
}

pub struct SetVariableValueCommand implements Owned {
pub:
	name                string
	value               string
	variables_reference u64
}

pub struct SetVariableArguments implements Owned, IClone {
pub:
	name                string
	value               string
	variables_reference u64
	format              ?ValueFormat
}

pub struct SetVariableResponse implements Owned, IClone {
pub:
	value                    string
	type_name                ?string
	variables_reference      ?u64
	named_variables          ?u64
	indexed_variables        ?u64
	memory_reference         ?string
	value_location_reference ?u64
}

pub struct ProtoSetVariableRequest implements Owned, IClone {
pub:
	project_id          u64
	client_id           u64
	variables_reference u64
	value               string
	name                string
}

pub struct ProtoSetVariableResponse implements Owned, IClone {
pub:
	client_id           u64
	value               string
	variable_type       ?string
	named_variables     ?u64
	variables_reference ?u64
	indexed_variables   ?u64
	memory_reference    ?string
}

pub struct RestartStackFrameCommand implements Owned, IClone {
pub:
	stack_frame_id u64
}

pub struct RestartFrameArguments implements Owned, IClone {
pub:
	frame_id u64
}

pub struct ProtoRestartStackFrameRequest implements Owned, IClone {
pub:
	project_id     u64
	client_id      u64
	stack_frame_id u64
}

pub struct ModulesCommand implements Owned, IClone {
}

pub struct ModulesArguments implements Owned, IClone {
pub:
	start_module ?u64
	module_count ?u64
}

pub struct ModulesResponse implements Owned, IClone {
pub:
	modules       []DebugModule
	total_modules ?u64
}

pub struct ProtoModulesRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
}

pub struct ProtoModulesResponse implements Owned, IClone {
pub:
	client_id u64
	modules   []ProtoModule
}

pub struct LoadedSourcesCommand implements Owned, IClone {
}

pub struct LoadedSourcesArguments implements Owned, IClone {
}

pub struct LoadedSourcesResponse implements Owned, IClone {
pub:
	sources []Source
}

pub struct ProtoLoadedSourcesRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
}

pub struct ProtoLoadedSourcesResponse implements Owned, IClone {
pub:
	client_id u64
	sources   []ProtoSource
}

pub struct StackTraceCommand implements Owned, IClone {
pub:
	thread_id   i64
	start_frame ?u64
	levels      ?u64
}

pub struct StackTraceArguments implements Owned, IClone {
pub:
	thread_id   i64
	start_frame ?u64
	levels      ?u64
	format      ?StackFrameFormat
}

pub struct StackTraceResponse implements Owned, IClone {
pub:
	stack_frames []StackFrame
	total_frames ?u64
}

pub struct ProtoStackTraceRequest implements Owned, IClone {
pub:
	project_id         u64
	client_id          u64
	thread_id          i64
	start_frame        ?u64
	stack_trace_levels ?u64
}

pub struct ProtoStackTraceResponse implements Owned, IClone {
pub:
	frames []ProtoStackFrame
}

pub struct ScopesCommand implements Owned, IClone {
pub:
	stack_frame_id u64
}

pub struct ScopesArguments implements Owned, IClone {
pub:
	frame_id u64
}

pub struct ScopesResponse implements Owned, IClone {
pub:
	scopes []Scope
}

pub struct ProtoScopesRequest implements Owned, IClone {
pub:
	project_id     u64
	client_id      u64
	stack_frame_id u64
}

pub struct ProtoScopesResponse implements Owned, IClone {
pub:
	scopes []ProtoScope
}

pub struct CompletionsQuery implements Owned, IClone {
pub:
	query    string
	frame_id ?u64
	column   u64
	line     ?u64
}

pub struct CompletionsArguments implements Owned, IClone {
pub:
	text     string
	frame_id ?u64
	column   u64
	line     ?u64
}

pub struct CompletionsResponse implements Owned, IClone {
pub:
	targets []CompletionItem
}

pub struct ProtoCompletionRequest implements Owned, IClone {
pub:
	client_id  u64
	project_id u64
	frame_id   ?u64
	query      string
	column     u64
	line       ?u64
}

pub struct ProtoCompletionResponse implements Owned, IClone {
pub:
	client_id   u64
	completions []ProtoCompletionItem
}

pub struct EvaluateCommand implements Owned, IClone {
pub:
	expression string
	frame_id   ?u64
	context    ?EvaluateContext
	source     ?Source
}

pub struct EvaluateArguments implements Owned, IClone {
pub:
	expression string
	frame_id   ?u64
	context    ?EvaluateContext
	source     ?Source
	line       ?u64
	column     ?u64
	format     ?ValueFormat
}

pub struct EvaluateResponse implements Owned, IClone {
pub:
	result                   string
	type_name                ?string
	presentation_hint        ?string
	variables_reference      u64
	named_variables          ?u64
	indexed_variables        ?u64
	memory_reference         ?string
	value_location_reference ?u64
}

pub struct ProtoEvaluateRequest implements Owned, IClone {
pub:
	client_id  u64
	project_id u64
	expression string
	frame_id   ?u64
	context    ?i32
}

pub struct ProtoEvaluateResponse implements Owned, IClone {
pub:
	result             string
	evaluate_type      ?string
	variable_reference u64
	named_variables    ?u64
	indexed_variables  ?u64
	memory_reference   ?string
}

pub struct ThreadsCommand implements Owned, IClone {
}

pub struct ThreadsArguments implements Owned, IClone {
}

pub struct ThreadsResponse implements Owned, IClone {
pub:
	threads []DebugThread
}

pub struct ProtoThreadsRequest implements Owned, IClone {
pub:
	project_id u64
	client_id  u64
}

pub struct ProtoThreadsResponse implements Owned, IClone {
pub:
	threads []ProtoThread
}

pub struct Initialize implements Owned, IClone {
pub:
	adapter_id string
}

pub struct ConfigurationDone implements Owned, IClone {
}

pub struct ConfigurationDoneArguments implements Owned, IClone {
}

pub struct Launch implements Owned, IClone {
pub:
	raw JsonValue
}

pub struct LaunchArguments implements Owned, IClone {
pub:
	raw JsonValue
}

pub struct Attach implements Owned, IClone {
pub:
	raw JsonValue
}

pub struct AttachArguments implements Owned, IClone {
pub:
	raw JsonValue
}

pub struct SourceBreakpoint implements Owned, IClone {
pub:
	line          u64
	column        ?u64
	condition     ?string
	hit_condition ?string
	log_message   ?string
}

pub struct SetBreakpoints implements Owned, IClone {
pub:
	source          Source
	breakpoints     []SourceBreakpoint
	source_modified ?bool
}

pub struct SetBreakpointsArguments implements Owned, IClone {
pub:
	source          Source
	breakpoints     ?[]SourceBreakpoint
	source_modified ?bool
	lines           ?[]u64
}

pub struct BreakpointsResponse implements Owned, IClone {
pub:
	breakpoints []Breakpoint
}

pub struct DataBreakpoint implements Owned, IClone {
pub:
	data_id       string
	access_type   ?string
	condition     ?string
	hit_condition ?string
}

pub struct SetDataBreakpointsCommand implements Owned, IClone {
pub:
	breakpoints []DataBreakpoint
}

pub struct SetDataBreakpointsArguments implements Owned, IClone {
pub:
	breakpoints []DataBreakpoint
}

pub struct DataBreakpointInfoArguments implements Owned, IClone {
pub:
	variables_reference ?u64
	name                string
	frame_id            ?u64
	bytes               ?u64
	as_address          ?bool
	mode                ?string
}

pub struct DataBreakpointInfoResponse implements Owned, IClone {
pub:
	data_id      ?string
	description  string
	access_types ?[]string
	can_persist  ?bool
}

pub struct ExceptionFilterOptions implements Owned, IClone {
pub:
	filter_id string
	condition ?string
}

pub struct SetExceptionBreakpointsArguments implements Owned, IClone {
pub:
	filters           []string
	filter_options    ?[]ExceptionFilterOptions
	exception_options ?[]string
}

pub struct ExceptionBreakpointsResponse implements Owned, IClone {
pub:
	breakpoints ?[]Breakpoint
}

pub struct LocationsCommand implements Owned, IClone {
pub:
	reference u64
}

pub struct LocationsArguments implements Owned, IClone {
pub:
	location_reference u64
}

pub struct LocationsResponse implements Owned, IClone {
pub:
	source     Source
	line       u64
	column     ?u64
	end_line   ?u64
	end_column ?u64
}

pub struct ProtoLocationsRequest implements Owned, IClone {
pub:
	project_id         u64
	session_id         u64
	location_reference u64
}

pub struct ProtoLocationsResponse implements Owned, IClone {
pub:
	source     ?ProtoSource
	line       u64
	column     ?u64
	end_line   ?u64
	end_column ?u64
}

pub struct ReadMemory implements Owned, IClone {
pub:
	memory_reference string
	offset           ?u64
	count            u64
}

pub struct ReadMemoryArguments implements Owned, IClone {
pub:
	memory_reference string
	offset           ?u64
	count            u64
}

pub struct DapReadMemoryResponse implements Owned, IClone {
pub:
	address          string
	data             ?string
	unreadable_bytes ?u64
}

pub struct WriteMemoryArguments implements Owned, IClone {
pub:
	memory_reference string
	offset           ?u64
	data             string
	allow_partial    ?bool
}

pub struct WriteMemoryResponse implements Owned, IClone {
pub:
	offset        ?u64
	bytes_written ?u64
}

pub struct InitializeArguments implements Owned, IClone {
pub:
	client_id                                 ?string
	client_name                               ?string
	adapter_id                                string
	locale                                    ?string
	path_format                               ?string
	supports_variable_type                    ?bool
	supports_variable_paging                  ?bool
	supports_run_in_terminal_request          ?bool
	supports_memory_references                ?bool
	supports_progress_reporting               ?bool
	supports_invalidated_event                ?bool
	lines_start_at1                           ?bool
	columns_start_at1                         ?bool
	supports_memory_event                     ?bool
	supports_args_can_be_interpreted_by_shell ?bool
	supports_start_debugging_request          ?bool
	supports_ansistyling                      ?bool
}

pub struct VariableDataBreakpoint implements Owned, IClone {
pub:
	variables_reference u64
	name                string
	bytes               ?u64
}

pub struct ExpressionDataBreakpoint implements Owned, IClone {
pub:
	expression string
	frame_id   ?u64
}

pub struct AddressDataBreakpoint implements Owned, IClone {
pub:
	address string
	bytes   ?u64
}

pub type DataBreakpointContext = VariableDataBreakpoint
	| ExpressionDataBreakpoint
	| AddressDataBreakpoint

pub struct PlainExceptionFilters implements Owned, IClone {
pub:
	filters []string
}

pub struct ExceptionFiltersWithOptions implements Owned, IClone {
pub:
	filters []ExceptionFilterOptions
}

pub type SetExceptionBreakpoints = PlainExceptionFilters | ExceptionFiltersWithOptions
