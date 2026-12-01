// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

pub fn thread_id_equal(a ThreadId, b ThreadId) bool { return a.value == b.value }

pub fn thread_id_compare(a ThreadId, b ThreadId) int {
	if a.value < b.value { return -1 }
	if a.value > b.value { return 1 }
	return 0
}

pub fn output_token_equal(a OutputToken, b OutputToken) bool { return a.value == b.value }

pub fn output_token_compare(a OutputToken, b OutputToken) int {
	if a.value < b.value { return -1 }
	if a.value > b.value { return 1 }
	return 0
}

pub fn output_token_default() OutputToken { return OutputToken{} }

pub fn thread_status_default() ThreadStatus { return .running }

pub fn thread_status_equal(a ThreadStatus, b ThreadStatus) bool { return a == b }

pub fn session_quirks_default() SessionQuirks { return SessionQuirks{} }

pub fn session_quirks_equal(a SessionQuirks, b SessionQuirks) bool {
	return a.compact == b.compact && a.prefer_thread_name == b.prefer_thread_name
}

pub fn thread_states_default() ThreadStates { return ThreadStates{} }

pub fn session_snapshot_default() SessionSnapshot { return SessionSnapshot{} }

pub fn stack_frame_clone(value &StackFrame) StackFrame { return value.clone() }

pub fn thread_clone(value &Thread) Thread { return value.clone() }

pub fn watcher_clone(value &Watcher) Watcher { return value.clone() }

pub fn data_breakpoint_state_clone(value &DataBreakpointState) DataBreakpointState {
	return value.clone()
}

pub fn running_mode_clone(value &RunningMode) RunningMode { return value.clone() }

pub fn completions_query_clone(value &CompletionsQuery) CompletionsQuery { return value.clone() }

fn value_equal(kind string, a string, b string, host &Host) bool {
	reply := sync_call(host, Request{ op: .value_equal, texts: [kind.clone(), a.clone(), b.clone()] })
	return reply.flags.len > 0 && reply.flags[0]
}

pub fn watcher_equal(a &Watcher, b &Watcher, host &Host) bool {
	if a.expression != b.expression || a.value != b.value || a.variables_reference != b.variables_reference || a.presentation_hint.len != b.presentation_hint.len {
		return false
	}
	if a.presentation_hint.len == 0 { return true }
	return value_equal('VariablePresentationHint', a.presentation_hint[0], b.presentation_hint[0], host)
}

pub fn data_breakpoint_state_equal(a &DataBreakpointState, b &DataBreakpointState, host &Host) bool {
	if !value_equal('DataBreakpoint', a.dap.opaque, b.dap.opaque, host) || a.is_enabled != b.is_enabled {
		return false
	}
	reply := sync_call(host, Request{ op: .data_context_equal, handles: a.context.clone(), args: Arguments{ context: b.context.clone() } })
	return reply.flags.len > 0 && reply.flags[0]
}

pub fn completions_query_equal(a &CompletionsQuery, b &CompletionsQuery) bool {
	return a.query == b.query && a.column == b.column && optional_u64_equal(a.line, b.line) && optional_u64_equal(a.frame_id, b.frame_id)
}

fn optional_u64_equal(a OptU64, b OptU64) bool {
	return a.present == b.present && (!a.present || a.value == b.value)
}

pub fn thread_id_hash(value ThreadId, hasher &Native, host &Host) {
	effect(host, Request{ op: .hash_i64, handles: [hasher.clone()], signed: [value.value] })
}

pub fn completions_query_hash(value &CompletionsQuery, hasher &Native, host &Host) {
	effect(host, Request{ op: .hash_string, handles: [hasher.clone()], texts: [value.query.clone()] })
	effect(host, Request{ op: .hash_u64, handles: [hasher.clone()], numbers: [value.column] })
	effect(host, Request{ op: .hash_option_u64, handles: [hasher.clone()], numbers: [value.line.value], flags: [value.line.present] })
	effect(host, Request{ op: .hash_option_u64, handles: [hasher.clone()], numbers: [value.frame_id.value], flags: [value.frame_id.present] })
}

pub fn state_event_clone(value &SessionEvent) SessionEvent {
	assert value.kind in [.state_running, .shutdown, .restart, .spawn_child_session]
	if value.kind == .spawn_child_session {
		return SessionEvent{ kind: value.kind, request: value.request.clone() }
	}
	return SessionEvent{ kind: value.kind }
}

