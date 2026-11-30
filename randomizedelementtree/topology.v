// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

fn node_random(id u64, config &Config, mut rng OwnedRng) Node {
	mut style := style_random_child(mut rng)
	entity := random_bool(mut rng, config.entity_density)
	mut features := features_random(config.handler_density, mut rng)
	features.animated = entity && config.animation_density > 0 && random_bool(mut rng, config.animation_density)
	if random_bool(mut rng, 0.35) { style.rich = rich_random(mut rng) }
	return Node{ id: id, style: style, is_entity: entity, features: features }
}

fn node_clone(node &Node) Node {
	return Node{ id: node.id, style: node.style, is_entity: node.is_entity, features: node.features, children: node.children.clone() }
}

pub fn (node &Node) clone() Node { return node_clone(node) }

pub fn (path &Path) clone() Path { return Path{ indices: path.indices.clone() } }

fn node_is_keyed(node &Node) bool {
	return !node.style.rich.unkeyed || node.id % 3 == 0 || node.is_entity
}

fn find_node(snapshot &Snapshot, id u64) ?int {
	for i in 0 .. snapshot.nodes.len { if snapshot.nodes[i].id == id { return i } }
	return none
}

pub fn snapshot_clone(snapshot &Snapshot) Snapshot {
	mut nodes := []Node{}
	for i in 0 .. snapshot.nodes.len { nodes << node_clone(&snapshot.nodes[i]) }
	mut paths := map[u64]Path{}
	for id in snapshot.paths_by_element_id.keys() {
		paths[id] = snapshot.paths_by_element_id[id].clone()
	}
	return Snapshot{ root: snapshot.root, roots: snapshot.roots.clone(), nodes: nodes, next_element_id: snapshot.next_element_id, render_options: snapshot.render_options, paths_by_element_id: paths }
}

pub fn (snapshot &Snapshot) clone() Snapshot { return snapshot_clone(snapshot) }

pub fn snapshot_descendant_count(snapshot &Snapshot) int { return snapshot.nodes.len }

pub fn snapshot_max_depth(snapshot &Snapshot) int {
	paths := node_paths(snapshot)
	mut depth := 0
	for i in 0 .. paths.values.len { depth = imax(depth, paths.values[i].indices.len) }
	return depth
}

pub fn snapshot_element_ids(snapshot &Snapshot) Ids {
	paths := node_paths(snapshot)
	mut ids := []u64{}
	for i in 0 .. paths.values.len {
		if n := node_at_path(snapshot, &paths.values[i]) { ids << snapshot.nodes[n].id }
	}
	return Ids{ values: ids }
}

pub fn snapshot_entity_count(snapshot &Snapshot) int {
	mut count := 0
	for i in 0 .. snapshot.nodes.len { count += int(snapshot.nodes[i].is_entity) }
	return count
}

pub fn snapshot_handler_count(snapshot &Snapshot) int {
	mut count := 0
	for i in 0 .. snapshot.nodes.len {
		count += features_handler_count(&snapshot.nodes[i].features)
	}
	return count
}

fn snapshot_rebuild_element_paths(mut snapshot Snapshot) {
	paths := node_paths(&snapshot)
	mut map_paths := map[u64]Path{}
	for i in 0 .. paths.values.len {
		if n := node_at_path(&snapshot, &paths.values[i]) {
			map_paths[snapshot.nodes[n].id] = paths.values[i].clone()
		}
	}
	snapshot.paths_by_element_id = map_paths
}

pub fn snapshot_node(snapshot &Snapshot, id u64) NodeChoice {
	if id !in snapshot.paths_by_element_id { return NodeChoice{} }
	path := snapshot.paths_by_element_id[id].clone()
	if i := node_at_path(snapshot, &path) {
		return NodeChoice{ values: [node_clone(&snapshot.nodes[i])] }
	}
	return NodeChoice{}
}

fn node_element_count(snapshot &Snapshot, node &Node) int {
	mut stack := node.children.clone()
	mut count := 1
	for stack.len > 0 {
		id := stack.pop()
		if i := find_node(snapshot, id) {
			count += 1
			stack << snapshot.nodes[i].children
		}
	}
	return count
}

