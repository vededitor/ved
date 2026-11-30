// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

pub fn confirm(modal &Modal, mut runtime Runtime) ! {
	core := modal.core.get()
	mut mode := Mode.default_mode
	mut distro := Text{}
	lock core.storage {
		mut state := &core.storage.states[0]
		mode = state.mode
		if mode == .create_remote_server && state.create_server.ssh_prompt.len > 0 {
			effect(&core.host, Request{ op: .prompt_confirm, handles: state.create_server.ssh_prompt.clone() })!
			return
		}
		if mode == .edit_nickname {
			text := state.edit_nickname.text.clone()
			write_settings_for(&state.workspace, &core.host, SettingsEdit{ kind: .nickname, index: server_index_ssh(state.edit_nickname.index), text: Text{ present: text.len > 0, value: text.clone() } })!
			reset_mode(mut state, .default_mode)
			focus_leases(&core.host, &state.focus)
			return
		}
		if mode == .add_wsl_distro { distro = state.wsl.selected_distro.clone() }
	}
	if mode == .create_remote_server { create_ssh_server(modal)! }
	if mode == .add_wsl_distro {
		assert distro.present
		connect_wsl_distro(modal, distro.value.clone())!
	}
	_ = runtime.tasks.len
}

pub fn picker_confirm(modal &Modal, secondary bool, mut runtime Runtime) ! {
	core := modal.core.get()
	mut actions := []Action{}
	rlock core.storage {
		state := &core.storage.states[0]
		index := state.picker.selected_index
		if index < 0 || index >= state.picker.matches.len { return }
		entry := state.picker.matches[index].clone()
		kind := match entry.kind {
			.add_server { ActionKind.create_server }
			.add_dev_container { ActionKind.create_container }
			.add_wsl { ActionKind.add_wsl }
			.project { ActionKind.open_project }
			.open_folder { ActionKind.open_folder }
			.view_server_options { ActionKind.view_options }
			else { ActionKind.none }
		}
		if kind == .none { return }
		if kind in [.create_server, .create_container, .add_wsl] {
			actions << Action{ kind: kind, host: core.host.clone(), target: [downgrade_modal(modal)] }
		} else {
			if entry.server < 0 || entry.server >= state.picker.state.servers.len { return }
			server := state.picker.state.servers[entry.server].clone()
			if kind == .open_project {
				if server.kind != .project || entry.project < 0 || entry.project >= server.projects.len {
					return
				}
				actions << Action{ kind: kind, target: [downgrade_modal(modal)], host: core.host.clone(), connection: server.connection.clone(), index: server.index, project: server.projects[entry.project].clone(), secondary: secondary }
			} else {
				if kind == .view_options && server.kind != .project { return }
				actions << Action{
					kind:       kind
					target:     [downgrade_modal(modal)]
					host:       core.host.clone()
					connection: entry_connection(&server)
					index:      server.index
					text:       if server.kind == .ssh_config {
						server.host.clone()
					} else {
						''.to_owned()
					}
					secondary:  server.kind == .ssh_config
				}
			}
		}
	}
	if actions.len > 0 { dispatch_action(actions[0].clone(), mut runtime)! }
}

pub fn dispatch_action(action Action, mut runtime Runtime) ! {
	if action.kind == .copy_address {
		copy_server_address(&action.workspace, &action.host, &action.text)!
		return
	}
	if action.kind == .learn_more {
		effect(&action.host, Request{ op: .open_url, text: 'https://zed.dev/docs/remote-development' })!
		return
	}
	if action.kind in [.confirm, .secondary_confirm] {
		effect(&action.host, Request{
			op:   .dispatch_action
			text: if action.kind == .confirm {
				'menu::Confirm'
			} else {
				'menu::SecondaryConfirm'
			}
		})!
		return
	}
	if action.target.len == 0 { return }
	modals := upgrade_modal(&action.target[0])
	if modals.values.len == 0 { return }
	modal := modals.values[0].clone()
	match action.kind {
		.modal_confirm { confirm(&modal, mut runtime)! }
		.cancel_notify {
			cancel(&modal)!
			core := modal.core.get()
			lock core.storage {
				notify(mut core.storage.states[0], &action.host)
			}
		}
		.create_server { enter_create_server(&modal)! }
		.create_container { init_dev_container_mode(&modal, mut runtime)! }
		.add_wsl { enter_add_wsl(&modal)! }
		.cancel, .config_dismiss { cancel(&modal)! }
		.config_confirm { dev_picker_confirm(&modal, false, mut runtime)! }
		.config_edit { dev_picker_confirm(&modal, true, mut runtime)! }
		.open_project {
			open_remote_project_entry(&modal, action.index, action.project.clone(), action.connection.clone(), action.secondary, mut runtime)!
		}
		.open_folder {
			core := modal.core.get()
			lock core.storage {
				dismiss(mut core.storage.states[0], &action.host)
			}
			mut index := action.index
			if action.secondary {
				index = server_index_ssh(create_host_from_ssh_config(&modal, &action.text)!)
			}
			create_remote_project(&modal, index, action.connection.clone(), mut runtime)!
		}
		.view_options { view_server_options(&modal, action.index, action.connection.clone())! }
		.delete_project { delete_remote_project(&modal, action.index, &action.project)! }
		.edit_nickname { enter_edit_nickname(&modal, SshServerIndex{ value: action.index.value })! }
		.remove_server {
			if action.index.kind == .ssh {
				remove_ssh_server(modal.clone(), SshServerIndex{ value: action.index.value }, action.text.clone(), mut runtime)!
			} else {
				remove_wsl_distro(modal.clone(), WslServerIndex{ value: action.index.value }, action.text.clone(), mut runtime)!
			}
		}
		.go_back {
			core := modal.core.get()
			lock core.storage {
				reset_mode(mut core.storage.states[0], .default_mode)
				focus_state(&core.storage.states[0], &action.host)
				notify(mut core.storage.states[0], &action.host)
			}
		}
		.open_log {
			effect(&action.host, Request{ op: .dispatch_action, text: 'OpenLog' })!
			core := modal.core.get()
			lock core.storage {
				dismiss(mut core.storage.states[0], &action.host)
				notify(mut core.storage.states[0], &action.host)
			}
		}
		.mouse_down {
			core := modal.core.get()
			rlock core.storage {
				focus_state(&core.storage.states[0], &action.host)
			}
		}
		.mouse_out {
			core := modal.core.get()
			lock core.storage {
				if core.storage.states[0].mode == .default_mode {
					dismiss(mut core.storage.states[0], &action.host)
				}
			}
		}
		else {}
	}
}