pub fn state_event_equal(a &SessionEvent, b &SessionEvent, host &Host) bool {
	if a.kind != b.kind { return false }
	assert a.kind in [.state_running, .shutdown, .restart, .spawn_child_session]
	if a.kind == .spawn_child_session {
		return value_equal('StartDebuggingRequestArguments', a.request, b.request, host)
	}
	return true
}

fn debug_indent(value string, count int) string {
	return value.replace('\n', '\n' + ' '.repeat(count))
}

fn debug_struct(name string, fields []DebugField, pretty bool) string {
	mut pieces := []string{}
	for field in fields {
		if pretty {
			pieces << '    ${field.name}: ${debug_indent(field.value, 4)},'
		} else {
			pieces << '${field.name}: ${field.value}'
		}
	}
	if pretty { return '${name} {\n${pieces.join('\n')}\n}' }
	return '${name} { ${pieces.join(', ')} }'
}

fn debug_tuple(name string, values []string, pretty bool) string {
	if !pretty { return '${name}(${values.join(', ')})' }
	mut lines := []string{}
	for value in values { lines << '    ${debug_indent(value, 4)},' }
	return '${name}(\n${lines.join('\n')}\n)'
}

fn debug_list(values []string, pretty bool) string {
	if values.len == 0 { return '[]' }
	if !pretty { return '[${values.join(', ')}]' }
	mut lines := []string{}
	for value in values { lines << '    ${debug_indent(value, 4)},' }
	return '[\n${lines.join('\n')}\n]'
}

fn debug_leaf(kind string, payload Reply, host &Host, pretty bool) string {
	reply := sync_call(host, Request{ op: .debug_format, texts: [kind.clone()], replies: [payload.clone()], flags: [pretty] })
	if reply.state == .failed { panic(reply.error) }
	return reply.result.clone()
}

fn debug_string(value string, host &Host, pretty bool) string {
	return debug_leaf('String', Reply{ result: value.clone() }, host, pretty)
}

fn debug_optional_u64(value OptU64, pretty bool) string {
	if !value.present { return 'None' }
	return debug_tuple('Some', [value.value.str()], pretty)
}

pub fn thread_id_debug(value ThreadId, pretty bool) string {
	return debug_tuple('ThreadId', [value.value.str()], pretty)
}

pub fn output_token_debug(value OutputToken, pretty bool) string {
	return debug_tuple('OutputToken', [value.value.str()], pretty)
}

pub fn thread_status_debug(value ThreadStatus) string { return thread_status_label(value) }

pub fn stack_frame_debug(value &StackFrame, host &Host, pretty bool) string {
	dap := debug_leaf('dap::StackFrame', Reply{ frames: [value.dap.clone()] }, host, pretty)
	scopes_value := debug_leaf('Vec<dap::Scope>', Reply{ scopes: value.scopes.clone() }, host, pretty)
	return debug_struct('StackFrame', [DebugField{ name: 'dap', value: dap.clone() },
		DebugField{ name: 'scopes', value: scopes_value.clone() }], pretty)
}

pub fn thread_debug(value &Thread, host &Host, pretty bool) string {
	dap := debug_leaf('dap::Thread', Reply{ threads: [value.dap.clone()] }, host, pretty)
	mut frames := []string{}
	for frame in value.stack_frames { frames << stack_frame_debug(&frame, host, pretty) }
	mut error_value := 'None'
	if value.stack_frames_error.len > 0 {
		text := debug_string(value.stack_frames_error[0], host, pretty)
		error_value = debug_tuple('Some', [text.clone()], pretty)
	}
	return debug_struct('Thread', [DebugField{ name: 'dap', value: dap.clone() },
		DebugField{ name: 'stack_frames', value: debug_list(frames.clone(), pretty) },
		DebugField{ name: 'stack_frames_error', value: error_value.clone() },
		DebugField{ name: '_has_stopped', value: value.has_stopped.str() }], pretty)
}

pub fn watcher_debug(value &Watcher, host &Host, pretty bool) string {
	hint := debug_leaf('Option<VariablePresentationHint>', Reply{ presentation_hint: value.presentation_hint.clone() }, host, pretty)
	return debug_struct('Watcher', [
		DebugField{ name: 'expression', value: debug_string(value.expression, host, pretty) },
		DebugField{ name: 'value', value: debug_string(value.value, host, pretty) },
		DebugField{ name: 'variables_reference', value: value.variables_reference.str() },
		DebugField{ name: 'presentation_hint', value: hint.clone() },
	], pretty)
}

