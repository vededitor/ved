// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

fn sandbox_permission_options(thread_label string, once_label string, always_label string) []PermissionOption {
	return [
		PermissionOption{ option_id: 'allow', name: once_label, kind: .allow_once },
		PermissionOption{ option_id: 'allow_thread', name: thread_label, kind: .allow_always },
		PermissionOption{ option_id: 'allow_always', name: always_label, kind: .allow_always },
		PermissionOption{ option_id: 'deny', name: 'Deny', kind: .reject_once },
	]
}

// Escalations offer once, the remainder of the thread, and persistent always.
// A live settings observer can satisfy an outstanding escalation without asking
// again when a sibling tool has just persisted the necessary grant.
pub fn (stream ToolCallEventStream) authorize_sandbox(mut runtime PermissionRuntime, request SandboxRequest, reason string, dependencies &PermissionDependencies) !PermissionTask {
	if stream.sandbox_request_covered_by_grants(runtime, request.clone(), dependencies)! {
		return runtime.ready_permission(PermissionTaskResult{ done: true })
	}
	state := runtime.permission_stream(stream)!
	label := if stream.is_subagent(runtime) {
		'Allow for this subagent'
	} else {
		'Allow for this thread'
	}
	options := PermissionOptions{ kind: .flat, flat: sandbox_permission_options(label, 'Allow once', 'Allow always') }
	auto_allow := auto_resolve_permission_outcome(options, true) or {
		return runtime.ready_permission(PermissionTaskResult{ done: true, failure: err.msg() })
	}
	details := PermissionAuthorizationDetails{ reason: reason, request: request.clone() }
	// Keep the command in the existing title; details describe access and reason.
	update := PermissionToolCallUpdate{ id: state.config.tool_call_id.clone(), details: details }
	operation := PermissionOperation{ kind: .sandbox, stream_id: stream.id, sandbox_request: request, options: options.clone(), auto_allow: auto_allow, settings_subscription: true }
	return stream.prompt_operation(mut runtime, operation, update, options, none, false, 'Failed to send sandbox authorization')
}

pub fn (stream ToolCallEventStream) sandbox_request_covered_by_grants(runtime &PermissionRuntime, request SandboxRequest, dependencies &PermissionDependencies) !bool {
	state := runtime.permission_stream(stream)!
	grants := runtime.grant_snapshot(state.config.grants_id)!
	return dependencies.sandbox_covered(request, grants)
}

pub fn (stream ToolCallEventStream) handle_sandbox_permission_outcome(mut runtime PermissionRuntime, outcome SelectedPermissionOutcome, request SandboxRequest, dependencies &PermissionDependencies) ! {
	assert outcome.params == none, 'unexpected params for sandbox permission'
	match outcome.option_id {
		'allow' {}
		'allow_thread' {
			state := runtime.permission_stream(stream)!
			ix := int(state.config.grants_id - 1)
			if request.unsandboxed { runtime.grants[ix].unsandboxed_granted = true }
			runtime.grants[ix].requests << request
			stream.persist_thread_grants(mut runtime)!
		}
		'allow_always' {
			stream.persist_sandbox_always_permission(mut runtime, request, dependencies)!
		}
		'deny' { return error('Permission to run tool denied by user') }
		else {
			runtime.permission_log('unexpected sandbox permission option_id: ${outcome.option_id}')
			return error('Permission to run tool denied by user')
		}
	}
}

// Enforce the union of this request, thread grants and persistent grants. Using
// the raw request would lose standing approvals on later tool calls.
pub fn (stream ToolCallEventStream) effective_sandbox_request(runtime &PermissionRuntime, request SandboxRequest, dependencies &PermissionDependencies) !SandboxRequest {
	state := runtime.permission_stream(stream)!
	grants := runtime.grant_snapshot(state.config.grants_id)!
	return dependencies.effective_sandbox(request, grants)
}

pub fn (stream ToolCallEventStream) sandbox_fallback_granted_for_thread(runtime &PermissionRuntime) bool {
	state := runtime.permission_stream(stream) or { return false }
	grants := runtime.grant_snapshot(state.config.grants_id) or { return false }
	return grants.fallback_granted
}

pub fn (stream ToolCallEventStream) unsandboxed_granted_for_thread(runtime &PermissionRuntime) bool {
	state := runtime.permission_stream(stream) or { return false }
	grants := runtime.grant_snapshot(state.config.grants_id) or { return false }
	return grants.unsandboxed_granted
}

// A model-requested escape, a creation fallback or a persistent escape disables
// host isolation, so callers may skip further per-host authorization.
pub fn (stream ToolCallEventStream) unsandboxed_access_granted(runtime &PermissionRuntime, dependencies &PermissionDependencies) !bool {
	if stream.unsandboxed_granted_for_thread(runtime) || stream.sandbox_fallback_granted_for_thread(runtime) {
		return true
	}
	return dependencies.persistent_unsandboxed()
}

// Sandbox-creation failure is an action choice: retry, run unsandboxed with one
// of three lifetimes, or deny. Retry counts remain visible on repeated attempts.
pub fn (stream ToolCallEventStream) authorize_sandbox_fallback(mut runtime PermissionRuntime, command ?string, reason string, docs_section ?string, retries uint) !PermissionTask {
	$if !linux && !windows {
		return error('sandbox creation fallback is supported only on Linux and Windows')
	}
	state := runtime.permission_stream(stream)!
	retry_label := if retries == 0 { 'Retry' } else { 'Retry (attempt ${retries})' }
	thread_label := if stream.is_subagent(runtime) {
		'Run without sandbox for this subagent'
	} else {
		'Run without sandbox for this thread'
	}
	mut choices := []PermissionOption{}
	// Retry is not an allow/deny decision. RejectAlways has no keybinding, so the
	// allow-once shortcut continues to mean Run without sandbox once.
	choices << PermissionOption{ option_id: 'retry', name: retry_label, kind: .reject_always }
	choices << sandbox_permission_options(thread_label, 'Run without sandbox once', 'Always run without sandbox')
	options := PermissionOptions{ kind: .flat, flat: choices }
	details := PermissionAuthorizationDetails{ command: command, reason: reason, docs_section: docs_section, fallback: true }
	// Preserve the actual command title instead of replacing it with a failure
	// reason; users must be able to see what would run without a sandbox.
	update := PermissionToolCallUpdate{ id: state.config.tool_call_id.clone(), details: details }
	return stream.prompt_operation(mut runtime, PermissionOperation{ kind: .sandbox_fallback, stream_id: stream.id }, update, options, none, true, 'Failed to send sandbox fallback authorization')
}

fn (stream ToolCallEventStream) handle_sandbox_fallback_outcome(mut runtime PermissionRuntime, outcome SelectedPermissionOutcome) !SandboxFallbackDecision {
	if outcome.option_id == 'retry' { return .retry }
	match outcome.option_id {
		'allow' { return .run_unsandboxed }
		'allow_thread', 'allow_always' {
			state := runtime.permission_stream(stream)!
			runtime.grants[int(state.config.grants_id - 1)].fallback_granted = true
			stream.persist_thread_grants(mut runtime)!
			if outcome.option_id == 'allow_always' {
				stream.persist_sandbox_unsandboxed_permission(mut runtime)!
			}
			return .run_unsandboxed
		}
		'deny' { return .deny }
		else {
			runtime.permission_log('unexpected sandbox fallback option_id: ${outcome.option_id}')
			return .deny
		}
	}
}
