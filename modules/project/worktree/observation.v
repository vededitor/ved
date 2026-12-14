// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

// The deprecated repository fields still travel through remote observer
// forwarding and the protocol's update splitter.
pub struct ProtoRepositoryEntry implements IClone {
pub mut:
	repository_id           u64
	branch_summary          ?gitstore.ProtoBranch
	updated_statuses        []gitstore.ProtoStatusEntry
	removed_statuses        []string
	current_merge_conflicts []string
}

// A remote observer is a detached foreground task. Closing its sender stops
// new updates while the callback and already queued updates continue draining.
pub struct DetachedUpdateObserver implements IClone {
pub mut:
	worktree_id u64
	observer    UpdateObservationState
	fs          FsBridge
}

pub fn split_worktree_update(update UpdateWorktree) []UpdateWorktree {
	mut result := []UpdateWorktree{}
	mut updated := 0
	mut removed := 0
	mut repositories := update.updated_repositories.clone()
	for {
		updated_end := if updated + 256 < update.updated_entries.len {
			updated + 256
		} else {
			update.updated_entries.len
		}
		removed_end := if removed + 256 < update.removed_entries.len {
			removed + 256
		} else {
			update.removed_entries.len
		}
		mut chunk := update.clone()
		chunk.updated_entries = update.updated_entries[updated..updated_end].clone()
		chunk.removed_entries = update.removed_entries[removed..removed_end].clone()
		chunk.updated_repositories.clear()
		chunk.removed_repositories.clear()
		mut limit := 256
		for repositories.len > 0 {
			mut repository := repositories[0].clone()
			updated_limit := if repository.updated_statuses.len < limit {
				repository.updated_statuses.len
			} else {
				limit
			}
			removed_limit := if repository.removed_statuses.len < limit {
				repository.removed_statuses.len
			} else {
				limit
			}
			chunk.updated_repositories << ProtoRepositoryEntry{
				repository_id:           repository.repository_id
				branch_summary:          repository.branch_summary
				updated_statuses:        repository.updated_statuses[..updated_limit].clone()
				removed_statuses:        repository.removed_statuses[..removed_limit].clone()
				current_merge_conflicts: repository.current_merge_conflicts.clone()
			}
			repository.updated_statuses = repository.updated_statuses[updated_limit..].clone()
			repository.removed_statuses = repository.removed_statuses[removed_limit..].clone()
			if repository.updated_statuses.len == 0 && repository.removed_statuses.len == 0 {
				repositories.delete(0)
			} else {
				repositories[0] = repository
			}
			consumed := updated_limit + removed_limit
			limit = if consumed >= limit { 0 } else { limit - consumed }
			if limit == 0 { break }
		}
		updated = updated_end
		removed = removed_end
		done := updated == update.updated_entries.len && removed == update.removed_entries.len && repositories.len == 0
		if done { chunk.removed_repositories = update.removed_repositories.clone() }
		chunk.is_last_update = update.is_last_update && done
		result << chunk
		if done { break }
	}
	return result
}

pub fn (tree &Worktree) observe_updates(project_id u64, callback NativeLease, mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	if tree.is_local() {
		LocalWorktree{ id: tree.id }.observe_updates(project_id, callback, mut cx)!
	} else {
		RemoteWorktree{ id: tree.id }.observe_updates(project_id, callback, mut cx)!
	}
}

pub fn (tree &LocalWorktree) observe_updates(project_id u64, callback NativeLease, mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	mut state := cx.state(tree.id) or { return error('worktree was dropped') }
	if mut observer := state.update_observer {
		observer.resume_generation++
		observer.paused = false
		state.update_observer = observer
		cx.states[tree.id] = state
		return
	}
	if callback.kind != .callback || callback.token == 0 {
		return error('update observer requires a live callback lease')
	}
	retained := state.fs.retain(callback)!
	state.update_observer = UpdateObservationState{
		id:         cx.allocate_id()
		project_id: project_id
		callback:   retained
		local:      true
		updates:    split_worktree_update(state.local_snapshot.snapshot.build_initial_update(project_id, state.local_snapshot.snapshot.worktree_id))
	}
	cx.states[tree.id] = state
}

