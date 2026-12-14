// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

// An embedder completes only requests whose native work has actually finished.
// Advancing drives the owned continuations until no immediate work remains;
// a pending native operation is retained across calls, just like a Rust future.
pub fn (mut store GitStore) complete_request(id u64, reply HostReply, mut cx GitContext) {
	cx.complete(id, reply)
	store.advance(mut cx)
}

pub fn (mut store GitStore) advance(mut cx GitContext) {
	if !store.alive { return }
	for {
		before_requests := cx.requests.len
		before_effects := cx.effects.len
		before_replies := cx.replies.keys()
		for repository_id in store.repositories.keys() {
			mut repo := store.repository(repository_id) or { continue }
			repo.advance(mut cx)
			continuations := repo.store_continuations.clone()
			repo.store_continuations.clear()
			events := repo.events.clone()
			repo.events.clear()
			store.repositories[repository_id] = repo.clone()
			for continuation in continuations {
				store.apply_store_continuation(repository_id, continuation.clone(), mut cx) or { cx.complete(continuation.id, HostReply{ failure: err.msg() }) }
			}
			for event in events { store.on_repository_event(repository_id, event, mut cx) }
		}
		store.advance_core_operations(mut cx)
		for id in store.rpc_operations.keys() { store.finish_rpc(id, mut cx) or { continue } }
		for buffer_id in store.diffs.keys() {
			mut state := store.buffer_git_state(buffer_id) or { continue }
			state.advance_recalculation(mut cx) or {
				cx.emit(HostEffect{ kind: 'log.error', buffer_id: buffer_id, message: err.msg() })
				false
			}
			state.advance_conflict_parse(mut cx) or {
				cx.emit(HostEffect{ kind: 'log.error', buffer_id: buffer_id, message: err.msg() })
				false
			}
			store.diffs[buffer_id] = state.clone()
		}
		store.finish_hunk_operations(mut cx)
		store.finish_index_writes(mut cx)
		for id in store.diff_operations.keys() {
			op := store.diff_operation(id) or { continue }
			if op.finished { continue }
			match op.kind {
				'display_refresh' { store.finish_display_diff_refresh(id, mut cx) or { continue } }
				'open' { store.finish_open_diff(id, mut cx) or { continue } }
				'conflict' { store.finish_open_conflict_set(id, mut cx) or { continue } }
				else {}
			}
		}
		store.advance_store_effects(mut cx)
		store.advance_rpc_streams(mut cx)
		store.advance_downstream(mut cx)
		// A completed native reply can be replaced by a bridge reply without
		// changing the count. Its new identity still wakes another continuation.
		if cx.requests.len == before_requests && cx.effects.len == before_effects && cx.replies.keys() == before_replies {
			break
		}
	}
}

fn (mut store GitStore) apply_store_continuation(repository_id u64, continuation StoreContinuation, mut cx GitContext) ! {
	mut result := RepositoryResult{}
	match continuation.kind {
		'set_active_repository' { store.set_active_repo_id(repository_id, mut cx) }
		'prepare_whole_file_index' {
			counts := store.prepare_whole_file_index(repository_id, continuation.paths, continuation.stage, mut cx)
			result.payload = json2.encode(counts)
		}
		'finish_whole_file_index' {
			request := json2.decode[RepositoryRequest](continuation.payload)!
			counts := json2.decode[map[u64]u64](request.payload)!
			store.finish_whole_file_index(repository_id, continuation.paths, counts, continuation.success, mut cx)
		}
		'set_index_written' {
			request := json2.decode[RepositoryRequest](continuation.payload)!
			store.set_index_written(repository_id, request.path, continuation.operation_count, cx)!
		}
		'reload_diff_bases_prepare' {
			result.payload = json2.encode(store.prepare_repository_diff_reload(repository_id, cx))
		}
		'reload_diff_bases_apply' {
			request := json2.decode[RepositoryRequest](continuation.payload)!
			store.apply_repository_diff_reload(json2.decode[[]BufferDiffBasesUpdate](request.payload)!, mut cx)
		}
		'build_permalink' {
			repo := store.repository_for_request(repository_id)!
			store.begin_permalink_bridge(repo, continuation, mut cx)!
			return
		}
		else { return error('unknown GitStore continuation ' + continuation.kind) }
	}
	cx.complete(continuation.id, HostReply{ payload: json2.encode(result) })
}

fn (mut store GitStore) advance_store_effects(mut cx GitContext) {
	end := cx.effects.len
	for i := store.store_effect_cursor; i < end; i++ {
		effect := cx.effects[i].clone()
		if effect.kind == 'git_store.conflicts_updated' {
			store.emit_store_event(GitStoreEvent{ kind: .conflicts_updated }, mut cx)
			continue
		}
		if effect.repository_id !in store.repositories { continue }
		match effect.kind {
			'notify' { store.on_jobs_updated(mut cx) }
			'store.downstream_snapshot' {
				downstream := store.downstream_client() or { continue }
				if effect.message != downstream.generation.str() { continue }
				snapshot := json2.decode[RepositorySnapshot](effect.payload) or {
					cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
					continue
				}
				store.enqueue_downstream(DownstreamUpdate{ kind: .repository, repository_id: effect.repository_id, snapshot: snapshot }, mut cx)
			}
			else {}
		}
	}
	store.store_effect_cursor = end
}

// The Rust askpass closure resolves GitStore::downstream_client at prompt time.
pub fn (store &GitStore) dispatch_remote_delegate(delegate_id u64, prompt string, mut cx GitContext) ?u64 {
	route := (&cx).remote_askpass_routes[delegate_id] or { return none }
	if route.store_id != store.id || !store.alive { return none }
	client := if downstream := store.downstream_client() {
		?u64(downstream.client_id)
	} else {
		?u64(none)
	}
	return begin_remote_delegate_prompt(delegate_id, prompt, client, mut cx)
}
