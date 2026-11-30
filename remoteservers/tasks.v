// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

fn task_set_reply(mut task Task, reply Reply) ! {
	task.receivers.clear()
	task.replies.clear()
	if reply.state == .pending {
		if reply.handles.len != 1 {
			return error('pending remote-server operation requires one owned receiver')
		}
		task.receivers = reply.handles.clone()
	} else {
		task.replies << reply.clone()
	}
}

fn task_reply(mut task Task) Reply {
	if task.replies.len > 0 {
		reply := task.replies[0].clone()
		task.replies.clear()
		return reply
	}
	if task.receivers.len == 0 { return Reply{ state: .cancelled } }
	receiver := task.receivers[0].clone()
	reply := task.host.poll(task.host.context_id, &receiver) or { Reply{ state: .failed, text: err.msg() } }
	return retain_reply_context(&reply, &task.host)
}

fn start_request(mut task Task, request Request) ! {
	reply := call(&task.host, request) or { Reply{ state: .failed, text: err.msg() } }
	task_set_reply(mut task, reply)!
}

fn task_target(task &Task) Modals {
	if task.strong_target.len > 0 { return Modals{ values: task.strong_target.clone() } }
	if task.target.len == 0 { return Modals{} }
	return upgrade_modal(&task.target[0])
}

fn task_prompt(mut task Task, title string, error_text string, phase int) ! {
	task.phase = phase
	start_request(mut task, Request{ op: .critical_prompt, text: title, detail: error_text, paths: ['OK'], level: 'Critical' })!
}

pub fn update_matches(modal &Modal, query string) ! {
	core := modal.core.get()
	weak := downgrade_modal(modal)
	lock core.storage {
		mut state := &core.storage.states[0]
		state.picker.query = query.clone()
		state.picker.filter_generation++
		remove_task_kind(mut state, .filter)
		trimmed := rust_trim(&query)
		if trimmed.len == 0 {
			state.picker.state.filter_active = false
			state.picker.state.filtered_servers.clear()
			rebuild_matches(mut state.picker)
			notify(mut state, &core.host)
			return
		}
		mut task := Task{ kind: .filter, host: core.host.clone(), target: [weak.clone()], query: trimmed.clone(), filter_data: [state.picker.state.filter_data.clone()], generation: state.picker.filter_generation }
		start_request(mut task, Request{ op: .filter_async, text: trimmed.clone(), servers: state.picker.state.filter_data.get().servers.clone(), flags: [false] })!
		state.tasks << task
	}
}

pub fn create_ssh_server(modal &Modal) ! {
	core := modal.core.get()
	weak := downgrade_modal(modal)
	lock core.storage {
		mut state := &core.storage.states[0]
		input := get_text(&state.create_server.address)
		if input.len == 0 { return }
		parsed := call(&core.host, Request{ op: .parse_ssh, text: input.clone() }) or {
			state.create_server.address_error = Text{ present: true, value: 'could not parse: ${err.msg()}' }
			state.create_server.ssh_prompt.clear()
			remove_task_kind(mut state, .ssh_setup)
			return
		}
		prompt := required_handle(&core.host, Request{
			op:         .new_prompt
			connection: parsed.connection.clone()
			flags:      [
				false,
				false,
			]
		})!
		mut task := Task{ kind: .ssh_setup, host: core.host.clone(), target: [weak.clone()], workspace: state.workspace.clone(), connection: parsed.connection.clone(), captures: state.create_server.address_editor.clone() }
		start_request(mut task, Request{ op: .connect, text: 'setup', connection: parsed.connection.clone(), handles: prompt.values.clone() })!
		state.create_server.read_only = true
		state.create_server.address_error = Text{}
		state.create_server.ssh_prompt = prompt.values.clone()
		effect(&core.host, Request{ op: .editor_read_only, flags: [true], handles: state.create_server.address_editor.clone() })!
		remove_task_kind(mut state, .ssh_setup)
		state.tasks << task
	}
}

