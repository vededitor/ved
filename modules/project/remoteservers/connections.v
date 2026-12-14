// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

pub fn open_remote_project_entry(modal &Modal, _ ServerIndex, project RemoteProject, connection Connection, secondary bool, mut runtime Runtime) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		workspace := weak_handles_upgrade(&state.workspace)
		if workspace.values.len == 0 {
			log_message(&core.host, 'workspace is no longer available')
			return
		}
		app := call(&core.host, Request{ op: .workspace_snapshot, handles: workspace.values.clone() })!
		if app.handles.len == 0 { return error('workspace snapshot must retain AppState') }
		dismiss(mut state, &core.host)
		replace := state.create_new_window == secondary && core.host.window_is_multiworkspace
		mut task := Task{ kind: .open_saved, host: core.host.clone(), captures: [app.handles[0].clone()], connection: connection.clone(), project: project.clone(), replace_window: replace }
		start_request(mut task, Request{ op: .open_remote, handles: task.captures.clone(), connection: connection.clone(), paths: project.paths.clone(), replace_window: replace })!
		runtime.tasks << task
	}
}

fn finish_open_saved(mut task Task, reply &Reply) !bool {
	if task.phase == 0 && reply.state == .failed {
		log_message(&task.host, 'Failed to connect: ${reply.text}')
		task_prompt(mut task, 'Failed to connect', reply.text.clone(), 1)!
		return false
	}
	return true
}

pub fn create_remote_project(modal &Modal, index ServerIndex, connection Connection, mut runtime Runtime) ! {
	core := modal.core.get()
	rlock core.storage {
		state := &core.storage.states[0]
		if !weak_handles_alive(&state.workspace) { return }
		runtime.tasks << Task{ kind: .create_project, host: core.host.clone(), workspace: state.workspace.clone(), index: index, connection: connection.clone(), create_new_window: state.create_new_window }
	}
}

fn begin_create_project(mut task Task) !bool {
	workspace := weak_handles_upgrade(&task.workspace)
	if workspace.values.len == 0 { return true }
	app := call(&task.host, Request{ op: .workspace_snapshot, handles: workspace.values.clone() })!
	if app.handles.len == 0 { return error('workspace snapshot must retain AppState') }
	task.captures = [app.handles[0].clone()]
	effect(&task.host, Request{ op: .new_connection_modal, connection: task.connection.clone(), handles: workspace.values.clone() })!
	prompt := call(&task.host, Request{ op: .active_connection_modal, handles: workspace.values.clone() })!
	// Another copy can replace the modal between toggling and looking it up.
	if prompt.handles.len == 0 { return true }
	task.phase = 1
	start_request(mut task, Request{ op: .connect, text: 'setup', connection: task.connection.clone(), handles: prompt.handles.clone() })!
	return false
}

fn finish_create_project(mut task Task, reply &Reply) !bool {
	if task.phase == 1 && reply.state == .failed {
		log_message(&task.host, reply.text.clone())
		task_prompt(mut task, 'Failed to connect', reply.text.clone(), 2)!
		return false
	}
	if task.phase in [1, 2] {
		workspace := weak_handles_upgrade(&task.workspace)
		if workspace.values.len == 0 { return true }
		effect(&task.host, Request{ op: .finish_connection_modal, handles: workspace.values.clone() })!
		if task.phase == 2 || reply.state != .ready || reply.handles.len == 0 {
			effect(&task.host, Request{ op: .toggle_default_modal, handles: workspace.values.clone(), flags: [task.create_new_window] })!
			return true
		}
		task.path_style = reply.path_style
		mut captures := task.captures.clone()
		captures << reply.handles[0].clone()
		project := required_handle(&task.host, Request{ op: .new_remote_project, handles: captures.clone(), flags: [true] })!
		task.captures << project.values[0].clone()
		task.phase = 3
		start_request(mut task, Request{ op: .resolve_home, text: '~', handles: project.values.clone() })!
		return false
	}
	if task.phase == 3 {
		home := if reply.state == .ready && reply.flag {
			reply.text.clone()
		} else if task.path_style == .unix {
			'/'.to_owned()
		} else {
			'C:\\'.to_owned()
		}
		workspace := weak_handles_upgrade(&task.workspace)
		if workspace.values.len == 0 { return true }
		effect(&task.host, Request{ op: .toggle_project_picker, handles: task.captures.clone(), connection: task.connection.clone(), index: task.index, text: home.clone(), flags: [task.create_new_window], detail: path_style_name(task.path_style) })!
		return true
	}
	return true
}

