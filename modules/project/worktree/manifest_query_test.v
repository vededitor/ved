// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.manifesttree

fn test_manifest_delegate_owns_worktree_snapshot() {
	mut snapshot := Snapshot{worktree_id: 42}
	snapshot.entries_by_path['src'] = Entry{kind: .unloaded_dir}
	snapshot.entries_by_path['Cargo.toml'] = Entry{kind: .file}
	delegate := manifesttree.new_delegate(snapshot)
	dir := 'src'
	file := 'Cargo.toml'
	missing := 'unknown'
	assert delegate.worktree_id() == 42
	assert delegate.exists(&dir, true)
	assert delegate.exists(&file, false)
	assert !delegate.exists(&missing, none)
}
