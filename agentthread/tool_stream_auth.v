// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

fn (stream ToolCallEventStream) prompt_operation(mut runtime PermissionRuntime, operation PermissionOperation, update PermissionToolCallUpdate, options PermissionOptions, context ?ToolPermissionContext, action_choice bool, error_prefix string) !PermissionTask {
	state := runtime.permission_stream(stream)!
	task := runtime.add_permission_operation(operation)
	runtime.enqueue_permission_event(stream, PermissionEvent{ kind: .authorization, event_stream_id: state.config.event_stream_id, task_id: task.id, tool_call_id: state.config.tool_call_id.clone(), update: update, options: options, context: context, action_choice: action_choice }) or {
		message := '${error_prefix}: ${err.msg()}'
		runtime.permission_log(message.clone())
		runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: message })
	}
	return task
}

// Third-party tools support a per-tool default, never per-input patterns.
// The two dropdown granularities are always and only this time.
pub fn (stream ToolCallEventStream) authorize_third_party_tool(mut runtime PermissionRuntime, title string, tool_id string, display_name string, dependencies &PermissionDependencies) !PermissionTask {
	options := PermissionOptions{
		kind:    .dropdown
		choices: [
			permission_choice('Always for ${display_name} MCP tool', 'always_allow_mcp:${tool_id}', 'always_deny_mcp:${tool_id}', .allow_always, .reject_always, []),
			permission_choice('Only this time', 'allow', 'deny', .allow_once, .reject_once, []),
		]
	}
	// The sibling decision function requires an input vector even for MCP.
	check := PermissionCheck{ tool_name: tool_id, input_values: [''] }
	return stream.run_authorization_loop(mut runtime, title, options, none, check, dependencies)
}

// Evaluate current settings before prompting. While pending, settings changes
// re-evaluate this same predicate, propagating an always-rule chosen on a sibling
// call or in another subagent. Always-confirm operations use the separate gate.
pub fn (stream ToolCallEventStream) authorize(mut runtime PermissionRuntime, title string, permission_context &ToolPermissionContext, dependencies &PermissionDependencies) !PermissionTask {
	options := permission_context.build_permission_options(dependencies)!
	check := PermissionCheck{ tool_name: permission_context.tool_name.clone(), input_values: permission_context.input_values.clone() }
	return stream.run_authorization_loop(mut runtime, title, options, permission_context.clone(), check, dependencies)
}

// Symlink escape or sensitive-file confirmations must ignore always-rules.
pub fn (stream ToolCallEventStream) authorize_always_prompt(mut runtime PermissionRuntime, title string, permission_context &ToolPermissionContext, dependencies &PermissionDependencies) !PermissionTask {
	options := permission_context.build_permission_options(dependencies)!
	return stream.run_authorization_loop(mut runtime, title, options, permission_context.clone(), none, dependencies)
}

pub fn (stream ToolCallEventStream) run_authorization_loop(mut runtime PermissionRuntime, title string, options PermissionOptions, context ?ToolPermissionContext, check_settings ?PermissionCheck, dependencies &PermissionDependencies) !PermissionTask {
	state := runtime.permission_stream(stream)!
	// Short-circuit when current settings give a definitive answer.
	has_check := check_settings != none
	mut retained_check := ?PermissionCheck(none)
	if check := check_settings {
		retained_check = check.clone()
		decision := dependencies.decide_permission(check)!
		if decision.mode == .allow {
			return runtime.ready_permission(PermissionTaskResult{ done: true })
		}
		if decision.mode == .deny {
			return runtime.ready_permission(PermissionTaskResult{ done: true, failure: decision.reason.clone() })
		}
	}
	mut auto_allow := ?SelectedPermissionOutcome(none)
	mut auto_deny := ?SelectedPermissionOutcome(none)
	if has_check {
		auto_allow = auto_resolve_permission_outcome(options, true) or { return runtime.ready_permission(PermissionTaskResult{ done: true, failure: err.msg() }) }
		auto_deny = auto_resolve_permission_outcome(options, false) or { return runtime.ready_permission(PermissionTaskResult{ done: true, failure: err.msg() }) }
	}
	operation := PermissionOperation{ kind: .tool, stream_id: stream.id, options: options.clone(), check: retained_check, auto_allow: auto_allow, auto_deny: auto_deny, settings_subscription: has_check }
	return stream.prompt_operation(mut runtime, operation, PermissionToolCallUpdate{ id: state.config.tool_call_id.clone(), title: title }, options, context, false, 'Failed to send tool call authorization')
}

// A decision is an action choice, not an interpreted permission. Preserve the
// chosen option ID so callers can distinguish Save, Discard and other actions.
pub fn (stream ToolCallEventStream) prompt_for_decision(mut runtime PermissionRuntime, title ?string, message ?string, options []PermissionOption) !PermissionTask {
	state := runtime.permission_stream(stream)!
	mut update := PermissionToolCallUpdate{ id: state.config.tool_call_id.clone(), title: permission_clone_string(title) }
	if content := message { update.content = [content.clone()] }
	choices := PermissionOptions{ kind: .flat, flat: options }
	return stream.prompt_operation(mut runtime, PermissionOperation{ kind: .decision, stream_id: stream.id }, update, choices, none, true, 'Failed to send tool call decision prompt')
}

// Form schemas and accept/decline/cancel responses are transported losslessly.
// The connection layer attaches the session scope, just as it does in Rust.
pub fn (stream ToolCallEventStream) request_elicitation(mut runtime PermissionRuntime, message string, schema_json string) !PermissionTask {
	state := runtime.permission_stream(stream)!
	task := runtime.add_permission_operation(PermissionOperation{ kind: .elicitation, stream_id: stream.id })
	runtime.enqueue_permission_event(stream, PermissionEvent{ kind: .elicitation, event_stream_id: state.config.event_stream_id, task_id: task.id, tool_call_id: state.config.tool_call_id.clone(), message: message, schema_json: schema_json }) or {
		failure_message := 'Failed to send elicitation request: ${err.msg()}'
		runtime.permission_log(failure_message.clone())
		runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: failure_message })
	}
	return task
}
