// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

import sync.arc

pub fn new_inner(host Host, workspace WeakLease, app_state WeakLease, create_new_window bool, mode Mode) !Modal {
	validate_host(&host)!
	settings_reply := call(&host, Request{ op: .read_settings })!
	focus := required_handle(&host, Request{ op: .new_focus })!
	picker := required_handle(&host, Request{
		op:    .new_picker
		text:  'remote'
		flags: [
			true,
			true,
			true,
		]
	})!
	subscriptions := handles(&host, Request{ op: .subscribe, text: 'settings-and-picker-dismiss' })!
	if subscriptions.values.len != 2 {
		return error('modal requires settings and picker-dismiss subscriptions')
	}
	config_hosts := []string{}
	state := State{ mode: mode, focus: focus.values.clone(), default_picker: picker.values.clone(), picker: picker_new(&settings_reply.settings, &config_hosts, false, true, host.is_windows), workspace: [workspace], app_state: [app_state], create_new_window: create_new_window, read_ssh_config: settings_reply.settings.read_ssh_config, subscriptions: subscriptions.values.clone() }
	modal := Modal{ core: arc.new(ModalCore{ host: host.clone(), storage: Storage{ states: [state] } }) }
	if settings_reply.settings.read_ssh_config { spawn_ssh_config_watch(&modal)! }
	return modal
}

pub fn new_modal(host Host, workspace WeakLease, app_state WeakLease, create_new_window bool) !Modal {
	return new_inner(host, workspace, app_state, create_new_window, .default_mode)
}

pub fn new_wsl(host Host, workspace WeakLease, app_state WeakLease, create_new_window bool) !Modal {
	if !host.is_windows { return error('WSL modal is only available on Windows') }
	modal := new_inner(host, workspace, app_state, create_new_window, .add_wsl_distro)!
	core := modal.core.get()
	lock core.storage {
		core.storage.states[0].wsl = add_wsl_new(&core.host)!
	}
	return modal
}

pub fn popover(host Host, workspace WeakLease, app_state WeakLease, create_new_window ?bool) !Modal {
	mut preference := false
	if requested := create_new_window {
		preference = requested
	} else {
		reply := call(&host, Request{ op: .default_open_in_new_window })!
		preference = reply.flag
	}
	modal := new_modal(host, workspace, app_state, preference)!
	core := modal.core.get()
	rlock core.storage {
		focus_state(&core.storage.states[0], &core.host)
	}
	return modal
}

pub fn create_server_new(host &Host) !CreateRemoteServer {
	editor := required_handle(host, Request{ op: .new_editor, text: 'single-line' })!
	focus_leases(host, &editor.values)
	return CreateRemoteServer{ address_editor: editor.values.clone() }
}

pub fn create_container_new(progress DevContainerCreationProgress, host &Host) !CreateRemoteDevContainer {
	first := required_handle(host, Request{ op: .new_focus })!
	second := required_handle(host, Request{ op: .new_focus })!
	return CreateRemoteDevContainer{
		progress: progress
		entries:  [
			first.values[0].clone(),
			second.values[0].clone(),
		]
	}
}

pub fn add_wsl_new(host &Host) !AddWslDistro {
	picker := required_handle(host, Request{ op: .new_picker, text: 'wsl', flags: [true] })!
	effect(host, Request{ op: .subscribe, text: 'wsl-selected-confirm-and-dismiss-cancel', handles: picker.values.clone(), flags: [true] })!
	return AddWslDistro{ picker: picker.values.clone() }
}

pub fn edit_nickname_new(index SshServerIndex, host &Host) !EditNicknameState {
	settings := call(host, Request{ op: .read_settings })!
	editor := required_handle(host, Request{ op: .new_editor, text: 'single-line' })!
	mut starting := ''
	if index.value >= 0 && index.value < settings.settings.ssh_connections.len {
		nick := settings.settings.ssh_connections[index.value].nickname.clone()
		if nick.present && nick.value.len > 0 { starting = nick.value.clone() }
	}
	effect(host, Request{ op: .editor_set_placeholder, text: 'Add a nickname for this server', handles: editor.values.clone() })!
	if starting.len > 0 {
		effect(host, Request{ op: .editor_set_text, text: starting.clone(), handles: editor.values.clone() })!
	}
	focus_leases(host, &editor.values)
	return EditNicknameState{ index: index, editor: editor.values.clone(), text: starting.clone() }
}

pub fn workspace_flags(workspace &[]WeakLease, host &Host) (bool, bool) {
	owners := weak_handles_upgrade(workspace)
	if owners.values.len == 0 { return false, true }
	reply := call(host, Request{ op: .workspace_snapshot, handles: owners.values.clone() }) or { return false, true }
	return reply.flag, reply.second_flag
}

fn refresh_state(mut state State, host &Host) ! {
	settings := call(host, Request{ op: .read_settings })!
	has_project, is_local := workspace_flags(&state.workspace, host)
	picker_reload(mut state.picker, &settings.settings, &state.ssh_config_servers, has_project, is_local, host)!
	effect(host, Request{ op: .notify, text: 'picker-refresh', handles: state.default_picker.clone() })!
}

pub fn refresh_default_picker(modal &Modal) ! {
	core := modal.core.get()
	lock core.storage {
		refresh_state(mut core.storage.states[0], &core.host)!
	}
}

