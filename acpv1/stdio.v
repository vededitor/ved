// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn connect(options StdioOptions, mut host ProcessHost) !StartupTask {
	return AcpConnection.stdio(options, mut host)
}

pub fn AcpConnection.stdio(options StdioOptions, mut host ProcessHost) !StartupTask {
	spawn_id := host.spawn_stdio(&options)!
	return StartupTask{ spawn_id: spawn_id, options: options.clone(), connection: AcpConnection{ id: options.agent_id.clone(), telemetry_id_value: options.agent_id.clone(), rpc: RpcRuntime{ connected: false }, acp_beta: options.acp_beta, accepts_subagent_updates: true, auth_status_enabled: options.acp_beta, defaults: AcpConnectionDefaults.new(options.default_mode, options.default_config_options), root_adapter: RootAdapter{ agent_server_store_id: options.agent_server_store_id } } }
}

fn (mut task StartupTask) fail(message string, mut host ProcessHost) {
	task.failure = message.clone()
	task.phase = .failed
	task.connection.release_connection(mut host)
}

pub fn (mut task StartupTask) abandon(mut host ProcessHost) {
	if task.phase in [.abandoned, .failed] { return }
	if task.initialize_id != 0 { task.connection.rpc.cancel_request(task.initialize_id) }
	task.phase = .abandoned
	task.connection.release_connection(mut host)
	// A spawn already submitted can still return a child; progress() releases
	// it on arrival so caller cancellation never leaks its installation lease.
}

const startup_error_grace_ms = u64(250)
const process_exit_drain_timeout_ms = u64(250)

fn (mut task StartupTask) begin_error_grace(message string, stage StartupPhase, mut host ProcessHost) {
	task.pending_failure = message.clone()
	task.race_stage = stage
	task.grace_started_at = host.now_ms
	task.phase = .error_grace
}

fn (mut task StartupTask) begin_exit_drain(stage StartupPhase, child_id u64, mut host ProcessHost) {
	task.rpc_failure = none
	task.race_stage = stage
	task.phase = .exit_drain
	mut observation := host.observation(child_id)
	if observation.exit_observed_at == none { observation.exit_observed_at = host.now_ms }
	host.observations[child_id] = observation
}

fn (mut task StartupTask) progress_startup_failure(child_id u64, state &ProcessState, mut host ProcessHost) {
	if failure := state.wait_failure {
		// `status?` propagates the OS wait failure without constructing Exited.
		task.rpc_failure = none
		task.fail(failure.clone(), mut host)
		return
	}
	if task.phase == .error_grace {
		if state.process_exited {
			task.begin_exit_drain(task.race_stage, child_id, mut host)
		} else if host.now_ms - task.grace_started_at >= startup_error_grace_ms {
			task.fail(task.pending_failure or { 'ACP startup failed' }, mut host)
			return
		} else {
			return
		}
	}
	if task.phase != .exit_drain { return }
	// The first race owns only stderr; after publication the source's drain
	// joins incoming-close/foreground-drain with stderr completion.
	drained := if task.race_stage == .connection {
		state.stderr_closed
	} else {
		task.connection.poll_transport_drain(child_id, state, mut host)
	}
	observation := host.observation(child_id)
	started := observation.exit_observed_at or { host.now_ms }
	if !drained && host.now_ms - started < process_exit_drain_timeout_ms { return }
	if !drained { task.connection.logs << 'Timed out draining ACP output after agent exit' }
	exit_error := process_exit_error(state)
	task.exit_error = exit_error.clone()
	task.fail(exit_error.message(), mut host)
}

