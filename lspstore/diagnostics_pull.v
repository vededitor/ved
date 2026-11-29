module lspstore

import json2

pub fn diagnostics_inter_file_dependencies(options &DiagnosticOptions) bool {
	return options.inter_file_dependencies
}

pub fn buffer_diagnostic_identifier(options &DiagnosticOptions) ?string {
	return options.identifier
}

// V does not need nested Option<Option<string>>: presence of the provider is
// separate from this result's optional identifier.
pub struct WorkspaceDiagnosticIdentifier implements IClone {
pub:
	identifier ?string
}

pub fn workspace_diagnostic_identifier(options &DiagnosticOptions) ?WorkspaceDiagnosticIdentifier {
	if !options.workspace_diagnostics { return none }
	return WorkspaceDiagnosticIdentifier{ identifier: options.identifier }
}

pub fn lsp_workspace_diagnostics_refresh(registration_id ?string, options DiagnosticOptions, server LanguageServer, mut cx LspContext) ?WorkspaceRefreshTask {
	identifier := workspace_diagnostic_identifier(&options) or { return none }
	id := cx.allocate_id()
	// The production source clamps nonzero timeouts to the default. Zero
	// disables the inactivity timer rather than causing an immediate timeout.
	mut timeout := cx.request_timeout_ms
	if timeout != 0 && timeout < 120000 { timeout = 120000 }
	return WorkspaceRefreshTask{ id: id, server_id: server.id, registration_id: registration_id, identifier: identifier.identifier, refresh_queue: [u64(0)], timeout_ms: timeout }
}

pub fn (store &LspStore) result_id_for_buffer_pull(server_id u64, buffer_id u64, registration_id ?string, cx &LspContext) ?string {
	if store.mode != .local { return none }
	buffer := cx.buffers[buffer_id] or { return none }
	file := buffer.file or { return none }
	encoded := store.local.buffer_pull_diagnostics_result_ids[server_id][optional_token_key(registration_id)][file.abs_path] or { return none }
	return token_from_key(encoded)
}

pub fn (mut store LspStore) set_workspace_refresh_token(server_id u64, registration_id ?string, token ?string) {
	if store.mode != .local { return }
	mut state := store.local.language_servers[server_id] or { return }
	if state.kind != .running { return }
	key := optional_token_key(registration_id)
	mut task := state.workspace_diagnostics_refresh_tasks[key] or { return }
	task.current_request_token = token
	state.workspace_diagnostics_refresh_tasks[key] = task
	store.local.language_servers[server_id] = state
}

pub fn (store &LspStore) result_ids_for_workspace_refresh(server_id u64, registration_id ?string) map[string]string {
	mut result := map[string]string{}
	if store.mode != .local { return result }
	key := optional_token_key(registration_id)
	for path, encoded in store.local.workspace_pull_diagnostics_result_ids[server_id][key] {
		if buffer_encoded := store.local.buffer_pull_diagnostics_result_ids[server_id][key][path] {
			if value := token_from_key(buffer_encoded) {
				result[path.clone()] = value
				continue
			}
		}
		if value := token_from_key(encoded) { result[path.clone()] = value }
	}
	return result
}

pub fn (mut store LspStore) pull_workspace_diagnostics(server_id u64) {
	if store.mode != .local { return }
	mut state := store.local.language_servers[server_id] or { return }
	if state.kind != .running { return }
	for key, original in state.workspace_diagnostics_refresh_tasks.clone() {
		mut task := original.clone()
		// Match the bounded refresh channel. A full channel already guarantees a
		// future pull, so a non-waiting refresh may be coalesced.
		if task.refresh_queue.len < 8 { task.refresh_queue << u64(0) }
		state.workspace_diagnostics_refresh_tasks[key] = task
	}
	store.local.language_servers[server_id] = state
}

pub fn (mut store LspStore) pull_workspace_diagnostics_once(mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut completion := RefreshCompletion{ id: id }
	if store.mode == .local {
		for server_id, original in store.local.language_servers.clone() {
			mut state := original.clone()
			if state.kind != .running { continue }
			for key, original_task in state.workspace_diagnostics_refresh_tasks.clone() {
				mut task := original_task.clone()
				waiter := cx.allocate_id()
				completion.children << waiter
				if task.refresh_queue.len < 8 {
					task.refresh_queue << waiter
					store.refresh_completions[waiter] = RefreshCompletion{ id: waiter }
				} else {
					store.refresh_completions[waiter] = RefreshCompletion{ id: waiter, complete: true, success: false }
				}
				state.workspace_diagnostics_refresh_tasks[key] = task
			}
			store.local.language_servers[server_id] = state
		}
	}
	completion.complete = completion.children.len == 0
	store.refresh_completions[id] = completion
	return id
}

