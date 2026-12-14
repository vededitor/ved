module dapcommand

import sync.arc

__global (
	native_created         int
	native_released        int
	native_errors_released int
)

struct NativeHandle implements Owned, Drop {
mut:
	address voidptr
}

fn new_native_handle() NativeHandle {
	native_created++
	return NativeHandle{ address: unsafe { malloc(8) } }
}

@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.address != unsafe { nil } {
		unsafe { free(handle.address) }
		handle.address = unsafe { nil }
		native_released++
	}
}

struct NativeError implements IError, Owned, Drop {
mut:
	handle NativeHandle
}

fn (_ &NativeError) msg() string { return 'module cannot be converted' }

fn (_ &NativeError) code() int { return 7 }

@[markused]
fn (mut value NativeError) drop() {
	value.handle.drop()
	native_errors_released++
}

struct TestConversions {}

fn (_ &TestConversions) variable_to_proto(value Variable) ProtoVariable {
	return ProtoVariable{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) variable_from_proto(value ProtoVariable) Variable {
	return Variable{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) module_to_proto(value DebugModule) ProtoModule {
	return ProtoModule{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) module_from_proto(value ProtoModule) !DebugModule {
	if value.payload == 'bad' { return IError(NativeError{ handle: new_native_handle() }) }
	return DebugModule{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) source_to_proto(value Source) ProtoSource {
	return ProtoSource{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) source_from_proto(value ProtoSource) Source {
	return Source{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) frame_to_proto(value StackFrame) ProtoStackFrame {
	return ProtoStackFrame{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) frame_from_proto(value ProtoStackFrame) StackFrame {
	return StackFrame{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) scope_to_proto(value Scope) ProtoScope {
	return ProtoScope{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) scope_from_proto(value ProtoScope) Scope {
	return Scope{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) completion_to_proto(value CompletionItem) ProtoCompletionItem {
	return ProtoCompletionItem{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) completion_from_proto(value ProtoCompletionItem) CompletionItem {
	return CompletionItem{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) thread_to_proto(value DebugThread) ProtoThread {
	return ProtoThread{ payload: 'wire:' + value.payload }
}

fn (_ &TestConversions) thread_from_proto(value ProtoThread) DebugThread {
	return DebugThread{ payload: value.payload.trim_string_left('wire:') }
}

fn (_ &TestConversions) evaluate_context_to_proto(value EvaluateContext) i32 {
	return match value.value {
		'repl' { 0 }
		'watch' { 1 }
		'hover' { 2 }
		'clipboard' { 3 }
		'variables' { 4 }
		else { 5 }
	}
}

fn (_ &TestConversions) evaluate_context_from_request(request &ProtoEvaluateRequest) EvaluateContext {
	value := request.context or { 0 }
	return EvaluateContext{
		value: match value {
			1 { 'watch' }
			2 { 'hover' }
			3 { 'clipboard' }
			4 { 'variables' }
			5 { 'unknown' }
			else { 'repl' }
		}
	}
}

fn test_step_granularity_defaults_optional_values_and_ignored_target() {
	codec := ProtoConversions(TestConversions{})
	request := ProtoNextRequest{ client_id: 9, project_id: 10, thread_id: -3, single_thread: false, granularity: 99 }
	next := NextCommand{}.from_proto(&request, &codec)
	assert next.inner.granularity == ?SteppingGranularity(.statement)
	assert next.inner.single_thread == ?bool(false)
	wire := next.to_proto(SessionId{11}, 12, &codec)
	assert wire.client_id == 11 && wire.project_id == 12 && wire.thread_id == -3
	assert wire.granularity == ?i32(0)
	assert next.client_id_from_proto(&request).value == 9
	assert next.to_dap().single_thread == ?bool(false)
	for granularity in [i32(0), 1, 2, -1] {
		input := ProtoStepInRequest{ thread_id: 7, granularity: granularity, target_id: 99 }
		step := StepInCommand{}.from_proto(&input, &codec)
		assert step.to_dap().target_id == none
		assert step.to_proto(SessionId{1}, 2, &codec).target_id == none
	}
	missing := ProtoStepOutRequest{ thread_id: 4 }
	assert StepOutCommand{}.from_proto(&missing, &codec).to_dap().granularity == none
	back := StepBackCommand{}.from_proto(&ProtoStepBackRequest{ thread_id: 5, granularity: 2 }, &codec)
	assert back.to_dap().granularity == ?SteppingGranularity(.instruction)
	assert !back.is_supported(&Capabilities{})
	assert back.is_supported(&Capabilities{ supports_step_back: true })
}

fn test_continue_pause_disconnect_and_termination_keep_distinct_absence() {
	codec := ProtoConversions(TestConversions{})
	client := SessionId{42}
	command := ContinueCommand{ args: ContinueArguments{ thread_id: 12, single_thread: true } }
	assert command.to_proto(client, 5, &codec).single_thread == ?bool(true)
	response := command.response_from_proto(ProtoContinueResponse{ client_id: 999, all_threads_continued: false }, &codec) or { panic(err) }
	assert response.all_threads_continued == ?bool(false)
	assert command.response_to_proto(client, ContinueResponse{}, &codec).all_threads_continued == none
	pause := PauseCommand{}.from_proto(&ProtoPauseRequest{ thread_id: -1 }, &codec)
	assert pause.to_dap().thread_id == -1
	disconnect := DisconnectCommand{ restart: false, terminate_debuggee: true, suspend_debuggee: none }
	wire := disconnect.to_proto(client, 6, &codec)
	assert wire.restart == ?bool(false) && wire.terminate_debuggee == ?bool(true) && wire.suspend_debuggee == none
	rebuilt := DisconnectCommand{}.from_proto(&wire, &codec).to_dap()
	assert rebuilt.restart == ?bool(false)
	terminate := TerminateCommand{ restart: true }
	assert !terminate.is_supported(&Capabilities{})
	assert terminate.is_supported(&Capabilities{ supports_terminate_request: true })
	assert terminate.to_dap().restart == ?bool(true)
	frame := RestartStackFrameCommand{ stack_frame_id: 88 }
	assert frame.to_dap().frame_id == 88
	assert frame.to_proto(client, 3, &codec).stack_frame_id == 88
	assert frame.is_supported(&Capabilities{ supports_restart_frame: true })
}

fn test_terminate_threads_empty_wire_becomes_none_and_owned_arrays_are_independent() {
	codec := ProtoConversions(TestConversions{})
	empty := TerminateThreadsCommand{}.from_proto(&ProtoTerminateThreadsRequest{}, &codec)
	assert empty.to_dap().thread_ids == none
	assert empty.to_proto(SessionId{1}, 2, &codec).thread_ids.len == 0
	request := ProtoTerminateThreadsRequest{ thread_ids: [i64(-2), 5, 9] }
	command := TerminateThreadsCommand{}.from_proto(&request, &codec)
	args := command.to_dap()
	assert args.thread_ids or { []i64{} } == [i64(-2), 5, 9]
	wire := command.to_proto(SessionId{3}, 4, &codec)
	assert wire.thread_ids == request.thread_ids
	assert command.to_dap().thread_ids or { []i64{} } == request.thread_ids
	assert command.is_supported(&Capabilities{ supports_terminate_threads_request: true })
}

fn test_restart_json_errors_fall_back_to_null_and_valid_values_round_trip() {
	codec := ProtoConversions(TestConversions{})
	invalid := RestartCommand{}.from_proto(&ProtoRestartRequest{ raw_args: '{broken'.bytes() }, &codec)
	assert invalid.raw.text == 'null'
	assert invalid.to_proto(SessionId{2}, 3, &codec).raw_args.bytestr() == 'null'
	input := ProtoRestartRequest{ raw_args: '{ "arguments": ["a", 3], "restart": true }'.bytes() }
	valid := RestartCommand{}.from_proto(&input, &codec)
	assert valid.to_dap().raw.text.contains('"arguments"')
	encoded := valid.to_proto(SessionId{4}, 5, &codec)
	decoded := RestartCommand{}.from_proto(&encoded, &codec)
	assert decoded.raw.text == valid.raw.text
	assert encoded.client_id == 4 && encoded.project_id == 5
	assert !valid.is_supported(&Capabilities{})
	assert valid.is_supported(&Capabilities{ supports_restart_request: true })
}

fn test_variables_protocol_intentionally_omits_filter_and_format() {
	codec := ProtoConversions(TestConversions{})
	command := VariablesCommand{ variables_reference: 7, filter: .indexed, start: 0, count: 0, format: ValueFormat{ hex: true } }
	args := command.to_dap()
	assert args.filter == ?VariablesFilter(.indexed) && args.start == ?u64(0) && args.count == ?u64(0)
	assert args.format or { ValueFormat{} }.hex == ?bool(true)
	wire := command.to_proto(SessionId{8}, 9, &codec)
	assert wire.filter == none && wire.format == none && wire.start == ?u64(0)
	inbound := ProtoVariablesRequest{ variables_reference: 10, filter: 1, format: ValueFormat{ hex: true }, start: 2, count: 3 }
	restored := VariablesCommand{}.from_proto(&inbound, &codec)
	assert restored.filter == none && restored.format == none
	assert restored.variables_reference == 10 && restored.start == ?u64(2) && restored.count == ?u64(3)
	assert restored.cacheable()
	response := command.response_to_proto(SessionId{8}, [Variable{ payload: 'first' },
		Variable{ payload: 'second' }], &codec)
	assert response.client_id == 8 && response.variables[0].payload == 'wire:first'
	returned := command.response_from_proto(response, &codec) or { panic(err) }
	assert returned[0].payload == 'first' && returned[1].payload == 'second'
}

fn test_set_variable_preserves_fields_and_clears_unrepresented_location() {
	codec := ProtoConversions(TestConversions{})
	command := SetVariableValueCommand{ name: 'x', value: 'new', variables_reference: 12 }
	assert command.to_dap().format == none
	wire := command.to_proto(SessionId{8}, 4, &codec)
	assert wire.name == 'x' && wire.value == 'new' && wire.variables_reference == 12
	assert SetVariableValueCommand{}.from_proto(&wire, &codec).value == 'new'
	inbound := SetVariableResponse{ value: '42', type_name: 'integer', variables_reference: 3, named_variables: 4, indexed_variables: 5, memory_reference: '0x8', value_location_reference: 100 }
	proto := command.response_to_proto(SessionId{8}, inbound, &codec)
	assert proto.client_id == 8
	result := command.response_from_proto(proto, &codec) or { panic(err) }
	assert result.value == '42' && result.type_name == ?string('integer')
	assert result.variables_reference == ?u64(3) && result.memory_reference == ?string('0x8')
	assert result.named_variables == ?u64(4) && result.indexed_variables == ?u64(5)
	assert result.value_location_reference == none
	assert command.is_supported(&Capabilities{ supports_set_variable: true })
}

fn test_module_filter_releases_native_conversion_errors_and_keeps_order() {
	native_created = 0
	native_released = 0
	native_errors_released = 0
	codec := ProtoConversions(TestConversions{})
	command := ModulesCommand{}
	result := command.response_from_proto(ProtoModulesResponse{
		modules: [
			ProtoModule{ payload: 'wire:a' },
			ProtoModule{ payload: 'bad' },
			ProtoModule{ payload: 'wire:c' },
		]
	}, &codec) or { panic(err) }
	assert result.len == 2 && result[0].payload == 'a' && result[1].payload == 'c'
	assert native_created == 1
	assert native_released == 1
	assert native_errors_released == 1
	assert command.to_dap().start_module == none && command.to_dap().module_count == none
	assert command.cacheable() && command.is_supported(&Capabilities{ supports_modules_request: true })
	wire := command.response_to_proto(SessionId{8}, result, &codec)
	assert wire.client_id == 8 && wire.modules[0].payload == 'wire:a' && wire.modules[1].payload == 'wire:c'
}

fn test_loaded_sources_frames_scopes_and_threads_use_typed_converters() {
	codec := ProtoConversions(TestConversions{})
	sources := LoadedSourcesCommand{}.response_from_proto(ProtoLoadedSourcesResponse{ sources: [ProtoSource{ payload: 'wire:main.rs' }] }, &codec) or { panic(err) }
	assert sources[0].payload == 'main.rs'
	assert LoadedSourcesCommand{}.response_to_proto(SessionId{7}, sources, &codec).client_id == 7
	stack := StackTraceCommand{ thread_id: 8, start_frame: 2, levels: 10 }
	request := stack.to_proto(SessionId{3}, 4, &codec)
	assert request.stack_trace_levels == ?u64(10) && request.start_frame == ?u64(2)
	assert stack.to_dap().format == none
	frames := stack.response_from_proto(ProtoStackTraceResponse{ frames: [ProtoStackFrame{ payload: 'wire:frame' }] }, &codec) or { panic(err) }
	assert stack.response_to_proto(SessionId{3}, frames, &codec).frames[0].payload == 'wire:frame'
	scope := ScopesCommand{ stack_frame_id: 11 }
	assert scope.to_dap().frame_id == 11
	scopes := scope.response_from_proto(ProtoScopesResponse{ scopes: [ProtoScope{ payload: 'wire:scope' }] }, &codec) or { panic(err) }
	assert scope.response_to_proto(SessionId{3}, scopes, &codec).scopes[0].payload == 'wire:scope'
	threads := ThreadsCommand{}.response_from_dap(ThreadsResponse{ threads: [DebugThread{ payload: 'thread' }] }) or { panic(err) }
	wire := ThreadsCommand{}.response_to_proto(SessionId{7}, threads, &codec)
	assert ThreadsCommand{}.response_from_proto(wire, &codec) or { panic(err) }[0].payload == 'thread'
}

fn test_completion_keeps_wire_line_but_omits_dap_line() {
	codec := ProtoConversions(TestConversions{})
	query := CompletionsQuery{ query: 'obj.', frame_id: 9, column: 4, line: 88 }
	assert query.to_dap().line == none
	request := query.to_proto(SessionId{5}, 6, &codec)
	assert request.line == ?u64(88) && request.column == 4
	assert CompletionsQuery{}.from_proto(&request, &codec).line == ?u64(88)
	response := query.response_from_proto(ProtoCompletionResponse{ completions: [ProtoCompletionItem{ payload: 'wire:method' }] }, &codec) or { panic(err) }
	assert response.targets[0].payload == 'method'
	assert query.response_to_proto(SessionId{5}, response, &codec).client_id == 5
	assert query.is_supported(&Capabilities{ supports_completions_request: true }) && query.cacheable()
}

fn test_evaluation_defaults_context_and_drops_source_presentation_fields() {
	codec := ProtoConversions(TestConversions{})
	command := EvaluateCommand{ expression: 'answer', frame_id: 7, context: EvaluateContext{ value: 'watch' }, source: Source{ payload: 'native source' } }
	args := command.to_dap()
	assert args.line == none && args.column == none && args.format == none
	assert (args.source or { Source{} }).payload == 'native source'
	wire := command.to_proto(SessionId{5}, 6, &codec)
	assert wire.context == ?i32(1)
	missing := EvaluateCommand{}.from_proto(&ProtoEvaluateRequest{ expression: 'missing' }, &codec)
	assert (missing.context or { EvaluateContext{} }).value == 'repl'
	assert missing.source == none
	response := EvaluateResponse{ result: 'yes', type_name: 'bool', presentation_hint: 'hide', variables_reference: 3, named_variables: 4, indexed_variables: 5, memory_reference: 'memory', value_location_reference: 99 }
	result := command.response_from_proto(command.response_to_proto(SessionId{5}, response, &codec), &codec) or { panic(err) }
	assert result.result == 'yes' && result.type_name == ?string('bool') && result.variables_reference == 3
	assert result.presentation_hint == none && result.value_location_reference == none
}

fn test_initialization_capabilities_and_launch_attach_json_are_complete() {
	args := Initialize{ adapter_id: 'lldb' }.to_dap()
	assert args.client_id == ?string('zed') && args.client_name == ?string('Zed') && args.adapter_id == 'lldb'
	assert args.locale == ?string('en-US') && args.path_format == ?string('path')
	assert args.supports_variable_type == ?bool(true) && args.supports_variable_paging == ?bool(false)
	assert args.supports_run_in_terminal_request == ?bool(true) && args.supports_memory_references == ?bool(true)
	assert args.supports_progress_reporting == ?bool(false) && args.supports_invalidated_event == ?bool(false)
	assert args.lines_start_at1 == ?bool(true) && args.columns_start_at1 == ?bool(true)
	assert args.supports_memory_event == ?bool(false) && args.supports_args_can_be_interpreted_by_shell == ?bool(false)
	assert args.supports_start_debugging_request == ?bool(true) && args.supports_ansistyling == ?bool(true)
	json := '{"program":"zed"}'
	raw := json_value(&json) or { panic(err) }
	launch := Launch{ raw: raw.clone() }
	attach := Attach{ raw: raw }
	assert launch.to_dap().raw.text == attach.to_dap().raw.text
	assert ConfigurationDone{}.is_supported(&Capabilities{ supports_configuration_done_request: true })
	assert !ConfigurationDone{}.is_supported(&Capabilities{})
}

fn test_breakpoint_arguments_preserve_empty_some_and_tagged_filter_variants() {
	command := SetBreakpoints{ source: Source{ payload: 'main' }, source_modified: false, breakpoints: []SourceBreakpoint{} }
	args := command.to_dap()
	assert args.lines == none && args.breakpoints != none && args.source_modified == ?bool(false)
	plain := SetExceptionBreakpoints(PlainExceptionFilters{ filters: ['caught', 'uncaught'] })
	plain_args := plain.to_dap()
	assert plain_args.filters == ['caught', 'uncaught'] && plain_args.filter_options == none
	options := SetExceptionBreakpoints(ExceptionFiltersWithOptions{ filters: [ExceptionFilterOptions{ filter_id: 'all', condition: 'x > 0' }] })
	option_args := options.to_dap()
	assert option_args.filters.len == 0 && option_args.filter_options != none && option_args.exception_options == none
	assert options.response_from_dap(ExceptionBreakpointsResponse{}) or { panic(err) }.len == 0
	data := SetDataBreakpointsCommand{ breakpoints: [DataBreakpoint{ data_id: 'id', access_type: 'write' }] }
	assert data.to_dap().breakpoints[0].data_id == 'id'
	assert data.is_supported(&Capabilities{ supports_data_breakpoints: true })
}

fn test_data_breakpoint_context_shared_ownership_and_exact_labels() {
	mut variable := data_breakpoint_info(DataBreakpointContext(VariableDataBreakpoint{ variables_reference: 9, name: 'count', bytes: 4 }), 'read')
	mut other := variable.clone()
	weak := variable.context.downgrade()
	assert variable.context.strong_count() == 2
	assert variable.borrowed_context().human_readable_label() == 'Variable: count'
	args := variable.to_dap()
	assert args.variables_reference == ?u64(9) && args.name == 'count' && args.as_address == ?bool(false) && args.bytes == ?u64(4)
	assert args.mode == ?string('read')
	variable.drop()
	assert other.to_dap().name == 'count'
	other.drop()
	assert weak.upgrade() == none
	expression := data_breakpoint_info(DataBreakpointContext(ExpressionDataBreakpoint{ expression: 'a + b', frame_id: 3 }), none)
	assert expression.borrowed_context().human_readable_label() == 'Expression: a + b'
	assert expression.to_dap().frame_id == ?u64(3) && expression.to_dap().variables_reference == none
	for size in [u64(0), 1, 2] {
		context := DataBreakpointContext(AddressDataBreakpoint{ address: '0x10', bytes: size })
		assert context.human_readable_label() == 'Address: 0x10 (${size} byte${if size == 1 {
			''
		} else {
			's'
		}})'
		command := data_breakpoint_info(context, none)
		assert command.to_dap().as_address == ?bool(true) && command.to_dap().name == '0x10'
	}
	no_size := DataBreakpointContext(AddressDataBreakpoint{ address: '0x20' })
	assert no_size.human_readable_label() == 'Address: 0x20'
}

fn test_locations_requires_source_and_uses_session_identity() {
	codec := ProtoConversions(TestConversions{})
	command := LocationsCommand{ reference: 99 }
	request := command.to_proto(SessionId{7}, 8, &codec)
	assert request.session_id == 7 && request.project_id == 8 && request.location_reference == 99
	assert command.client_id_from_proto(&request).value == 7
	command.response_from_proto(ProtoLocationsResponse{ line: 2 }, &codec) or {
		assert err.msg() == 'Missing `source` field in Locations proto'
		drop_owned(err)
		response := LocationsResponse{ source: Source{ payload: 'main' }, line: 1, column: 2, end_line: 3, end_column: 4 }
		wire := command.response_to_proto(SessionId{7}, response, &codec)
		result := command.response_from_proto(wire, &codec) or { panic(err) }
		assert result.source.payload == 'main' && result.line == 1 && result.column == ?u64(2) && result.end_line == ?u64(3) && result.end_column == ?u64(4)
		return
	}
	assert false
}

fn test_memory_response_shares_owned_bytes_and_address_until_last_release() {
	command := ReadMemory{ memory_reference: 'ref', offset: 2, count: 3 }
	assert command.is_supported(&Capabilities{ supports_read_memory_request: true }) && command.cacheable()
	args := command.to_dap()
	assert args.offset == ?u64(2) && args.count == 3 && args.memory_reference == 'ref'
	mut response := command.response_from_dap(DapReadMemoryResponse{ address: '0x100', data: 'AAH/', unreadable_bytes: 4 }) or { panic(err) }
	mut other := response.clone()
	weak_content := response.content.downgrade()
	weak_address := response.address.downgrade()
	assert *response.bytes() == [u8(0), 1, 255]
	assert response.content.strong_count() == 2 && response.address.strong_count() == 2
	response.drop()
	assert *other.address_text() == '0x100' && *other.bytes() == [u8(0), 1, 255]
	other.drop()
	assert weak_content.upgrade() == none && weak_address.upgrade() == none
	empty := command.response_from_dap(DapReadMemoryResponse{ address: 'end' }) or { panic(err) }
	assert empty.bytes().len == 0
}

fn test_read_memory_rejects_invalid_and_noncanonical_base64_with_context() {
	for invalid in ['Zg', 'Zh==', 'Zm9=', 'AA=A', 'AA==AAAA', ' A==', 'AA-_', '===='] {
		ReadMemory{}.response_from_dap(DapReadMemoryResponse{ address: 'a', data: invalid.clone() }) or {
			assert err.msg().contains("parsing base64 data from DAP's ReadMemory response")
			drop_owned(err)
			continue
		}
		assert false, 'accepted invalid base64 ' + invalid
	}
	for pair in [['', ''], ['Zg==', 'f'], ['Zm8=', 'fo'], ['Zm9v', 'foo'], ['Zm9vYg==', 'foob']] {
		assert (decode_standard_base64(&pair[0]) or { panic(err) }).bytestr() == pair[1]
	}
	write := WriteMemoryArguments{ memory_reference: 'ptr', offset: 0, data: 'AQ==', allow_partial: false }
	assert write.to_dap().allow_partial == ?bool(false)
	assert write.is_supported(&Capabilities{ supports_write_memory_request: true })
}

struct NativeCommand implements Owned, Drop {
mut:
	handle NativeHandle
	label  string
}

@[markused]
fn (mut command NativeCommand) drop() {
	command.handle.drop()
	command.label = ''
}

struct NativeArguments implements Owned {
pub:
	label string
}

struct NativeReply implements Owned, Drop {
pub:
	fail bool
mut:
	handle NativeHandle
	text   string
}

@[markused]
fn (mut reply NativeReply) drop() {
	reply.handle.drop()
	reply.text = ''
}

struct NativeProto implements Owned {
pub:
	client_id  u64
	project_id u64
	label      string
}

struct NativeProtoResponse implements Owned {
pub:
	text string
}

fn (_ &NativeCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_read_memory_request or { false }
}

fn (_ &NativeCommand) cacheable() bool { return true }

fn (command &NativeCommand) to_dap() NativeArguments {
	return NativeArguments{ label: command.label.clone() }
}

fn (_ &NativeCommand) response_from_dap(message NativeReply) !string {
	defer { drop_owned(message) }
	if message.fail { return IError(NativeError{ handle: new_native_handle() }) }
	return message.text.clone()
}

fn (_ &NativeCommand) client_id_from_proto(request &NativeProto) SessionId {
	return SessionId{request.client_id}
}

fn (_ &NativeCommand) from_proto(request &NativeProto, _conversions &ProtoConversions) NativeCommand {
	return NativeCommand{ handle: new_native_handle(), label: request.label.clone() }
}

fn (command &NativeCommand) to_proto(client SessionId, project u64, _conversions &ProtoConversions) NativeProto {
	return NativeProto{ client_id: client.value, project_id: project, label: command.label.clone() }
}

fn (_ &NativeCommand) response_to_proto(_client SessionId, message string, _conversions &ProtoConversions) NativeProtoResponse {
	return NativeProtoResponse{ text: message }
}

fn (_ &NativeCommand) response_from_proto(message NativeProtoResponse, _conversions &ProtoConversions) !string {
	return message.text
}

fn test_shared_local_command_drops_one_native_capture_after_last_clone() {
	native_created = 0
	native_released = 0
	mut owner := shared_local_command[NativeCommand, NativeArguments, NativeReply, string](NativeCommand{ handle: new_native_handle(), label: 'capture' })
	mut copy := owner.clone()
	assert owner.strong_count() == 2
	assert !owner.cacheable()
	assert NativeCommand{}.cacheable()
	assert owner.is_supported(&Capabilities{ supports_read_memory_request: true })
	assert !owner.is_supported(&Capabilities{})
	owner.drop()
	assert native_released == 0 && copy.strong_count() == 1
	assert copy.to_dap().label == 'capture'
	copy.drop()
	assert native_created == 1
	assert native_released == 1
}

fn test_shared_local_response_forwarding_consumes_native_payloads_on_success_and_error() {
	native_created = 0
	native_released = 0
	native_errors_released = 0
	mut owner := shared_local_command[NativeCommand, NativeArguments, NativeReply, string](NativeCommand{ handle: new_native_handle(), label: 'request' })
	result := owner.response_from_dap(NativeReply{ handle: new_native_handle(), text: 'result' }) or { panic(err) }
	assert result == 'result'
	assert native_created == 2
	assert native_released == 1
	owner.response_from_dap(NativeReply{ handle: new_native_handle(), text: 'ignored', fail: true }) or {
		assert err.msg() == 'module cannot be converted'
		drop_owned(err)
		assert native_created == 4 && native_released == 3 && native_errors_released == 1
		owner.drop()
		assert native_released == 4
		return
	}
	assert false
}

fn test_shared_protocol_factory_and_forwarders_keep_independent_native_owners() {
	native_created = 0
	native_released = 0
	codec := ProtoConversions(TestConversions{})
	mut owner := shared_dap_command[NativeCommand, NativeArguments, NativeReply, string, NativeProto, NativeProtoResponse](NativeCommand{ handle: new_native_handle(), label: 'first' })
	request := NativeProto{ client_id: 8, project_id: 9, label: 'second' }
	mut created := owner.from_proto(&request, &codec)
	mut cloned := owner.clone()
	assert native_created == 2 && owner.strong_count() == 2 && created.strong_count() == 1
	assert owner.client_id_from_proto(&request).value == 8
	assert created.to_dap().label == 'second'
	wire := created.to_proto(SessionId{10}, 11, &codec)
	assert wire.client_id == 10 && wire.project_id == 11 && wire.label == 'second'
	response := created.response_to_proto(SessionId{10}, 'response'.to_owned(), &codec)
	assert created.response_from_proto(response, &codec) or { panic(err) } == 'response'
	created.drop()
	assert native_released == 1
	owner.drop()
	assert native_released == 1 && cloned.to_dap().label == 'first'
	cloned.drop()
	assert native_released == 2
}

fn test_typed_trait_adapters_preserve_request_response_and_factory_types() {
	codec := ProtoConversions(TestConversions{})
	command := DapCommand[ContinueCommand, ContinueArguments, ContinueResponse, ContinueResponse, ProtoContinueRequest, ProtoContinueResponse](ContinueCommand{ args: ContinueArguments{ thread_id: 4 } })
	request := command_to_proto(&command, SessionId{7}, 8, &codec)
	assert command_client_id_from_proto(&command, &request).value == 7
	recreated := command_from_proto(&command, &request, &codec)
	assert recreated.to_dap().thread_id == 4
	response := command_response_to_proto(&command, SessionId{7}, ContinueResponse{ all_threads_continued: true }, &codec)
	assert (command_response_from_proto(&command, response, &codec) or { panic(err) }).all_threads_continued == ?bool(true)
	local := LocalDapCommand[ContinueArguments, ContinueResponse, ContinueResponse](ContinueCommand{ args: ContinueArguments{ thread_id: 6 } })
	assert local_command_to_dap(&local).thread_id == 6
	assert (local_command_response_from_dap(&local, ContinueResponse{ all_threads_continued: false }) or { panic(err) }).all_threads_continued == ?bool(false)
	assert local_command_is_supported(&Capabilities{}) && !local_command_cacheable()
}
