// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

pub fn new_dev_container(host Host, workspace WeakLease, app_state Lease, configs Configs, context Leases, mut runtime Runtime) !Modal {
	modal := new_inner(host, workspace, downgrade_lease(&app_state), false, .create_remote_dev_container)!
	core := modal.core.get()
	if configs.values.len > 1 {
		lock core.storage {
			setup_config_selection(mut core.storage.states[0], &core.host, &configs.values)!
		}
	} else {
		lock core.storage {
			core.storage.states[0].container = create_container_new(DevContainerCreationProgress{ kind: .creating }, &core.host)!
		}
		if context.values.len > 0 {
			open_dev_container(&modal, configs.clone(), app_state.clone(), context.values[0].clone(), mut runtime)!
			view_in_progress_dev_container(&modal)!
		} else {
			log_message(&core.host, 'No active project directory for Dev Container')
		}
	}
	return modal
}

fn setup_config_selection(mut state State, host &Host, configs &[]DevContainerConfig) ! {
	picker := required_handle(host, Request{ op: .new_picker, text: 'dev-container', flags: [true] })!
	state.dev_picker = dev_picker_new(configs.clone())
	state.dev_container_picker = picker.values.clone()
	reset_mode(mut state, .create_remote_dev_container)
	state.container = create_container_new(DevContainerCreationProgress{ kind: .selecting_config }, host)!
}

pub fn init_dev_container_mode(modal &Modal, mut runtime Runtime) ! {
	core := modal.core.get()
	mut configs := []DevContainerConfig{}
	mut context := []Lease{}
	rlock core.storage {
		workspace := weak_handles_upgrade(&core.storage.states[0].workspace)
		if workspace.values.len > 0 {
			found := call(&core.host, Request{ op: .find_configs, handles: workspace.values.clone() }) or { Reply{} }
			configs = found.configs.clone()
			if configs.len <= 1 {
				workspace_info := call(&core.host, Request{ op: .workspace_snapshot, text: 'dev-container-context', handles: workspace.values.clone() }) or { Reply{} }
				context = workspace_info.handles.clone()
			}
		}
	}
	if configs.len > 1 {
		lock core.storage {
			setup_config_selection(mut core.storage.states[0], &core.host, &configs)!
			notify(mut core.storage.states[0], &core.host)
		}
	} else if context.len >= 2 {
		open_dev_container(modal, Configs{ values: configs.clone() }, context[0].clone(), context[1].clone(), mut runtime)!
		view_in_progress_dev_container(modal)!
	} else {
		log_message(&core.host, 'No active project directory for Dev Container')
	}
}

pub fn dev_picker_confirm(modal &Modal, secondary bool, mut runtime Runtime) ! {
	core := modal.core.get()
	mut selected := []DevContainerConfig{}
	mut context := []Lease{}
	rlock core.storage {
		state := &core.storage.states[0]
		index := state.dev_picker.selected_index
		if index >= 0 && index < state.dev_picker.matching_candidates.len {
			selected << state.dev_picker.matching_candidates[index].clone()
		}
		if !secondary {
			workspace := weak_handles_upgrade(&state.workspace)
			if workspace.values.len > 0 {
				workspace_info := call(&core.host, Request{ op: .workspace_snapshot, text: 'dev-container-context', handles: workspace.values.clone() }) or { Reply{} }
				context = workspace_info.handles.clone()
			}
		}
	}
	if secondary {
		edit_in_dev_container_json(modal, Configs{ values: selected.clone() }, mut runtime)!
	} else if context.len >= 2 {
		open_dev_container(modal, Configs{ values: selected.clone() }, context[0].clone(), context[1].clone(), mut runtime)!
		view_in_progress_dev_container(modal)!
	} else {
		log_message(&core.host, 'No active project directory for Dev Container')
	}
}

pub fn dev_picker_dismissed(modal &Modal) ! { cancel(modal)! }

pub fn edit_in_dev_container_json(modal &Modal, configs Configs, mut runtime Runtime) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		workspace := weak_handles_upgrade(&state.workspace)
		if workspace.values.len == 0 {
			dismiss(mut state, &core.host)
			notify(mut state, &core.host)
			return
		}
		path := if configs.values.len > 0 {
			configs.values[0].config_path.clone()
		} else {
			'.devcontainer/devcontainer.json'.to_owned()
		}
		open_config_in_workspace(state, &core.host, &workspace.values, &path, mut runtime)!
		dismiss(mut state, &core.host)
		notify(mut state, &core.host)
	}
}

