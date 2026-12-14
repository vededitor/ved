// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub struct ConnectOptions implements IClone {
pub mut:
	agent_id              string
	agent_server_store_id u64
	project_id            u64
	project_native_lease  u64
	command               acpv1.AgentServerCommand
	installation_lease    u64
	info                  json2.Any = json2.null
	acp_beta              bool
	settings              acpv1.SettingsSnapshot
}

pub fn (options &ConnectOptions) clone() ConnectOptions {
	return ConnectOptions{ agent_id: options.agent_id.clone(), agent_server_store_id: options.agent_server_store_id, project_id: options.project_id, project_native_lease: options.project_native_lease, command: options.command.clone(), installation_lease: options.installation_lease, info: acpv1.clone_protocol(&options.info), acp_beta: options.acp_beta, settings: options.settings.clone() }
}

pub struct ConnectionRuntime implements IClone {
pub mut:
	present            bool
	client_runtime     u64
	stderr_task        u64
	wait_task          u64
	child              u64
	installation_lease u64
	quit_subscription  u64
	connection_handle  u64
	drain_observer     u64
	cleanup_requested  bool
	child_released     bool
}

pub struct StdioStartup implements IClone {
pub:
	child        u64
	stderr_task  u64
	runtime      u64
	drain_sender u64
}

pub enum TransportKind {
	spawn_stdio
	start_client
	subscribe_app_quit
	race_startup
	publish_initialization
	watch_process
	release_runtime
	release_child
}

pub struct ClientContextDescriptor implements IClone {
pub:
	builder_name             string = 'zed-v2'
	protocol_version         int    = 2
	auth_status_weak         bool
	pending_session_updates  bool = true
	session_list_present     bool
	active_request_scopes    bool   = true
	accepts_subagent_updates bool   = true
	incoming_handlers        string = 'with_v2_client_ingress'
	close_cleanup            string = 'runtime.disconnect_cleanup'
}

pub struct TransportRequest implements IClone {
pub:
	id                     u64
	kind                   TransportKind
	options                ConnectOptions
	runtime                ConnectionRuntime
	stdio                  bool
	initialization_failure ?Failure
	initialization_success bool
	client_context         ClientContextDescriptor
}

pub struct TransportReply implements IClone {
pub:
	failure                  ?Failure
	runtime                  ConnectionRuntime
	elicitation_native_lease u64
	elicitation_store_id     u64
	supports_terminal_auth   bool
	connection_published     bool
	startup_ready            bool
	drain_observer_released  bool
	debug_messages           []acpv1.DebugMessage
}

pub fn (reply &TransportReply) clone() TransportReply {
	mut messages := []acpv1.DebugMessage{}
	for message in reply.debug_messages { messages << message.clone() }
	return TransportReply{ failure: clone_failure(reply.failure), runtime: reply.runtime.clone(), elicitation_store_id: reply.elicitation_store_id, elicitation_native_lease: reply.elicitation_native_lease, supports_terminal_auth: reply.supports_terminal_auth, connection_published: reply.connection_published, startup_ready: reply.startup_ready, drain_observer_released: reply.drain_observer_released, debug_messages: messages }
}

// runtime::{race_startup,watch_process,publish_connection,drain_transport} and
// transport::spawn_stdio are sibling/native boundaries. Their actual futures
// complete these typed requests. They cannot fabricate initialization success.
pub struct TransportAdapter implements Owned {
pub mut:
	enabled     bool
	next_id     u64
	requests    []TransportRequest
	replies     map[u64]TransportReply
	outstanding map[u64]TransportKind
}

pub enum StartupPhase {
	idle
	spawning
	starting
	initializing
	arbitrating
	ready
	failed
}

pub struct StartupState implements IClone {
pub mut:
	phase                   StartupPhase
	options                 ConnectOptions
	stdio                   bool
	request_id              u64
	race_id                 u64
	initialize_id           u64
	failure                 ?Failure
	initialization_reported bool
	terminal_auth           bool
	holds_project           bool
}

pub enum InitializeOutcomeKind {
	initialized
	lower_version
	unexpected
	failure
}