pub fn (tree &RemoteWorktree) observe_updates(project_id u64, callback NativeLease, mut cx WorktreeContext) ! {
	cx.drain_file_releases()
	if callback.kind != .callback || callback.token == 0 {
		return error('update observer requires a live callback lease')
	}
	initial := cx.state(tree.id) or { return error('worktree was dropped') }
	retained := initial.fs.retain(callback)!
	Worktree{ id: tree.id, kind: .remote }.stop_observing_updates(mut cx)
	mut state := cx.state(tree.id) or {
		initial.fs.release(retained) or { cx.logs << err.msg() }
		return error('worktree was dropped')
	}
	state.update_observer = UpdateObservationState{
		id:         cx.allocate_id()
		project_id: project_id
		callback:   retained
		updates:    split_worktree_update(state.remote_snapshot.build_initial_update(project_id, state.remote_snapshot.worktree_id))
	}
	cx.states[tree.id] = state
}

pub fn (tree &Worktree) stop_observing_updates(mut cx WorktreeContext) {
	cx.drain_file_releases()
	current := cx.states[tree.id] or { return }
	mut state := current.clone()
	mut observer := state.update_observer or { return }
	state.update_observer = none
	cx.states[tree.id] = state.clone()
	if observer.local || cx.closed {
		if request := observer.waiting { cx.cancel_request(request) }
		state.fs.release(observer.callback) or { cx.logs << err.msg() }
	} else {
		observer.closed = true
		cx.detached_observers[observer.id] = DetachedUpdateObserver{
			worktree_id: tree.id
			observer:    observer
			fs:          state.fs.clone()
		}
	}
}

fn (mut cx WorktreeContext) advance_observation_record(id u64, mut observer UpdateObservationState) bool {
	if waiting := observer.waiting {
		reply := cx.take_reply(waiting) or { return false }
		observer.waiting = none
		if reply.cancelled || reply.failure.len > 0 || !reply.accepted {
			if observer.local || cx.closed {
				observer.paused = observer.started_generation == observer.resume_generation
			} else {
				return true
			}
		} else if observer.updates.len > 0 {
			observer.updates.delete(0)
		}
	}
	if observer.closed && observer.updates.len == 0 { return true }
	if !observer.paused && observer.updates.len > 0 {
		mut next := observer.updates[0].clone()
		next.project_id = observer.project_id
		chunks := split_worktree_update(next)
		if chunks.len > 1 {
			observer.updates.delete(0)
			observer.updates.insert(0, chunks.clone())
		}
		observer.started_generation = observer.resume_generation
		observer.waiting = cx.request(NativeRequest{ kind: .observer, worktree_id: id, resource: observer.callback, update: chunks[0] })
	}
	return false
}

pub fn (mut cx WorktreeContext) advance_observer(id u64) {
	cx.drain_file_releases()
	mut state := cx.state(id) or { return }
	mut observer := state.update_observer or { return }
	if cx.advance_observation_record(id, mut observer) {
		state.update_observer = none
		cx.states[id] = state.clone()
		state.fs.release(observer.callback) or { cx.logs << err.msg() }
	} else {
		state.update_observer = observer
		cx.states[id] = state
	}
}

pub fn (mut cx WorktreeContext) advance_detached_observers() {
	mut ids := cx.detached_observers.keys()
	ids.sort()
	for id in ids {
		mut detached := cx.detached_observers[id] or { continue }
		if cx.advance_observation_record(detached.worktree_id, mut detached.observer) {
			cx.detached_observers.delete(id)
			// The source detached task takes the current sender on completion,
			// even if a later observation call has replaced that sender.
			Worktree{ id: detached.worktree_id, kind: .remote }.stop_observing_updates(mut cx)
			detached.fs.release(detached.observer.callback) or { cx.logs << err.msg() }
		} else {
			cx.detached_observers[id] = detached
		}
	}
}

pub fn (mut cx WorktreeContext) drop_detached_observers() {
	ids := cx.detached_observers.keys()
	for id in ids {
		detached := cx.detached_observers[id] or { continue }
		cx.detached_observers.delete(id)
		if waiting := detached.observer.waiting { cx.cancel_request(waiting) }
		detached.fs.release(detached.observer.callback) or { cx.logs << err.msg() }
	}
}