fn node_paths(snapshot &Snapshot) Paths {
	mut paths := []Path{}
	mut stack := []Path{}
	for i := snapshot.roots.len - 1; i >= 0; i-- { stack << Path{ indices: [i] } }
	for stack.len > 0 {
		path := stack[stack.len - 1].clone()
		stack.delete(stack.len - 1)
		if n := node_at_path(snapshot, &path) {
			for i := snapshot.nodes[n].children.len - 1; i >= 0; i-- {
				mut child_path := path.indices.clone()
				child_path << i
				stack << Path{ indices: child_path }
			}
			paths << path.clone()
		}
	}
	return Paths{ values: paths }
}

// Mutable lookups return stable arena indices, never an escaping borrow into an owner.
fn node_at_path(snapshot &Snapshot, path &Path) ?int {
	if path.indices.len == 0 { return none }
	mut parent := -1
	for index in path.indices {
		if index < 0 { return none }
		if parent == -1 {
			if index >= snapshot.roots.len { return none }
			parent = find_node(snapshot, snapshot.roots[index]) or { return none }
		} else {
			if index >= snapshot.nodes[parent].children.len { return none }
			parent = find_node(snapshot, snapshot.nodes[parent].children[index]) or { return none }
		}
	}
	return parent
}

fn node_at_path_mut(snapshot &Snapshot, path &Path) ?int { return node_at_path(snapshot, path) }

fn children_at_path(snapshot &Snapshot, path &Path) Ids {
	if path.indices.len == 0 { return Ids{ values: snapshot.roots.clone() } }
	if i := node_at_path(snapshot, path) {
		return Ids{ values: snapshot.nodes[i].children.clone() }
	}
	return Ids{}
}

fn children_at_path_mut(snapshot &Snapshot, path &Path) ?int {
	if path.indices.len == 0 { return -1 }
	return node_at_path(snapshot, path)
}

fn insert_node(mut snapshot Snapshot, mut parent_path Path, node Node) (int, Path) {
	parent := children_at_path_mut(&snapshot, &parent_path) or {
		parent_path.indices.clear()
		-1
	}
	id := node.id
	index := if parent < 0 { snapshot.roots.len } else { snapshot.nodes[parent].children.len }
	snapshot.nodes << node_clone(&node)
	if parent < 0 { snapshot.roots << id } else { snapshot.nodes[parent].children << id }
	mut inserted := parent_path.indices.clone()
	inserted << index
	return index, Path{ indices: inserted }
}

fn random_parent_path(snapshot &Snapshot, mut rng OwnedRng) Path {
	paths := node_paths(snapshot)
	index := random_usize_inclusive(mut rng, 0, paths.values.len)
	if index < paths.values.len { return paths.values[index].clone() }
	return Path{}
}

fn random_node_path(snapshot &Snapshot, mut rng OwnedRng) PathChoice {
	paths := node_paths(snapshot)
	if paths.values.len == 0 { return PathChoice{} }
	index := random_usize(mut rng, 0, paths.values.len)
	return PathChoice{ values: [paths.values[index].clone()] }
}

fn random_leaf_path(snapshot &Snapshot, mut rng OwnedRng) PathChoice {
	paths := node_paths(snapshot)
	mut leaves := []Path{}
	for i in 0 .. paths.values.len {
		if n := node_at_path(snapshot, &paths.values[i]) {
			if snapshot.nodes[n].children.len == 0 { leaves << paths.values[i].clone() }
		}
	}
	if leaves.len == 0 { return PathChoice{} }
	index := random_usize(mut rng, 0, leaves.len)
	return PathChoice{ values: [leaves[index].clone()] }
}

fn parent_paths_with_multiple_children(snapshot &Snapshot) Paths {
	mut parents := []Path{}
	if snapshot.roots.len >= 2 { parents << Path{} }
	paths := node_paths(snapshot)
	for i in 0 .. paths.values.len {
		if n := node_at_path(snapshot, &paths.values[i]) {
			if snapshot.nodes[n].children.len >= 2 { parents << paths.values[i].clone() }
		}
	}
	return Paths{ values: parents }
}

fn nearest_entity_id(snapshot &Snapshot, path &Path) ?u64 {
	mut prefix := Path{}
	mut nearest := ?u64(none)
	for index in path.indices {
		prefix.indices << index
		n := node_at_path(snapshot, &prefix) or { return none }
		if snapshot.nodes[n].is_entity { nearest = snapshot.nodes[n].id }
	}
	return nearest
}

fn path_starts_with(path &Path, prefix &Path) bool {
	if path.indices.len < prefix.indices.len { return false }
	for i in 0 .. prefix.indices.len { if path.indices[i] != prefix.indices[i] { return false } }
	return true
}
