// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/manifest_tree.rs.
module manifesttree

import modules.project.lspservertree { ProjectPath }
import modules.project.manifestpathtrie as trie
import modules.project.worktreestore as store

// The snapshot owns its entries. A missing path is distinct from a file.
pub interface Snapshot {
	id() u64
	entry_is_dir(path &string) ?bool
}

pub struct ManifestQueryDelegate implements Owned {
	snapshot Snapshot
}

pub fn new_delegate(snapshot Snapshot) ManifestQueryDelegate {
	return ManifestQueryDelegate{snapshot}
}

pub fn (delegate &ManifestQueryDelegate) exists(path &string, is_dir ?bool) bool {
	directory := delegate.snapshot.entry_is_dir(path) or { return false }
	if required := is_dir { return directory == required }
	return true
}

pub fn (delegate &ManifestQueryDelegate) worktree_id() u64 {
	return delegate.snapshot.id()
}

// A host forwards store and settings notifications to the tree. Resource
// leases unregister on drop. A missing worktree has no subscription.
pub interface Host {
mut:
	subscribe_store() store.Resource
	observe_settings() store.Resource
	subscribe_worktree(id u64) ?store.Resource
	removed_path(change &store.Resource) ?string
	entry_path(entry_id u64) ?string
	has_provider(name &string) bool
	search(name &string, path &string, depth int, delegate &ManifestQueryDelegate) ?string
}

struct WorktreeRoots implements Owned {
	subscription store.Resource
mut:
	roots trie.RootPathTrie
}

fn new_worktree_roots(subscription store.Resource) WorktreeRoots {
	return WorktreeRoots{ subscription: subscription, roots: trie.new() }
}

pub struct ManifestTree implements Owned {
mut:
	host Host
	subscriptions []store.Resource
	root_points map[u64]WorktreeRoots
}

pub fn new(host Host) ManifestTree {
	mut tree := ManifestTree{ host: host }
	tree.subscriptions << tree.host.subscribe_store()
	tree.subscriptions << tree.host.observe_settings()
	return tree
}

pub fn (mut tree ManifestTree) root_for_path(path &ProjectPath, name &string, delegate &ManifestQueryDelegate) ?ProjectPath {
	id := path.worktree_id
	assert id == delegate.worktree_id()
	if id !in tree.root_points {
		subscription := tree.host.subscribe_worktree(id) or { return none }
		tree.root_points[id] = new_worktree_roots(subscription)
	}
	key := trie.new_path(&path.path)
	mark := tree.root_points[id].roots.lookup(&key, name)
	if mark.presence == .present {
		return ProjectPath{ worktree_id: id, path: mark.path.clone() }
	}
	if mark.depth == 0 || !tree.host.has_provider(name) { return none }
	root := tree.host.search(name, &path.path, mark.depth, delegate) or {
		tree.root_points[id].roots.insert(&key, name.clone(), .known_absent)
		return none
	}
	root_key := trie.new_path(&root)
	tree.root_points[id].roots.insert(&root_key, name.clone(), .present)
	return ProjectPath{ worktree_id: id, path: root }
}

pub fn (mut tree ManifestTree) root_for_path_or_worktree_root(path &ProjectPath, name ?&string, delegate &ManifestQueryDelegate) ProjectPath {
	if label := name {
		if root := tree.root_for_path(path, label, delegate) { return root }
	}
	return ProjectPath{ worktree_id: path.worktree_id }
}

pub fn (mut tree ManifestTree) settings_changed() {
	for id, _ in tree.root_points {
		tree.root_points[id].roots = trie.new()
	}
}

pub fn (mut tree ManifestTree) on_worktree_store_event(event &store.StoreEvent) {
	id := event.worktree_id
	if id !in tree.root_points { return }
	match event.kind {
		.removed { tree.root_points.delete(id) }
		.updated_entries {
			for change in event.changes {
				if removed := tree.host.removed_path(&change) {
					key := trie.new_path(&removed)
					tree.root_points[id].roots.remove(&key)
				}
			}
		}
		.deleted_entry {
			path := tree.host.entry_path(event.entry_id) or { return }
			key := trie.new_path(&path)
			tree.root_points[id].roots.remove(&key)
		}
		else {}
	}
}
