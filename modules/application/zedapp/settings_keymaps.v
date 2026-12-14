// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import json2

pub const ai_action_namespaces = ['acp::', 'agent::', 'assistant::', 'edit_prediction::',
	'inline_assistant::', 'zeta::']

pub fn is_ai_keybinding(binding &KeyBinding) bool {
	for namespace in ai_action_namespaces {
		if binding.action_name.starts_with(namespace) { return true }
	}
	return false
}

pub fn filter_disabled_ai_bindings(bindings []KeyBinding, cx &AppContext) []KeyBinding {
	return filter_ai_bindings(bindings, cx.settings.disable_ai)
}

fn filter_ai_bindings(bindings []KeyBinding, disable_ai bool) []KeyBinding {
	if !disable_ai { return bindings }
	mut retained := []KeyBinding{}
	for binding in bindings {
		if !is_ai_keybinding(&binding) { retained << binding.clone() }
	}
	return retained
}

pub fn reload_menus(mut cx AppContext) {
	// app_menus and GPUI set_menus are external dependencies. The translated
	// caller determines exactly when this build-and-set operation occurs.
	cx.emit(HostRequest{
		operation: 'menus.build_and_set'
		flags:     {
			'disable_ai': cx.settings.disable_ai
		}
	})
}

pub fn reload_keymaps(user_key_bindings []KeyBinding, mut cx AppContext) Task {
	cx.settings_runtime.key_bindings.clear()
	cx.emit(HostRequest{ operation: 'keymap.clear_bindings' })
	return start_keymap_reload(user_key_bindings, true, mut cx)
}

pub fn load_default_keymap(mut cx AppContext) Task {
	return start_keymap_reload([]KeyBinding{}, false, mut cx)
}

fn start_keymap_reload(user_bindings []KeyBinding, full_reload bool, mut cx AppContext) Task {
	task := cx.new_task()
	mut reload := KeymapReload{
		task:           task
		layers:         keymap_layers(&cx)
		user_bindings:  user_bindings
		is_full_reload: full_reload
		disable_ai:     cx.settings.disable_ai
	}
	if reload.layers.len == 0 {
		finish_keymap_reload(&reload, mut cx)
	} else {
		request_keymap_layer(mut reload, mut cx)
		cx.settings_runtime.keymap_reloads[task.id] = reload
	}
	return task
}

fn keymap_layers(cx &AppContext) []KeymapLayer {
	base := cx.settings.base_keymap
	if base == .none { return []KeymapLayer{} }
	default_path := match cx.platform {
		'macos' { 'keymaps/default-macos.json' }
		'windows' { 'keymaps/default-windows.json' }
		else { 'keymaps/default-linux.json' }
	}
	mut layers := [KeymapLayer{ path: default_path, source: 'default' }]
	if path := base_keymap_asset_path(base, cx.platform.clone()) {
		layers << KeymapLayer{ path: path, source: 'base' }
	}
	if cx.settings.vim_enabled || cx.settings.helix_enabled {
		layers << KeymapLayer{ path: 'keymaps/vim.json', source: 'vim' }
	}
	// The specific-overrides asset is deliberately not AI-filtered in Rust.
	layers << KeymapLayer{
		path:      if cx.platform == 'macos' {
			'keymaps/specific-overrides-macos.json'
		} else {
			'keymaps/specific-overrides.json'
		}
		source:    'default'
		filter_ai: false
	}
	return layers
}

pub fn base_keymap_asset_path(base BaseKeymap, platform string) ?string {
	name := match base {
		.jetbrains { 'jetbrains' }
		.sublime_text { 'sublime_text' }
		.atom { 'atom' }
		.textmate {
			if platform == 'macos' { 'textmate' } else { return none }
		}
		.emacs { 'emacs' }
		.cursor { 'cursor' }
		.vscode { 'vscode' }
		.zed, .none { return none }
	}
	return 'keymaps/' + (if platform == 'macos' { 'macos' } else { 'linux' }) + '/${name}.json'
}

fn request_keymap_layer(mut reload KeymapReload, mut cx AppContext) {
	layer := reload.layers[reload.next_layer].clone()
	reload.request_id = cx.request(HostRequest{
		operation: 'keymap.load_asset'
		path:      layer.path.clone()
		data:      {
			'source': layer.source.clone()
		}
	})
}

fn bind_keymap_values(bindings []KeyBinding, mut cx AppContext) {
	for binding in bindings { cx.settings_runtime.key_bindings << binding.clone() }
	cx.emit(HostRequest{ operation: 'keymap.bind_keys', content: json2.encode(bindings) })
}