fn path_style_name(style PathStyle) string {
	if style == .unix { return 'Unix' }
	return 'Windows'
}

pub fn project_picker_new(modal &Modal, create_new_window bool, index ServerIndex, connection Connection, project Lease, home_dir string) ! {
	core := modal.core.get()
	weak := downgrade_modal(modal)
	// Both the initial query and relative_to are the remote home, not client cwd.
	created := call(&core.host, Request{
		op:      .new_project_picker
		text:    home_dir.clone()
		detail:  home_dir.clone()
		handles: [project.clone()]
		flags:   [
			false,
			true,
			true,
		]
	})!
	if created.handles.len != 2 {
		return error('project picker requires picker and owned path receiver')
	}
	mut connection_string := ''
	if connection.kind == .ssh {
		formatted := call(&core.host, Request{ op: .ssh_connection_string, connection: connection.clone() })!
		connection_string = formatted.text.clone()
	} else if connection.kind == .wsl {
		connection_string = connection.distro_name.clone()
	}
	lock core.storage {
		mut state := &core.storage.states[0]
		reset_mode(mut state, .project_picker)
		state.project_picker = ProjectPicker{ create_new_window: create_new_window, index: index, connection: connection.clone(), connection_string: connection_string.clone(), project: [project.clone()], home_dir: home_dir.clone(), picker: [created.handles[0].clone()] }
		state.tasks << Task{ kind: .project_paths, host: core.host.clone(), target: [weak.clone()], workspace: state.workspace.clone(), receivers: [created.handles[1].clone()], captures: [project.clone()], index: index, connection: connection.clone(), create_new_window: create_new_window }
		notify(mut state, &core.host)
	}
}

pub fn project_picker_modal(host Host, workspace WeakLease, app_state WeakLease, create_new_window bool, index ServerIndex, connection Connection, project Lease, home_dir string) !Modal {
	modal := new_modal(host, workspace, app_state, create_new_window)!
	project_picker_new(&modal, create_new_window, index, connection, project, home_dir)!
	return modal
}

pub fn project_picker_focus_handle(picker &ProjectPicker) Leases {
	return Leases{ values: picker.picker.clone() }
}

