// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub enum FailureKind {
	ordinary
	protocol
	response_callback_dropped
	submission_disconnected
	unsupported_version
	disconnect
	resource_not_found
}

pub struct Failure implements IClone {
pub:
	kind     FailureKind
	message  string
	protocol ?acpv1.RpcFailure
}

pub fn (failure &Failure) msg() string { return failure.message.clone() }

pub fn (failure &Failure) clone() Failure {
	mut protocol := ?acpv1.RpcFailure(none)
	if value := failure.protocol { protocol = value.clone() }
	return Failure{ kind: failure.kind, message: failure.message.clone(), protocol: protocol }
}

pub fn shared_session_error(failure &Failure) Failure { return failure.clone() }

pub struct SessionContext implements IClone {
pub:
	cwd                    string
	additional_directories []string
	mcp_servers            []json2.Any
}

pub fn (context &SessionContext) clone() SessionContext {
	return SessionContext{ cwd: context.cwd.clone(), additional_directories: context.additional_directories.clone(), mcp_servers: clone_values(context.mcp_servers) }
}

pub struct SessionInitialization implements IClone {
pub:
	operation_id u64
	request_id   u64
}

pub struct SessionOwner implements IClone {
pub mut:
	thread_id         u64
	project_entity_id u64
	context           SessionContext
	history_loaded    bool
	initialization    ?SessionInitialization
	closing           ?u64
}

pub struct SessionReplay implements IClone {
pub mut:
	finished  bool
	completed []string
}

pub struct AcpSession implements IClone {
pub mut:
	thread_id            u64
	subagent_root        ?string
	replay               ?SessionReplay
	config_cell_id       u64
	release_subscription u64
}

pub struct ConfigOptions implements IClone {
pub mut:
	id           u64
	options      []json2.Any
	revision     u64
	watcher_open bool = true
}

pub fn (options &ConfigOptions) clone() ConfigOptions {
	return ConfigOptions{ id: options.id, options: clone_values(options.options), revision: options.revision, watcher_open: options.watcher_open }
}

// A nonzero native_lease is an actual host-retained Entity, not merely an ID.
// Local owners share this lease until the final local reference is released.
pub struct ThreadCapture implements IClone {
pub:
	thread_id            u64
	native_lease         u64
	action_log_id        u64
	release_subscription u64
}

pub struct ThreadState implements IClone {
pub mut:
	capture                    ThreadCapture
	session_id                 string
	project_id                 u64
	parent_thread_id           u64
	work_dirs                  []string
	title                      ?string
	strong_refs                int
	alive                      bool = true
	has_received_session_state bool
}

pub struct ThreadLease implements Owned {
pub:
	thread_id    u64
	native_lease u64
}

pub struct SessionNotification implements IClone {
pub:
	session_id string
	update     json2.Any = json2.null
}

pub fn (notification &SessionNotification) clone() SessionNotification {
	return SessionNotification{ session_id: notification.session_id.clone(), update: acpv1.clone_protocol(&notification.update) }
}

pub struct SubagentRegistration implements IClone {
pub:
	session_id      string
	root_session_id string
	capture         ThreadCapture
	config_options  []json2.Any
}

pub fn (registration &SubagentRegistration) clone() SubagentRegistration {
	return SubagentRegistration{ session_id: registration.session_id.clone(), root_session_id: registration.root_session_id.clone(), capture: registration.capture.clone(), config_options: clone_values(registration.config_options) }
}

pub enum NativeKind {
	create_thread
	apply_initial_state
	config_options_updated
	mark_activity_unconfirmed
	prepare_session_close
	handle_session_closed
	invalidate_replayed_subagent_state
	push_notice
	apply_session_notification
	dispatch_ingress
	take_pending_updates
	begin_session_creation
	finish_session_creation
	finish_request
	cancel_request_elicitations
	close_undelivered_session
	first_class_terminal_auth
	release_entity_lease
}

pub struct NativeRequest implements IClone {
pub:
	id                    u64
	kind                  NativeKind
	thread_id             u64
	native_lease          u64
	project_id            u64
	project_native_lease  u64
	session_id            string
	request_id            u64
	agent_id              string
	agent_server_store_id u64
	title                 ?string
	context               SessionContext
	payload               json2.Any = json2.null
}

pub fn (request &NativeRequest) clone() NativeRequest {
	return NativeRequest{ id: request.id, kind: request.kind, thread_id: request.thread_id, native_lease: request.native_lease, project_id: request.project_id, project_native_lease: request.project_native_lease, session_id: request.session_id.clone(), request_id: request.request_id, agent_id: request.agent_id.clone(), agent_server_store_id: request.agent_server_store_id, title: clone_string(request.title), context: request.context.clone(), payload: acpv1.clone_protocol(&request.payload) }
}