pub struct InitializeOutcome implements IClone {
pub:
	kind             InitializeOutcomeKind
	response         json2.Any = json2.null
	failure          ?Failure
	description      string
	v1_only_mismatch bool
}

fn (mut adapter TransportAdapter) enqueue(kind TransportKind, options &ConnectOptions, runtime &ConnectionRuntime, stdio bool, success bool, failure ?Failure) !u64 {
	if !adapter.enabled { return error('ACP v2 transport adapter is unavailable') }
	adapter.next_id++
	id := adapter.next_id
	adapter.outstanding[id] = kind
	adapter.requests << TransportRequest{ id: id, kind: kind, options: options.clone(), runtime: runtime.clone(), stdio: stdio, initialization_success: success, initialization_failure: clone_failure(failure), client_context: ClientContextDescriptor{ auth_status_weak: options.acp_beta } }
	return id
}

pub fn (mut adapter TransportAdapter) take_requests() []TransportRequest {
	mut result := []TransportRequest{}
	for request in adapter.requests { result << request.clone() }
	adapter.requests.clear()
	return result
}

pub fn (mut adapter TransportAdapter) complete(id u64, reply &TransportReply) ! {
	if id !in adapter.outstanding || id in adapter.replies {
		return error('Unknown or completed transport request')
	}
	adapter.replies[id] = reply.clone()
}

fn (mut adapter TransportAdapter) take_reply(id u64) ?TransportReply {
	reply := adapter.replies[id] or { return none }
	result := reply.clone()
	adapter.replies.delete(id)
	adapter.outstanding.delete(id)
	return result
}

pub fn (mut c AcpV2Connection) stdio(options &ConnectOptions) ! {
	if c.startup.phase != .idle { return error('Connection startup has already begun') }
	c.configure_connection(options)
	if !c.retain_project(options.project_id) {
		return error('Native project strong lease is unavailable')
	}
	project := c.projects[options.project_id] or { return error('Native project strong lease is unavailable') }
	mut configured := options.clone()
	configured.project_native_lease = project.native_lease
	id := c.transport.enqueue(.spawn_stdio, &configured, &c.runtime, true, false, none) or {
		c.release_project(options.project_id)
		return err
	}
	c.startup = StartupState{ phase: .spawning, holds_project: true, options: configured, stdio: true, request_id: id }
}

pub fn (mut c AcpV2Connection) connect(options &ConnectOptions) ! {
	if c.startup.phase != .idle { return error('Connection startup has already begun') }
	c.configure_connection(options)
	id := c.transport.enqueue(.start_client, options, &c.runtime, false, false, none)!
	c.startup = StartupState{ phase: .starting, options: options.clone(), request_id: id }
}

fn (mut c AcpV2Connection) configure_connection(options &ConnectOptions) {
	c.id = options.agent_id.clone()
	c.agent_server_store_id = options.agent_server_store_id
	c.acp_beta = options.acp_beta
	c.auth_status_enabled = options.acp_beta
	c.settings = options.settings.clone()
}

fn initialize_request(options &ConnectOptions, terminal_auth bool) json2.Any {
	mut capabilities := {
		'elicitation': json2.Any({
			'form': json2.Any(map[string]json2.Any{})
			'url':  json2.Any(map[string]json2.Any{})
		})
	}
	if terminal_auth {
		capabilities['auth'] = json2.Any({
			'terminal': json2.Any(map[string]json2.Any{})
		})
	}
	return json2.Any({
		'protocolVersion': json2.Any(2)
		'info':            acpv1.clone_protocol(&options.info)
		'capabilities':    json2.Any(capabilities)
	})
}

