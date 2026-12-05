// SPDX-License-Identifier: GPL-3.0-or-later
module acpterminal

enum CreatePhase {
	start
	environment
	spawning
	complete
}

pub struct CreateTerminalTask {
	host    Host
	project Entity @[required]
mut:
	phase    CreatePhase
	command  string
	args     []string
	env_vars []EnvVar
	cwd      ?string
	env      map[string]string
	request  []Entity
}

pub fn create_terminal_entity(command string, args &[]string, env_vars []EnvVar, cwd ?string, project &Entity, host Host) CreateTerminalTask {
	return CreateTerminalTask{
		host:     host
		project:  project.clone()
		command:  command
		args:     args.clone()
		env_vars: env_vars
		cwd:      cwd
	}
}

pub fn (mut task CreateTerminalTask) poll() !EntityPoll {
	return task.poll_inner() or {
		task.request = []Entity{}
		task.phase = .complete
		return err
	}
}

fn environment_or_empty(mut result EnvironmentPoll) map[string]string {
	if result.values.len > 0 { return result.values.pop() }
	return map[string]string{}
}

fn completed_terminal(mut result EntityPoll) !EntityPoll {
	if result.values.len != 1 { return error('terminal task completed without a terminal') }
	return EntityPoll{ ready: true, values: [result.values.pop()] }
}

fn (mut task CreateTerminalTask) poll_inner() !EntityPoll {
	if task.phase == .complete { return EntityPoll{ ready: true } }
	if task.phase == .start {
		if directory := task.cwd {
			request := task.host.begin_directory_environment(&task.project, directory.clone()) or {
				task.phase = .environment
				return task.spawn_with_environment()
			}
			task.request = [request]
			task.phase = .environment
		} else {
			task.phase = .environment
			return task.spawn_with_environment()
		}
	}
	if task.phase == .environment {
		mut environment := task.host.poll_environment(&task.request[0]) or {
			task.request = []Entity{}
			return task.spawn_with_environment()
		}
		if !environment.ready { return EntityPoll{} }
		task.env = environment_or_empty(mut environment)
		task.request = []Entity{}
		return task.spawn_with_environment()
	}
	mut result := task.host.poll_terminal(&task.request[0])!
	if !result.ready { return EntityPoll{} }
	response := completed_terminal(mut result)!
	task.request = []Entity{}
	task.phase = .complete
	return response
}

fn (mut task CreateTerminalTask) spawn_with_environment() !EntityPoll {
	disable_pagers_through_env(mut task.env)
	for variable in task.env_vars { task.env[variable.key.clone()] = variable.value.clone() }
	task.env_vars = []EnvVar{}
	// Use remote shell or default system shell, as appropriate
	shell := task.host.remote_system_shell(&task.project) or { task.host.default_system_shell_preferring_bash() }
	windows := task.host.project_is_windows(&task.project)
	invocation := task.host.build_shell(shell, windows, true, task.command.clone(), task.args.clone())
	environment := task.env
	task.env = map[string]string{}
	specification := SpawnInTerminal{ command: invocation.program, args: invocation.args, cwd: task.cwd, env: environment }
	task.cwd = none
	task.request = [task.host.begin_terminal(&task.project, specification)!]
	task.phase = .spawning
	return task.poll_inner()
}

// Disable pagers so agent/terminal commands don't hang behind interactive UIs
pub fn disable_pagers_through_env(mut env map[string]string) {
	env['PAGER'] = ''
	// Override user core.pager (e.g. delta) which Git prefers over PAGER
	env['GIT_PAGER'] = 'cat'
}
