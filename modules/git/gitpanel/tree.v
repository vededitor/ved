// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

pub fn (mut state TreeViewState) build_tree_entries(section Section, entries []GitStatusEntry, mut seen_directories map[string]bool) []VisibleTreeEntry {
	if entries.len == 0 { return []VisibleTreeEntry{} }
	mut sorted := entries.clone()
	sorted.sort(a.repo_path < b.repo_path)
	mut arena := TreeArena{ nodes: [TreeNode{}] }
	for entry in sorted {
		components := entry.repo_path.split('/')
		if components.len == 0 {
			arena.nodes[0].files << entry.clone()
			continue
		}
		mut current := 0
		mut current_path := ''
		for index, component in components {
			if index == components.len - 1 {
				arena.nodes[current].files << entry.clone()
			} else {
				if current_path.len > 0 { current_path += '/' }
				current_path += component
				mut next := -1
				for child in arena.nodes[current].children {
					if arena.nodes[child].name == component {
						next = child
						break
					}
				}
				if next < 0 {
					next = arena.nodes.len
					arena.nodes << TreeNode{ name: component.clone(), path: current_path.clone() }
					arena.nodes[current].children << next
				}
				current = next
			}
		}
	}
	flattened, _ := state.flatten_tree(&arena, 0, section, 0, mut seen_directories)
	return flattened
}

pub fn (mut state TreeViewState) flatten_tree(arena &TreeArena, node_index int, section Section, depth int, mut seen_directories map[string]bool) ([]VisibleTreeEntry, []GitStatusEntry) {
	mut all_statuses := []GitStatusEntry{}
	mut flattened := []VisibleTreeEntry{}
	node := arena.nodes[node_index].clone()
	// BTreeMap visits directories lexicographically, before files.
	mut children := node.children.clone()
	for i in 1 .. children.len {
		mut j := i
		for j > 0 && arena.nodes[children[j]].name < arena.nodes[children[j - 1]].name {
			children[j], children[j - 1] = children[j - 1], children[j]
			j--
		}
	}
	for child_index in children {
		terminal, name := TreeViewState.compact_directory_chain(arena, child_index)
		path := arena.nodes[terminal].path or { arena.nodes[child_index].path or { continue } }
		child_flattened, child_statuses := state.flatten_tree(arena, terminal, section, depth + 1, mut seen_directories)
		key := TreeKey{ section: section, path: path.clone() }
		key_id := key.id()
		expanded := state.expanded_dirs[key_id] or { true }
		state.expanded_dirs[key_id] = expanded
		seen_directories[key_id] = true
		state.directory_descendants[key_id] = child_statuses.clone()
		flattened << VisibleTreeEntry{
			entry:   GitListEntry{ kind: .directory, directory: GitTreeDirEntry{ key: key.clone(), name: name.clone(), depth: depth, expanded: expanded }, section: section }
			visible: true
		}
		for child in child_flattened {
			flattened << VisibleTreeEntry{ entry: child.entry.clone(), visible: expanded && child.visible }
		}
		all_statuses << child_statuses.clone()
	}
	for file in node.files {
		all_statuses << file.clone()
		flattened << VisibleTreeEntry{ entry: GitListEntry{ kind: .tree_status, entry: file.clone(), tree_depth: depth, section: section }, visible: true }
	}
	return flattened, all_statuses
}

pub fn TreeViewState.compact_directory_chain(arena &TreeArena, start int) (int, string) {
	mut index := start
	mut parts := [arena.nodes[index].name.clone()]
	for arena.nodes[index].files.len == 0 && arena.nodes[index].children.len == 1 {
		child := arena.nodes[index].children[0]
		if arena.nodes[child].path == none { break }
		parts << arena.nodes[child].name.clone()
		index = child
	}
	return index, parts.join('/')
}