pub fn (mut task StartupTask) progress(mut host ProcessHost) {
	if task.phase == .abandoned {
		if reply := host.spawn_reply(task.spawn_id) {
			if process := reply.process {
				host.release_child(ChildHandle{ id: process.child_id, installation_lease: task.options.installation_lease })
			}
		}
		return
	}
	if task.phase == .failed { return }
	if task.phase == .ready {
		task.connection.poll_process(mut host)
		task.connection.progress()
		return
	}
	if task.phase == .spawn {
		reply := host.spawn_reply(task.spawn_id) or { return }
		if failure := reply.failure {
			task.fail(failure, mut host)
			return
		}
		process := reply.process or {
			task.fail('Native stdio spawn returned no process', mut host)
			return
		}
		task.connection.child_handle = ChildHandle{ id: process.child_id, installation_lease: task.options.installation_lease }
		task.connection.runtime_handle = connect_client_future('zed', process.runtime_id)
		task.connection.elicitation_store_id = process.elicitation_store_id
		task.connection.stderr_handle = process.stderr
		task.connection.debug_messages = process.debug_messages.clone()
		host.effect(ProcessRequest{ kind: .start_io, child_id: process.child_id, builder: task.connection.runtime_handle.builder.clone(), incoming: process.incoming, outgoing: process.outgoing, stderr: process.stderr })
		task.phase = .connection
	}
	child := task.connection.child_handle or {
		task.fail('ACP child was released during startup', mut host)
		return
	}
	state := host.state(child.id) or { return }
	if task.phase in [.error_grace, .exit_drain] {
		task.connection.observe_transport(child.id, &state, mut host)
		task.connection.progress()
		task.progress_startup_failure(child.id, &state, mut host)
		return
	}
	if task.phase == .connection {
		// futures::select polls the initialized future first. A handle already
		// published wins this first race even if process status is also ready.
		if state.connection_published {
			task.connection.runtime_handle.published = true
			task.connection.rpc.connected = true
			task.connection.observe_transport(child.id, &state, mut host)
			task.initialize_id = task.connection.rpc.send_request('initialize', task.options.initialize_params()) or {
				task.begin_error_grace(err.msg(), .initialize, mut host)
				task.progress_startup_failure(child.id, &state, mut host)
				return
			}
			task.phase = .initialize
		} else {
			if failure := state.failure {
				task.begin_error_grace(failure.clone(), .connection, mut host)
			} else if state.incoming_closed {
				task.begin_error_grace('Failed to receive ACP connection handle', .connection, mut host)
			} else if failure := state.wait_failure {
				task.fail(failure.clone(), mut host)
				return
			} else if state.process_exited {
				task.begin_exit_drain(.connection, child.id, mut host)
			} else {
				return
			}
			task.connection.observe_transport(child.id, &state, mut host)
			task.progress_startup_failure(child.id, &state, mut host)
			return
		}
	}
	task.connection.observe_transport(child.id, &state, mut host)
	task.connection.progress()
	reply := task.connection.rpc.poll_request(task.initialize_id) or {
		if failure := state.wait_failure {
			task.fail(failure.clone(), mut host)
		} else if state.process_exited {
			task.begin_exit_drain(.initialize, child.id, mut host)
			task.progress_startup_failure(child.id, &state, mut host)
		}
		return
	}
	if failure := reply.failure {
		task.rpc_failure = failure.clone()
		task.begin_error_grace(failure.message.clone(), .initialize, mut host)
		task.progress_startup_failure(child.id, &state, mut host)
		return
	}
	task.connection.apply_initialize_response(clone_protocol(&reply.value), &task.options) or {
		task.fail(err.msg(), mut host)
		return
	}
	host.effect(ProcessRequest{ kind: .watch_process, child_id: child.id, installation_lease: child.installation_lease, stderr: task.connection.stderr_handle })
	task.connection.wait_handle = host.next_id
	task.phase = .ready
	task.connection.refresh_auth_status()
}

pub fn (mut c AcpConnection) apply_initialize_response(response json2.Any, options &StdioOptions) ! {
	version := p_field(&response, 'protocolVersion') or { return error('Initialize response is missing protocolVersion') }
	if (p_integer(&version) or { return error('Invalid protocol version') }) < minimum_supported_version {
		return error('Unsupported ACP protocol version')
	}
	capabilities := p_field(&response, 'agentCapabilities') or { return error('Initialize response is missing agentCapabilities') }
	c.capabilities = capabilities_from_v1(capabilities)!
	if info := p_field(&response, 'agentInfo') {
		// Prefer the agent-provided name, including an explicitly empty one.
		c.telemetry_id_value = p_string_field(&info, 'name') or { c.id.clone() }
		if version_name := p_string_field(&info, 'version') {
			if version_name != '' { c.agent_version_value = version_name }
		}
	} else {
		c.telemetry_id_value = c.id.clone()
	}
	c.session_list_available = c.capabilities.session_list
	// TODO: Remove this override once Google releases its official auth methods.
	if c.id == 'gemini' {
		mut args := []string{}
		for arg in options.command.args {
			if arg !in ['--experimental-acp', '--acp'] { args << arg.clone() }
		}
		mut env := map[string]json2.Any{}
		if variables := options.command.env {
			for key, value in variables { env[key] = json2.Any(value.clone()) }
		}
		terminal := json2.Any({
			'label':   json2.Any('gemini /auth')
			'command': json2.Any(options.command.path.clone())
			'args':    p_strings(args)
			'env':     json2.Any(env)
		})
		c.auth_methods_value = [json2.Any({
			'type':        json2.Any('agent')
			'methodId':    json2.Any(gemini_terminal_auth_method_id)
			'name':        json2.Any('Login')
			'description': json2.Any('Login with your Google or Vertex AI account')
			'_meta':       json2.Any({
				'terminal-auth': terminal
			})
		})]
	} else {
		methods := p_field(&response, 'authMethods') or { json2.Any([]json2.Any{}) }
		c.auth_methods_value = auth_methods_from_v1(p_array(&methods) or { return error('Invalid authMethods') })!
	}
	subscription := c.defaults.observe_settings(c.id.clone(), &options.settings)
	c.settings_subscription = if subscription.active { u64(1) } else { u64(0) }
	c.auth_status_enabled = options.acp_beta && c.capabilities.auth_status
	if !c.auth_status_enabled { c.auth_status_value = none }
}

