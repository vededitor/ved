module lspstore

import json2
import crypto.rand as crypto_rand
import math

pub struct LocalStoreOptions implements IClone {
pub mut:
	buffer_store_id    u64
	worktree_store_id  u64
	prettier_store_id  u64
	toolchain_store_id u64
	environment_id     u64
	languages_id       u64
	http_client_id     u64
	fs_id              u64
	manifest_tree_id   u64
}

pub fn LspStore.init(mut cx LspContext) {
	request_handlers := ['handle_lsp_query', 'handle_restart_language_servers',
		'handle_stop_language_servers', 'handle_cancel_language_server_work', 'handle_format_buffers',
		'handle_apply_code_action_kind', 'handle_resolve_completion_documentation',
		'handle_apply_code_action', 'handle_get_project_symbols', 'handle_resolve_inlay_hint',
		'handle_resolve_code_action', 'handle_resolve_document_link', 'handle_get_color_presentation',
		'handle_open_buffer_for_symbol', 'handle_refresh_inlay_hints', 'handle_refresh_semantic_tokens',
		'handle_refresh_code_lens', 'handle_refresh_document_colors', 'handle_refresh_document_links',
		'handle_refresh_document_highlights', 'handle_refresh_folding_ranges',
		'handle_refresh_document_symbols', 'handle_on_type_formatting',
		'handle_apply_additional_edits_for_completion', 'handle_register_buffer_with_language_servers',
		'handle_rename_project_entry', 'handle_pull_workspace_diagnostics', 'handle_lsp_get_completions',
		'handle_lsp_command.GetDocumentHighlights', 'handle_lsp_command.GetDocumentSymbols',
		'handle_lsp_command.PrepareRename', 'handle_routed_lsp_command.PerformRename',
		'handle_lsp_command.LinkedEditingRange', 'handle_execute_lsp_command',
		'handle_lsp_ext_cancel_flycheck', 'handle_lsp_ext_run_flycheck', 'handle_lsp_ext_clear_flycheck',
		'handle_lsp_command.ExpandMacro', 'handle_lsp_command.ExpandAbbreviation',
		'handle_lsp_command.OpenDocs', 'handle_lsp_command.GoToParentModule',
		'handle_lsp_command.GetLspRunnables', 'handle_lsp_command.SwitchSourceHeader']
	for handler in request_handlers {
		cx.emit('proto.add_entity_request_handler', 0, {
			'handler': handler
		})
	}
	for handler in ['handle_lsp_query_response', 'handle_start_language_server',
		'handle_update_language_server', 'handle_language_server_log',
		'handle_update_diagnostic_summary'] {
		cx.emit('proto.add_entity_message_handler', 0, {
			'handler': handler
		})
	}
}

pub fn (store &LspStore) as_remote() ?RemoteLspStore {
	if store.mode == .remote { return store.remote.clone() }
	return none
}

pub fn (store &LspStore) as_local() ?LocalLspStore {
	if store.mode == .local { return store.local.clone() }
	return none
}

pub fn (mut store LspStore) as_local_mut() ?&LocalLspStore {
	if store.mode == .local { return &store.local }
	return none
}

pub fn (store &LspStore) upstream_client() ?ProtoClientLink {
	if store.mode == .remote && store.remote.upstream_client {
		return ProtoClientLink{ project_id: store.remote.upstream_project_id }
	}
	return none
}

pub fn LspStore.new_local(options LocalStoreOptions, mut cx LspContext) !LspStore {
	id := cx.allocate_id()
	mut store := LspStore{ id: id, mode: .local, buffer_store_id: options.buffer_store_id, worktree_store_id: options.worktree_store_id, languages_registry_id: options.languages_id, nonce: crypto_rand.bytes(16)!, local: LocalLspStore{ owner_id: id, worktree_store: options.worktree_store_id, toolchain_store: options.toolchain_store_id, environment_id: options.environment_id, languages_id: options.languages_id, http_client_id: options.http_client_id, fs_id: options.fs_id, prettier_store_id: options.prettier_store_id, yarn_id: cx.allocate_id() } }
	for kind in ['buffer_store', 'worktree_store', 'prettier_store', 'toolchain_store', 'settings',
		'language_registry', 'app_quit'] {
		cx.emit('subscribe', id, {
			'source': kind
		})
	}
	subscribe_to_binary_statuses(options.languages_id, id, mut cx)
	store.previous_language_reload_count = store.settings.language_reload_count
	return store
}

