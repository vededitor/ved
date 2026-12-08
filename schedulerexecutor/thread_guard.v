// SPDX-License-Identifier: GPL-3.0-or-later
module schedulerexecutor

// Keep this guard before the owned future. Its nongeneric destructor checks
// thread affinity before structural cleanup reaches the inner future.
pub struct ThreadAffinityGuard implements Drop {
	creator_thread u64
mut:
	location string
	dropped bool
}

pub fn new_thread_affinity_guard(location string) ThreadAffinityGuard {
	return ThreadAffinityGuard{creator_thread: current_thread_id(), location: location}
}

pub fn (guard &ThreadAffinityGuard) check_poll() {
	assert guard.creator_thread == current_thread_id(), "local task polled by a thread that didn't spawn it. Task spawned at ${guard.location}"
}

pub fn (mut guard ThreadAffinityGuard) drop() {
	if guard.dropped { return }
	assert guard.creator_thread == current_thread_id(), "local task dropped by a thread that didn't spawn it. Task spawned at ${guard.location}"
	guard.dropped = true
	unsafe { guard.location.free() }
}
