// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module manifesttree

import modules.project.lspservertree { ProjectPath }
import sync.arc
import modules.project.worktreestore as store

struct Entries {
	tree u64
	paths map[string]bool
}

fn (s &Entries) id() u64 { return s.tree }
fn (s &Entries) entry_is_dir(path &string) ?bool { return s.paths[*path] or { return none } }

struct Lease {
	key u64
	releases arc.Atomic[int]
}

fn (lease &Lease) id() u64 { return lease.key }
fn (lease &Lease) release() { lease.releases.add(1) }

struct Fixture {
	releases arc.Atomic[int] = arc.new_atomic(0)
	searches arc.Atomic[int] = arc.new_atomic(0)
	depth arc.Atomic[int] = arc.new_atomic(0)
	enabled arc.Atomic[bool] = arc.new_atomic(true)
}

fn (f &Fixture) lease(key u64) store.Resource {
	return store.resource(Lease{key, f.releases.clone()})
}

fn (mut f Fixture) subscribe_store() store.Resource { return f.lease(100) }
fn (mut f Fixture) observe_settings() store.Resource { return f.lease(101) }

fn (mut f Fixture) subscribe_worktree(id u64) ?store.Resource {
	if id == 99 { return none }
	return f.lease(id)
}

fn (mut _ Fixture) removed_path(change &store.Resource) ?string {
	if change.id() == 7 { return 'pkg' }
	return none
}

fn (mut _ Fixture) entry_path(id u64) ?string {
	if id == 8 { return 'pkg' }
	return none
}

fn (mut f Fixture) has_provider(_ &string) bool { return f.enabled.load() }

fn (mut f Fixture) search(name &string, path &string, depth int, delegate &ManifestQueryDelegate) ?string {
	f.searches.add(1)
	f.depth.store(depth)
	mut prefix := path.clone()
	for _ in 0 .. depth {
		file := if prefix == '' { name.clone() } else { prefix + '/' + *name }
		if delegate.exists(&file, false) { return prefix }
		if prefix == '' { break }
		prefix = if prefix.contains('/') { prefix.all_before_last('/').clone() } else { '' }

	}
	return none
}

fn test_negative_prefix_depth_and_label_isolation() {
	calls := arc.new_atomic(0)
	depth := arc.new_atomic(0)
	mut tree := new(Fixture{ searches: calls.clone(), depth: depth.clone() })
	delegate := new_delegate(Entries{1, {'pkg/nested/Cargo.toml': false, 'pkg': true, 'pyproject.toml': false}})
	cargo := 'Cargo.toml'
	python := 'pyproject.toml'
	parent := ProjectPath{1, 'pkg'}
	assert tree.root_for_path(&parent, &cargo, &delegate) == none
	assert depth.load() == 2
	assert tree.root_for_path(&parent, &cargo, &delegate) == none
	assert calls.load() == 1
	child := ProjectPath{1, 'pkg/nested/src'}
	assert tree.root_for_path(&child, &cargo, &delegate)?.path == 'pkg/nested'
	assert depth.load() == 2
	other := ProjectPath{1, 'pkg/nested/tests'}
	assert tree.root_for_path(&other, &cargo, &delegate)?.path == 'pkg/nested'
	assert calls.load() == 2
	assert tree.root_for_path(&child, &python, &delegate)?.path == ''
	assert depth.load() == 4
	assert tree.root_for_path(&parent, &python, &delegate)?.path == ''
	assert calls.load() == 3
}

fn test_missing_provider_and_worktree_do_not_poison_cache() {
	enabled := arc.new_atomic(false)
	calls := arc.new_atomic(0)
	mut tree := new(Fixture{enabled: enabled.clone(), searches: calls.clone()})
	name := 'Cargo.toml'
	path := ProjectPath{1, 'pkg'}
	delegate := new_delegate(Entries{1, {'pkg/Cargo.toml': false}})
	assert tree.root_for_path_or_worktree_root(&path, none, &delegate).worktree_id == 1
	assert tree.root_points.len == 0
	assert tree.root_for_path_or_worktree_root(&path, &name, &delegate).path == ''
	enabled.store(true)
	assert tree.root_for_path_or_worktree_root(&path, &name, &delegate).path == 'pkg'
	missing := ProjectPath{99, 'pkg'}
	unknown := new_delegate(Entries{tree: 99})
	assert tree.root_for_path(&missing, &name, &unknown) == none
	assert 99 !in tree.root_points
	assert calls.load() == 1
}

fn test_eviction_settings_and_subscription_lifetimes() {
	releases := arc.new_atomic(0)
	calls := arc.new_atomic(0)
	{
		mut tree := new(Fixture{ releases: releases.clone(), searches: calls.clone() })
		name := 'Cargo.toml'
		path := ProjectPath{1, 'pkg/src'}
		other := ProjectPath{2, 'pkg/src'}
		found := new_delegate(Entries{1, {'pkg/Cargo.toml': false}})
		absent := new_delegate(Entries{tree: 2})
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert tree.root_for_path(&other, &name, &absent) == none
		tree.on_worktree_store_event(&store.StoreEvent{kind: .deleted_entry, worktree_id: 1, entry_id: 9})
		tree.on_worktree_store_event(&store.StoreEvent{kind: .updated_git_repositories, worktree_id: 1})
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert calls.load() == 2
		tree.on_worktree_store_event(&store.StoreEvent{kind: .deleted_entry, worktree_id: 1, entry_id: 8})
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert calls.load() == 3
		f := Fixture{}
		tree.on_worktree_store_event(&store.StoreEvent{kind: .updated_entries, worktree_id: 1, changes: [f.lease(6), f.lease(7)]})
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert tree.root_for_path(&other, &name, &absent) == none
		assert calls.load() == 4
		tree.settings_changed()
		assert releases.load() == 0
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert tree.root_for_path(&other, &name, &absent) == none
		assert calls.load() == 6
		tree.on_worktree_store_event(&store.StoreEvent{kind: .removed, worktree_id: 1})
		assert releases.load() == 1
		assert tree.root_for_path(&path, &name, &found)?.path == 'pkg'
		assert calls.load() == 7
	}
	assert releases.load() == 5
}

fn test_snapshot_file_and_directory_filter() {
	delegate := new_delegate(Entries{3, {'src': true, 'file': false}})
	dir := 'src'
	file := 'file'
	missing := 'gone'
	assert delegate.worktree_id() == 3
	assert delegate.exists(&dir, none) && delegate.exists(&dir, true)
	assert !delegate.exists(&dir, false)
	assert delegate.exists(&file, false) && !delegate.exists(&file, true)
	assert !delegate.exists(&missing, none)
}