// Canonical mutations returned by the sibling ingress implementation.
// The expected thread identity prevents a stale native callback from replacing
// a new registration that reused the same session ID.
pub struct SessionMutation implements IClone {
pub:
	session_id          string
	expected_thread_id  u64
	config_options      ?[]json2.Any
	replay_finished     ?bool
	replay_completed    ?[]string
	remove_registration bool
}

pub fn (mutation &SessionMutation) clone() SessionMutation {
	mut options := ?[]json2.Any(none)
	if values := mutation.config_options { options = clone_values(values) }
	mut completed := ?[]string(none)
	if values := mutation.replay_completed { completed = values.clone() }
	return SessionMutation{ session_id: mutation.session_id.clone(), expected_thread_id: mutation.expected_thread_id, config_options: options, replay_finished: mutation.replay_finished, replay_completed: completed, remove_registration: mutation.remove_registration }
}

pub struct NativeReply implements IClone {
pub:
	failure                ?Failure
	value                  json2.Any = json2.null
	capture                ?ThreadCapture
	notifications          []SessionNotification
	registrations          []SubagentRegistration
	state_received_threads []u64
	session_mutations      []SessionMutation
	auth_status_update     ?json2.Any
}

pub fn (reply &NativeReply) clone() NativeReply {
	mut notifications := []SessionNotification{}
	for entry in reply.notifications { notifications << entry.clone() }
	mut registrations := []SubagentRegistration{}
	for entry in reply.registrations { registrations << entry.clone() }
	mut mutations := []SessionMutation{}
	for mutation in reply.session_mutations { mutations << mutation.clone() }
	mut status := ?json2.Any(none)
	if value := reply.auth_status_update { status = acpv1.clone_protocol(&value) }
	return NativeReply{ session_mutations: mutations, auth_status_update: status, failure: clone_failure(reply.failure), value: acpv1.clone_protocol(&reply.value), capture: reply.capture, notifications: notifications, registrations: registrations, state_received_threads: reply.state_received_threads.clone() }
}

// GPUI, SDK ingress, ElicitationStore and sibling notification helpers are
// unavailable dependencies. Requests stay pending until the host completes them.
pub struct NativeAdapter implements Owned {
pub mut:
	enabled     bool
	next_id     u64
	requests    []NativeRequest
	replies     map[u64]NativeReply
	outstanding map[u64]NativeKind
}

pub enum OperationKind {
	scoped
	ordered
	new_session
	open_session
	close_session
	set_config
	receipt
	auth_query
	terminal_auth
}

pub enum OperationPhase {
	unpolled
	waiting_previous
	creating_thread
	marking_unconfirmed
	waiting_reply
	taking_pending
	applying_notifications
	applying_initial
	waiting_native
	draining
	acknowledging
	callback_drain
	abandoning
	defaults
	waiting_default
	warning_notice
	failure_drain
	closing_native
	cleanup
	done
}

pub struct Operation implements IClone {
pub mut:
	id                       u64
	kind                     OperationKind
	phase                    OperationPhase
	method                   string
	params                   json2.Any = json2.null
	request_id               u64
	thread_id                u64
	project_id               u64
	session_id               string
	context                  SessionContext
	requested_work_dirs      []string
	refresh_context          bool
	title                    ?string
	replay_history           bool
	previous                 u64
	native_id                u64
	drain_id                 u64
	callers                  []u64
	response                 json2.Any = json2.null
	failure                  ?Failure
	notifications            []SessionNotification
	notification_index       int
	application_success      bool
	application_acknowledged bool
	abandoned                bool
	callback_live            bool = true
	pending_creation         bool
	holds_thread             bool
	holds_project            bool
	temporary_thread         bool
	close_on_error           bool
	session_cleanup_queued   bool
	abandon_step             int
	attempted                []string
	default_operation        u64
	default_config_id        string
	config_cell_id           u64
	config_id                string
	config_value             json2.Any = json2.null
	auth_generation          u64
	discard_result           bool
	list_response            ?acpv1.AgentSessionListResponse
}

