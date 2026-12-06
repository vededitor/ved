// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

pub const exit_drain_timeout_ms = u64(250)

pub fn mcp_configurations_for_project(project &Entity, mut host Host) []NamedConfiguration {
	inventory := host.project_configurations(project)
	defer { drop_owned(inventory) }
	mut result := []NamedConfiguration{}
	for i in 0 .. inventory.entries.len {
		entry := &inventory.entries[i]
		if entry.configuration.len == 0 { continue }
		config := entry.configuration[0].get()
		if !inventory.local && !config.remote && config.kind in [.custom, .extension] { continue }
		result << NamedConfiguration{ id: entry.id.clone(), configuration: entry.configuration[0].clone() }
	}
	return result
}

// Native PathBuf equality belongs to the platform adapter; the source-local
// ordering and duplicate suppression are retained here, without assuming UTF-8
// path spelling, drive prefixes, or case normalization.
pub fn work_dirs_from_session_info(cwd string, additional_directories []string, mut host Host) []string {
	mut paths := [cwd]
	for i in 0 .. additional_directories.len {
		mut present := false
		for j in 0 .. paths.len {
			existing := paths[j].clone()
			additional := &additional_directories[i]
			if host.native_paths_equal(&existing, additional) {
				present = true
				break
			}
		}
		if !present { paths << additional_directories[i].clone() }
	}
	return paths
}

pub struct ExitDrainJob implements Drop {
pub:
	status ExitStatus
mut:
	drain     []DrainTask
	debug_log []Entity
}

pub fn exited_load_error_after_drain(status ExitStatus, drained DrainTask, debug_log Entity) ExitDrainJob {
	return ExitDrainJob{ status: status, drain: [drained], debug_log: [debug_log] }
}

pub fn (mut job ExitDrainJob) run(mut host Host) AcpError {
	assert job.drain.len == 1 && job.debug_log.len == 1, 'exit-drain job already consumed'
	mut drain := job.drain.pop()
	defer { drop_owned(drain) }
	debug_log := job.debug_log.pop()
	defer { drop_owned(debug_log) }
	drained := drain.wait(exit_drain_timeout_ms) or {
		drop_owned(err)
		false
	}
	if !drained { host.log(.warning, 'Timed out draining ACP output after agent exit') }
	return AcpError{ frames: [ErrorFrame{ kind: .exited, message: 'Agent exited', exit_code: job.status.code, exit_signal: job.status.signal, stderr: host.trailing_stderr(&debug_log) }] }
}

@[markused]
pub fn (mut job ExitDrainJob) drop() {
	job.drain = []DrainTask{}
	job.debug_log = []Entity{}
}

pub struct ConnectJob implements Drop {
mut:
	arguments []ConnectParameters
}

pub fn connect(args ConnectParameters) ConnectJob { return ConnectJob{ arguments: [args] } }

pub fn (mut job ConnectJob) run(mut host Host) !Entity {
	assert job.arguments.len == 1, 'connect job already consumed'
	args := job.arguments.pop()
	defer { drop_owned(args) }
	mut negotiation := []AcpError{}
	if host.acp_beta_enabled() {
		mut operation := host.connect_v2(args.clone())
		defer { drop_owned(operation) }
		if connection := operation.wait() {
			return connection
		} else {
			error := take_error(err)
			if error.is_kind(.unsupported_version) || error.is_kind(.invalid_initialize_response) {
				negotiation << error
			} else {
				return error
			}
		}
	}
	mut operation := host.connect_v1(args.clone())
	defer { drop_owned(operation) }
	return operation.wait() or {
		error := take_error(err)
		if negotiation.len > 0 { return fallback_failure(error, negotiation.pop()) }
		return error
	}
}

@[markused]
pub fn (mut job ConnectJob) drop() { job.arguments = []ConnectParameters{} }

pub fn terminal_auth_task_id(agent_id &string, method_id &string) string {
	return 'external-agent-${*agent_id}-${*method_id}-login'
}

pub fn terminal_auth_task(command &Command, agent_id &string, method &TerminalAuthMethod, mut host Host) SpawnInTerminal {
	return host.build_terminal_auth_task(terminal_auth_task_id(agent_id, &method.method_id), method.name.clone(), host.command_path_lossy(command), command.args.clone(), command.env.clone())
}

struct AuthTaskArguments {
	agent_id string
	store    WeakEntity
	terminal TerminalAuthMethod
}

pub struct TerminalAuthJob implements Drop {
mut:
	arguments []AuthTaskArguments
}

pub fn first_class_terminal_auth_task(agent_id string, store WeakEntity, terminal TerminalAuthMethod) TerminalAuthJob {
	return TerminalAuthJob{ arguments: [AuthTaskArguments{ agent_id: agent_id, store: store, terminal: terminal }] }
}

pub fn (mut job TerminalAuthJob) run(mut host Host) !SpawnInTerminal {
	assert job.arguments.len == 1, 'terminal-auth job already consumed'
	args := job.arguments.pop()
	defer { drop_owned(args) }
	store := args.store.upgrade() or { return failure('Agent server store was released') }
	defer { drop_owned(store) }
	agent := host.external_agent(&store, &args.agent_id) or { return failure('Agent server not found') }
	mut environment := map[string]string{}
	for i in 0 .. args.terminal.env.len {
		environment[args.terminal.env[i].name] = args.terminal.env[i].value.clone()
	}
	mut operation := host.resolve_terminal_command(agent, args.terminal.args.clone(), environment) or {
		error := take_error(err)
		return error.context(ErrorFrame{ message: 'Failed to get agent command' })
	}
	defer { drop_owned(operation) }
	resolved := operation.wait()!
	defer { drop_owned(resolved) }
	return terminal_auth_task(&resolved.command, &args.agent_id, &args.terminal, mut host)
}

@[markused]
pub fn (mut job TerminalAuthJob) drop() { job.arguments = []AuthTaskArguments{} }