pub fn connect_wsl_distro(modal &Modal, distro string) ! {
	core := modal.core.get()
	if !core.host.is_windows { return error('WSL connection is only available on Windows') }
	weak := downgrade_modal(modal)
	lock core.storage {
		mut state := &core.storage.states[0]
		options := Connection{ kind: .wsl, distro_name: distro.clone() }
		prompt := required_handle(&core.host, Request{
			op:         .new_prompt
			connection: options.clone()
			flags:      [
				true,
				false,
			]
		})!
		mut task := Task{ kind: .wsl_setup, host: core.host.clone(), target: [weak.clone()], workspace: state.workspace.clone(), connection: options.clone(), captures: state.wsl.picker.clone() }
		start_request(mut task, Request{ op: .connect, text: 'setup', connection: options.clone(), handles: prompt.values.clone() })!
		state.wsl.connection_prompt = prompt.values.clone()
		remove_task_kind(mut state, .wsl_setup)
		state.tasks << task
	}
}

fn finish_setup(mut task Task, reply &Reply, mut state State) !bool {
	if reply.state == .failed && task.phase == 0 {
		log_message(&task.host, reply.text.clone())
		task_prompt(mut task, 'Failed to connect', reply.text.clone(), 1)!
		return false
	}
	if task.phase == 0 && reply.state == .ready && reply.handles.len > 0 {
		state.retained_connections << reply.handles[0].clone()
		if task.kind == .ssh_setup {
			log_message(&task.host, 'ssh server created')
			effect(&task.host, Request{ op: .telemetry, text: 'SSH Server Created' })!
			write_settings_for(&state.workspace, &task.host, SettingsEdit{ kind: .add_ssh, connection: task.connection.clone() })!
		} else {
			effect(&task.host, Request{ op: .telemetry, text: 'WSL Distro Added' })!
			workspace := weak_handles_upgrade(&state.workspace)
			if workspace.values.len == 0 {
				log_message(&task.host, 'workspace is no longer available')
				return true
			}
			effect(&task.host, Request{ op: .add_wsl_distro, handles: workspace.values.clone(), connection: task.connection.clone() })!
		}
		reset_mode(mut state, .default_mode)
		focus_state(state, &task.host)
		notify(mut state, &task.host)
		return true
	}
	if task.kind == .ssh_setup {
		state.mode = .create_remote_server
		state.create_server.read_only = false
		state.create_server.address_error = Text{}
		state.create_server.ssh_prompt.clear()
		effect(&task.host, Request{ op: .editor_read_only, flags: [false], handles: task.captures.clone() })!
	} else {
		state.mode = .add_wsl_distro
		state.wsl.connection_prompt.clear()
	}
	notify(mut state, &task.host)
	return true
}

pub fn poll_modal(modal &Modal) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		if state.deferred_refresh {
			state.deferred_refresh = false
			refresh_state(mut state, &core.host)!
		}
		count := state.tasks.len
		for _ in 0 .. count {
			if state.tasks.len == 0 { break }
			mut task := state.tasks.pop_left()
			done := run_retained_task(mut task, mut state) or {
				log_message(&core.host, err.msg())
				true
			}
			if done { consume_task(task) } else { state.tasks << task }
		}
	}
}

fn run_retained_task(mut task Task, mut state State) !bool {
	if task.kind == .watch { return poll_watch(mut task, mut state) }
	if task.kind == .filter && task.generation != state.picker.filter_generation { return true }
	reply := task_reply(mut task)
	if reply.state == .pending { return false }
	match task.kind {
		.filter {
			if reply.state == .ready {
				state.picker.state.filter_active = true
				state.picker.state.filtered_servers = reply.filters.clone()
				rebuild_matches(mut state.picker)
				notify(mut state, &task.host)
			}
			return true
		}
		.ssh_setup, .wsl_setup { return finish_setup(mut task, &reply, mut state) }
		.project_paths { return finish_project_paths(mut task, &reply, mut state) }
		else { return error('detached task stored in modal') }
	}
}