fn (mut store LspStore) finish_refresh_waiters(waiters []u64, success bool) {
	for id in waiters {
		if id != 0 {
			store.refresh_completions[id] = RefreshCompletion{ id: id, complete: true, success: success }
		}
	}
}

pub fn (mut store LspStore) drop_workspace_refresh_tasks(state &LanguageServerState, mut cx LspContext) {
	for _, task in state.workspace_diagnostics_refresh_tasks {
		store.finish_refresh_waiters(task.waiters.clone(), false)
		store.finish_refresh_waiters(task.queued_waiters.clone(), false)
		store.finish_refresh_waiters(task.refresh_queue.clone(), false)
		if task.request_id != 0 { cx.cancel_request(task.request_id) }
	}
}

pub fn (mut store LspStore) poll_refresh_completion(id u64) ?bool {
	mut completion := store.refresh_completions[id] or { return none }
	if completion.complete { return completion.success }
	if completion.children.len == 0 { return none }
	for child in completion.children {
		value := store.refresh_completions[child] or { return none }
		if !value.complete { return none }
		completion.success = completion.success && value.success
	}
	completion.complete = true
	store.refresh_completions[id] = completion.clone()
	return completion.success
}

fn refresh_backoff(attempts int) i64 {
	if attempts >= 5 { return 1000 }
	return i64(50) << attempts
}

pub fn (mut store LspStore) poll_workspace_diagnostics(mut cx LspContext) {
	if store.mode != .local { return }
	for server_id, original_state in store.local.language_servers.clone() {
		if original_state.kind != .running { continue }
		for key, original_task in original_state.workspace_diagnostics_refresh_tasks {
			mut task := original_task.clone()
			if task.phase == .closed { continue }
			if task.phase == .requesting {
				// Refreshes arriving while a request is in flight remain waiters for
				// the next attempt. Progress extends inactivity without resolving it.
				if task.refresh_queue.len > 0 {
					task.refresh_requested = true
					for waiter in task.refresh_queue {
						if waiter != 0 { task.queued_waiters << waiter }
					}
					task.refresh_queue.clear()
				}
				mut failure := ''
				response := (cx.request_result(task.request_id) or {
					failure = err.msg()
					Pending[string]{}
				}).value
				if failure.len > 0 {
					outcome := if failure.contains('connection reset') {
						WorkspacePullOutcome.connection_reset
					} else if failure.contains('retrigger') {
						WorkspacePullOutcome.cancelled_retrigger
					} else if failure.contains('denied') {
						WorkspacePullOutcome.denied
					} else {
						WorkspacePullOutcome.failure
					}
					store.write_workspace_refresh(server_id, key.clone(), task)
					store.complete_workspace_pull(server_id, key.clone(), outcome, WorkspaceDiagnosticReport{}, failure, mut cx)
					continue
				}
				if payload := response {
					parsed := json2.decode[WorkspaceDiagnosticReport](payload) or {
						store.write_workspace_refresh(server_id, key.clone(), task)
						store.complete_workspace_pull(server_id, key.clone(), .failure, WorkspaceDiagnosticReport{}, err.msg(), mut cx)
						continue
					}
					store.write_workspace_refresh(server_id, key.clone(), task)
					store.complete_workspace_pull(server_id, key.clone(), .success, parsed, '', mut cx)
					continue
				}
				if task.timeout_ms > 0 && cx.now_ms - task.last_progress_at >= task.timeout_ms {
					// Inactivity releases all current callers, but does not cancel a
					// server's intentionally long-lived workspace request.
					store.finish_refresh_waiters(task.waiters.clone(), false)
					store.finish_refresh_waiters(task.queued_waiters.clone(), false)
					task.waiters.clear()
					task.queued_waiters.clear()
					task.last_progress_at = cx.now_ms
				}
				store.write_workspace_refresh(server_id, key.clone(), task)
				continue
			}
			if task.phase == .idle {
				if task.refresh_queue.len == 0 { continue }
				for waiter in task.refresh_queue { if waiter != 0 { task.waiters << waiter } }
				task.refresh_queue.clear()
				task.phase = .backoff
				task.due_at = cx.now_ms + refresh_backoff(task.attempts)
			}
			if task.phase == .repull {
				if task.refresh_queue.len == 0 && cx.now_ms < task.due_at { continue }
				for waiter in task.refresh_queue { if waiter != 0 { task.waiters << waiter } }
				task.refresh_queue.clear()
				task.phase = .backoff
				task.due_at = cx.now_ms + refresh_backoff(task.attempts)
			}
			if task.phase == .backoff && cx.now_ms >= task.due_at {
				task.requests++
				if task.attempts > 50 {
					store.finish_refresh_waiters(task.waiters.clone(), false)
					store.finish_refresh_waiters(task.queued_waiters.clone(), false)
					task.waiters.clear()
					task.queued_waiters.clear()
					task.attempts = 48
					task.phase = .idle
					cx.emit('log.error', server_id, {
						'message': 'Failed to pull workspace diagnostics 50 times, pausing until the next refresh'
					})
				} else {
					task.attempts++
					task.waiters << task.queued_waiters
					task.queued_waiters.clear()
					for waiter in task.refresh_queue { if waiter != 0 { task.waiters << waiter } }
					task.refresh_queue.clear()
					mut token := 'workspace/diagnostic/${server_id}/${task.requests}'
					if registration := task.registration_id {
						token += '/${workspace_diagnostics_token_start}${registration}'
					}
					task.current_request_token = token.clone()
					previous := store.result_ids_for_workspace_refresh(server_id, task.registration_id)
					mut previous_ids := []map[string]string{}
					for path, value in previous {
						if uri := file_path_to_lsp_url(path) {
							previous_ids << {
								'uri':   uri
								'value': value
							}
						}
					}
					mut params := map[string]json2.Any{}
					params['previousResultIds'] = json2.decode[json2.Any](json2.encode(previous_ids)) or { json2.Any([]json2.Any{}) }
					if identifier := task.identifier {
						params['identifier'] = json2.Any(identifier)
					}
					params['partialResultToken'] = json2.Any(token)
					task.request_id = cx.begin_request(server_id, 'workspace/diagnostic', json2.encode(params))
					task.last_progress_at = cx.now_ms
					task.refresh_requested = false
					task.phase = .requesting
				}
			}
			store.write_workspace_refresh(server_id, key, task)
		}
	}
}

