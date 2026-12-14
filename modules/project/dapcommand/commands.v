// SPDX-License-Identifier: GPL-3.0-or-later
module dapcommand

pub fn (_ &StepCommand) from_proto(request ProtoNextRequest) StepCommand {
	return StepCommand{
		thread_id:     request.thread_id
		single_thread: request.single_thread
		granularity:   if value := request.granularity {
			?SteppingGranularity(match value {
				1 { .line }
				2 { .instruction }
				else { .statement }
			})
		} else {
			?SteppingGranularity(none)
		}
	}
}

pub fn (_ &NextCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &NextCommand) cacheable() bool {
	return false
}

pub fn (command &NextCommand) to_dap() NextArguments {
	return NextArguments{ thread_id: command.inner.thread_id, single_thread: command.inner.single_thread, granularity: command.inner.granularity }
}

pub fn (_ &NextCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &NextCommand) client_id_from_proto(request &ProtoNextRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &NextCommand) from_proto(request &ProtoNextRequest, conversions &ProtoConversions) NextCommand {
	return NextCommand{ inner: StepCommand{}.from_proto(ProtoNextRequest{ project_id: request.project_id, client_id: request.client_id, thread_id: request.thread_id, single_thread: request.single_thread, granularity: request.granularity }) }
}

pub fn (command &NextCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoNextRequest {
	return ProtoNextRequest{
		project_id:    project
		client_id:     client.value
		thread_id:     command.inner.thread_id
		single_thread: command.inner.single_thread
		granularity:   if value := command.inner.granularity {
			?i32(i32(value))
		} else {
			?i32(none)
		}
	}
}

pub fn (_ &NextCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &NextCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &StepInCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &StepInCommand) cacheable() bool {
	return false
}

pub fn (command &StepInCommand) to_dap() StepInArguments {
	return StepInArguments{ thread_id: command.inner.thread_id, single_thread: command.inner.single_thread, granularity: command.inner.granularity, target_id: none }
}

pub fn (_ &StepInCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &StepInCommand) client_id_from_proto(request &ProtoStepInRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &StepInCommand) from_proto(request &ProtoStepInRequest, conversions &ProtoConversions) StepInCommand {
	return StepInCommand{ inner: StepCommand{}.from_proto(ProtoNextRequest{ project_id: request.project_id, client_id: request.client_id, thread_id: request.thread_id, single_thread: request.single_thread, granularity: request.granularity }) }
}

pub fn (command &StepInCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoStepInRequest {
	return ProtoStepInRequest{
		project_id:    project
		client_id:     client.value
		thread_id:     command.inner.thread_id
		single_thread: command.inner.single_thread
		granularity:   if value := command.inner.granularity {
			?i32(i32(value))
		} else {
			?i32(none)
		}
		target_id:     none
	}
}

pub fn (_ &StepInCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &StepInCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &StepOutCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &StepOutCommand) cacheable() bool {
	return false
}

pub fn (command &StepOutCommand) to_dap() StepOutArguments {
	return StepOutArguments{ thread_id: command.inner.thread_id, single_thread: command.inner.single_thread, granularity: command.inner.granularity }
}

pub fn (_ &StepOutCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &StepOutCommand) client_id_from_proto(request &ProtoStepOutRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &StepOutCommand) from_proto(request &ProtoStepOutRequest, conversions &ProtoConversions) StepOutCommand {
	return StepOutCommand{ inner: StepCommand{}.from_proto(ProtoNextRequest{ project_id: request.project_id, client_id: request.client_id, thread_id: request.thread_id, single_thread: request.single_thread, granularity: request.granularity }) }
}

pub fn (command &StepOutCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoStepOutRequest {
	return ProtoStepOutRequest{
		project_id:    project
		client_id:     client.value
		thread_id:     command.inner.thread_id
		single_thread: command.inner.single_thread
		granularity:   if value := command.inner.granularity {
			?i32(i32(value))
		} else {
			?i32(none)
		}
	}
}

pub fn (_ &StepOutCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &StepOutCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &StepBackCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_step_back or { false }
}

pub fn (_ &StepBackCommand) cacheable() bool {
	return false
}

pub fn (command &StepBackCommand) to_dap() StepBackArguments {
	return StepBackArguments{ thread_id: command.inner.thread_id, single_thread: command.inner.single_thread, granularity: command.inner.granularity }
}

pub fn (_ &StepBackCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &StepBackCommand) client_id_from_proto(request &ProtoStepBackRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &StepBackCommand) from_proto(request &ProtoStepBackRequest, conversions &ProtoConversions) StepBackCommand {
	return StepBackCommand{ inner: StepCommand{}.from_proto(ProtoNextRequest{ project_id: request.project_id, client_id: request.client_id, thread_id: request.thread_id, single_thread: request.single_thread, granularity: request.granularity }) }
}

pub fn (command &StepBackCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoStepBackRequest {
	return ProtoStepBackRequest{
		project_id:    project
		client_id:     client.value
		thread_id:     command.inner.thread_id
		single_thread: command.inner.single_thread
		granularity:   if value := command.inner.granularity {
			?i32(i32(value))
		} else {
			?i32(none)
		}
	}
}

pub fn (_ &StepBackCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &StepBackCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &ContinueCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &ContinueCommand) cacheable() bool {
	return false
}

pub fn (command &ContinueCommand) to_dap() ContinueArguments {
	return command.args.clone()
}

pub fn (_ &ContinueCommand) response_from_dap(message ContinueResponse) !ContinueResponse {
	return message
}

pub fn (_ &ContinueCommand) client_id_from_proto(request &ProtoContinueRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &ContinueCommand) from_proto(request &ProtoContinueRequest, conversions &ProtoConversions) ContinueCommand {
	return ContinueCommand{ args: ContinueArguments{ thread_id: request.thread_id, single_thread: request.single_thread } }
}

pub fn (command &ContinueCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoContinueRequest {
	return ProtoContinueRequest{ project_id: project, client_id: client.value, thread_id: command.args.thread_id, single_thread: command.args.single_thread }
}

pub fn (_ &ContinueCommand) response_to_proto(client SessionId, message ContinueResponse, conversions &ProtoConversions) ProtoContinueResponse {
	return ProtoContinueResponse{ client_id: client.value, all_threads_continued: message.all_threads_continued }
}

pub fn (_ &ContinueCommand) response_from_proto(message ProtoContinueResponse, conversions &ProtoConversions) !ContinueResponse {
	return ContinueResponse{ all_threads_continued: message.all_threads_continued }
}

pub fn (_ &PauseCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &PauseCommand) cacheable() bool {
	return false
}

pub fn (command &PauseCommand) to_dap() PauseArguments {
	return PauseArguments{ thread_id: command.thread_id }
}

pub fn (_ &PauseCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &PauseCommand) client_id_from_proto(request &ProtoPauseRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &PauseCommand) from_proto(request &ProtoPauseRequest, conversions &ProtoConversions) PauseCommand {
	return PauseCommand{ thread_id: request.thread_id }
}

pub fn (command &PauseCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoPauseRequest {
	return ProtoPauseRequest{ project_id: project, client_id: client.value, thread_id: command.thread_id }
}

pub fn (_ &PauseCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &PauseCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &DisconnectCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &DisconnectCommand) cacheable() bool {
	return false
}

pub fn (command &DisconnectCommand) to_dap() DisconnectArguments {
	return DisconnectArguments{ restart: command.restart, terminate_debuggee: command.terminate_debuggee, suspend_debuggee: command.suspend_debuggee }
}

pub fn (_ &DisconnectCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &DisconnectCommand) client_id_from_proto(request &ProtoDisconnectRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &DisconnectCommand) from_proto(request &ProtoDisconnectRequest, conversions &ProtoConversions) DisconnectCommand {
	return DisconnectCommand{ restart: request.restart, terminate_debuggee: request.terminate_debuggee, suspend_debuggee: request.suspend_debuggee }
}

pub fn (command &DisconnectCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoDisconnectRequest {
	return ProtoDisconnectRequest{ project_id: project, client_id: client.value, restart: command.restart, terminate_debuggee: command.terminate_debuggee, suspend_debuggee: command.suspend_debuggee }
}

pub fn (_ &DisconnectCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &DisconnectCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &TerminateCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_terminate_request or { false }
}

pub fn (_ &TerminateCommand) cacheable() bool {
	return false
}

pub fn (command &TerminateCommand) to_dap() TerminateArguments {
	return TerminateArguments{ restart: command.restart }
}

pub fn (_ &TerminateCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &TerminateCommand) client_id_from_proto(request &ProtoTerminateRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &TerminateCommand) from_proto(request &ProtoTerminateRequest, conversions &ProtoConversions) TerminateCommand {
	return TerminateCommand{ restart: request.restart }
}

pub fn (command &TerminateCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoTerminateRequest {
	return ProtoTerminateRequest{ project_id: project, client_id: client.value, restart: command.restart }
}

pub fn (_ &TerminateCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &TerminateCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &RestartStackFrameCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_restart_frame or { false }
}

pub fn (_ &RestartStackFrameCommand) cacheable() bool {
	return false
}

pub fn (command &RestartStackFrameCommand) to_dap() RestartFrameArguments {
	return RestartFrameArguments{ frame_id: command.stack_frame_id }
}

pub fn (_ &RestartStackFrameCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &RestartStackFrameCommand) client_id_from_proto(request &ProtoRestartStackFrameRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &RestartStackFrameCommand) from_proto(request &ProtoRestartStackFrameRequest, conversions &ProtoConversions) RestartStackFrameCommand {
	return RestartStackFrameCommand{ stack_frame_id: request.stack_frame_id }
}

pub fn (command &RestartStackFrameCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoRestartStackFrameRequest {
	return ProtoRestartStackFrameRequest{ project_id: project, client_id: client.value, stack_frame_id: command.stack_frame_id }
}

pub fn (_ &RestartStackFrameCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &RestartStackFrameCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &TerminateThreadsCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_terminate_threads_request or { false }
}

pub fn (_ &TerminateThreadsCommand) cacheable() bool {
	return false
}

pub fn (command &TerminateThreadsCommand) to_dap() TerminateThreadsArguments {
	return TerminateThreadsArguments{ thread_ids: command.thread_ids }
}

pub fn (_ &TerminateThreadsCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &TerminateThreadsCommand) client_id_from_proto(request &ProtoTerminateThreadsRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &TerminateThreadsCommand) from_proto(request &ProtoTerminateThreadsRequest, conversions &ProtoConversions) TerminateThreadsCommand {
	return TerminateThreadsCommand{
		thread_ids: if request.thread_ids.len == 0 {
			?[]i64(none)
		} else {
			?[]i64(request.thread_ids.clone())
		}
	}
}

pub fn (command &TerminateThreadsCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoTerminateThreadsRequest {
	owned := TerminateThreadsArguments{ thread_ids: command.thread_ids }
	return ProtoTerminateThreadsRequest{ project_id: project, client_id: client.value, thread_ids: owned.thread_ids or { []i64{} } }
}

pub fn (_ &TerminateThreadsCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &TerminateThreadsCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &RestartCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_restart_request or { false }
}

pub fn (_ &RestartCommand) cacheable() bool {
	return false
}

pub fn (command &RestartCommand) to_dap() RestartArguments {
	return RestartArguments{ raw: command.raw.clone() }
}

pub fn (_ &RestartCommand) response_from_dap(message Unit) !Unit {
	return Unit{}
}

pub fn (_ &RestartCommand) client_id_from_proto(request &ProtoRestartRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &RestartCommand) from_proto(request &ProtoRestartRequest, conversions &ProtoConversions) RestartCommand {
	text := request.raw_args.bytestr()
	raw := json_value(&text) or {
		log_owned_error(err)
		JsonValue{}
	}
	return RestartCommand{ raw: raw }
}

pub fn (command &RestartCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoRestartRequest {
	return ProtoRestartRequest{ project_id: project, client_id: client.value, raw_args: command.raw.text.bytes() }
}

pub fn (_ &RestartCommand) response_to_proto(client SessionId, message Unit, conversions &ProtoConversions) Unit {
	return Unit{}
}

pub fn (_ &RestartCommand) response_from_proto(message Unit, conversions &ProtoConversions) !Unit {
	return Unit{}
}

pub fn (_ &VariablesCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &VariablesCommand) cacheable() bool {
	return true
}

pub fn (command &VariablesCommand) to_dap() VariablesArguments {
	return VariablesArguments{ variables_reference: command.variables_reference, filter: command.filter, start: command.start, count: command.count, format: command.format }
}

pub fn (_ &VariablesCommand) response_from_dap(message VariablesResponse) ![]Variable {
	return message.variables
}

pub fn (_ &VariablesCommand) client_id_from_proto(request &ProtoVariablesRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &VariablesCommand) from_proto(request &ProtoVariablesRequest, conversions &ProtoConversions) VariablesCommand {
	return VariablesCommand{ variables_reference: request.variables_reference, start: request.start, count: request.count, filter: none, format: none }
}

pub fn (command &VariablesCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoVariablesRequest {
	return ProtoVariablesRequest{ project_id: project, client_id: client.value, variables_reference: command.variables_reference, start: command.start, count: command.count, filter: none, format: none }
}

pub fn (_ &VariablesCommand) response_to_proto(client SessionId, message []Variable, conversions &ProtoConversions) ProtoVariablesResponse {
	return ProtoVariablesResponse{ client_id: client.value, variables: variables_to_proto(message, conversions) }
}

pub fn (_ &VariablesCommand) response_from_proto(message ProtoVariablesResponse, conversions &ProtoConversions) ![]Variable {
	return variables_from_proto(message.variables, conversions)
}

pub fn (_ &SetVariableValueCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_set_variable or { false }
}

pub fn (_ &SetVariableValueCommand) cacheable() bool {
	return false
}

pub fn (command &SetVariableValueCommand) to_dap() SetVariableArguments {
	return SetVariableArguments{ format: none, name: command.name.clone(), value: command.value.clone(), variables_reference: command.variables_reference }
}

pub fn (_ &SetVariableValueCommand) response_from_dap(message SetVariableResponse) !SetVariableResponse {
	return message
}

pub fn (_ &SetVariableValueCommand) client_id_from_proto(request &ProtoSetVariableRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &SetVariableValueCommand) from_proto(request &ProtoSetVariableRequest, conversions &ProtoConversions) SetVariableValueCommand {
	return SetVariableValueCommand{ name: request.name.clone(), value: request.value.clone(), variables_reference: request.variables_reference }
}

pub fn (command &SetVariableValueCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoSetVariableRequest {
	return ProtoSetVariableRequest{ project_id: project, client_id: client.value, name: command.name.clone(), value: command.value.clone(), variables_reference: command.variables_reference }
}

pub fn (_ &SetVariableValueCommand) response_to_proto(client SessionId, message SetVariableResponse, conversions &ProtoConversions) ProtoSetVariableResponse {
	return ProtoSetVariableResponse{ client_id: client.value, value: message.value, variable_type: message.type_name, named_variables: message.named_variables, variables_reference: message.variables_reference, indexed_variables: message.indexed_variables, memory_reference: message.memory_reference }
}

pub fn (_ &SetVariableValueCommand) response_from_proto(message ProtoSetVariableResponse, conversions &ProtoConversions) !SetVariableResponse {
	return SetVariableResponse{
		value:                    message.value
		type_name:                message.variable_type
		variables_reference:      message.variables_reference
		named_variables:          message.named_variables
		indexed_variables:        message.indexed_variables
		memory_reference:         message.memory_reference
		value_location_reference: none // TODO
	}
}

pub fn (_ &ModulesCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_modules_request or { false }
}

pub fn (_ &ModulesCommand) cacheable() bool {
	return true
}

pub fn (command &ModulesCommand) to_dap() ModulesArguments {
	return ModulesArguments{ start_module: none, module_count: none }
}

pub fn (_ &ModulesCommand) response_from_dap(message ModulesResponse) ![]DebugModule {
	return message.modules
}

pub fn (_ &ModulesCommand) client_id_from_proto(request &ProtoModulesRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &ModulesCommand) from_proto(request &ProtoModulesRequest, conversions &ProtoConversions) ModulesCommand {
	return ModulesCommand{}
}

pub fn (command &ModulesCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoModulesRequest {
	return ProtoModulesRequest{ project_id: project, client_id: client.value }
}

pub fn (_ &ModulesCommand) response_to_proto(client SessionId, message []DebugModule, conversions &ProtoConversions) ProtoModulesResponse {
	return ProtoModulesResponse{ client_id: client.value, modules: modules_to_proto(message, conversions) }
}

pub fn (_ &ModulesCommand) response_from_proto(message ProtoModulesResponse, conversions &ProtoConversions) ![]DebugModule {
	return modules_from_proto(message.modules, conversions)
}

pub fn (_ &LoadedSourcesCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_loaded_sources_request or { false }
}

pub fn (_ &LoadedSourcesCommand) cacheable() bool {
	return true
}

pub fn (command &LoadedSourcesCommand) to_dap() LoadedSourcesArguments {
	return LoadedSourcesArguments{}
}

pub fn (_ &LoadedSourcesCommand) response_from_dap(message LoadedSourcesResponse) ![]Source {
	return message.sources
}

pub fn (_ &LoadedSourcesCommand) client_id_from_proto(request &ProtoLoadedSourcesRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &LoadedSourcesCommand) from_proto(request &ProtoLoadedSourcesRequest, conversions &ProtoConversions) LoadedSourcesCommand {
	return LoadedSourcesCommand{}
}

pub fn (command &LoadedSourcesCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoLoadedSourcesRequest {
	return ProtoLoadedSourcesRequest{ project_id: project, client_id: client.value }
}

pub fn (_ &LoadedSourcesCommand) response_to_proto(client SessionId, message []Source, conversions &ProtoConversions) ProtoLoadedSourcesResponse {
	return ProtoLoadedSourcesResponse{ client_id: client.value, sources: sources_to_proto(message, conversions) }
}

pub fn (_ &LoadedSourcesCommand) response_from_proto(message ProtoLoadedSourcesResponse, conversions &ProtoConversions) ![]Source {
	return sources_from_proto(message.sources, conversions)
}

pub fn (_ &StackTraceCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &StackTraceCommand) cacheable() bool {
	return true
}

pub fn (command &StackTraceCommand) to_dap() StackTraceArguments {
	return StackTraceArguments{ thread_id: command.thread_id, start_frame: command.start_frame, levels: command.levels, format: none }
}

pub fn (_ &StackTraceCommand) response_from_dap(message StackTraceResponse) ![]StackFrame {
	return message.stack_frames
}

pub fn (_ &StackTraceCommand) client_id_from_proto(request &ProtoStackTraceRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &StackTraceCommand) from_proto(request &ProtoStackTraceRequest, conversions &ProtoConversions) StackTraceCommand {
	return StackTraceCommand{ thread_id: request.thread_id, start_frame: request.start_frame, levels: request.stack_trace_levels }
}

pub fn (command &StackTraceCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoStackTraceRequest {
	return ProtoStackTraceRequest{ project_id: project, client_id: client.value, thread_id: command.thread_id, start_frame: command.start_frame, stack_trace_levels: command.levels }
}

pub fn (_ &StackTraceCommand) response_to_proto(client SessionId, message []StackFrame, conversions &ProtoConversions) ProtoStackTraceResponse {
	return ProtoStackTraceResponse{ frames: frames_to_proto(message, conversions) }
}

pub fn (_ &StackTraceCommand) response_from_proto(message ProtoStackTraceResponse, conversions &ProtoConversions) ![]StackFrame {
	return frames_from_proto(message.frames, conversions)
}

pub fn (_ &ScopesCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &ScopesCommand) cacheable() bool {
	return true
}

pub fn (command &ScopesCommand) to_dap() ScopesArguments {
	return ScopesArguments{ frame_id: command.stack_frame_id }
}

pub fn (_ &ScopesCommand) response_from_dap(message ScopesResponse) ![]Scope {
	return message.scopes
}

pub fn (_ &ScopesCommand) client_id_from_proto(request &ProtoScopesRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &ScopesCommand) from_proto(request &ProtoScopesRequest, conversions &ProtoConversions) ScopesCommand {
	return ScopesCommand{ stack_frame_id: request.stack_frame_id }
}

pub fn (command &ScopesCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoScopesRequest {
	return ProtoScopesRequest{ project_id: project, client_id: client.value, stack_frame_id: command.stack_frame_id }
}

pub fn (_ &ScopesCommand) response_to_proto(client SessionId, message []Scope, conversions &ProtoConversions) ProtoScopesResponse {
	return ProtoScopesResponse{ scopes: scopes_to_proto(message, conversions) }
}

pub fn (_ &ScopesCommand) response_from_proto(message ProtoScopesResponse, conversions &ProtoConversions) ![]Scope {
	return scopes_from_proto(message.scopes, conversions)
}

pub fn (_ &ThreadsCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &ThreadsCommand) cacheable() bool {
	return true
}

pub fn (command &ThreadsCommand) to_dap() ThreadsArguments {
	return ThreadsArguments{}
}

pub fn (_ &ThreadsCommand) response_from_dap(message ThreadsResponse) ![]DebugThread {
	return message.threads
}

pub fn (_ &ThreadsCommand) client_id_from_proto(request &ProtoThreadsRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &ThreadsCommand) from_proto(request &ProtoThreadsRequest, conversions &ProtoConversions) ThreadsCommand {
	return ThreadsCommand{}
}

pub fn (command &ThreadsCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoThreadsRequest {
	return ProtoThreadsRequest{ project_id: project, client_id: client.value }
}

pub fn (_ &ThreadsCommand) response_to_proto(client SessionId, message []DebugThread, conversions &ProtoConversions) ProtoThreadsResponse {
	return ProtoThreadsResponse{ threads: threads_to_proto(message, conversions) }
}

pub fn (_ &ThreadsCommand) response_from_proto(message ProtoThreadsResponse, conversions &ProtoConversions) ![]DebugThread {
	return threads_from_proto(message.threads, conversions)
}

pub fn (_ &CompletionsQuery) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_completions_request or { false }
}

pub fn (_ &CompletionsQuery) cacheable() bool {
	return true
}

pub fn (command &CompletionsQuery) to_dap() CompletionsArguments {
	return CompletionsArguments{ text: command.query.clone(), frame_id: command.frame_id, column: command.column, line: none }
}

pub fn (_ &CompletionsQuery) response_from_dap(message CompletionsResponse) !CompletionsResponse {
	return message
}

pub fn (_ &CompletionsQuery) client_id_from_proto(request &ProtoCompletionRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &CompletionsQuery) from_proto(request &ProtoCompletionRequest, conversions &ProtoConversions) CompletionsQuery {
	return CompletionsQuery{ query: request.query.clone(), frame_id: request.frame_id, column: request.column, line: request.line }
}

pub fn (command &CompletionsQuery) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoCompletionRequest {
	return ProtoCompletionRequest{ project_id: project, client_id: client.value, query: command.query.clone(), frame_id: command.frame_id, column: command.column, line: command.line }
}

pub fn (_ &CompletionsQuery) response_to_proto(client SessionId, message CompletionsResponse, conversions &ProtoConversions) ProtoCompletionResponse {
	return ProtoCompletionResponse{ client_id: client.value, completions: completions_to_proto(message.targets, conversions) }
}

pub fn (_ &CompletionsQuery) response_from_proto(message ProtoCompletionResponse, conversions &ProtoConversions) !CompletionsResponse {
	return CompletionsResponse{ targets: completions_from_proto(message.completions, conversions) }
}

pub fn (_ &EvaluateCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &EvaluateCommand) cacheable() bool {
	return false
}

pub fn (command &EvaluateCommand) to_dap() EvaluateArguments {
	return EvaluateArguments{ expression: command.expression.clone(), frame_id: command.frame_id, context: command.context, source: command.source, line: none, column: none, format: none }
}

pub fn (_ &EvaluateCommand) response_from_dap(message EvaluateResponse) !EvaluateResponse {
	return message
}

pub fn (_ &EvaluateCommand) client_id_from_proto(request &ProtoEvaluateRequest) SessionId {
	return SessionId{ value: request.client_id }
}

pub fn (_ &EvaluateCommand) from_proto(request &ProtoEvaluateRequest, conversions &ProtoConversions) EvaluateCommand {
	return EvaluateCommand{ expression: request.expression.clone(), frame_id: request.frame_id, context: conversions.evaluate_context_from_request(request), source: none }
}

pub fn (command &EvaluateCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoEvaluateRequest {
	return ProtoEvaluateRequest{ project_id: project, client_id: client.value, expression: command.expression.clone(), frame_id: command.frame_id, context: context_to_proto(command.context, conversions) }
}

pub fn (_ &EvaluateCommand) response_to_proto(client SessionId, message EvaluateResponse, conversions &ProtoConversions) ProtoEvaluateResponse {
	return ProtoEvaluateResponse{ result: message.result, evaluate_type: message.type_name, variable_reference: message.variables_reference, named_variables: message.named_variables, indexed_variables: message.indexed_variables, memory_reference: message.memory_reference }
}

pub fn (_ &EvaluateCommand) response_from_proto(message ProtoEvaluateResponse, conversions &ProtoConversions) !EvaluateResponse {
	return EvaluateResponse{
		result:                   message.result.clone()
		type_name:                message.evaluate_type
		presentation_hint:        none
		variables_reference:      message.variable_reference
		named_variables:          message.named_variables
		indexed_variables:        message.indexed_variables
		memory_reference:         message.memory_reference
		value_location_reference: none // Source marker: //TODO
	}
}

pub fn (_ &Initialize) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &Initialize) cacheable() bool {
	return false
}

pub fn (command &Initialize) to_dap() InitializeArguments {
	return dap_client_capabilities(command.adapter_id.clone())
}

pub fn (_ &Initialize) response_from_dap(message Capabilities) !Capabilities {
	return message
}

pub fn (_ &ConfigurationDone) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_configuration_done_request or { false }
}

pub fn (_ &ConfigurationDone) cacheable() bool {
	return false
}

pub fn (command &ConfigurationDone) to_dap() ConfigurationDoneArguments {
	return ConfigurationDoneArguments{}
}

pub fn (_ &ConfigurationDone) response_from_dap(message Unit) !Unit {
	return message
}

pub fn (_ &Launch) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &Launch) cacheable() bool {
	return false
}

pub fn (command &Launch) to_dap() LaunchArguments {
	return LaunchArguments{ raw: command.raw.clone() }
}

pub fn (_ &Launch) response_from_dap(message Unit) !Unit {
	return message
}

pub fn (_ &Attach) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &Attach) cacheable() bool {
	return false
}

pub fn (command &Attach) to_dap() AttachArguments {
	return AttachArguments{ raw: command.raw.clone() }
}

pub fn (_ &Attach) response_from_dap(message Unit) !Unit {
	return message
}

pub fn (_ &SetBreakpoints) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &SetBreakpoints) cacheable() bool {
	return false
}

pub fn (command &SetBreakpoints) to_dap() SetBreakpointsArguments {
	return SetBreakpointsArguments{ source: command.source.clone(), breakpoints: command.breakpoints.clone(), source_modified: command.source_modified, lines: none }
}

pub fn (_ &SetBreakpoints) response_from_dap(message BreakpointsResponse) ![]Breakpoint {
	return message.breakpoints
}

pub fn (_ &SetDataBreakpointsCommand) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_data_breakpoints or { false }
}

pub fn (_ &SetDataBreakpointsCommand) cacheable() bool {
	return false
}

pub fn (command &SetDataBreakpointsCommand) to_dap() SetDataBreakpointsArguments {
	return SetDataBreakpointsArguments{ breakpoints: command.breakpoints.clone() }
}

pub fn (_ &SetDataBreakpointsCommand) response_from_dap(message BreakpointsResponse) ![]Breakpoint {
	return message.breakpoints
}

pub fn (_ &LocationsCommand) is_supported(capabilities &Capabilities) bool {
	return local_command_is_supported(capabilities)
}

pub fn (_ &LocationsCommand) cacheable() bool {
	return true
}

pub fn (command &LocationsCommand) to_dap() LocationsArguments {
	return LocationsArguments{ location_reference: command.reference }
}

pub fn (_ &LocationsCommand) response_from_dap(message LocationsResponse) !LocationsResponse {
	return message
}

pub fn (_ &LocationsCommand) client_id_from_proto(request &ProtoLocationsRequest) SessionId {
	return SessionId{ value: request.session_id }
}

pub fn (_ &LocationsCommand) from_proto(request &ProtoLocationsRequest, conversions &ProtoConversions) LocationsCommand {
	return LocationsCommand{ reference: request.location_reference }
}

pub fn (command &LocationsCommand) to_proto(client SessionId, project u64, conversions &ProtoConversions) ProtoLocationsRequest {
	return ProtoLocationsRequest{ project_id: project, session_id: client.value, location_reference: command.reference }
}

pub fn (_ &LocationsCommand) response_to_proto(client SessionId, message LocationsResponse, conversions &ProtoConversions) ProtoLocationsResponse {
	return ProtoLocationsResponse{ source: conversions.source_to_proto(message.source), line: message.line, column: message.column, end_line: message.end_line, end_column: message.end_column }
}

pub fn (_ &LocationsCommand) response_from_proto(message ProtoLocationsResponse, conversions &ProtoConversions) !LocationsResponse {
	source := message.source or { return error('Missing `source` field in Locations proto') }
	return LocationsResponse{ source: conversions.source_from_proto(source), line: message.line, column: message.column, end_line: message.end_line, end_column: message.end_column }
}

pub fn (_ &WriteMemoryArguments) is_supported(capabilities &Capabilities) bool {
	return capabilities.supports_write_memory_request or { false }
}

pub fn (_ &WriteMemoryArguments) cacheable() bool {
	return false
}

pub fn (command &WriteMemoryArguments) to_dap() WriteMemoryArguments {
	return command.clone()
}

pub fn (_ &WriteMemoryArguments) response_from_dap(message WriteMemoryResponse) !WriteMemoryResponse {
	return message
}