pub fn LspStore.new_remote(buffer_store_id u64, worktree_store_id u64, languages_id u64, project_id u64, mut cx LspContext) !LspStore {
	id := cx.allocate_id()
	for kind in ['buffer_store', 'worktree_store', 'language_registry'] {
		cx.emit('subscribe', id, {
			'source': kind
		})
	}
	return LspStore{ id: id, mode: .remote, buffer_store_id: buffer_store_id, worktree_store_id: worktree_store_id, languages_registry_id: languages_id, nonce: crypto_rand.bytes(16)!, remote: RemoteLspStore{ upstream_client: true, upstream_project_id: project_id } }
}

pub fn (store &LspStore) cached_inlay_hint(buffer_id u64, id u64) ?InlayHint {
	for chunk in store.hint_chunks[buffer_id] {
		for _, hints in chunk.hints {
			for hint in hints { if hint.id == id { return hint.clone() } }
		}
	}
	return none
}

pub fn (mut store LspStore) on_buffer_store_event(event BufferStoreEvent, mut cx LspContext) {
	match event.kind {
		.added { store.on_buffer_added(event.buffer_id, mut cx) or { cx.log(err.msg()) } }
		.changed_file_path {
			if old_file := event.old_file {
				if store.mode == .local {
					store.local.reset_buffer(event.buffer_id, old_file.clone(), mut cx)
					if event.buffer_id in store.local.registered_buffers {
						store.local.unregister_old_buffer_from_language_servers(event.buffer_id, old_file, mut cx)
					}
				}
			}
			store.detect_language_for_buffer(event.buffer_id, mut cx)
			if store.mode == .local {
				store.local.initialize_buffer(event.buffer_id, mut cx)
				if event.buffer_id in store.local.registered_buffers {
					store.local.register_buffer_with_language_servers(event.buffer_id, []LanguageServerSelector{}, .automatic, mut cx)
				}
			}
		}
		.dropped { store.cleanup_buffer_lsp_data(event.buffer_id) }
		.other {}
	}
}

pub fn (mut store LspStore) on_worktree_store_event(event WorktreeStoreEvent, mut cx LspContext) {
	match event.kind {
		.added {
			if worktree := cx.worktrees[event.worktree_id] {
				if worktree.is_local {
					cx.emit('subscribe.worktree_entries', event.worktree_id, {})
				}
			}
		}
		.removed { store.remove_worktree(event.worktree_id, mut cx) }
		.update_sent { store.send_diagnostic_summaries(event.worktree_id, mut cx) }
		.updated_entries {
			store.invalidate_diagnostic_summaries_for_removed_entries(event.worktree_id, event.changes, mut cx)
		}
		.other {}
	}
}

pub fn (mut store LspStore) on_prettier_store_event(added bool, server_id u64, name string, server LanguageServer, mut cx LspContext) {
	if added {
		store.register_supplementary_language_server(server_id, name, server, mut cx)
	} else {
		store.unregister_supplementary_language_server(server_id, mut cx)
	}
}

pub fn (mut store LspStore) on_toolchain_store_event(activated bool) {
	if activated { store.request_workspace_config_refresh() }
}

pub fn (mut store LspStore) request_workspace_config_refresh() {
	store.workspace_config_refresh_pending = true
}

pub fn (store &LspStore) prettier_store() ?u64 {
	if store.mode == .local { return store.local.prettier_store_id }
	return none
}

pub fn (mut store LspStore) on_buffer_event(buffer_id u64, event BufferEventKind, mut cx LspContext) {
	match event {
		.edited, .line_ending_changed { store.on_buffer_edited(buffer_id, mut cx) }
		.saved { store.on_buffer_saved(buffer_id, mut cx) }
		.reloaded { store.on_buffer_reloaded(buffer_id, mut cx) }
		.settings_changed { store.on_buffer_settings_changed(buffer_id, mut cx) }
		.other {}
	}
}

pub fn (mut store LspStore) on_buffer_settings_changed(buffer_id u64, mut cx LspContext) {
	if store.mode != .local { return }
	buffer := cx.buffers[buffer_id] or { return }
	if buffer.language_name == '' || !buffer.formatting_settings.prettier_allowed { return }
	cx.emit('prettier.install_default', store.local.prettier_store_id, {
		'buffer_id':   buffer_id.str()
		'language':    buffer.language_name.clone()
		'worktree_id': buffer.worktree_id.str()
	})
}

