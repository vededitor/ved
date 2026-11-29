module lspstore

import json2

pub fn (mut store LspStore) disk_based_diagnostics_started(server_id u64, mut cx LspContext) {
	if mut status := store.language_server_statuses[server_id] {
		status.has_pending_diagnostic_updates = true
		store.language_server_statuses[server_id] = status
	}
	cx.emit('DiskBasedDiagnosticsStarted', server_id, {})
	cx.emit('LanguageServerUpdate.DiskBasedDiagnosticsUpdating', server_id, {})
}

pub fn (mut store LspStore) disk_based_diagnostics_finished(server_id u64, mut cx LspContext) {
	if mut status := store.language_server_statuses[server_id] {
		status.has_pending_diagnostic_updates = false
		store.language_server_statuses[server_id] = status
	}
	cx.emit('DiskBasedDiagnosticsFinished', server_id, {})
	cx.emit('LanguageServerUpdate.DiskBasedDiagnosticsUpdated', server_id, {})
}

// Saving repeatedly replaces the deadline. The first save starts the event;
// completion is emitted only after one quiet second, never synchronously.
pub fn (mut store LspStore) simulate_disk_based_diagnostics_events_if_needed(server_id u64, mut cx LspContext) {
	if store.mode != .local { return }
	state := store.local.language_servers[server_id] or { return }
	if state.kind != .running || state.adapter.disk_based_diagnostics_progress_token != none {
		return
	}
	was_pending := server_id in store.disk_diagnostic_due_at
	store.disk_diagnostic_due_at[server_id] = cx.now_ms + 1000
	if !was_pending { store.disk_based_diagnostics_started(server_id, mut cx) }
}

pub fn (mut store LspStore) poll_disk_diagnostics(mut cx LspContext) {
	for server_id, deadline in store.disk_diagnostic_due_at.clone() {
		if cx.now_ms >= deadline {
			store.disk_diagnostic_due_at.delete(server_id)
			store.disk_based_diagnostics_finished(server_id, mut cx)
			if mut state := store.local.language_servers[server_id] {
				state.simulate_disk_based_diagnostics_completion = none
				store.local.language_servers[server_id] = state
			}
		}
	}
}

pub fn (store &LspStore) language_server_statuses() map[u64]LanguageServerStatus {
	return store.language_server_statuses.clone()
}

pub fn (store &LspStore) should_forward_untagged_binary_status(server_name string) bool {
	if store.mode != .local { return false }
	for _, seed in store.local.language_server_seeds { if seed.name == server_name { return true } }
	for _, status in store.language_server_statuses {
		if status.name == server_name { return true }
	}
	return false
}

pub fn (mut store LspStore) on_lsp_progress(params ProgressParams, server_id u64, disk_token ?string, mut cx LspContext) {
	if work := params.work_done {
		store.handle_work_done_progress(work, server_id, disk_token, params.token, mut cx)
		return
	}
	report := params.workspace_report or { return }
	if params.token.kind != .text || store.mode != .local { return }
	token := params.token.text.clone()
	mut registration := ?string(none)
	if token.contains(workspace_diagnostics_token_start) {
		registration = token.all_after(workspace_diagnostics_token_start)
	}
	key := if token.contains(workspace_diagnostics_token_start) {
		'1' + token.all_after(workspace_diagnostics_token_start)
	} else {
		'0'
	}
	mut state := store.local.language_servers[server_id] or { return }
	if state.kind != .running { return }
	mut task := state.workspace_diagnostics_refresh_tasks[key] or { return }
	current := task.current_request_token or { return }
	if current != token { return }
	task.last_progress_at = cx.now_ms
	state.workspace_diagnostics_refresh_tasks[key] = task
	store.local.language_servers[server_id] = state
	store.apply_workspace_diagnostic_report(server_id, report, registration, mut cx)
}

pub fn (mut store LspStore) handle_work_done_progress(work WorkDoneProgress, server_id u64, disk_token ?string, token ProgressToken, mut cx LspContext) {
	status := store.language_server_statuses[server_id] or { return }
	if token.key() !in status.progress_tokens { return }
	mut disk := false
	if prefix := disk_token { disk = token.kind == .text && token.text.starts_with(prefix) }
	match work.kind {
		.begin {
			if disk { store.disk_based_diagnostics_started(server_id, mut cx) }
			store.on_lsp_work_start(server_id, token, LanguageServerProgress{
				title:                              work.title
				message:                            work.message
				percentage:                         work.percentage
				is_cancellable:                     work.cancellable or { false }
				is_disk_based_diagnostics_progress: disk
				last_update_at:                     cx.now_ms
			}, mut cx)
		}
		.report {
			store.on_lsp_work_progress(server_id, token, LanguageServerProgress{
				message:                            work.message
				percentage:                         work.percentage
				is_cancellable:                     work.cancellable or { false }
				is_disk_based_diagnostics_progress: disk
				last_update_at:                     cx.now_ms
			}, mut cx)
		}
		.end {
			mut updated := status.clone()
			updated.progress_tokens.delete(token.key())
			store.language_server_statuses[server_id] = updated
			store.on_lsp_work_end(server_id, token, mut cx)
			if disk { store.disk_based_diagnostics_finished(server_id, mut cx) }
		}
	}
}

