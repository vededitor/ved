// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

pub struct SettingsTask implements Owned {
mut:
	owners   []Handle
	entries  []Job[Handle]
	location []SettingsLocation
	category string
	key      []string
	done     bool
}

pub fn get_settings(state &WasmState, location ?SettingsLocation, category string, key ?string, mut host Host) SettingsTask {
	mut locations := []SettingsLocation{}
	if value := location { locations << value.clone() }
	mut keys := []string{}
	if value := key { keys << value.clone() }
	entry := host.begin_main_thread(&state.native)
	return SettingsTask{ owners: [state.native.clone()], entries: [entry], location: locations, category: category, key: keys }
}

fn (mut task SettingsTask) finish() {
	task.done = true
	task.entries = []Job[Handle]{}
	task.owners = []Handle{}
	task.location = []SettingsLocation{}
	task.category = ''
	task.key = []string{}
}

pub fn (mut task SettingsTask) poll(mut host Host) CallPoll[string] {
	assert !task.done
	mut entered := task.entries[0].poll()
	if entered.state == .pending { return call_pending[string]() }
	if entered.state == .failed {
		problem := entered.take_error()
		task.finish()
		return call_error[string](problem, false, false)
	}
	mut permit := entered.take()
	defer { permit.drop() }
	text := settings_on_main_thread(&permit, &task.location, &task.category, &task.key, mut host) or {
		problem := failure_from(err)
		task.finish()
		return call_error[string](problem, false, false)
	}
	task.finish()
	return call_ready[string](text)
}

fn settings_on_main_thread(permit &Handle, input &[]SettingsLocation, category &string, keys &[]string, mut host Host) !string {
	mut location := []SettingsLocation{}
	if input.len > 0 {
		if path := host.relative_unix_path(input[0].path.clone()) {
			location << SettingsLocation{ worktree_id: input[0].worktree_id, path: path }
		}
	}
	key := if keys.len > 0 { keys[0].clone() } else { '' }
	match *category {
		'language' {
			settings := host.language_settings(permit, &location, keys)
			payload := SettingsPayload(LanguageSettings{ tab_size: settings.tab_size, hard_tabs: settings.hard_tabs, preferred_line_length: settings.preferred_line_length })
			return host.serialize_settings(&payload)!
		}
		'lsp' {
			settings := if keys.len > 0 {
				host.lsp_settings(permit, &location, &key) or { LspSettings{} }
			} else {
				LspSettings{}
			}
			payload := SettingsPayload(settings)
			return host.serialize_settings(&payload)!
		}
		'context_servers' {
			settings := if keys.len > 0 {
				host.context_settings(permit, &location, &key) or { host.default_context_settings() }
			} else {
				host.default_context_settings()
			}
			match settings.kind {
				.stdio {
					payload := context_stdio_payload(&settings)
					return host.serialize_settings(&payload)!
				}
				.extension {
					payload := context_extension_payload(&settings)
					return host.serialize_settings(&payload)!
				}
				.http { return failure('remote context server settings not supported in 0.6.0') }
			}
		}
		else { return failure('Unknown settings category: ${*category}') }
	}
}

fn context_stdio_payload(settings &NativeContextSettings) SettingsPayload {
	mut path := ?string(none)
	if value := settings.path_utf8 { path = value.clone() }
	mut arguments := []string{cap: settings.arguments.len}
	for i in 0 .. settings.arguments.len { arguments << settings.arguments[i].clone() }
	mut environment := ?map[string]string(none)
	if values := settings.env { environment = context_environment_copy(&values) }
	return SettingsPayload(ContextSettings{
		command:  SettingsCommand{ path: path, arguments: arguments, env: environment }
		settings: none
	})
}

fn context_environment_copy(values &map[string]string) map[string]string {
	mut copied := map[string]string{}
	for key, value in values { copied[key.clone()] = value.clone() }
	return copied
}

fn context_extension_payload(settings &NativeContextSettings) SettingsPayload {
	return SettingsPayload(ContextSettings{ command: none, settings: settings.settings.clone() })
}
