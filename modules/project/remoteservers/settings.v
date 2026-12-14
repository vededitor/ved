// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

pub enum SettingsEditKind {
	add_ssh
	add_wsl
	delete_ssh
	delete_wsl
	delete_project
	add_project
	nickname
}

pub struct SettingsEdit implements Owned {
pub:
	kind       SettingsEditKind
	index      ServerIndex
	connection Connection
	project    RemoteProject
	text       Text
}

pub fn apply_settings_edit(mut settings Settings, edit &SettingsEdit) {
	match edit.kind {
		.add_ssh {
			settings.has_ssh_connections = true
			settings.ssh_connections << Connection{ kind: .ssh, host: edit.connection.host.clone(), username: edit.connection.username.clone(), port: edit.connection.port, args: edit.connection.args.clone(), has_args: true, port_forwards: edit.connection.port_forwards.clone(), connection_timeout: edit.connection.connection_timeout }
		}
		.add_wsl {
			settings.has_wsl_connections = true
			settings.wsl_connections << edit.connection.clone()
		}
		.delete_ssh {
			if settings.has_ssh_connections && edit.index.value >= 0 && edit.index.value < settings.ssh_connections.len {
				settings.ssh_connections.delete(edit.index.value)
			}
		}
		.delete_wsl {
			if settings.has_wsl_connections {
				assert edit.index.value >= 0 && edit.index.value < settings.wsl_connections.len
				settings.wsl_connections.delete(edit.index.value)
			}
		}
		.nickname {
			if settings.has_ssh_connections && edit.index.value >= 0 && edit.index.value < settings.ssh_connections.len {
				settings.ssh_connections[edit.index.value].nickname = edit.text.clone()
			}
		}
		.delete_project, .add_project {
			if edit.index.kind == .ssh {
				if settings.has_ssh_connections && edit.index.value >= 0 && edit.index.value < settings.ssh_connections.len {
					edit_projects(mut settings.ssh_connections[edit.index.value].projects, edit)
				}
			} else {
				if settings.has_wsl_connections && edit.index.value >= 0 && edit.index.value < settings.wsl_connections.len {
					edit_projects(mut settings.wsl_connections[edit.index.value].projects, edit)
				}
			}
		}
	}
}

fn edit_projects(mut projects []RemoteProject, edit &SettingsEdit) {
	if edit.kind == .delete_project {
		for ix, project in projects {
			if project_compare(&project, &edit.project) == 0 {
				projects.delete(ix)
				return
			}
		}
	} else {
		projects << edit.project.clone()
		projects = sorted_projects(&projects)
	}
}

fn write_settings_for(workspace &[]WeakLease, host &Host, edit SettingsEdit) ! {
	owners := weak_handles_upgrade(workspace)
	if owners.values.len == 0 {
		log_message(host, 'workspace is no longer available')
		return
	}
	reply := call(host, Request{ op: .read_settings })!
	mut settings := reply.settings.clone()
	apply_settings_edit(mut settings, &edit)
	effect(host, Request{ op: .write_settings, settings: settings.clone(), handles: owners.values.clone() })!
}

pub fn update_settings_file(modal &Modal, edit SettingsEdit) ! {
	core := modal.core.get()
	rlock core.storage {
		write_settings_for(&core.storage.states[0].workspace, &core.host, edit)!
	}
}

pub fn delete_ssh_server(modal &Modal, index SshServerIndex) ! {
	update_settings_file(modal, SettingsEdit{ kind: .delete_ssh, index: server_index_ssh(index) })!
}

pub fn delete_wsl_distro(modal &Modal, index WslServerIndex) ! {
	update_settings_file(modal, SettingsEdit{ kind: .delete_wsl, index: server_index_wsl(index) })!
}

pub fn delete_ssh_project(modal &Modal, index SshServerIndex, project &RemoteProject) ! {
	update_settings_file(modal, SettingsEdit{ kind: .delete_project, index: server_index_ssh(index), project: project.clone() })!
}

pub fn delete_wsl_project(modal &Modal, index WslServerIndex, project &RemoteProject) ! {
	update_settings_file(modal, SettingsEdit{ kind: .delete_project, index: server_index_wsl(index), project: project.clone() })!
}

pub fn delete_remote_project(modal &Modal, index ServerIndex, project &RemoteProject) ! {
	match index.kind {
		.ssh { delete_ssh_project(modal, SshServerIndex{ value: index.value }, project)! }
		.wsl { delete_wsl_project(modal, WslServerIndex{ value: index.value }, project)! }
	}
}

pub fn add_ssh_server(modal &Modal, options Connection) ! {
	update_settings_file(modal, SettingsEdit{ kind: .add_ssh, connection: options })!
}

pub fn create_host_from_ssh_config(modal &Modal, host_name &string) !SshServerIndex {
	core := modal.core.get()
	settings := call(&core.host, Request{ op: .read_settings })!
	index := SshServerIndex{ value: settings.settings.ssh_connections.len }
	add_ssh_server(modal, Connection{ kind: .ssh, host: host_name.clone() })!
	lock core.storage {
		reset_mode(mut core.storage.states[0], .default_mode)
	}
	return index
}

pub fn copy_server_address(workspace &[]WeakLease, host &Host, address &string) ! {
	effect(host, Request{ op: .clipboard, text: address.clone() })!
	owners := weak_handles_upgrade(workspace)
	if owners.values.len == 0 { return }
	effect(host, Request{ op: .toast, text: 'Copied server address (${*address}) to clipboard', detail: 'SshServerAddressCopiedToClipboard:${*address}', handles: owners.values.clone(), flags: [true] })!
}
