// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

struct RequestValidation {
	valid   bool
	failure string
}

struct BuildOutput {
	task         SpawnInTerminal
	locator      OptionalText
	extra_config JsonValue
}

pub fn (running &RunningState) resolve_scenario(scenario DebugScenario, context arc.Arc[debuggerrunning.TaskContext], buffer []arc.Arc[debuggerrunning.Resource], worktree_id ?u64, host &Host) ResolveScenarioJob {
	workspace := running.workspace.upgrade() or {
		drop_owned(scenario)
		drop_owned(context)
		drop_owned(buffer)
		return ResolveScenarioJob{ error: some_text('no workspace') }
	}
	project := host.workspace_project(workspace.get())
	snapshot := host.project_snapshot(project.get())
	job := ResolveScenarioData{ running: running.owner.downgrade(), project: project.clone(), workspace: workspace.downgrade(), weak_project: project.downgrade(), dap_store: snapshot.dap_store.downgrade(), task_store: snapshot.task_store.downgrade(), registry: host.dap_registry(), scenario: scenario, task_context: context, buffer: buffer, worktree_id: worktree_id, is_windows: snapshot.is_windows, remote_shell: snapshot.remote_shell.clone() }
	drop_owned(snapshot)
	drop_owned(project)
	drop_owned(workspace)
	return ResolveScenarioJob{ data: [job] }
}

pub fn (job ResolveScenarioJob) run(window &Window, host &Host) !DebugTaskDefinition {
	defer { drop_owned(job) }
	if job.error.present { return error(job.error.text) }
	assert job.data.len == 1
	return resolve_scenario_body(&job.data[0], window, host)
}

fn validate_request(registry &Resource, adapter &string, config &JsonValue, host &Host) RequestValidation {
	adapters := host.find_adapter(registry, adapter)
	defer { drop_owned(adapters) }
	if adapters.len == 0 {
		return RequestValidation{ failure: '${*adapter}: is not a valid adapter name' }
	}
	mut valid := true
	mut failure := ''
	_ := host.request_kind(adapters[0].get(), config) or {
		valid = false
		failure = err.msg()
		''
	}
	return RequestValidation{ valid: valid, failure: failure }
}

fn resolve_scenario_body(job &ResolveScenarioData, window &Window, host &Host) !DebugTaskDefinition {
	mut config := job.scenario.config.clone()
	empty_key := ''
	relativize_paths(&empty_key, mut config, job.task_context.get(), host)
	substitute_variables_in_config(mut config, job.task_context.get(), host)
	placeholder := host.process_id_placeholder()
	if contains_substring(&config, &placeholder) || job.scenario.label.contains(placeholder) {
		process := host.pick_process(ProcessPickerRequest{ workspace: job.workspace.clone(), project: job.project.clone() }, window) or { return error('No process selected with config that contains ${placeholder}') }
		substitute_process_id_in_config(mut config, process, host)
	}
	validation := validate_request(job.registry.get(), &job.scenario.adapter, &config, host)
	mut output := []BuildOutput{}
	if job.scenario.build.len > 0 {
		build := &job.scenario.build[0]
		mut templates := []TaskTemplate{}
		mut locator := OptionalText{}
		match build.kind {
			.template {
				templates = build.template.clone()
				locator = build.locator.clone()
			}
			.by_name {
				templates = host.find_task_template(&job.task_store, &job.buffer, job.worktree_id, &build.label)!
			}
		}
		if templates.len == 0 {
			return error("Couldn't find task template for ${build.debug_text}")
		}
		resolved := resolve_templates(&templates, job.task_context.get(), host)
		drop_owned(templates)
		if resolved.len == 0 {
			return error('Could not resolve task variables within a debug scenario')
		}
		mut task := resolved[0].clone()
		drop_owned(resolved)
		mut extra := JsonValue{}
		if locator.present {
			extra = config.clone()
			$if debug {
				assert !validation.valid
			}
		} else if !validation.valid {
			located := host.scenario_for_build(&job.dap_store, task.original.clone(), job.scenario.adapter.clone(), task.resolved.label.clone()) or { LocatedBuild{} }
			if located.found {
				extra = located.scenario.config.clone()
				if located.scenario.build.len > 0 && located.scenario.build[0].kind == .template {
					locator = located.scenario.build[0].locator.clone()
				}
			}
			drop_owned(located)
		}
		if job.remote_shell.present && task.resolved.shell.kind == .system {
			task.resolved.shell = Shell{ kind: .program, program: job.remote_shell.text.clone() }
		}
		command := host.shell_command(&task.resolved.shell, job.is_windows, &task.resolved.command, &task.resolved.args)
		mut with_shell := task.resolved.clone()
		with_shell.command_label = command.label.clone()
		with_shell.command = some_text(command.command.clone())
		with_shell.args = command.args.clone()
		host.save_for_task(&job.workspace, &with_shell.save)
		run_build_terminal(job, with_shell, window, host)!
		output << BuildOutput{ task: task.resolved.clone(), locator: locator, extra_config: extra }
		drop_owned(task)
	}
	if !validation.valid {
		if output.len > 0 {
			if !output[0].locator.present {
				return error('Could not find a valid locator for a build task and configure is invalid with error: ${validation.failure}')
			}
			request := host.run_locator(&job.dap_store, &output[0].locator.text, output[0].task.clone())!
			adapters := host.find_adapter(job.registry.get(), &job.scenario.adapter)
			if adapters.len == 0 {
				return error('${job.scenario.adapter}: is not a valid adapter name')
			}
			scenario := host.config_from_zed(adapters[0].get(), ZedDebugConfig{ label: job.scenario.label.clone(), adapter: job.scenario.adapter.clone(), request: request })!
			drop_owned(adapters)
			config = scenario.config.clone()
			drop_owned(scenario)
			config = host.merge_non_null(output[0].extra_config.clone(), config)
			substitute_variables_in_config(mut config, job.task_context.get(), host)
		} else {
			return error("Zed cannot determine how to run this debug scenario. `build` field was not provided and Debug Adapter won't accept provided configuration because: ${validation.failure}")
		}
	}
	return DebugTaskDefinition{ label: job.scenario.label.clone(), adapter: job.scenario.adapter.clone(), config: config, tcp_connection: job.scenario.tcp_connection.clone() }
}

