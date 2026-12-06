// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservercore

import sync.arc

pub interface SettingsChanged {
	changed(failure ?string)
}

pub struct SettingsCallback {
pub:
	callback SettingsChanged
}

struct ServerSettingsChanged {
	host    arc.Arc[Host]
	session arc.Arc[ChannelOwner]
}

fn (callback &ServerSettingsChanged) changed(failure ?string) {
	if message := failure {
		callback.host.get().process.log('info', 'Server settings failed to change: ${message}')
		envelope := Envelope{ project_id: remote_server_project_id, kind: 'Toast', notification_id: 'server-settings-failed', message: 'Error in settings on remote host ${callback.host.get().paths.settings}: ${message}' }
		callback.session.get().borrow().send(&envelope) or { callback.host.get().process.log('error', '${err}') }
	} else {
		envelope := Envelope{ project_id: remote_server_project_id, kind: 'HideToast', notification_id: 'server-settings-failed' }
		callback.session.get().borrow().send(&envelope) or { callback.host.get().process.log('error', '${err}') }
	}
}

pub struct NodeObserver implements Drop {
pub mut:
	host     arc.Arc[Host]
	sender   arc.Arc[ChannelOwner]
	previous []NodeSettings
	released bool
}

@[markused]
pub fn (mut observer NodeObserver) drop() {
	if observer.released { return }
	observer.released = true
	observer.sender.drop()
	observer.host.drop()
	observer.previous = []NodeSettings{}
}

pub fn (mut observer NodeObserver) changed() ?NodeBinaryOptions {
	settings := observer.host.get().runtime.node_settings()
	if observer.previous.len > 0 && settings == observer.previous[0] { return none }
	observer.host.get().process.log('info', 'Got new node settings: ${settings}')
	mut paths := []NodePaths{}
	if node := settings.path {
		node_path := tilde(observer.host.get(), node)
		npm := if path := settings.npm_path {
			tilde(observer.host.get(), path)
		} else {
			path_join(parent_path(node_path), 'npm')
		}
		paths << NodePaths{ node: node_path, npm: npm }
	}
	options := NodeBinaryOptions{
		allow_path_lookup:     !settings.ignore_system_version
		allow_binary_download: true
		use_paths:             if paths.len > 0 {
			?NodePaths(paths[0].clone())
		} else {
			none
		}
	}
	observer.previous = [settings]
	observer.host.get().runtime.send_node_options(observer.sender.get(), &options) or {}
	return options
}

// TODO: Implement this setting
pub fn initialize_settings(host &arc.Arc[Host], session arc.Arc[ChannelOwner]) arc.Arc[ChannelOwner] {
	mut watch := host.get().runtime.watch_settings(host.get().paths.settings)
	callback := arc.new(SettingsCallback{ callback: ServerSettingsChanged{ host: host.clone(), session: session } })
	handle_settings_file_changes(host, watch.receiver.clone(), watch.tasks.pop(), callback)
	node := host.get().runtime.channel('node_options')
	host.get().runtime.observe_node_settings(NodeObserver{ host: host.clone(), sender: node.sender.clone() })
	return node.receiver.clone()
}

pub fn handle_settings_file_changes(host &arc.Arc[Host], receiver arc.Arc[ChannelOwner], watcher TaskLease, callback arc.Arc[SettingsCallback]) {
	initial := receiver.get().borrow().receive() or { panic('server settings stream closed before initial content: ${err}') }
	if initial.closed { panic('server settings stream closed before initial content') }
	host.get().runtime.set_server_settings(initial.message.json) or { host.get().process.log('error', '${err}') }
	host.get().runtime.detach(Job{ kind: .settings, hosts: [host.clone()], channels: [receiver], tasks: [watcher], settings_callbacks: [callback] })
}

fn run_settings(job &Job) {
	host := job.hosts[0].get()
	for {
		value := job.channels[0].get().borrow().receive() or { return }
		if value.closed { return }
		mut failures := []string{}
		host.runtime.set_server_settings(value.message.json) or {
			host.process.log('error', 'Failed to load server settings: ${err}')
			failures << err.msg()
		}
		failure := if failures.len > 0 { ?string(failures[0]) } else { none }
		job.settings_callbacks[0].get().callback.changed(failure)
		host.runtime.refresh_windows()
	}
}

pub fn read_proxy_settings(host &Host) ?string {
	if value := host.runtime.proxy_setting() {
		trimmed := value.trim_space()
		if trimmed != '' {
			if url := host.runtime.parse_proxy_url(trimmed) {
				return url
			} else {
				host.process.log('error', 'Error parsing proxy settings: ${err}')
			}
		}
	}
	return host.runtime.environment_proxy()
}
