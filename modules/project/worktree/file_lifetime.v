// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import sync
import sync.arc

// A File Arc owns one strong worktree reference, just as Arc<File> contains one
// Entity<Worktree> in Rust. Its last drop may occur away from the context thread.
// The queue never stores a pointer to the movable, uniquely owned context.
struct FileEntityOwner implements Drop {
	context_id   u64
	entity_lease u64
}

struct FileOwnership {
	owner ?arc.Arc[FileEntityOwner]
}

fn (ownership &FileOwnership) clone() FileOwnership {
	if owner := ownership.owner { return FileOwnership{ owner: owner.clone() } }
	return FileOwnership{}
}

__global (
	file_release_lock         sync.Mutex
	file_release_next_context = u64(1)
	file_release_queues       = map[u64][]u64{}
)

fn (mut owner FileEntityOwner) drop() {
	file_release_lock.lock()
	if owner.context_id in file_release_queues {
		mut queue := file_release_queues[owner.context_id].clone()
		queue << owner.entity_lease
		file_release_queues[owner.context_id] = queue
	}
	file_release_lock.unlock()
}

fn (mut cx WorktreeContext) ensure_file_release_queue() ! {
	if cx.closed { return error('worktree context is closed') }
	if cx.file_release_context != 0 { return }
	file_release_lock.lock()
	if file_release_next_context == 0 {
		file_release_lock.unlock()
		return error('worktree context identity space exhausted')
	}
	cx.file_release_context = file_release_next_context
	file_release_next_context++
	file_release_queues[cx.file_release_context] = []u64{}
	file_release_lock.unlock()
}

fn (mut cx WorktreeContext) own_file(worktree_id u64) !FileOwnership {
	cx.ensure_file_release_queue()!
	lease := cx.retain(worktree_id)!
	return FileOwnership{ owner: arc.new(FileEntityOwner{ context_id: cx.file_release_context, entity_lease: lease }) }
}

fn (cx &WorktreeContext) pending_file_releases(worktree_id u64) int {
	if cx.file_release_context == 0 { return 0 }
	file_release_lock.lock()
	mut count := 0
	for lease in cx.file_releases_in_flight {
		if (cx.entity_leases[lease] or { u64(0) }) == worktree_id { count++ }
	}
	if queue := file_release_queues[cx.file_release_context] {
		for lease in queue {
			if (cx.entity_leases[lease] or { u64(0) }) == worktree_id { count++ }
		}
	}
	file_release_lock.unlock()
	return count
}

pub fn (mut cx WorktreeContext) drain_file_releases() {
	if cx.draining_file_releases || cx.file_release_context == 0 || cx.closed { return }
	cx.draining_file_releases = true
	for {
		if cx.closed { break }
		file_release_lock.lock()
		if cx.file_release_context !in file_release_queues {
			file_release_lock.unlock()
			break
		}
		queue := file_release_queues[cx.file_release_context].clone()
		cx.file_releases_in_flight = queue.clone()
		file_release_queues[cx.file_release_context] = []u64{}
		file_release_lock.unlock()
		if queue.len == 0 { break }
		// Native release callbacks execute only after the queue lock is released.
		for lease in queue { cx.release_lease(lease) }
		cx.file_releases_in_flight.clear()
	}
	cx.file_releases_in_flight.clear()
	cx.draining_file_releases = false
}

pub fn (mut cx WorktreeContext) shutdown() {
	if cx.closed { return }
	cx.drain_file_releases()
	cx.closed = true
	file_release_lock.lock()
	file_release_queues.delete(cx.file_release_context)
	file_release_lock.unlock()
	for task_id in cx.tasks.keys() { cx.cancel_task(task_id) }
	for id in cx.states.keys() {
		// A native callback may close the context during an outer final release.
		// Its zero-count entity is already being destroyed by that outer call.
		if id !in cx.strong_refs { continue }
		cx.strong_refs[id] = 1
		cx.release(id)
	}
	cx.drop_detached_observers()
	cx.tasks.clear()
	cx.entity_leases.clear()
	cx.strong_refs.clear()
	cx.requests.clear()
	cx.live_requests.clear()
	cx.replies.clear()
}

pub fn (mut cx WorktreeContext) drop() { cx.shutdown() }