fn finish_project_paths(mut task Task, reply &Reply, mut state State) !bool {
	if task.phase == 0 {
		workspace := weak_handles_upgrade(&task.workspace)
		if workspace.values.len == 0 { return true }
		if reply.state != .ready || !reply.flag {
			effect(&task.host, Request{ op: .toggle_default_modal, flags: [task.create_new_window], handles: workspace.values.clone() })!
			return true
		}
		app := call(&task.host, Request{ op: .workspace_snapshot, handles: workspace.values.clone() })!
		if app.handles.len == 0 { return true }
		task.captures << app.handles[0].clone()
		task.phase = 1
		start_request(mut task, Request{ op: .determine_paths, handles: [task.captures[0].clone()], paths: reply.paths.clone() })!
		return false
	}
	if task.phase == 1 {
		if reply.state != .ready {
			if reply.state == .failed { log_message(&task.host, reply.text.clone()) }
			return true
		}
		task.project = RemoteProject{ paths: reply.paths.clone() }
		task.positions = reply.positions.clone()
		settings_reply := call(&task.host, Request{ op: .read_settings })!
		mut settings := settings_reply.settings.clone()
		edit := SettingsEdit{ kind: .add_project, index: task.index, project: task.project.clone() }
		apply_settings_edit(mut settings, &edit)
		effect(&task.host, Request{ op: .write_settings, handles: [task.captures[1].clone()], settings: settings.clone() }) or { log_message(&task.host, err.msg()) }
		if task.create_new_window {
			options := call(&task.host, Request{ op: .build_window_options, handles: [task.captures[1].clone()] }) or {
				log_message(&task.host, err.msg())
				return true
			}
			window := call(&task.host, Request{ op: .open_window, handles: task.captures.clone(), paths: options.paths.clone() }) or {
				log_message(&task.host, err.msg())
				return true
			}
			if window.handles.len == 0 { return true }
			task.captures << window.handles[0].clone()
			effect(&task.host, Request{ op: .telemetry, text: 'SSH Project Created' })!
		} else if !task.host.window_is_multiworkspace {
			return true
		}
		task.phase = 2
		start_request(mut task, Request{ op: .open_existing, handles: task.captures.clone(), paths: task.project.paths.clone(), connection: task.connection.clone(), replace_window: !task.create_new_window })!
		return false
	}
	if task.phase == 2 {
		if reply.state == .ready {
			count := if reply.items.len < task.positions.len {
				reply.items.len
			} else {
				task.positions.len
			}
			for i in 0 .. count {
				navigate_opened_item(&task.host, &reply.items[i], &task.positions[i])
			}
		} else if reply.state == .failed {
			log_message(&task.host, reply.text.clone())
		}
		dismiss(mut state, &task.host)
		return true
	}
	return true
}

fn navigate_opened_item(host &Host, item &OpenedItem, position &PathPosition) {
	if !item.editor || !item.singleton || item.lease.len == 0 { return }
	if row := position.row {
		column := position.column or { u32(0) }
		effect(host, Request{
			op:      .navigate_editor
			handles: item.lease.clone()
			row:     if row == 0 {
				0
			} else {
				row - 1
			}
			column:  if column == 0 { 0 } else { column - 1 }
		}) or {}
	}
}

pub fn remove_ssh_server(modal Modal, index SshServerIndex, address string, mut runtime Runtime) ! {
	begin_remove_server(modal, server_index_ssh(index), address, mut runtime)!
}

pub fn remove_wsl_distro(modal Modal, index WslServerIndex, distro string, mut runtime Runtime) ! {
	begin_remove_server(modal, server_index_wsl(index), distro, mut runtime)!
}

fn begin_remove_server(modal Modal, index ServerIndex, name string, mut runtime Runtime) ! {
	core := modal.core.get()
	message := if index.kind == .ssh {
		'Remove server `${name}`?'
	} else {
		'Remove WSL distro `${name}`?'
	}
	mut task := Task{ kind: if index.kind == .ssh { .remove_ssh } else { .remove_wsl }, host: core.host.clone(), strong_target: [modal.clone()], index: index }
	start_request(mut task, Request{
		op:    .warning_prompt
		level: 'Warning'
		text:  message
		paths: [
			'Yes, remove it',
			'No, keep it',
		]
	})!
	runtime.tasks << task
}

fn finish_remove_server(mut task Task, reply &Reply) !bool {
	if reply.state != .ready { return true }
	if number := reply.number {
		if number != 0 { return true }
		modals := task_target(task)
		if modals.values.len == 0 { return true }
		modal := modals.values[0].clone()
		if task.kind == .remove_ssh {
			delete_ssh_server(&modal, SshServerIndex{ value: task.index.value })!
		} else {
			delete_wsl_distro(&modal, WslServerIndex{ value: task.index.value })!
		}
		core := modal.core.get()
		lock core.storage {
			reset_mode(mut core.storage.states[0], .default_mode)
			notify(mut core.storage.states[0], &task.host)
		}
	}
	return true
}