pub fn settings_changed(modal &Modal) ! {
	core := modal.core.get()
	settings := call(&core.host, Request{ op: .read_settings })!
	mut start_watch := false
	lock core.storage {
		mut state := &core.storage.states[0]
		if state.read_ssh_config != settings.settings.read_ssh_config {
			state.read_ssh_config = settings.settings.read_ssh_config
			remove_task_kind(mut state, .watch)
			if state.read_ssh_config {
				start_watch = true
			} else {
				state.ssh_config_servers.clear()
			}
		}
		refresh_state(mut state, &core.host)!
	}
	if start_watch { spawn_ssh_config_watch(modal)! }
}

fn remove_task_kind(mut state State, kind TaskKind) {
	for i := state.tasks.len - 1; i >= 0; i-- {
		if state.tasks[i].kind == kind { state.tasks.delete(i) }
	}
}

fn reset_mode(mut state State, mode Mode) {
	remove_task_kind(mut state, .ssh_setup)
	remove_task_kind(mut state, .wsl_setup)
	remove_task_kind(mut state, .project_paths)
	state.create_server = CreateRemoteServer{}
	state.wsl = AddWslDistro{}
	state.edit_nickname = EditNicknameState{}
	state.view_options = ViewServerOptionsState{}
	state.container = CreateRemoteDevContainer{}
	state.project_picker = ProjectPicker{}
	state.mode = mode
}

pub fn on_before_dismiss(modal &Modal) bool {
	core := modal.core.get()
	rlock core.storage {
		return core.storage.states[0].allow_dismissal
	}
}

pub fn focus_handle(modal &Modal) Leases {
	core := modal.core.get()
	rlock core.storage {
		state := &core.storage.states[0]
		return match state.mode {
			.default_mode { Leases{ values: state.default_picker.clone() } }
			.project_picker { Leases{ values: state.project_picker.picker.clone() } }
			else { Leases{ values: state.focus.clone() } }
		}
	}
}

pub fn get_text(value &string) string { return rust_trim(value) }

pub fn set_editor_text(modal &Modal, text string) {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		if state.mode == .edit_nickname { state.edit_nickname.text = text.clone() }
		if state.mode == .create_remote_server && !state.create_server.read_only {
			state.create_server.address = text.clone()
		}
	}
}

pub fn select_match(modal &Modal, index int) {
	core := modal.core.get()
	lock core.storage {
		core.storage.states[0].picker.selected_index = index
	}
}

pub fn set_wsl_distro(modal &Modal, distro string) {
	core := modal.core.get()
	lock core.storage {
		core.storage.states[0].wsl.selected_distro = Text{ present: true, value: distro }
	}
}

pub fn view_server_options(modal &Modal, index ServerIndex, connection Connection) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		if (index.kind == .ssh && connection.kind != .ssh) || (index.kind == .wsl && connection.kind != .wsl) {
			log_message(&core.host, 'server index and connection options mismatch')
			reset_mode(mut state, .default_mode)
			return
		}
		mut entries := []Lease{}
		for _ in 0 .. if index.kind == .ssh { 4 } else { 2 } {
			focus := required_handle(&core.host, Request{ op: .new_focus })!
			entries << focus.values[0].clone()
		}
		reset_mode(mut state, .view_server_options)
		state.view_options = ViewServerOptionsState{ index: index, connection: connection.clone(), entries: entries.clone() }
		focus_state(state, &core.host)
		notify(mut state, &core.host)
	}
}

pub fn options_entries(options &ViewServerOptionsState) Leases {
	return Leases{ values: options.entries.clone() }
}

pub fn view_in_progress_dev_container(modal &Modal) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		state.allow_dismissal = false
		reset_mode(mut state, .create_remote_dev_container)
		state.container = create_container_new(DevContainerCreationProgress{ kind: .creating }, &core.host)!
		focus_state(state, &core.host)
		notify(mut state, &core.host)
	}
}

pub fn cancel(modal &Modal) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		if state.mode == .default_mode {
			dismiss(mut state, &core.host)
			return
		}
		if state.mode == .create_remote_server && state.create_server.ssh_prompt.len > 0 {
			text := state.create_server.address.clone()
			fresh := create_server_new(&core.host)!
			reset_mode(mut state, .create_remote_server)
			state.create_server = fresh.clone()
			state.create_server.address = text.clone()
			effect(&core.host, Request{ op: .editor_set_text, text: text.clone(), handles: state.create_server.address_editor.clone() })!
			notify(mut state, &core.host)
			return
		}
		if state.mode == .create_remote_dev_container && state.container.progress.kind == .error {
			dismiss(mut state, &core.host)
			return
		}
		state.allow_dismissal = true
		reset_mode(mut state, .default_mode)
		focus_state(state, &core.host)
		notify(mut state, &core.host)
	}
}

pub fn enter_create_server(modal &Modal) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		fresh := create_server_new(&core.host)!
		reset_mode(mut state, .create_remote_server)
		state.create_server = fresh.clone()
		notify(mut state, &core.host)
	}
}

pub fn enter_edit_nickname(modal &Modal, index SshServerIndex) ! {
	core := modal.core.get()
	lock core.storage {
		mut state := &core.storage.states[0]
		fresh := edit_nickname_new(index, &core.host)!
		reset_mode(mut state, .edit_nickname)
		state.edit_nickname = fresh.clone()
		notify(mut state, &core.host)
	}
}

pub fn enter_add_wsl(modal &Modal) ! {
	core := modal.core.get()
	if !core.host.is_windows { return }
	lock core.storage {
		mut state := &core.storage.states[0]
		fresh := add_wsl_new(&core.host)!
		reset_mode(mut state, .add_wsl_distro)
		state.wsl = fresh.clone()
		notify(mut state, &core.host)
	}
}