pub fn (mut c AcpV2Connection) complete_initialize(outcome &InitializeOutcome) ! {
	if c.startup.phase != .initializing { return error('No ACP v2 initialization is pending') }
	mut failure := clone_failure(outcome.failure)
	match outcome.kind {
		.initialized {}
		.lower_version {
			failure = Failure{ kind: .unsupported_version, message: outcome.description.clone() }
		}
		.unexpected {
			failure = ordinary('Unexpected ACP initialization outcome: ${outcome.description}')
		}
		.failure {
			if outcome.v1_only_mismatch {
				original := outcome.failure or { ordinary(outcome.description.clone()) }
				failure = Failure{ kind: .unsupported_version, message: original.message.clone(), protocol: original.protocol }
			} else if failure == none {
				failure = ordinary(outcome.description.clone())
			}
		}
	}
	if value := failure {
		c.startup.failure = value.clone()
		c.rpc.receive_reply(c.startup.initialize_id, acpv1.RpcReply{ failure: value.protocol or { acpv1.RpcFailure{ code: -32603, message: value.message.clone() } } })!
	} else {
		c.rpc.receive_reply(c.startup.initialize_id, acpv1.RpcReply{ value: acpv1.clone_protocol(&outcome.response) })!
	}
}

fn (mut c AcpV2Connection) startup_failed(failure Failure) {
	c.startup.failure = failure
	c.startup.phase = .failed
	if c.startup.holds_project {
		c.startup.holds_project = false
		c.release_project(c.startup.options.project_id)
	}
	c.release_runtime()
}

fn (mut c AcpV2Connection) report_initialization(success bool) {
	if c.startup.initialization_reported { return }
	c.startup.initialization_reported = true
	if c.startup.stdio {
		c.transport.enqueue(.publish_initialization, &c.startup.options, &c.runtime, true, success, c.startup.failure) or { c.logs << err.msg() }
		c.startup.phase = .arbitrating
	} else if success {
		c.startup.phase = .ready
		if c.startup.holds_project {
			c.startup.holds_project = false
			c.release_project(c.startup.options.project_id)
		}
	} else {
		failure := c.startup.failure or { ordinary('ACP v2 initialization failed') }
		c.startup_failed(failure)
	}
}