fn run_build_terminal(job &ResolveScenarioData, task SpawnInTerminal, window &Window, host &Host) ! {
	native_task := host.create_terminal_task(job.project.get(), task)
	defer { drop_owned(native_task) }
	terminal := host.await_terminal(native_task.get())!
	defer { drop_owned(terminal) }
	view := host.new_terminal_view(terminal.clone(), job.workspace.clone(), job.weak_project.clone(), window)!
	host.running_update(&job.running, RunningUpdate{ kind: .install_terminal, terminal: [view] }, window, host)!
	success := host.await_terminal_exit(terminal.get()) or { return error('Failed to wait for completed task: ${err.msg()}') }
	if !success { return error('Build failed') }
}

pub fn terminal_spec(request &TerminalRequest, session &SessionSnapshot, shell Shell) SpawnInTerminal {
	cwd := if request.cwd.len > 0 {
		some_text(request.cwd.clone())
	} else {
		assert session.binary_present
		session.binary_cwd.clone()
	}
	mut envs := session.project_env.clone()
	if request.env.kind == .object {
		for i in 0 .. request.env.fields.len {
			entry := &request.env.fields[i]
			if entry.value.kind == .string_value {
				envs[entry.key.clone()] = entry.value.text.clone()
			}
		}
	}
	mut args := request.args.clone()
	mut command := OptionalText{}
	if 'VSCODE_INSPECTOR_OPTIONS' in envs {
		// Handle special case for NodeJS debug adapter
		// If the Node binary path is provided (possibly with arguments like --experimental-network-inspection),
		// we set the command to None
		// This prevents the NodeJS REPL from appearing, which is not the desired behavior
		// The expected usage is for users to provide their own Node command, e.g., `node test.js`
		// This allows the NodeJS debug client to attach correctly
		mut positional := 0
		for i in 0 .. args.len { if !args[i].starts_with('--') { positional++ } }
		if positional > 1 {
			command = some_text(args[0].clone())
			args.delete(0)
		}
	} else if args.len > 0 {
		command = some_text(args[0].clone())
		args.delete(0)
	}
	title := if request.title.present && request.title.text.len > 0 {
		request.title.text.clone()
	} else if command.present {
		command.text.clone()
	} else {
		'Debug terminal'
	}
	return SpawnInTerminal{ id: 'debug', full_label: title.clone(), label: title.clone(), command: command, args: args, command_label: title, cwd: cwd, env: envs, use_new_terminal: true, allow_concurrent_runs: true, reveal_no_focus: true, reveal_in_dock: true, hide_never: true, shell: shell, show_summary: false, show_command: false, show_rerun: false }
}

pub fn (running &RunningState) handle_run_in_terminal(request &TerminalRequest, sender arc.Arc[debuggerrunning.Resource], _ &Window, host &Host) RunTerminalJob {
	workspace := running.workspace.upgrade() or {
		drop_owned(sender)
		return RunTerminalJob{ error: some_text('no workspace') }
	}
	project := host.workspace_project(workspace.get())
	session := host.session_snapshot(running.session_owner.get())
	cwd := if request.cwd.len > 0 {
		some_text(request.cwd.clone())
	} else {
		assert session.binary_present
		session.binary_cwd.clone()
	}
	shell := host.terminal_shell(project.get(), &cwd)
	spec := terminal_spec(request, &session, shell)
	task := host.create_terminal_task(project.get(), spec)
	job := RunTerminalData{ running: running.owner.clone(), task: [task], workspace: running.workspace.clone(), project: project.downgrade(), sender: sender }
	drop_owned(project)
	drop_owned(workspace)
	return RunTerminalJob{ data: [job] }
}

pub fn (job RunTerminalJob) run(window &Window, host &Host) ! {
	defer { drop_owned(job) }
	if job.error.present { return error(job.error.text) }
	assert job.data.len == 1
	mut pid := ?u32(none)
	mut failure := OptionalText{}
	if value := run_terminal_body(&job.data[0], window, host) {
		pid = value
	} else {
		failure = some_text(err.msg())
	}
	host.send_pid(job.data[0].sender.get(), pid, failure)!
}

fn run_terminal_body(job &RunTerminalData, window &Window, host &Host) !u32 {
	assert job.task.len > 0
	terminal := host.await_terminal(job.task[0].get())!
	defer { drop_owned(terminal) }
	view := host.new_terminal_view(terminal.clone(), job.workspace.clone(), job.project.clone(), window)!
	weak := job.running.downgrade()
	host.running_update(&weak, RunningUpdate{ kind: .install_terminal, terminal: [view] }, window, host)!
	return host.terminal_pid(terminal.get()) or { return error('Terminal was spawned but PID was not available') }
}

fn resolve_templates(templates &[]TaskTemplate, context &TaskContext, host &Host) []ResolvedTask {
	id := 'debug-build-task'
	template := templates[0].clone()
	result := host.resolve_task(&template, &id, context)
	drop_owned(template)
	return result
}
