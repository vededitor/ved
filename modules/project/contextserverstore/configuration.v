// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.llm.chatcompletion
import sync.arc

struct ConfigurationRequest implements Owned {
	id       string
	settings Settings
mut:
	done           bool
	started_ms     u64
	futures        []Resource
	configurations []Configuration
}

fn begin_configuration(settings Settings, id string, registry &arc.Arc[contextserverstore.Resource], worktrees &arc.Arc[contextserverstore.Resource], host &Host) ConfigurationRequest {
	mut request := ConfigurationRequest{ id: id, settings: settings }
	match request.settings.kind {
		.custom {
			request.configurations << Configuration{ kind: .custom, command_value: request.settings.command.clone(), remote_flag: request.settings.remote }
			request.done = true
		}
		.http {
			if url := host.parse_url(&request.settings.url) {
				request.configurations << Configuration{ kind: .http, url: url, headers: request.settings.headers.clone(), timeout: request.settings.timeout, oauth: if client := request.settings.oauth {
					?OAuthClientSettings(client.clone())
				} else {
					?OAuthClientSettings(none)
				} }
			} else {
				host.log_message(err.msg())
			}
			request.done = true
		}
		.extension {
			if descriptor := host.descriptor(registry.get(), &request.id) {
				if future := host.begin_command(descriptor, worktrees.clone()) {
					request.futures << future
					request.started_ms = host.clock_ms()
				} else {
					host.log_message('Failed to create context server configuration from settings: ${err.msg()}')
					request.done = true
				}
			} else {
				request.done = true
			}
		}
	}
	return request
}

fn poll_configuration(mut request ConfigurationRequest, host &Host) {
	if request.done { return }
	if response := host.poll_command(&request.futures[0]) {
		if response.ready {
			if response.error_message == '' {
				request.configurations << Configuration{ kind: .extension, command_value: response.command.clone(), extension_settings: request.settings.extension_settings.clone(), remote_flag: request.settings.remote }
			} else {
				host.log_message('Failed to create context server configuration from settings: ${response.error_message}')
			}
			request.done = true
		}
	} else {
		host.log_message('Failed to create context server configuration from settings: ${err.msg()}')
		request.done = true
	}
	if !request.done && host.clock_ms() - request.started_ms >= extension_command_timeout_ms {
		host.log_message('Timed out resolving command for extension context server ${request.id}')
		request.done = true
	}
	if request.done {
		future := request.futures.pop()
		drop_owned(future)
	}
}

pub fn from_settings(settings Settings, id string, registry arc.Arc[contextserverstore.Resource], worktrees arc.Arc[contextserverstore.Resource], host &Host) ?Configuration {
	defer {
		drop_owned(registry)
		drop_owned(worktrees)
	}
	mut request := begin_configuration(settings, id, &registry, &worktrees, host)
	for !request.done {
		poll_configuration(mut request, host)
		if !request.done {
			host.wait_io() or {
				host.log_message(err.msg())
				return none
			}
		}
	}
	if request.configurations.len == 0 { return none }
	return request.configurations.pop()
}

pub fn resolve_all_context_server_settings(worktrees &arc.Arc[contextserverstore.Resource], host &Host) []SettingsEntry {
	visible := host.visible_worktrees(worktrees.get())
	mut merged := []SettingsEntry{}
	if visible.len == 0 {
		// Without this, user servers are missing until the first worktree is added,
		// and never appear in a window that has no folder.
		settings := host.settings(none)
		for i := 0; i < settings.len; i++ {
			merged << SettingsEntry{ id: settings[i].id.clone(), settings: settings[i].settings.clone() }
		}
	} else {
		for worktree in visible {
			settings := host.settings(worktree.id)
			for i := 0; i < settings.len; i++ {
				if settings_index(&merged, &settings[i].id) < 0 {
					merged << SettingsEntry{ id: settings[i].id.clone(), worktree_id: worktree.id, settings: settings[i].settings.clone() }
				}
			}
			drop_owned(settings)
		}
	}
	return merged
}

fn settings_equal(left &[]SettingsEntry, right &[]SettingsEntry) bool {
	if left.len != right.len { return false }
	for i := 0; i < left.len; i++ {
		index := settings_index(right, &left[i].id)
		if index < 0 || left[i].worktree_id != right[index].worktree_id || !settings_value_equal(&left[i].settings, &right[index].settings) {
			return false
		}
	}
	return true
}

fn settings_value_equal(left &Settings, right &Settings) bool {
	if left.kind != right.kind || left.enabled != right.enabled { return false }
	return match left.kind {
		.custom { left.command == right.command && left.remote == right.remote }
		.extension {
			left.remote == right.remote && json_equal(&left.extension_settings, &right.extension_settings)
		}
		.http {
			left.url == right.url && left.headers == right.headers && left.timeout == right.timeout && left.oauth == right.oauth
		}
	}
}

fn configuration_equal(left &Configuration, right &Configuration) bool {
	if left.kind != right.kind { return false }
	return match left.kind {
		.custom {
			left.command_value == right.command_value && left.remote_flag == right.remote_flag && left.launcher == right.launcher
		}
		.extension {
			left.command_value == right.command_value && left.remote_flag == right.remote_flag && json_equal(&left.extension_settings, &right.extension_settings)
		}
		.http {
			left.url.serialized == right.url.serialized && left.headers == right.headers && left.timeout == right.timeout && left.oauth == right.oauth
		}
	}
}

fn json_equal(left &chatcompletion.JsonValue, right &chatcompletion.JsonValue) bool {
	if left.text == right.text { return true }
	if left.text.starts_with('{') && right.text.starts_with('{') {
		l := left.object() or { return false }
		r := right.object() or { return false }
		if l.len != r.len { return false }
		for key, value in l {
			if other := r[key] {
				if !json_equal(&value, &other) { return false }
			} else {
				return false
			}
		}
		return true
	}
	if left.text.starts_with('[') && right.text.starts_with('[') {
		l := left.array() or { return false }
		r := right.array() or { return false }
		if l.len != r.len { return false }
		for i := 0; i < l.len; i++ { if !json_equal(&l[i], &r[i]) { return false } }
		return true
	}
	left_numeric := left.text.len > 0 && (left.text[0] == `-` || (left.text[0] >= `0` && left.text[0] <= `9`))
	right_numeric := right.text.len > 0 && (right.text[0] == `-` || (right.text[0] >= `0` && right.text[0] <= `9`))
	left_float := left_numeric && (left.text.contains('.') || left.text.contains('e') || left.text.contains('E'))
	right_float := right_numeric && (right.text.contains('.') || right.text.contains('e') || right.text.contains('E'))
	if left_float && right_float { return left.text.f64() == right.text.f64() }
	return false
}

pub fn working_directory_for(configuration &Configuration, root_path OptionalPath, is_remote_project bool) OptionalPath {
	if configuration.kind == .http || is_remote_project { return OptionalPath{} }
	return root_path
}

fn sort_server_ids(mut ids []string) {
	// Sort context servers: ones without mcp-server- prefix first, then prefixed ones.
	ids.sort_with_compare(fn (left &string, right &string) int {
		lp := left.starts_with('mcp-server-')
		rp := right.starts_with('mcp-server-')
		if lp && !rp { return 1 }
		if !lp && rp { return -1 }
		if *left < *right { return -1 }
		if *left > *right { return 1 }
		return 0
	})
}