pub fn poll_runtime(mut runtime Runtime) ! {
	count := runtime.tasks.len
	for _ in 0 .. count {
		mut task := runtime.tasks.pop_left()
		done := run_detached_task(mut task) or {
			log_message(&task.host, err.msg())
			true
		}
		if done { consume_task(task) } else { runtime.tasks << task }
	}
}

fn run_detached_task(mut task Task) !bool {
	if task.kind == .create_project && task.phase == 0 { return begin_create_project(mut task) }
	if task.kind == .open_config && task.phase == 0 { return begin_open_config(mut task) }
	reply := task_reply(mut task)
	if reply.state == .pending { return false }
	match task.kind {
		.open_saved { return finish_open_saved(mut task, &reply) }
		.container { return finish_container(mut task, &reply) }
		.create_project { return finish_create_project(mut task, &reply) }
		.remove_ssh, .remove_wsl { return finish_remove_server(mut task, &reply) }
		.open_config {
			if reply.state == .failed { log_message(&task.host, reply.text.clone()) }
			return true
		}
		else { return error('retained task stored in detached runtime') }
	}
}

pub fn spawn_ssh_config_watch(modal &Modal) ! {
	core := modal.core.get()
	weak := downgrade_modal(modal)
	user_path := call(&core.host, Request{ op: .user_ssh_config_path })!
	log_message(&core.host, 'SSH: Watching User Config at: ${user_path.detail}')
	user := call(&core.host, Request{ op: .watch_user_config, text: user_path.text.clone(), handles: user_path.handles.clone() })!
	if user.handles.len != 2 {
		return error('watch adapter must retain both stream and background watcher')
	}
	mut task := Task{ kind: .watch, host: core.host.clone(), target: [weak.clone()], receivers: [user.handles[0].clone()], captures: [user.handles[1].clone()], global_finished: !core.host.has_global_ssh_config }
	if core.host.has_global_ssh_config {
		global_path := call(&core.host, Request{ op: .global_ssh_config_path })!
		log_message(&core.host, 'SSH: Watching Global Config at: ${global_path.detail}')
		global := call(&core.host, Request{ op: .watch_global_config, text: global_path.text.clone(), handles: global_path.handles.clone() })!
		if global.handles.len != 2 {
			return error('global watch adapter must retain both stream and background watcher')
		}
		task.global_receiver = [global.handles[0].clone()]
		task.captures << global.handles[1].clone()
	} else {
		log_message(&core.host, 'SSH: No Global Config defined.')
	}
	lock core.storage {
		remove_task_kind(mut core.storage.states[0], .watch)
		core.storage.states[0].tasks << task
	}
}

fn poll_watch(mut task Task, mut state State) !bool {
	for _ in 0 .. 2 {
		global := task.watch_next_global
		task.watch_next_global = !task.watch_next_global
		if (global && task.global_finished) || (!global && task.user_finished) { continue }
		receiver := if global { task.global_receiver[0].clone() } else { task.receivers[0].clone() }
		reply := task.host.poll(task.host.context_id, &receiver)!
		if reply.state == .pending { continue }
		if reply.state in [.cancelled, .failed] {
			if global { task.global_finished = true } else { task.user_finished = true }
			continue
		}
		parsed := call(&task.host, Request{ op: .parse_ssh_hosts, text: reply.text.clone() })!
		if global {
			task.global_hosts = sorted_unique(&parsed.paths)
		} else {
			task.user_hosts = sorted_unique(&parsed.paths)
		}
		mut all_hosts := task.global_hosts.clone()
		all_hosts << task.user_hosts.clone()
		state.ssh_config_servers = sorted_unique(&all_hosts)
		refresh_state(mut state, &task.host)!
		notify(mut state, &task.host)
		break
	}
	return task.user_finished && task.global_finished
}