fn finish_keymap_reload(reload &KeymapReload, mut cx AppContext) {
	if reload.is_full_reload {
		mut user := reload.user_bindings.clone()
		for mut binding in user { binding.source = 'user' }
		bind_keymap_values(filter_ai_bindings(user, reload.disable_ai), mut cx)
		reload_menus(mut cx)
		// Windows' HistoryManager owns its jump list instead of this dock menu.
		if cx.platform != 'windows' {
			cx.emit(HostRequest{
				operation: 'app.set_dock_menu'
				arguments: [
					'New Window',
					'workspace::NewWindow',
				]
			})
		}
		cx.emit(HostRequest{ operation: 'keymap_editor.trigger_keymap_changed' })
	}
	cx.finish_task(reload.task, HostUnit{})
}

fn advance_keymap_reloads(mut cx AppContext) bool {
	mut progressed := false
	for task_id in cx.settings_runtime.keymap_reloads.keys() {
		mut reload := (cx.settings_runtime.keymap_reloads[task_id] or { continue }).clone()
		reply := cx.take_reply(reload.request_id) or { continue }
		progressed = true
		if !reply.ok {
			message := 'Default keymap asset failed to load: ${reply.error}'
			cx.fail_task(reload.task, message.clone())
			cx.emit(HostRequest{ operation: 'app.panic', text: message })
			cx.settings_runtime.keymap_reloads.delete(task_id)
			continue
		}
		if reply.value is HostKeyBindings {
			layer := reload.layers[reload.next_layer].clone()
			mut bindings := reply.value.values.clone()
			for mut binding in bindings { binding.source = layer.source.clone() }
			if layer.filter_ai { bindings = filter_ai_bindings(bindings, reload.disable_ai) }
			bind_keymap_values(bindings, mut cx)
			reload.next_layer++
			if reload.next_layer == reload.layers.len {
				finish_keymap_reload(&reload, mut cx)
				cx.settings_runtime.keymap_reloads.delete(task_id)
			} else {
				request_keymap_layer(mut reload, mut cx)
				cx.settings_runtime.keymap_reloads[task_id] = reload
			}
		} else {
			message := 'Keymap asset adapter returned an incompatible result'
			cx.fail_task(reload.task, message)
			cx.emit(HostRequest{ operation: 'app.panic', text: message })
			cx.settings_runtime.keymap_reloads.delete(task_id)
		}
	}
	return progressed
}

// Owns the receiver and the watcher for the entire asynchronous loop. Incoming
// events are queued; one iteration chooses base > layout > file, matching
// select_biased!. A migration or reload must complete before the next iteration.
pub fn handle_keymap_file_changes(user_keymap_watcher Task, mut cx AppContext) u64 {
	id := cx.alloc_id()
	mut worker := KeymapWorker{
		id:                id
		retained_watcher:  user_keymap_watcher
		old_base_keymap:   cx.settings.base_keymap
		old_vim_enabled:   cx.settings.vim_enabled
		old_helix_enabled: cx.settings.helix_enabled
		old_disable_ai:    cx.settings.disable_ai
		current_layout_id: cx.settings_runtime.keyboard_layout_id.clone()
		current_mapping:   cx.settings_runtime.keyboard_mapping_snapshot()
	}
	cx.emit(HostRequest{ operation: 'settings.observe_store', subject_id: id, text: 'keymap' })
	cx.emit(HostRequest{ operation: 'app.observe_keyboard_layout', subject_id: id })
	worker.initial_task = load_default_keymap(mut cx)
	cx.settings_runtime.keymap_workers[id] = worker
	return id
}

pub fn enqueue_user_keymap_content(worker_id u64, content string, mut cx AppContext) {
	mut worker := (cx.settings_runtime.keymap_workers[worker_id] or { return }).clone()
	worker.user_contents << content
	cx.settings_runtime.keymap_workers[worker_id] = worker
}

pub fn close_user_keymap_channel(worker_id u64, mut cx AppContext) {
	mut worker := (cx.settings_runtime.keymap_workers[worker_id] or { return }).clone()
	worker.user_channel_closed = true
	cx.settings_runtime.keymap_workers[worker_id] = worker
}

pub fn on_keymap_settings_changed(mut cx AppContext) {
	for id in cx.settings_runtime.keymap_workers.keys() {
		mut worker := (cx.settings_runtime.keymap_workers[id] or { continue }).clone()
		new_base := cx.settings.base_keymap
		new_vim := cx.settings.vim_enabled
		new_helix := cx.settings.helix_enabled
		new_disable := cx.settings.disable_ai
		if worker.old_disable_ai != new_disable { reload_menus(mut cx) }
		if worker.old_base_keymap != new_base || worker.old_vim_enabled != new_vim || worker.old_helix_enabled != new_helix || worker.old_disable_ai != new_disable {
			worker.old_base_keymap = new_base
			worker.old_vim_enabled = new_vim
			worker.old_helix_enabled = new_helix
			worker.old_disable_ai = new_disable
			worker.base_updates++
		}
		cx.settings_runtime.keymap_workers[id] = worker
	}
}