pub fn (mut store LspStore) on_buffer_added(buffer_id u64, mut cx LspContext) ! {
	if buffer_id !in cx.buffers { return error('buffer is not open') }
	cx.emit('buffer.set_language_registry', buffer_id, {
		'registry_id': store.languages_registry_id.str()
	})
	cx.emit('subscribe.buffer_events', buffer_id, {})
	store.parse_modeline(buffer_id, mut cx)
	store.detect_language_for_buffer(buffer_id, mut cx)
	if store.mode == .local { store.local.initialize_buffer(buffer_id, mut cx) }
}

pub fn (mut store LspStore) refresh_background_diagnostics_for_buffers(buffers []u64, mut cx LspContext) u64 {
	if store.mode != .local { return 0 }
	for buffer in buffers {
		if buffer in store.local.buffers_to_refresh_hash_set { continue }
		store.local.buffers_to_refresh_hash_set[buffer] = true
		store.local.buffers_to_refresh_queue << buffer
		if store.local.buffers_to_refresh_queue.len == 1 && store.background_diagnostics_active_request == 0 {
			store.local.background_diagnostics_worker = cx.allocate_id()
			store.background_diagnostics_due_at = cx.now_ms + cross_buffer_diagnostics_pull_delay_ms
		}
	}
	return store.local.background_diagnostics_worker
}

pub fn (mut store LspStore) refresh_next_buffer(mut cx LspContext) ?u64 {
	if store.mode != .local { return none }
	for store.local.buffers_to_refresh_queue.len > 0 {
		id := store.local.buffers_to_refresh_queue[0]
		store.local.buffers_to_refresh_queue.delete(0)
		store.local.buffers_to_refresh_hash_set.delete(id)
		if id in cx.buffers {
			return store.pull_diagnostics_for_buffer(id, mut cx) or {
				cx.log(err.msg())
				continue
			}
		}
	}
	return none
}

pub fn (mut store LspStore) background_diagnostics_worker(mut cx LspContext) {
	if store.mode != .local { return }
	if store.background_diagnostics_active_request != 0 {
		mut failed := false
		result := (store.finish_pull_diagnostics_for_buffer(store.background_diagnostics_active_request, mut cx) or {
			cx.log(err.msg())
			failed = true
			Pending[bool]{}
		}).value
		if !failed && result == none { return }
		store.background_diagnostics_active_request = 0
		store.background_diagnostics_due_at = cx.now_ms + cross_buffer_diagnostics_pull_delay_ms
	}
	if cx.now_ms < store.background_diagnostics_due_at { return }
	if request := store.refresh_next_buffer(mut cx) {
		store.background_diagnostics_active_request = request
	} else {
		store.local.background_diagnostics_worker = 0
	}
}

pub fn (mut store LspStore) on_buffer_reloaded(buffer_id u64, mut cx LspContext) {
	if store.parse_modeline(buffer_id, mut cx) {
		store.detect_language_for_buffer(buffer_id, mut cx)
	}
	if request := store.pull_diagnostics_for_buffer(buffer_id, mut cx) {
		store.buffer_reload_tasks[buffer_id] = request
	} else {
		cx.log(err.msg())
	}
}

pub fn (mut store LspStore) register_buffer_with_language_servers(buffer_id u64, selectors []LanguageServerSelector, mut cx LspContext) u64 {
	handle := cx.allocate_id()
	store.open_handles[handle] = buffer_id
	if store.mode == .local {
		store.local.registered_buffers[buffer_id]++
		// Register before checking for a file: unnamed open buffers must become
		// eligible after save or after a language extension finishes loading.
		buffer := cx.buffers[buffer_id] or { return handle }
		file := buffer.file or { return handle }
		if !file.is_local { return handle }
		if store.local.registered_buffers[buffer_id] == 1 {
			store.local.register_buffer_with_language_servers(buffer_id, selectors, .automatic, mut cx)
		}
	} else if upstream := store.upstream_client() {
		cx.begin_request(0, 'proto.RegisterBufferWithLanguageServers', json2.encode({
			'project_id':   upstream.project_id.str()
			'buffer_id':    buffer_id.str()
			'only_servers': json2.encode(selectors)
		}))
	}
	return handle
}

