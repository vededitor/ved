// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

pub fn (settings &RemoteSettings) ssh_connections() []SshConnection { return settings.ssh.clone() }
pub fn (settings &RemoteSettings) wsl_connections() []WslConnection { return settings.wsl.clone() }

pub fn (settings &RemoteSettings) fill_connection_options_from_settings(mut options SshConnectionOptions, adapters &SettingsAdapters) {
	host := adapters.host_to_string(&options.host)
	connections := settings.ssh_connections()
	for index in 0 .. connections.len {
		connection := &connections[index]
		if connection.host == host && connection.username == options.username && connection.port == options.port {
			options.nickname = clone_text(connection.nickname)
			options.upload_binary_over_ssh = connection.upload_binary_over_ssh or { false }
			options.args = connection.args.clone()
			options.port_forwards = if forwards := connection.port_forwards { ?[]PortForward(forwards.clone()) } else { ?[]PortForward(none) }
			break
		}
	}
}

pub fn (settings &RemoteSettings) connection_options_for(host string, port ?u16, username ?string, adapters &SettingsAdapters) SshConnectionOptions {
	mut options := SshConnectionOptions{ host: adapters.parse_host(host), port: port, username: username }
	settings.fill_connection_options_from_settings(mut options, adapters)
	return options
}

pub fn connection_into_options(connection Connection, adapters &SettingsAdapters) RemoteConnectionOptions {
	return match connection {
		SshConnection { RemoteConnectionOptions(adapters.ssh_options(connection)) }
		WslConnection { RemoteConnectionOptions(adapters.wsl_options(connection)) }
		DevContainerConnection { RemoteConnectionOptions(DockerConnectionOptions{
			name: connection.name
			remote_user: connection.remote_user
			container_id: connection.container_id
			upload_binary_over_docker_exec: false
			use_podman: connection.use_podman
			remote_env: connection.remote_env
		}) }
	}
}

pub fn connection_from_ssh(connection SshConnection) Connection { return connection }
pub fn connection_from_wsl(connection WslConnection) Connection { return connection }

pub fn remote_settings_from_content(content &SettingsContent) RemoteSettings {
	return RemoteSettings{
		ssh: if connections := content.ssh_connections { connections.clone() } else { []SshConnection{} }
		wsl: if connections := content.wsl_connections { connections.clone() } else { []WslConnection{} }
		read_ssh_config: content.read_ssh_config or { panic('read_ssh_config must be resolved by settings defaults') }
	}
}

fn clone_text(text ?string) ?string { if value := text { return value.clone() }; return none }

fn clone_options(options &RemoteConnectionOptions) RemoteConnectionOptions {
	return match options {
		SshConnectionOptions { RemoteConnectionOptions(clone_ssh_options(options)) }
		WslConnectionOptions { RemoteConnectionOptions(clone_wsl_options(options)) }
		DockerConnectionOptions { RemoteConnectionOptions(clone_docker_options(options)) }
	}
}

fn clone_ssh_options(options &SshConnectionOptions) SshConnectionOptions { return options.clone() }
fn clone_wsl_options(options &WslConnectionOptions) WslConnectionOptions { return options.clone() }
fn clone_docker_options(options &DockerConnectionOptions) DockerConnectionOptions { return options.clone() }

fn error_title(options &RemoteConnectionOptions) string {
	return match options {
		SshConnectionOptions { 'Failed to connect over SSH'.to_owned() }
		WslConnectionOptions { 'Failed to connect to WSL'.to_owned() }
		DockerConnectionOptions { 'Failed to connect to Dev Container'.to_owned() }
	}
}