fn open_config_in_workspace(state &State, host &Host, workspace &[]Lease, path &string, mut runtime Runtime) ! {
	trees := call(host, Request{ op: .visible_worktrees, handles: workspace.clone() })!
	mut selected := []Lease{}
	for tree in trees.worktrees {
		if tree.root_exists && tree.is_dir {
			selected = tree.lease.clone()
			break
		}
	}
	if selected.len == 0 { return }
	relative := call(host, Request{ op: .relative_path, text: path.clone(), detail: 'Unix' }) or {
		log_message(host, 'Invalid devcontainer path: ${*path} - ${err.msg()}')
		return
	}
	runtime.tasks << Task{ kind: .open_config, host: host.clone(), workspace: state.workspace.clone(), query: relative.text.clone(), captures: selected.clone() }
}

fn begin_open_config(mut task Task) !bool {
	workspace := weak_handles_upgrade(&task.workspace)
	if workspace.values.len == 0 { return true }
	mut captures := workspace.values.clone()
	captures << task.captures.clone()
	task.phase = 1
	start_request(mut task, Request{ op: .open_path, text: task.query.clone(), handles: captures.clone(), flags: [true] })!
	return false
}

pub fn open_dev_container(modal &Modal, configs Configs, app_state Lease, context Lease, mut runtime Runtime) ! {
	core := modal.core.get()
	mut task := Task{ kind: .container, host: core.host.clone(), target: [downgrade_modal(modal)], weak_app: [downgrade_lease(&app_state)], captures: [context.clone()], config: configs.values.clone(), replace_window: core.host.window_is_multiworkspace }
	start_request(mut task, Request{ op: .environment, handles: [context.clone()] })!
	runtime.tasks << task
}

fn finish_container(mut task Task, reply &Reply) !bool {
	if task.phase == 0 {
		if reply.state == .cancelled { return true }
		task.phase = 1
		start_request(mut task, Request{ op: .start_container, configs: task.config.clone(), handles: task.captures.clone(), text: reply.text.clone(), paths: reply.paths.clone() })!
		return false
	}
	if task.phase == 1 {
		if reply.state == .failed {
			log_message(&task.host, 'Failed to start dev container: ${reply.text}')
			task.query = reply.text.clone()
			task_prompt(mut task, 'Failed to start Dev Container. See logs for details', reply.text.clone(), 2)!
			return false
		}
		if reply.state != .ready { return true }
		for extension in reply.connection.extension_ids {
			log_message(&task.host, 'Installing extension ${extension} from devcontainer')
			effect(&task.host, Request{ op: .install_extension, text: extension.clone() }) or { log_message(&task.host, err.msg()) }
		}
		container_dismiss_target(task)
		app := weak_handles_upgrade(&task.weak_app)
		if app.values.len == 0 { return true }
		task.phase = 3
		task.captures << app.values[0].clone()
		start_request(mut task, Request{ op: .open_remote, connection: reply.connection.clone(), paths: [reply.text.clone()], replace_window: task.replace_window, handles: [app.values[0].clone()] })!
		return false
	}
	if task.phase == 2 {
		container_error_target(task)!
		return true
	}
	if task.phase == 3 && reply.state == .failed {
		log_message(&task.host, 'Failed to connect: ${reply.text}')
		task_prompt(mut task, 'Failed to connect', reply.text.clone(), 4)!
		return false
	}
	return true
}

fn container_dismiss_target(task &Task) {
	modals := task_target(task)
	if modals.values.len == 0 { return }
	core := modals.values[0].core.get()
	lock core.storage {
		core.storage.states[0].allow_dismissal = true
		dismiss(mut core.storage.states[0], &task.host)
	}
}

fn container_error_target(task &Task) ! {
	modals := task_target(task)
	if modals.values.len == 0 { return }
	core := modals.values[0].core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		state.allow_dismissal = true
		reset_mode(mut state, .create_remote_dev_container)
		state.container = create_container_new(DevContainerCreationProgress{ kind: .error, message: task.query.clone() }, &task.host)!
		focus_state(state, &task.host)
	}
}