pub fn (mut store LspStore) release_open_lsp_buffer(handle u64, mut cx LspContext) {
	buffer_id := store.open_handles[handle] or { return }
	store.open_handles.delete(handle)
	if store.mode != .local { return }
	count := store.local.registered_buffers[buffer_id] or {
		cx.log('bad refcounting')
		return
	}
	if count > 1 {
		store.local.registered_buffers[buffer_id] = count - 1
		return
	}
	store.cleanup_buffer_lsp_data(buffer_id)
	store.local.registered_buffers.delete(buffer_id)
	store.local.buffers_opened_in_servers.delete(buffer_id)
	buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file or { return }
	store.local.unregister_old_buffer_from_language_servers(buffer_id, file.clone(), mut cx)
	for server_id, original in store.local.buffer_pull_diagnostics_result_ids.clone() {
		mut by_registration := map[string]map[string]string{}
		for key, original_paths in original {
			mut paths := original_paths.clone()
			paths.delete(file.abs_path)
			if paths.len > 0 { by_registration[key] = paths }
		}
		store.local.buffer_pull_diagnostics_result_ids[server_id] = by_registration
	}
	mut clear_servers := []u64{}
	for id, _ in store.local.language_servers {
		if !store.local.server_pulls_workspace_diagnostics(id) { clear_servers << id }
	}
	// Pushed diagnostics remain valid after close; pulled document diagnostics
	// are removed unless a workspace pull still owns the path's verdict.
	store.clear_path_diagnostics_for_servers(file.abs_path, clear_servers, DiagnosticRetention{ kind: .non_pulled }, mut cx)
}

pub fn (mut store LspStore) maintain_buffer_languages(reload_count u64, mut cx LspContext) {
	if reload_count > store.previous_language_reload_count {
		store.previous_language_reload_count = reload_count
		for id, original in cx.buffers.clone() {
			mut buffer := original.clone()
			file := buffer.file or { continue }
			// Detach using the old language before clearing it, so didClose and
			// per-server snapshots cannot leak across a registry reload.
			if store.mode == .local && id in store.local.registered_buffers {
				if uri := file_path_to_lsp_url(file.abs_path) {
					store.local.unregister_buffer_from_language_servers(id, uri, mut cx)
				}
			}
			buffer.language_name = ''
			cx.buffers[id] = buffer
		}
	}
	mut detect := []u64{}
	mut with_language := []u64{}
	mut unknown := []u64{}
	for id, buffer in cx.buffers {
		language := cx.languages[buffer.language_name] or { Language{ plain_text: true } }
		if buffer.language_name == '' || language.plain_text || (buffer.file != none && buffer.content_language_detection_enabled) {
			detect << id
		} else {
			with_language << id
			if buffer.contains_unknown_injections { unknown << id }
		}
	}
	// Visible worktrees get the first chance to launch a server which can later
	// be reused in invisible worktrees.
	mut ordered := []u64{}
	for id in detect {
		if buffer := cx.buffers[id] {
			if cx.worktrees[buffer.worktree_id].visible { ordered << id }
		}
	}
	for id in detect { if id !in ordered { ordered << id } }
	for id in ordered {
		store.detect_language_for_buffer(id, mut cx)
		if store.mode == .local {
			store.local.initialize_buffer(id, mut cx)
			if id in store.local.registered_buffers {
				store.local.register_buffer_with_language_servers(id, []LanguageServerSelector{}, .automatic, mut cx)
			}
		}
	}
	if store.mode == .local {
		for id in with_language {
			if id in store.local.registered_buffers {
				store.local.register_buffer_with_language_servers(id, []LanguageServerSelector{}, .automatic, mut cx)
			}
		}
	}
	for id in unknown {
		cx.emit('buffer.reparse', id, {
			'force': 'false'
		})
	}
}