pub fn on_keyboard_layout_changed(layout_id string, mapping ?map[string]string, mut cx AppContext) {
	cx.settings_runtime.keyboard_layout_id = layout_id.clone()
	cx.settings_runtime.keyboard_mapping = mapping
	for id in cx.settings_runtime.keymap_workers.keys() {
		mut worker := (cx.settings_runtime.keymap_workers[id] or { continue }).clone()
		if cx.platform == 'windows' {
			if worker.current_layout_id != layout_id {
				worker.current_layout_id = layout_id.clone()
				worker.layout_updates++
			}
		} else if !same_keyboard_mapping(worker.mapping_snapshot(), cx.settings_runtime.keyboard_mapping_snapshot()) {
			worker.current_mapping = cx.settings_runtime.keyboard_mapping_snapshot()
			worker.layout_updates++
		}
		cx.settings_runtime.keymap_workers[id] = worker
	}
}

fn same_keyboard_mapping(left ?map[string]string, right ?map[string]string) bool {
	if l := left {
		if r := right { return l == r }
		return false
	}
	return right == none
}

fn (runtime &SettingsRuntime) keyboard_mapping_snapshot() ?map[string]string {
	if values := runtime.keyboard_mapping { return values.clone() }
	return none
}

fn (worker &KeymapWorker) mapping_snapshot() ?map[string]string {
	if values := worker.current_mapping { return values.clone() }
	return none
}

fn request_user_keymap_parse(mut worker KeymapWorker, mut cx AppContext) {
	emit_migration_changed('keymap', worker.migrating_in_memory, mut cx)
	worker.request_id = cx.request(HostRequest{ operation: 'keymap.load_content', content: worker.user_keymap_content.clone() })
	worker.phase = .parsing
}

fn report_keymap_result(result &KeymapLoadResult, mut cx AppContext) {
	id := 'type:KeymapParseErrorNotification'
	match result.kind {
		.success { dismiss_settings_notification(id, mut cx) }
		.some_failed { show_keymap_file_load_error(id, result.error_message.clone(), mut cx) }
		.json_parse_failure {
			show_keymap_file_json_error(id, result.error_message.clone(), mut cx)
		}
	}
}

fn advance_keymap_workers(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.settings_runtime.keymap_workers.keys() {
		mut worker := (cx.settings_runtime.keymap_workers[id] or { continue }).clone()
		if !worker.active { continue }
		match worker.phase {
			.initial_defaults {
				result := cx.task_result(worker.initial_task) or { continue }
				progressed = true
				if result.ok { worker.phase = .waiting_event } else { worker.active = false }
			}
			.waiting_event {
				if worker.base_updates > 0 {
					worker.base_updates--
					request_user_keymap_parse(mut worker, mut cx)
				} else if worker.layout_updates > 0 {
					worker.layout_updates--
					request_user_keymap_parse(mut worker, mut cx)
				} else if worker.user_contents.len > 0 {
					worker.pending_user_content = worker.user_contents[0].clone()
					worker.user_contents.delete(0)
					worker.request_id = cx.request(HostRequest{ operation: 'migrator.migrate_keymap', content: worker.pending_user_content.clone() })
					worker.phase = .migrating
				} else if worker.user_channel_closed {
					// next() returns None: retain both prior content and migration flag.
					request_user_keymap_parse(mut worker, mut cx)
				} else {
					continue
				}
				progressed = true
			}
			.migrating {
				reply := cx.take_reply(worker.request_id) or { continue }
				progressed = true
				worker.user_keymap_content = worker.pending_user_content.clone()
				worker.migrating_in_memory = false
				if reply.ok && reply.value is HostOptionalText {
					if migrated := reply.value.value {
						worker.user_keymap_content = migrated.clone()
						worker.migrating_in_memory = true
					}
				}
				request_user_keymap_parse(mut worker, mut cx)
			}
			.parsing {
				reply := cx.take_reply(worker.request_id) or { continue }
				progressed = true
				if !reply.ok {
					worker.load_result = KeymapLoadResult{ kind: .json_parse_failure, error_message: reply.error.clone() }
				} else if reply.value is HostKeymapResult {
					worker.load_result = reply.value.value.clone()
				} else {
					worker.load_result = KeymapLoadResult{ kind: .json_parse_failure, error_message: 'Keymap parser adapter returned an incompatible result' }
				}
				if worker.load_result.kind == .success || (worker.load_result.kind == .some_failed && worker.load_result.key_bindings.len > 0) {
					worker.reload_task = reload_keymaps(worker.load_result.key_bindings.clone(), mut cx)
					worker.phase = .reloading
				} else {
					report_keymap_result(&worker.load_result, mut cx)
					worker.phase = .waiting_event
				}
			}
			.reloading {
				result := cx.task_result(worker.reload_task) or { continue }
				progressed = true
				if result.ok {
					report_keymap_result(&worker.load_result, mut cx)
					worker.phase = .waiting_event
				} else {
					worker.active = false
				}
			}
		}
		cx.settings_runtime.keymap_workers[id] = worker
	}
	return progressed
}
