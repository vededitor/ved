// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

struct RemoveRepositoryMessage {
	project_id u64
	id         u64
}

pub fn (store &GitStore) downstream_client() ?DownstreamClient {
	if downstream := store.state.downstream { return downstream.clone() }
	return none
}

pub fn (store &GitStore) upstream_client() ?u64 {
	return if store.state.mode == .remote { store.state.upstream_client } else { none }
}

pub fn (mut store GitStore) shared(project_id u64, client_id u64, mut cx GitContext) {
	if previous := store.downstream_client() {
		if store.is_local() {
			if waiting := previous.waiting {
				cx.emit(HostEffect{ kind: 'task.cancel', id: waiting })
			}
		}
	}
	store.downstream_generation++
	cx.downstream_generations[store.id] = store.downstream_generation
	cx.downstream_enabled[store.id] = true
	mut downstream := DownstreamClient{ client_id: client_id, project_id: project_id, generation: store.downstream_generation }
	if store.state.mode == .remote {
		for id in store.repositories.keys() {
			repo := store.repository(id) or { continue }
			store.send_forwarded_message('rpc.send_split_update_repository', client_id, project_id, repo.snapshot_data.id, json2.encode(repo.snapshot_data.initial_update(project_id),
				escape_unicode: true
				time_as_unix:   true
			), mut cx)
		}
		store.state.downstream = downstream.clone()
	} else {
		for id in store.repositories.keys() {
			repo := store.repository(id) or { continue }
			downstream.updates << DownstreamUpdate{ kind: .repository, repository_id: repo.snapshot_data.id, snapshot: repo.snapshot_data.clone() }
		}
		store.state.downstream = downstream.clone()
		store.advance_downstream(mut cx)
	}
}

pub fn (mut store GitStore) unshared(mut cx GitContext) {
	if downstream := store.downstream_client() {
		if store.state.mode == .local {
			if id := downstream.waiting { cx.emit(HostEffect{ kind: 'task.cancel', id: id }) }
		}
	}
	store.state.downstream = none
	store.downstream_generation++
	cx.downstream_generations[store.id] = store.downstream_generation
	cx.downstream_enabled[store.id] = false
	store.shared_diffs.clear()
}

pub fn (mut store GitStore) forget_shared_diffs_for(peer_id u64) {
	store.shared_diffs.delete(peer_id)
}

pub fn (mut store GitStore) enqueue_downstream(update DownstreamUpdate, mut cx GitContext) {
	mut downstream := store.downstream_client() or { return }
	if store.state.mode != .local { return }
	downstream.updates << update.clone()
	store.state.downstream = downstream.clone()
	store.advance_downstream(mut cx)
}

// The local downstream worker serializes updates and retains its previous
// snapshots. Splitting a protocol update is an external rpc-crate operation;
// the adapter sends all of its pieces in order and supplies the actual result.
pub fn (mut store GitStore) advance_downstream(mut cx GitContext) {
	if !store.alive { return }
	mut downstream := store.downstream_client() or { return }
	if store.state.mode != .local { return }
	if waiting := (&downstream).waiting {
		reply := cx.take_reply(waiting) or { return }
		if reply.cancelled || reply.failure != none {
			// The Rust worker's failed future is discarded, then its state drops.
			store.state.downstream = none
			cx.downstream_enabled[store.id] = false
			return
		}
		downstream.waiting = none
	}
	if downstream.updates.len == 0 {
		store.state.downstream = downstream.clone()
		return
	}
	update := downstream.updates[0].clone()
	downstream.updates.delete(0)
	mut request := HostRequest{ peer_id: downstream.client_id, client_id: downstream.client_id, project_id: downstream.project_id, repository_id: update.repository_id }
	match update.kind {
		.repository {
			message := if old := (&downstream).snapshots[update.repository_id] {
				update.snapshot.build_update(&old, downstream.project_id)
			} else {
				update.snapshot.initial_update(downstream.project_id)
			}
			downstream.snapshots[update.repository_id] = update.snapshot.clone()
			request.kind = 'rpc.send_split_update_repository'
			request.payload = json2.encode(message, escape_unicode: true, time_as_unix: true)
		}
		.remove {
			request.kind = 'rpc.send_remove_repository'
			request.payload = json2.encode(RemoveRepositoryMessage{ project_id: downstream.project_id, id: update.repository_id },
				escape_unicode: true
				time_as_unix:   true
			)
		}
	}
	downstream.waiting = cx.request(request)
	store.state.downstream = downstream.clone()
}

pub fn (mut store GitStore) complete_downstream(request_id u64, reply HostReply, mut cx GitContext) {
	downstream := store.downstream_client() or { return }
	if downstream.waiting != ?u64(request_id) { return }
	cx.complete(request_id, reply)
	store.advance_downstream(mut cx)
}

fn (mut store GitStore) send_forwarded_message(kind string, client_id u64, project_id u64, repository_id u64, payload string, mut cx GitContext) {
	request_id := cx.request(HostRequest{ kind: kind, peer_id: client_id, client_id: client_id, project_id: project_id, repository_id: repository_id, payload: payload })
	store.core_operations[request_id] = CoreOperation{ id: request_id, kind: 'forward', request_id: request_id, detached: true }
}

pub fn (mut store GitStore) send_downstream_diff_bases(update UpdateDiffBases, mut cx GitContext) {
	downstream := store.downstream_client() or { return }
	mut message := update.clone()
	message.project_id = downstream.project_id
	store.send_forwarded_message('rpc.send_update_diff_bases', downstream.client_id, downstream.project_id, 0, json2.encode(message,
		escape_unicode: true
		time_as_unix:   true
	), mut cx)
}
