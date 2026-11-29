// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// This is the canonical owner. Rust Rc/RefCell clones are represented by IDs
// into these cells; an owned snapshot is never used as the live shared cell.
pub struct AcpConnection implements Owned {
pub mut:
	id                        string
	telemetry_id_value        string
	agent_version_value       ?string
	rpc                       RpcRuntime
	capabilities              AgentCapabilities
	accepts_subagent_updates  bool
	acp_beta                  bool
	defaults                  AcpConnectionDefaults
	sessions                  map[string]AcpSession
	pending_sessions          map[string]PendingAcpSession
	threads                   map[u64]ThreadState
	next_thread_id            u64
	next_action_log_id        u64
	next_release_subscription u64
	mode_cells                map[u64]SessionModeState
	config_cells              map[u64]ConfigOptions
	next_mode_cell            u64
	next_config_cell          u64
	config_operations         map[u64]ConfigOperation
	default_operations        map[u64]DefaultConfigOperation
	session_list_updates      []SessionListUpdate
	list_operations           map[u64]SessionListOperation
	project_mcp               map[u64][]McpConfiguration
	session_list_available    bool
	next_session_operation    u64
	session_operations        map[u64]SessionOperation
	next_session_task         u64
	session_tasks             map[u64]SessionTaskRecord
	logs                      []string
	handlers                  HandlerRuntime
	auth_methods_value        []json2.Any
	auth_status_enabled       bool
	auth_status_value         ?json2.Any
	auth_status_revision      u64
	auth_request              ?u64
	elicitation_store_id      u64
	debug_messages            []DebugMessage
	root_operations           map[u64]RootOperation
	runtime_handle            RuntimeHandle
	child_handle              ?ChildHandle
	stderr_handle             u64
	wait_handle               u64
	settings_subscription     u64
	root_adapter              RootAdapter
	load_error_events         []ThreadLoadError
	connection_lost_events    []u64
}

pub struct SessionReplay {
pub mut:
	finished bool
}

pub struct AcpSession implements IClone {
pub mut:
	thread_id            u64
	subagent_root        ?string
	replay               ?SessionReplay
	suppress_abort_err   bool
	mode_id              ?u64
	config_id            ?u64
	default_config_task  ?u64
	release_subscription u64
}

pub struct PendingAcpSession {
pub mut:
	thread_id    u64
	operation_id u64
}

// The live thread_state belongs to the external ACP-thread_state module. The identity,
// strong leases and constructor inputs below preserve Entity/WeakEntity
// lifetime without copying the canonical thread_state into every continuation.
pub struct ThreadState implements IClone {
pub mut:
	id                  u64
	session_id          string
	project_id          u64
	work_dirs           []string
	parent_session_id   ?string
	title               ?string
	strong_refs         int
	alive               bool = true
	connection_lost     bool
	action_log_id       u64
	prompt_capabilities json2.Any = json2.null
}

pub struct SessionTask implements Owned {
pub:
	id u64
}

pub enum SessionTaskStatus {
	pending
	ready
	failed
	abandoned
}

pub struct SessionTaskResult implements IClone {
pub:
	status      SessionTaskStatus
	thread_id   ?u64
	failure     ?string
	rpc_failure ?RpcFailure
}

pub struct SessionTaskRecord implements IClone {
pub mut:
	id             u64
	operation_id   u64
	thread_id      ?u64
	status         SessionTaskStatus
	failure        ?string
	rpc_failure    ?RpcFailure
	holding_thread bool
}

pub enum SessionOperationKind {
	new_session
	load
	resume
	close
}

pub enum SessionOperationPhase {
	waiting_previous
	prepare
	waiting_reply
	waiting_failure_drain
	waiting_close_reply
	waiting_close_drain
	done
}

pub struct SessionOperation implements IClone {
pub mut:
	id                     u64
	kind                   SessionOperationKind
	phase                  SessionOperationPhase
	session_id             string
	thread_id              u64
	project_id             u64
	work_dirs              []string
	title                  ?string
	mcp_servers            []json2.Any
	replays_history        bool
	initial_config_options bool
	previous_operation     u64
	request_id             u64
	close_request_id       u64
	drain_id               u64
	failure                ?string
	rpc_failure            ?RpcFailure
	caller_ids             []u64
	config_applied         bool
}

