// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub fn clone_repository_pair(id ProjectEntryId, repository &LocalRepositoryEntry) (ProjectEntryId, LocalRepositoryEntry) {
	return id, repository.clone()
}

pub fn snapshot_debug_paths(snapshot &Snapshot) string {
	mut entries := []string{}
	for entry in snapshot.sorted_entries() { entries << '${entry.path}: ${entry.id.value}' }
	return '{' + entries.join(', ') + '}'
}

pub fn snapshot_debug_ids(snapshot &Snapshot) string {
	mut ids := snapshot.entries_by_id.keys()
	ids.sort()
	mut entries := []string{}
	for id in ids {
		if entry := snapshot.entries_by_id[id] {
			entries << 'PathEntry { id: ${entry.id.value}, path: ${entry.path}, scan_id: ${entry.scan_id} }'
		}
	}
	return '[' + entries.join(', ') + ']'
}