fn (mut c AcpV2Connection) progress_startup() bool {
	// Keep the child alive until startup arbitration distinguishes a protocol
	// rejection from a natural process exit. Race policy belongs to runtime.rs.
	if c.startup.stdio && c.startup.race_id != 0 && c.startup.phase !in [.ready, .failed] {
		if result := c.transport.take_reply(c.startup.race_id) {
			c.startup.race_id = 0
			if failure := result.failure {
				c.startup_failed(failure)
				return true
			}
			if !result.startup_ready || !c.startup.initialization_reported || c.startup.failure != none {
				c.startup_failed(ordinary('Startup arbitration did not return a completed initialized connection'))
				return true
			}
			if !c.runtime.present {
				c.startup_failed(ordinary('Agent connection shut down during startup'))
				return true
			}
			c.runtime.wait_task = c.transport.enqueue(.watch_process, &c.startup.options, &c.runtime, true, true, none) or {
				c.startup_failed(ordinary(err.msg()))
				return true
			}
			c.startup.phase = .ready
			if c.startup.holds_project {
				c.startup.holds_project = false
				c.release_project(c.startup.options.project_id)
			}
			return true
		}
	}
	if c.startup.phase == .ready && c.runtime.wait_task != 0 {
		if reply := c.transport.take_reply(c.runtime.wait_task) {
			c.runtime.wait_task = 0
			if failure := reply.failure { c.logs << 'ACP v2 agent exited: ${failure.message}' }
			return true
		}
	}
	match c.startup.phase {
		.spawning {
			reply := c.transport.take_reply(c.startup.request_id) or { return false }
			if failure := reply.failure {
				c.startup_failed(failure)
				return true
			}
			if reply.runtime.child == 0 {
				c.startup_failed(ordinary('Stdio spawn did not provide an owned child'))
				return true
			}
			c.runtime = reply.runtime.clone()
			c.runtime.installation_lease = c.startup.options.installation_lease
			for message in reply.debug_messages { c.debug_messages << message.clone() }
			c.startup.race_id = c.transport.enqueue(.race_startup, &c.startup.options, &c.runtime, true, false, none) or {
				c.startup_failed(ordinary(err.msg()))
				return true
			}
			c.startup.request_id = c.transport.enqueue(.start_client, &c.startup.options, &c.runtime, true, false, none) or {
				c.startup_failed(ordinary(err.msg()))
				return true
			}
			c.startup.phase = .starting
			return true
		}
		.starting {
			reply := c.transport.take_reply(c.startup.request_id) or { return false }
			if failure := reply.failure {
				c.startup.failure = failure
				c.report_initialization(false)
				return true
			}
			if !reply.connection_published || reply.runtime.connection_handle == 0 {
				c.startup.failure = ordinary('Failed to receive ACP v2 connection handle')
				c.report_initialization(false)
				return true
			}
			c.runtime = reply.runtime.clone()
			c.runtime.present = true
			if reply.elicitation_store_id == 0 || reply.elicitation_native_lease == 0 {
				c.startup.failure = ordinary('Client runtime did not supply a strong elicitation Entity lease')
				c.report_initialization(false)
				return true
			}
			c.elicitation_store_id = reply.elicitation_store_id
			c.elicitation_native_lease = reply.elicitation_native_lease
			c.elicitation_strong_refs = 1
			c.startup.terminal_auth = reply.supports_terminal_auth
			if reply.drain_observer_released { c.logs << 'ACP startup drain observer was released' }
			c.runtime.quit_subscription = c.transport.enqueue(.subscribe_app_quit, &c.startup.options, &c.runtime, c.startup.stdio, false, none) or {
				c.logs << err.msg()
				0
			}
			c.initialize_request_value = initialize_request(&c.startup.options, reply.supports_terminal_auth)
			c.startup.initialize_id = c.rpc.send_request('initialize', acpv1.clone_protocol(&c.initialize_request_value)) or {
				c.startup.failure = ordinary(err.msg())
				c.report_initialization(false)
				return true
			}
			c.startup.phase = .initializing
			return true
		}
		.initializing {
			reply := c.rpc.poll_request(c.startup.initialize_id) or { return false }
			c.rpc.release_response(c.startup.initialize_id)
			if failure := reply.failure {
				if c.startup.failure == none {
					c.startup.failure = protocol_failure(&failure, false, false)
				}
				c.report_initialization(false)
				return true
			}
			if !c.runtime.present {
				c.startup.failure = ordinary('Agent connection shut down during startup')
				c.report_initialization(false)
				return true
			}
			c.initialize_response_value = acpv1.clone_protocol(&reply.value)
			caps := field(&reply.value, 'capabilities') or { json2.Any(map[string]json2.Any{}) }
			auth := field(&caps, 'auth') or { json2.Any(map[string]json2.Any{}) }
			c.auth_status_enabled = c.acp_beta && has(&auth, 'status')
			c.refresh_auth_status()
			c.report_initialization(true)
			return true
		}
		else { return false }
	}
}

fn (mut c AcpV2Connection) release_runtime() {
	if !c.runtime.present && c.runtime.child == 0 { return }
	if !c.runtime.cleanup_requested {
		c.runtime.cleanup_requested = true
		c.transport.enqueue(.release_runtime, &c.startup.options, &c.runtime, c.startup.stdio, false, none) or { c.logs << err.msg() }
	}
	if c.runtime.child != 0 && !c.runtime.child_released {
		c.runtime.child_released = true
		c.transport.enqueue(.release_child, &c.startup.options, &c.runtime, c.startup.stdio, false, none) or { c.logs << err.msg() }
	}
	c.runtime.present = false
}

pub fn (mut c AcpV2Connection) shutdown() { c.release_runtime() }

pub fn (mut c AcpV2Connection) on_app_quit() { c.release_runtime() }

pub fn (mut c AcpV2Connection) disconnect(message string) {
	c.incoming_closed = true
	c.rpc.disconnect(message)
}

pub fn (mut c AcpV2Connection) release_connection() {
	c.released = true
	if c.elicitation_native_lease != 0 && c.elicitation_strong_refs > 0 {
		c.release_elicitation_lease(ElicitationLease{ entity_id: c.elicitation_store_id, native_lease: c.elicitation_native_lease })
	}
	c.release_runtime()
	ids := c.tasks.keys()
	for id in ids { c.abandon_task(id) }
}