pub fn (op &Operation) clone() Operation {
	mut notifications := []SessionNotification{}
	for entry in op.notifications { notifications << entry.clone() }
	return Operation{ id: op.id, kind: op.kind, phase: op.phase, method: op.method.clone(), params: acpv1.clone_protocol(&op.params), request_id: op.request_id, thread_id: op.thread_id, project_id: op.project_id, session_id: op.session_id.clone(), context: op.context.clone(), requested_work_dirs: op.requested_work_dirs.clone(), refresh_context: op.refresh_context, title: clone_string(op.title), replay_history: op.replay_history, previous: op.previous, native_id: op.native_id, drain_id: op.drain_id, callers: op.callers.clone(), response: acpv1.clone_protocol(&op.response), failure: clone_failure(op.failure), notifications: notifications, notification_index: op.notification_index, application_success: op.application_success, application_acknowledged: op.application_acknowledged, abandoned: op.abandoned, callback_live: op.callback_live, pending_creation: op.pending_creation, holds_thread: op.holds_thread, holds_project: op.holds_project, temporary_thread: op.temporary_thread, close_on_error: op.close_on_error, session_cleanup_queued: op.session_cleanup_queued, abandon_step: op.abandon_step, attempted: op.attempted.clone(), default_operation: op.default_operation, default_config_id: op.default_config_id.clone(), config_cell_id: op.config_cell_id, config_id: op.config_id.clone(), config_value: acpv1.clone_protocol(&op.config_value), discard_result: op.discard_result, list_response: clone_list_response(op.list_response), auth_generation: op.auth_generation }
}

pub struct Task implements Owned {
pub:
	id u64
}

pub struct TaskRecord implements IClone {
pub mut:
	id            u64
	operation_id  u64
	done          bool
	abandoned     bool
	holds_thread  bool
	thread_id     u64
	failure       ?Failure
	list_response ?acpv1.AgentSessionListResponse
	value         json2.Any = json2.null
}

pub fn (task &TaskRecord) clone() TaskRecord {
	return TaskRecord{ id: task.id, operation_id: task.operation_id, done: task.done, abandoned: task.abandoned, holds_thread: task.holds_thread, thread_id: task.thread_id, failure: clone_failure(task.failure), list_response: clone_list_response(task.list_response), value: acpv1.clone_protocol(&task.value) }
}

pub struct TaskResult implements IClone {
pub:
	done          bool
	abandoned     bool
	thread_id     ?u64
	failure       ?Failure
	list_response ?acpv1.AgentSessionListResponse
	value         json2.Any = json2.null
}

pub struct V2SessionConfigOptions implements IClone {
pub:
	session_id string
	thread_id  u64
	cell_id    u64
	read_only  bool
}

pub struct ConfigWatch {
pub:
	cell_id  u64
	revision u64
}

pub struct V2SessionList implements IClone {
pub:
	delete_supported bool
}

pub struct V2SessionSubmissions implements IClone {
pub:
	session_id   string
	capabilities json2.Any = json2.null
}

pub fn (submissions &V2SessionSubmissions) clone() V2SessionSubmissions {
	return V2SessionSubmissions{ session_id: submissions.session_id.clone(), capabilities: acpv1.clone_protocol(&submissions.capabilities) }
}

// The receipt consumer must explicitly acknowledge application or abandon it.
// This handle cancels acceptance RPCs only, never accepted session work.
pub struct ReceiptSubmission implements Owned {
pub:
	task_id      u64
	operation_id u64
}

pub struct AcpV2Connection implements Owned {
pub mut:
	id                        string
	rpc                       acpv1.RpcRuntime
	native                    NativeAdapter
	initialize_request_value  json2.Any = json2.null
	initialize_response_value json2.Any = json2.null
	acp_beta                  bool
	agent_server_store_id     u64
	elicitation_store_id      u64
	elicitation_native_lease  u64
	elicitation_strong_refs   int
	projects                  map[u64]ProjectState
	settings                  acpv1.SettingsSnapshot
	sessions                  map[string]AcpSession
	session_owners            map[string]SessionOwner
	threads                   map[u64]ThreadState
	config_cells              map[u64]ConfigOptions
	operations                map[u64]Operation
	tasks                     map[u64]TaskRecord
	pending_open              map[string]u64
	active_request_scopes     map[u64]bool
	pending_creation_scopes   map[u64]bool
	next_config_cell          u64
	next_operation            u64
	next_task                 u64
	auth_status_enabled       bool
	auth_status_value         ?json2.Any
	auth_revision             u64
	auth_generation           u64
	debug_messages            []acpv1.DebugMessage
	logs                      []string
	incoming_closed           bool
	terminated                bool
	released                  bool
	native_ingress            u64
	native_ingress_id         u64
	runtime                   ConnectionRuntime
	transport                 TransportAdapter
	startup                   StartupState
	cleanup_requests          []u64
}