fn process_exit_error(state &ProcessState) ProcessExitError {
	return ProcessExitError{
		exit_code:   state.exit_code
		exit_signal: state.exit_signal
		stderr:      cfg_optional_string(state.trailing_stderr)
	}
}

fn (mut c AcpConnection) observe_transport(child_id u64, state &ProcessState, mut host ProcessHost) {
	c.runtime_handle.process_exited = state.process_exited
	c.runtime_handle.stderr_drained = state.stderr_closed
	if (state.incoming_closed || state.failure != none) && !c.runtime_handle.cleanup_requested {
		c.runtime_handle.cleanup_requested = true
		c.rpc.disconnect(state.failure or { 'ACP incoming transport closed' })
		host.effect(ProcessRequest{ kind: .disconnect_cleanup, child_id: child_id })
		if c.auth_status_enabled {
			if request := c.auth_request { c.rpc.cancel_request(request) }
			c.auth_request = none
			c.handle_auth_status_update(json2.Any({
				'state': json2.Any('unknown')
			}))
		}
	}
	c.runtime_handle.cleanup_finished = state.cleanup_finished
	if state.incoming_closed { c.poll_transport_drain(child_id, state, mut host) }
}

fn (mut c AcpConnection) poll_transport_drain(child_id u64, state &ProcessState, mut host ProcessHost) bool {
	if !state.incoming_closed { return false }
	mut observation := host.observation(child_id)
	if observation.drain_id == none {
		observation.drain_id = c.rpc.drain_foreground() or {
			c.logs << err.msg()
			return false
		}
		host.observations[child_id] = observation
	}
	barrier := observation.drain_id or { return false }
	if state.stderr_closed && c.rpc.drain_complete(barrier) {
		c.runtime_handle.transport_drained = true
		return true
	}
	return false
}

pub fn (mut c AcpConnection) poll_process(mut host ProcessHost) {
	child := c.child_handle or { return }
	state := host.state(child.id) or { return }
	c.observe_transport(child.id, &state, mut host)
	if c.wait_handle == 0 { return }
	mut observation := host.observation(child.id)
	if failure := state.wait_failure {
		// runtime::watch_process logs an Err from status(); it does not invent
		// an ExitStatus and does not emit a session LoadError::Exited.
		if !observation.wait_failure_reported {
			c.logs << 'ACP process wait failed: ${failure}'
			observation.wait_failure_reported = true
			host.observations[child.id] = observation
		}
		c.wait_handle = 0
		return
	}
	if !state.process_exited { return }
	if observation.exit_observed_at == none {
		observation.exit_observed_at = host.now_ms
		host.observations[child.id] = observation
	}
	started := observation.exit_observed_at or { host.now_ms }
	if !c.runtime_handle.transport_drained && host.now_ms - started < process_exit_drain_timeout_ms {
		return
	}
	if !c.runtime_handle.transport_drained {
		c.logs << 'Timed out draining ACP output after agent exit'
	}
	exit_error := process_exit_error(&state)
	emit_load_error_to_all_sessions(mut c, exit_error.protocol_value())
	c.wait_handle = 0
}

pub fn (mut c AcpConnection) release_connection(mut host ProcessHost) {
	c.release_client_handlers()
	if !c.runtime_handle.shutdown_requested {
		c.runtime_handle.shutdown_requested = true
		if child := c.child_handle {
			host.effect(ProcessRequest{ kind: .shutdown, child_id: child.id })
		}
	}
	if child := c.child_handle {
		host.release_child(child)
		c.child_handle = none
	}
	ids := c.rpc.requests.keys()
	for id in ids {
		c.rpc.cancel_request(id)
		c.rpc.release_response(id)
	}
	c.rpc.disconnect('ACP connection released')
	c.settings_subscription = 0
	c.defaults.subscription = DefaultsSubscription{}
}