pub fn data_breakpoint_state_debug(value &DataBreakpointState, host &Host, pretty bool) string {
	dap := debug_leaf('DataBreakpoint', Reply{ result: value.dap.opaque.clone() }, host, pretty)
	context := debug_leaf('DataBreakpointContext', Reply{ handles: value.context.clone() }, host, pretty)
	return debug_struct('DataBreakpointState', [
		DebugField{ name: 'dap', value: dap.clone() },
		DebugField{ name: 'is_enabled', value: value.is_enabled.str() },
		DebugField{ name: 'context', value: context.clone() },
	], pretty)
}

pub fn session_quirks_debug(value SessionQuirks, pretty bool) string {
	return debug_struct('SessionQuirks', [
		DebugField{ name: 'compact', value: value.compact.str() },
		DebugField{ name: 'prefer_thread_name', value: value.prefer_thread_name.str() },
	], pretty)
}

pub fn completions_query_debug(value &CompletionsQuery, host &Host, pretty bool) string {
	return debug_struct('CompletionsQuery', [
		DebugField{ name: 'query', value: debug_string(value.query, host, pretty) },
		DebugField{ name: 'column', value: value.column.str() },
		DebugField{ name: 'line', value: debug_optional_u64(value.line, pretty) },
		DebugField{ name: 'frame_id', value: debug_optional_u64(value.frame_id, pretty) },
	], pretty)
}

pub fn session_event_debug(value &SessionEvent, host &Host, pretty bool) string {
	match value.kind {
		.modules { return 'Modules' }
		.loaded_sources { return 'LoadedSources' }
		.stack_trace { return 'StackTrace' }
		.variables { return 'Variables' }
		.watchers { return 'Watchers' }
		.threads { return 'Threads' }
		.invalidate_inline_value { return 'InvalidateInlineValue' }
		.capabilities_loaded { return 'CapabilitiesLoaded' }
		.data_breakpoint_info { return 'DataBreakpointInfo' }
		.console_output { return 'ConsoleOutput' }
		.historic_snapshot_selected { return 'HistoricSnapshotSelected' }
		.stopped {
			mut id := 'None'
			if value.thread_id.present {
				id = debug_tuple('Some', [thread_id_debug(ThreadId{ value: value.thread_id.value }, pretty)], pretty)
			}
			return debug_tuple('Stopped', [id.clone()], pretty)
		}
		.run_in_terminal {
			request := debug_leaf('RunInTerminalRequestArguments', Reply{ result: value.request.clone() }, host, pretty)
			sender := debug_leaf('mpsc::Sender<Result<u32>>', Reply{ handles: value.handles.clone() }, host, pretty)
			return debug_struct('RunInTerminal', [
				DebugField{ name: 'request', value: request.clone() },
				DebugField{ name: 'sender', value: sender.clone() },
			], pretty)
		}
		else { return state_event_debug(value, host, pretty) }
	}
}

pub fn state_event_debug(value &SessionEvent, host &Host, pretty bool) string {
	match value.kind {
		.state_running { return 'Running' }
		.shutdown { return 'Shutdown' }
		.restart { return 'Restart' }
		.spawn_child_session {
			request := debug_leaf('StartDebuggingRequestArguments', Reply{ result: value.request.clone() }, host, pretty)
			return debug_struct('SpawnChildSession', [DebugField{ name: 'request', value: request.clone() }], pretty)
		}
		else { panic('not a SessionStateEvent') }
	}
}

pub fn launch_browser_debug(value &LaunchBrowserParams, host &Host, pretty bool) string {
	params := json_map_value(&value.params, host) or { panic(err.msg()) }
	other := json_map_value(&value.other, host) or { panic(err.msg()) }
	p := sync_call(host, Request{ op: .debug_format, texts: ['HashMap<String,Value>'], json_values: [params.clone()], flags: [pretty] })
	o := sync_call(host, Request{ op: .debug_format, texts: ['HashMap<String,Value>'], json_values: [other.clone()], flags: [pretty] })
	return debug_struct('LaunchBrowserInCompanionParams', [
		DebugField{ name: 'server_port', value: value.server_port.str() },
		DebugField{ name: 'params', value: p.result.clone() },
		DebugField{ name: 'other', value: o.result.clone() },
	], pretty)
}

pub fn kill_browser_debug(value KillBrowserParams, pretty bool) string {
	return debug_struct('KillCompanionBrowserParams', [DebugField{ name: 'launch_id', value: value.launch_id.str() }], pretty)
}