pub fn (state &ThreadState) clone() ThreadState {
	return ThreadState{
		id:                  state.id
		session_id:          state.session_id.clone()
		project_id:          state.project_id
		work_dirs:           state.work_dirs.clone()
		parent_session_id:   cfg_optional_string(state.parent_session_id)
		title:               cfg_optional_string(state.title)
		strong_refs:         state.strong_refs
		alive:               state.alive
		connection_lost:     state.connection_lost
		action_log_id:       state.action_log_id
		prompt_capabilities: clone_protocol(&state.prompt_capabilities)
	}
}

pub fn (operation &SessionOperation) clone() SessionOperation {
	return SessionOperation{
		id:                     operation.id
		kind:                   operation.kind
		phase:                  operation.phase
		session_id:             operation.session_id.clone()
		thread_id:              operation.thread_id
		project_id:             operation.project_id
		work_dirs:              operation.work_dirs.clone()
		title:                  cfg_optional_string(operation.title)
		mcp_servers:            cfg_clone_options(operation.mcp_servers)
		replays_history:        operation.replays_history
		initial_config_options: operation.initial_config_options
		previous_operation:     operation.previous_operation
		request_id:             operation.request_id
		close_request_id:       operation.close_request_id
		drain_id:               operation.drain_id
		failure:                cfg_optional_string(operation.failure)
		rpc_failure:            cfg_optional_failure(operation.rpc_failure)
		caller_ids:             operation.caller_ids.clone()
		config_applied:         operation.config_applied
	}
}

pub fn (c &AcpConnection) session_snapshot(session_id string) ?AcpSession {
	if session := c.sessions[session_id] { return session.clone() }
	return none
}

pub fn (c &AcpConnection) pending_session_snapshot(session_id string) ?PendingAcpSession {
	return c.pending_sessions[session_id] or { none }
}

pub fn (c &AcpConnection) thread_snapshot(thread_id u64) ?ThreadState {
	if thread_state := c.threads[thread_id] { return thread_state.clone() }
	return none
}

pub fn (c &AcpConnection) thread_alive(thread_id u64) bool {
	thread_state := c.threads[thread_id] or { return false }
	return thread_state.alive && thread_state.strong_refs > 0
}

pub fn (c &AcpConnection) is_replaying(session_id string) bool {
	session := c.sessions[session_id] or { return false }
	if root := session.subagent_root { return c.is_replaying(root) }
	if replay := session.replay { return !replay.finished }
	return false
}

fn (c &AcpConnection) session_operation(id u64) ?SessionOperation {
	if operation := c.session_operations[id] { return operation.clone() }
	return none
}

fn (c &AcpConnection) session_task_record(id u64) ?SessionTaskRecord {
	if task := c.session_tasks[id] { return task.clone() }
	return none
}

pub fn (c &AcpConnection) session_task(id u64) ?SessionTaskResult {
	task := c.session_tasks[id] or { return none }
	return SessionTaskResult{
		status:      task.status
		thread_id:   task.thread_id
		failure:     cfg_optional_string(task.failure)
		rpc_failure: cfg_optional_failure(task.rpc_failure)
	}
}

pub fn (task &SessionTaskRecord) clone() SessionTaskRecord {
	return SessionTaskRecord{
		id:             task.id
		operation_id:   task.operation_id
		thread_id:      task.thread_id
		status:         task.status
		failure:        cfg_optional_string(task.failure)
		rpc_failure:    cfg_optional_failure(task.rpc_failure)
		holding_thread: task.holding_thread
	}
}

pub fn (result &SessionTaskResult) clone() SessionTaskResult {
	return SessionTaskResult{
		status:      result.status
		thread_id:   result.thread_id
		failure:     cfg_optional_string(result.failure)
		rpc_failure: cfg_optional_failure(result.rpc_failure)
	}
}

fn session_optional_json(value &json2.Any, key string) ?json2.Any {
	if value is map[string]json2.Any {
		if member := value[key] {
			if member is json2.Null { return none }
			return clone_protocol(&member)
		}
	}
	return none
}