pub fn (mut store LspStore) on_lsp_work_start(server_id u64, token ProgressToken, progress LanguageServerProgress, mut cx LspContext) {
	if mut status := store.language_server_statuses[server_id] {
		status.pending_work[token.key()] = progress.clone()
		store.language_server_statuses[server_id] = status
		cx.notify()
	}
	cx.emit('LanguageServerUpdate.WorkStart', server_id, {
		'token':    json2.encode(token)
		'progress': json2.encode(progress)
	})
}

pub fn (mut store LspStore) on_lsp_work_progress(server_id u64, token ProgressToken, progress LanguageServerProgress, mut cx LspContext) {
	mut did_update := false
	if mut status := store.language_server_statuses[server_id] {
		key := token.key()
		if mut previous := status.pending_work[key] {
			if progress.last_update_at - previous.last_update_at >= server_progress_throttle_timeout_ms {
				previous.last_update_at = progress.last_update_at
				if message := progress.message { previous.message = message }
				if percentage := progress.percentage { previous.percentage = percentage }
				previous.is_cancellable = progress.is_cancellable
				status.pending_work[key] = previous
				did_update = true
			}
		} else {
			status.pending_work[key] = progress.clone()
			did_update = true
		}
		store.language_server_statuses[server_id] = status
	}
	if did_update {
		cx.emit('LanguageServerUpdate.WorkProgress', server_id, {
			'token':    json2.encode(token)
			'progress': json2.encode(progress)
		})
	}
}

pub fn (mut store LspStore) on_lsp_work_end(server_id u64, token ProgressToken, mut cx LspContext) {
	mut refresh := false
	if mut status := store.language_server_statuses[server_id] {
		if previous := status.pending_work[token.key()] {
			refresh = !previous.is_disk_based_diagnostics_progress
		}
		status.pending_work.delete(token.key())
		store.language_server_statuses[server_id] = status
		if refresh { store.refresh_inlay_hints_on_work_end(server_id, mut cx) }
		cx.notify()
	}
	cx.emit('LanguageServerUpdate.WorkEnd', server_id, {
		'token': json2.encode(token)
	})
}

pub fn (store &LspStore) language_servers_running_disk_based_diagnostics() []u64 {
	mut ids := []u64{}
	for id, status in store.language_server_statuses {
		if status.has_pending_diagnostic_updates { ids << id }
	}
	ids.sort()
	return ids
}

pub fn (mut store LspStore) cancel_language_server_work_for_buffers(buffer_ids []u64, mut cx LspContext) {
	if upstream := store.upstream_client() {
		cx.begin_request(0, 'proto.CancelLanguageServerWork', json2.encode({
			'project_id': upstream.project_id.str()
			'buffer_ids': json2.encode(buffer_ids)
		}))
	} else if store.mode == .local {
		mut ids := map[u64]bool{}
		for buffer_id in buffer_ids {
			for id in store.language_servers_for_local_buffer(buffer_id, cx) { ids[id] = true }
		}
		for id, _ in ids { store.cancel_language_server_work(id, none, mut cx) }
	}
}

pub fn (mut store LspStore) cancel_language_server_work(server_id u64, token_to_cancel ?ProgressToken, mut cx LspContext) {
	if store.mode == .local {
		state := store.local.language_servers[server_id] or { return }
		if state.kind != .running { return }
		status := store.language_server_statuses[server_id] or { return }
		for key, progress in status.pending_work {
			if wanted := token_to_cancel {
				if wanted.key() != key { continue }
			}
			if progress.is_cancellable {
				token := status.progress_tokens[key] or {
					ProgressToken{
						kind:   if key.starts_with('n:') {
							.number
						} else {
							.text
						}
						number: key[2..].int()
						text:   key[2..]
					}
				}
				cx.emit('lsp.notify', server_id, {
					'method': 'window/workDoneProgress/cancel'
					'params': json2.encode(token.to_lsp())
				})
			}
		}
	} else if upstream := store.upstream_client() {
		cx.begin_request(0, 'proto.CancelLanguageServerWork', json2.encode({
			'project_id': upstream.project_id.str()
			'server_id':  server_id.str()
			'token':      json2.encode(token_to_cancel)
		}))
	}
}