pub fn (mut store LspStore) parse_modeline(buffer_id u64, mut cx LspContext) bool {
	mut buffer := cx.buffers[buffer_id] or { return false }
	mut first_end := math.min(buffer.text.len, 1024)
	for first_end > 0 && first_end < buffer.text.len && (buffer.text[first_end] & 0xc0) == 0x80 {
		first_end--
	}
	mut last_start := math.max(0, buffer.text.len - 1024)
	for last_start > 0 && last_start < buffer.text.len && (buffer.text[last_start] & 0xc0) == 0x80 {
		last_start--
	}
	first := buffer.text[..first_end].split_into_lines()
	last := buffer.text[last_start..].split_into_lines()
	count := math.max(store.settings.modeline_lines, 0)
	first_lines := first[..math.min(count, first.len)].clone()
	last_lines := last[math.max(0, last.len - count)..].clone()
	// modeline::parse_modeline is an external boundary. The parser input is
	// exposed exactly; this host snapshot supplies its synchronous result.
	cx.emit('modeline.parse', buffer_id, {
		'first_lines': json2.encode(first_lines)
		'last_lines':  json2.encode(last_lines)
	})
	previous := json2.encode(buffer.clone().modeline)
	buffer.modeline = if settings := cx.modeline_results[buffer_id] {
		?ModelineSettings(settings)
	} else {
		?ModelineSettings(none)
	}
	changed := previous != json2.encode(buffer.clone().modeline)
	cx.buffers[buffer_id] = buffer
	return changed
}

pub fn (mut store LspStore) detect_language_for_buffer(buffer_id u64, mut cx LspContext) {
	mut buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file or { return }
	mut selected := store.language_selections[buffer_id] or { LanguageSelection{} }
	mut has_modeline_mode := false
	if modeline := buffer.modeline {
		if mode := modeline.mode {
			has_modeline_mode = true
			for name, language in cx.languages {
				if name.to_lower() == mode.to_lower() {
					selected = LanguageSelection{ language_name: name.clone(), loaded: language.loaded }
					break
				}
			}
		}
	}
	if selected.language_name == '' && !has_modeline_mode {
		extension := file.path.all_after_last('.')
		for name, language in cx.languages {
			if extension in language.file_extensions {
				selected = LanguageSelection{ language_name: name.clone(), loaded: language.loaded }
				break
			}
		}
	}
	if selected.language_name != '' {
		if selected.loaded {
			buffer.content_language_detection_enabled = false
			cx.buffers[buffer_id] = buffer
			store.set_language_for_buffer(buffer_id, selected.language_name, mut cx)
		}
	} else {
		cx.emit('LanguageDetected', buffer_id, {
			'language': ''
		})
	}
}

pub fn (mut store LspStore) set_language_for_buffer(buffer_id u64, new_language string, mut cx LspContext) {
	mut buffer := cx.buffers[buffer_id] or { return }
	mut detached := []u64{}
	mut detached_path := ?string(none)
	if file := buffer.file {
		if store.mode == .local && buffer_id in store.local.registered_buffers {
			if uri := file_path_to_lsp_url(file.abs_path) {
				detached = store.local.unregister_buffer_from_language_servers(buffer_id, uri, mut cx)
				detached_path = file.abs_path.clone()
			}
		}
	}
	if buffer.language_name != new_language {
		buffer.language_name = new_language.clone()
		cx.buffers[buffer_id] = buffer.clone()
		cx.emit('buffer.set_language', buffer_id, {
			'language': new_language.clone()
		})
	}
	if buffer.file != none && store.mode == .local && buffer_id in store.local.registered_buffers {
		store.local.register_buffer_with_language_servers(buffer_id, []LanguageServerSelector{}, .automatic, mut cx)
	}
	if path := detached_path {
		mut clear_ids := []u64{}
		reattached := store.local.language_server_ids_for_buffer(buffer_id, cx)
		for id in detached {
			if id !in reattached && !store.local.server_pulls_workspace_diagnostics(id) {
				clear_ids << id
			}
		}
		if mut data := store.lsp_data[buffer_id] {
			for id in clear_ids { data.remove_server_data(id) }
			store.lsp_data[buffer_id] = data
		}
		store.clear_path_diagnostics_for_servers(path, clear_ids, DiagnosticRetention{}, mut cx)
	}
	store.on_buffer_settings_changed(buffer_id, mut cx)
	cx.emit('LanguageDetected', buffer_id, {
		'language': new_language
	})
}

pub fn (store &LspStore) buffer_store() u64 { return store.buffer_store_id }

pub fn (mut store LspStore) set_active_entry(entry ?u64) { store.active_entry = entry }

pub fn (store &LspStore) worktree_store() u64 { return store.worktree_store_id }

pub fn (store &LspStore) downstream_client() ?ProtoClientLink {
	if store.downstream_client_connected {
		return ProtoClientLink{ project_id: store.downstream_project_id }
	}
	return none
}

pub fn (mut store LspStore) wait_for_remote_buffer(id u64, mut cx LspContext) u64 {
	return cx.begin_request(0, 'buffer_store.wait_for_remote_buffer', id.str())
}
