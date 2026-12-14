// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub struct AgentServerCommand implements IClone {
pub:
	path string
	args []string
	env  ?map[string]string
}

pub struct StdioOptions implements IClone {
pub:
	agent_id               string
	agent_server_store_id  u64
	project_id             u64
	command                AgentServerCommand
	installation_lease     u64
	default_mode           ?string
	default_config_options map[string]AgentConfigOptionValue
	version                string
	release_channel        ?string
	acp_beta               bool
	settings               SettingsSnapshot
}

pub enum ProcessRequestKind {
	spawn_stdio
	start_io
	watch_process
	shutdown
	release_child
	disconnect_cleanup
}

pub struct ProcessRequest implements IClone {
pub mut:
	id                 u64
	kind               ProcessRequestKind
	project_id         u64
	command            AgentServerCommand
	child_id           u64
	installation_lease u64
	builder            ClientBuilder
	incoming           u64
	outgoing           u64
	stderr             u64
}

pub struct SpawnedProcess implements IClone {
pub:
	child_id             u64
	incoming             u64
	outgoing             u64
	stderr               u64
	runtime_id           u64
	elicitation_store_id u64
	debug_messages       []DebugMessage
}

pub struct ProcessSpawnReply implements IClone {
pub:
	process ?SpawnedProcess
	failure ?string
}

pub struct ProcessState implements IClone {
pub:
	connection_published bool
	incoming_closed      bool
	stderr_closed        bool
	process_exited       bool
	exit_code            ?int
	exit_signal          ?int
	// ProcessStatus is Result<ExitStatus>; an OS wait failure is not an exit.
	wait_failure ?string
	// A connection/SDK failure is the initialized future's Err branch.
	failure ?string
	// Supplied by the native debug-log adapter after its latest stderr read.
	trailing_stderr  ?string
	cleanup_finished bool
}

pub struct ProcessObservation {
pub mut:
	drain_id              ?u64
	exit_observed_at      ?u64
	wait_failure_reported bool
}

pub struct ProcessExitError implements IClone {
pub:
	exit_code   ?int
	exit_signal ?int
	stderr      ?string
}

pub fn (failure &ProcessExitError) message() string {
	mut message := 'Agent process exited'
	if code := failure.exit_code { message += ' with code ${code}' }
	if signal := failure.exit_signal { message += ' with signal ${signal}' }
	if stderr := failure.stderr { message += ': ${stderr}' }
	return message
}

pub fn (failure &ProcessExitError) protocol_value() json2.Any {
	mut value := {
		'kind': json2.Any('exited')
	}
	if code := failure.exit_code { value['exitCode'] = json2.Any(code) }
	if signal := failure.exit_signal { value['signal'] = json2.Any(signal) }
	if stderr := failure.stderr { value['stderr'] = json2.Any(stderr.clone()) }
	return json2.Any(value)
}

// Native process spawning, Lines transport, the SDK I/O future and installation
// leases are missing sibling APIs. They have typed, externally completed calls.
pub struct ProcessHost implements Owned {
pub mut:
	enabled           bool
	next_id           u64
	requests          []ProcessRequest
	spawn_replies     map[u64]ProcessSpawnReply
	states            map[u64]ProcessState
	observations      map[u64]ProcessObservation
	released_children map[u64]bool
	// Host-supplied monotonic time. Advancing this never blocks a UI turn.
	now_ms u64
}

pub fn (mut host ProcessHost) set_monotonic_time(now_ms u64) ! {
	if now_ms < host.now_ms { return error('Process host clock must be monotonic') }
	host.now_ms = now_ms
}

fn (host &ProcessHost) observation(child_id u64) ProcessObservation {
	return host.observations[child_id] or { ProcessObservation{} }
}

pub fn (host &ProcessHost) spawn_reply(id u64) ?ProcessSpawnReply {
	if reply := host.spawn_replies[id] { return reply.clone() }
	return none
}

pub fn (host &ProcessHost) state(child_id u64) ?ProcessState {
	if state := host.states[child_id] { return state.clone() }
	return none
}

pub fn (mut host ProcessHost) spawn_stdio(options &StdioOptions) !u64 {
	if !host.enabled { return error('Native stdio process adapter is unavailable') }
	host.next_id++
	id := host.next_id
	host.requests << ProcessRequest{ id: id, kind: .spawn_stdio, project_id: options.project_id, command: options.command.clone(), installation_lease: options.installation_lease }
	return id
}

pub fn (mut host ProcessHost) complete_spawn(id u64, reply ProcessSpawnReply) ! {
	if id == 0 || id > host.next_id || id in host.spawn_replies {
		return error('Unknown or already completed stdio spawn')
	}
	snapshot := reply.clone()
	if process := snapshot.process {
		if process.child_id == 0 || process.runtime_id == 0 {
			return error('Native process and runtime identities must be nonzero')
		}
		host.states[process.child_id] = ProcessState{}
		host.observations[process.child_id] = ProcessObservation{}
	}
	host.spawn_replies[id] = reply
}

pub fn (mut host ProcessHost) update_process(child_id u64, state ProcessState) ! {
	if child_id !in host.states { return error('Unknown native process') }
	if state.process_exited && state.wait_failure != none {
		return error('Process wait cannot both fail and return an exit status')
	}
	host.states[child_id] = state
}

fn (mut host ProcessHost) effect(request ProcessRequest) {
	host.next_id++
	mut stored := request.clone()
	stored.id = host.next_id
	host.requests << stored
}

fn (mut host ProcessHost) release_child(child ChildHandle) {
	if host.released_children[child.id] or { false } { return }
	host.released_children[child.id] = true
	host.effect(ProcessRequest{ kind: .release_child, child_id: child.id, installation_lease: child.installation_lease })
}

pub enum StartupPhase {
	spawn
	connection
	initialize
	error_grace
	exit_drain
	ready
	failed
	abandoned
}

pub struct StartupTask implements Owned {
pub mut:
	phase            StartupPhase
	connection       AcpConnection
	options          StdioOptions
	spawn_id         u64
	initialize_id    u64
	failure          ?string
	grace_started_at u64
	rpc_failure      ?RpcFailure
	pending_failure  ?string
	race_stage       StartupPhase
	exit_error       ?ProcessExitError
}

fn (options &StdioOptions) initialize_params() json2.Any {
	mut info := {
		'name':    json2.Any('zed')
		'version': json2.Any(options.version.clone())
	}
	if title := options.release_channel { info['title'] = json2.Any(title.clone()) }
	return json2.Any({
		'protocolVersion':    json2.Any(1)
		'clientCapabilities': client_capabilities_for_agent(options.agent_id.clone())
		'clientInfo':         json2.Any(info)
	})
}