fn (mut store LspStore) write_workspace_refresh(server_id u64, key string, task WorkspaceRefreshTask) {
	if mut state := store.local.language_servers[server_id] {
		if key !in state.workspace_diagnostics_refresh_tasks { return }
		state.workspace_diagnostics_refresh_tasks[key] = task
		store.local.language_servers[server_id] = state
	}
}

pub fn (mut store LspStore) complete_workspace_pull(server_id u64, key string, outcome WorkspacePullOutcome, report WorkspaceDiagnosticReport, message string, mut cx LspContext) {
	state := store.local.language_servers[server_id] or { return }
	mut task := state.workspace_diagnostics_refresh_tasks[key] or { return }
	if task.phase != .requesting { return }
	task.current_request_token = none
	match outcome {
		.timeout, .connection_reset {
			task.phase = .backoff
			task.due_at = cx.now_ms + refresh_backoff(task.attempts)
		}
		.cancelled_retrigger {
			task.attempts = 0
			task.phase = if task.refresh_requested { .backoff } else { .repull }
			task.due_at = cx.now_ms + if task.refresh_requested {
				refresh_backoff(0)
			} else {
				workspace_diagnostics_repull_delay_ms
			}
		}
		.failure, .denied {
			cx.emit(if outcome == .denied { 'log.debug' } else { 'log.error' }, server_id, {
				'message': message
			})
			store.finish_refresh_waiters(task.waiters.clone(), false)
			task.waiters.clear()
			task.phase = if task.refresh_requested { .backoff } else { .idle }
			task.due_at = cx.now_ms + refresh_backoff(task.attempts)
		}
		.success {
			task.attempts = 0
			store.apply_workspace_diagnostic_report(server_id, report, task.registration_id, mut cx)
			store.finish_refresh_waiters(task.waiters.clone(), true)
			task.waiters.clear()
			task.phase = if task.refresh_requested { .backoff } else { .repull }
			task.due_at = cx.now_ms + if task.refresh_requested {
				refresh_backoff(0)
			} else {
				workspace_diagnostics_repull_delay_ms
			}
		}
	}
	store.write_workspace_refresh(server_id, key, task)
}

pub fn (mut store LspStore) pull_document_diagnostics_for_server(server_id u64, source_buffer_id ?u64, mut cx LspContext) u64 {
	if store.mode != .local { return 0 }
	mut buffers := []u64{}
	for buffer_id, servers in store.local.buffers_opened_in_servers {
		if id := source_buffer_id {
			if id == buffer_id { continue }
		}
		if server_id in servers { buffers << buffer_id }
	}
	return store.refresh_background_diagnostics_for_buffers(buffers, mut cx)
}

pub fn (mut store LspStore) pull_document_diagnostics_for_buffer_edit(buffer_id u64, mut cx LspContext) {
	if buffer_id !in cx.buffers { return }
	servers := store.language_server_ids_for_opened_buffer(buffer_id) or { return }
	for server_id in servers {
		if !store.text_document_capability_matches_for_server(buffer_id, server_id, 'textDocument/diagnostic', cx) {
			continue
		}
		state := store.local.language_servers[server_id] or { continue }
		if provider := state.server.capabilities.diagnostic_provider {
			if diagnostics_inter_file_dependencies(&provider) {
				store.pull_document_diagnostics_for_server(server_id, buffer_id, mut cx)
			}
		}
	}
}
