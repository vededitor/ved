// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// These readonly map accessors retain the map's owner and return independent
// snapshots. A direct read through a mutable map can transfer its contents in
// ownership mode, which is incorrect for the source's cloned entity handles.
pub fn (store &GitStore) buffer_git_state(buffer_id u64) ?BufferGitState {
	if value := store.diffs[buffer_id] { return value.clone() }
	return none
}

pub fn (store &GitStore) diff_operation(id u64) ?DiffOperation {
	if value := store.diff_operations[id] { return value.clone() }
	return none
}

pub fn (host &DiffHost) native_diff(id u64) ?NativeBufferDiff {
	if value := host.diffs[id] { return value.clone() }
	return none
}

pub fn (host &DiffHost) conflict_snapshot(id u64) ?NativeConflictSet {
	if value := host.conflicts[id] { return value.clone() }
	return none
}

pub fn (host &DiffHost) display_snapshot(id u64) ?DisplayDiffBuffers {
	if value := host.display_buffers[id] { return value.clone() }
	return none
}
