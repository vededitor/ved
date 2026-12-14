// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

import sync.arc

fn data_new(snapshot Snapshot) SharedData {
	shared state := TreeData{ snapshots: [snapshot_clone(&snapshot)] }
	return SharedData{ core: arc.new(DataCore{ state: state }) }
}

fn registry_new() Registry {
	shared state := EntityStore{}
	return Registry{ core: arc.new(RegistryCore{ state: state }) }
}

fn data_snapshot(data &SharedData) Snapshot {
	core := data.core.get()
	rlock core.state {
		return snapshot_clone(&core.state.snapshots[0])
	}
}

fn data_replace(data &SharedData, snapshot &Snapshot) {
	core := data.core.get()
	lock core.state {
		core.state.snapshots[0] = snapshot_clone(snapshot)
	}
}

pub fn tree_new(seed u64, count int, factory &RngFactory, host &Host) Tree {
	return tree_from_config(config_new(seed, count), factory, host)
}

pub fn tree_new_with_config(config Config, factory &RngFactory, host &Host) Tree {
	mut tree := tree_from_config(config, factory, host)
	tree_synchronize_entities(mut tree)
	return tree
}

pub fn tree_from_config(config Config, factory &RngFactory, host &Host) Tree {
	mut rng := seed_rng(factory, config.seed)
	mut snapshot := Snapshot{}
	mut deepest := Path{}
	for index in 0 .. config.element_count {
		mut parent := Path{}
		match config.topology {
			.wide {}
			.deep { parent = deepest.clone() }
			.mixed { parent = random_parent_path(&snapshot, mut rng) }
			.narrow {
				if random_bool(mut rng, 0.8) { parent = deepest.clone() }
			}
		}
		node := node_random(u64(index), &config, mut rng)
		_, inserted := insert_node(mut snapshot, mut parent, node)
		deepest = inserted.clone()
	}
	snapshot.root = style_random_root(mut rng)
	snapshot.next_element_id = u64(config.element_count)
	snapshot.render_options = RenderOptions{ cached_views: config.cached_views, hover_styles: config.hover_styles, paths: config.paths }
	snapshot_rebuild_element_paths(mut snapshot)
	return Tree{ data: data_new(snapshot), registry: registry_new(), config: config, rng: rng, host: clone_host(host) }
}

pub fn tree_from_snapshot(snapshot Snapshot, factory &RngFactory, host &Host) Tree {
	config := config_new(0, snapshot_descendant_count(&snapshot))
	return Tree{ data: data_new(snapshot), registry: registry_new(), config: config, rng: seed_rng(factory, 0), host: clone_host(host) }
}

pub fn tree_from_snapshot_with_entities(snapshot Snapshot, factory &RngFactory, host &Host) Tree {
	mut tree := tree_from_snapshot(snapshot, factory, host)
	tree_synchronize_entities(mut tree)
	return tree
}

pub fn tree_snapshot(tree &Tree) Snapshot { return data_snapshot(&tree.data) }

pub fn tree_mutate(mut tree Tree) Mutation {
	kind := all_mutations[random_usize(mut tree.rng, 0, all_mutations.len)]
	return apply_mutation_without_notification(mut tree, kind).mutation
}

pub fn tree_apply_random_mutation(mut tree Tree) Mutation {
	kind := all_mutations[random_usize(mut tree.rng, 0, all_mutations.len)]
	return tree_apply_mutation(mut tree, kind)
}

pub fn tree_apply_mutation(mut tree Tree, kind MutationKind) Mutation {
	applied := apply_mutation_without_notification(mut tree, kind)
	if applied.synchronize_entities { tree_synchronize_entities(mut tree) }
	tree_notify_owner(&tree, applied.owner_entity_id)
	return applied.mutation
}

pub fn tree_random_element_id(mut tree Tree) ?u64 {
	snapshot := tree_snapshot(&tree)
	choice := random_node_path(&snapshot, mut tree.rng)
	if choice.values.len == 0 { return none }
	n := node_at_path(&snapshot, &choice.values[0]) or { return none }
	return snapshot.nodes[n].id
}

pub fn tree_alternate_element_color(mut tree Tree, element_id u64) bool {
	mut snapshot := tree_snapshot(&tree)
	if element_id !in snapshot.paths_by_element_id { return false }
	path := snapshot.paths_by_element_id[element_id].clone()
	owner := nearest_entity_id(&snapshot, &path)
	n := node_at_path_mut(&snapshot, &path) or { return false }
	first := Color{ h: 0, s: 1, l: 0.5, a: 1 }
	second := Color{ h: 0.5, s: 1, l: 0.5, a: 1 }
	snapshot.nodes[n].style.background = if color_equal(snapshot.nodes[n].style.background, first) {
		second
	} else {
		first
	}
	data_replace(&tree.data, &snapshot)
	tree_notify_owner(&tree, owner)
	return true
}

pub fn tree_churn_element_ids(mut tree Tree) {
	mut snapshot := tree_snapshot(&tree)
	snapshot.render_options.id_generation += 1
	data_replace(&tree.data, &snapshot)
	host_call(&tree.host, HostRequest{ op: .notify_root })
}

pub fn tree_insert_child(mut tree Tree) Mutation {
	return apply_mutation_without_notification(mut tree, .insert).mutation
}

pub fn tree_remove_child(mut tree Tree) ?Mutation {
	mut snapshot := tree_snapshot(&tree)
	applied := remove_child_internal(mut snapshot, false, mut tree.rng) or { return none }
	purge_removed_scroll_handles(&tree, &snapshot)
	data_replace(&tree.data, &snapshot)
	return applied.mutation
}

fn applied_root(kind MutationTag) Applied { return Applied{ mutation: Mutation{ kind: kind } } }

fn apply_mutation_without_notification(mut tree Tree, kind MutationKind) Applied {
	mut snapshot := tree_snapshot(&tree)
	applied := mutate_snapshot(mut snapshot, kind, &tree.config, mut tree.rng)
	if applied.mutation.kind == .removed { purge_removed_scroll_handles(&tree, &snapshot) }
	data_replace(&tree.data, &snapshot)
	return applied
}

fn mutate_snapshot(mut snapshot Snapshot, kind MutationKind, config &Config, mut rng OwnedRng) Applied {
	match kind {
		.root_color {
			snapshot.root.background = random_color(mut rng)
			return applied_root(.root_color)
		}
		.root_opacity {
			snapshot.root.opacity = random_opacity(mut rng)
			return applied_root(.root_opacity)
		}
		.root_border {
			style_randomize_border(mut snapshot.root, mut rng)
			return applied_root(.root_border)
		}
		.root_bounds {
			snapshot.root.width = random_f32(mut rng, 520, 980)
			snapshot.root.height = random_f32(mut rng, 360, 760)
			return applied_root(.root_bounds)
		}
		.root_clipping {
			snapshot.root.clipped = !snapshot.root.clipped
			return applied_root(.root_clipping)
		}
		.root_visibility {
			snapshot.root.visible = !snapshot.root.visible
			return applied_root(.root_visibility)
		}
		.root_text_style {
			text_mutate(mut snapshot.root.rich.text, mut rng)
			return applied_root(.root_text_style)
		}
		.root_scope {
			snapshot.render_options.root_scope = (snapshot.render_options.root_scope + 1) % 3
			return applied_root(.root_scope)
		}
		.child_color { return mutate_random_child(mut snapshot, .color, config, mut rng) }
		.child_opacity { return mutate_random_child(mut snapshot, .opacity, config, mut rng) }
		.child_border { return mutate_random_child(mut snapshot, .border, config, mut rng) }
		.child_bounds { return mutate_random_child(mut snapshot, .bounds, config, mut rng) }
		.child_clipping { return mutate_random_child(mut snapshot, .clipping, config, mut rng) }
		.child_visibility { return mutate_random_child(mut snapshot, .visibility, config, mut rng) }
		.child_text { return mutate_random_child(mut snapshot, .text, config, mut rng) }
		.child_display { return mutate_random_child(mut snapshot, .display, config, mut rng) }
		.child_layout { return mutate_random_child(mut snapshot, .layout, config, mut rng) }
		.child_text_style { return mutate_random_child(mut snapshot, .text_style, config, mut rng) }
		.child_measured_content {
			return mutate_random_child(mut snapshot, .measured_content, config, mut rng)
		}
		.child_popup { return mutate_random_child(mut snapshot, .popup, config, mut rng) }
		.insert { return insert_child_internal(mut snapshot, config, mut rng) }
		.remove {
			return remove_child_internal(mut snapshot, false, mut rng) or { insert_child_internal(mut snapshot, config, mut rng) }
		}
		.remove_leaf {
			return remove_child_internal(mut snapshot, true, mut rng) or { insert_child_internal(mut snapshot, config, mut rng) }
		}
		.reorder { return reorder_child(mut snapshot, config, mut rng) }
	}
}

fn insert_child_internal(mut snapshot Snapshot, config &Config, mut rng OwnedRng) Applied {
	id := snapshot.next_element_id
	snapshot.next_element_id += 1
	mut parent := random_parent_path(&snapshot, mut rng)
	mut parent_id := ?u64(none)
	if n := node_at_path(&snapshot, &parent) { parent_id = snapshot.nodes[n].id }
	owner := nearest_entity_id(&snapshot, &parent)
	node := node_random(id, config, mut rng)
	index, _ := insert_node(mut snapshot, mut parent, node)
	snapshot_rebuild_element_paths(mut snapshot)
	return Applied{ mutation: Mutation{ kind: .inserted, element_id: id, parent_id: parent_id, index: index }, owner_entity_id: owner, synchronize_entities: true }
}

fn remove_child_internal(mut snapshot Snapshot, leaves_only bool, mut rng OwnedRng) ?Applied {
	choice := if leaves_only {
		random_leaf_path(&snapshot, mut rng)
	} else {
		random_node_path(&snapshot, mut rng)
	}
	if choice.values.len == 0 { return none }
	path := choice.values[0].clone()
	if path.indices.len == 0 { return none }
	index := path.indices.last()
	parent := Path{ indices: path.indices[..path.indices.len - 1].clone() }
	mut parent_id := ?u64(none)
	if n := node_at_path(&snapshot, &parent) { parent_id = snapshot.nodes[n].id }
	owner := nearest_entity_id(&snapshot, &parent)
	parent_index := children_at_path_mut(&snapshot, &parent) or { return none }
	siblings := children_at_path(&snapshot, &parent)
	if index >= siblings.values.len { return none }
	removed_id := siblings.values[index]
	n := find_node(&snapshot, removed_id) or { return none }
	count := node_element_count(&snapshot, &snapshot.nodes[n])
	mut removed := []u64{}
	mut stack := [removed_id]
	for stack.len > 0 {
		id := stack.pop()
		removed << id
		if position := find_node(&snapshot, id) { stack << snapshot.nodes[position].children }
	}
	if parent_index < 0 {
		snapshot.roots.delete(index)
	} else {
		snapshot.nodes[parent_index].children.delete(index)
	}
	for position := snapshot.nodes.len - 1; position >= 0; position-- {
		if snapshot.nodes[position].id in removed { snapshot.nodes.delete(position) }
	}
	snapshot_rebuild_element_paths(mut snapshot)
	return Applied{ mutation: Mutation{ kind: .removed, element_id: removed_id, parent_id: parent_id, index: index, removed_element_count: count }, owner_entity_id: owner, synchronize_entities: true }
}

fn purge_removed_scroll_handles(tree &Tree, snapshot &Snapshot) {
	core := tree.data.core.get()
	lock core.state {
		ids := core.state.scroll_handles.keys()
		for id in ids {
			if find_node(snapshot, id) == none { core.state.scroll_handles.delete(id) }
		}
	}
}

fn mutate_random_child(mut snapshot Snapshot, mutation ChildMutation, config &Config, mut rng OwnedRng) Applied {
	choice := random_node_path(&snapshot, mut rng)
	if choice.values.len == 0 { return insert_child_internal(mut snapshot, config, mut rng) }
	owner := nearest_entity_id(&snapshot, &choice.values[0])
	n := node_at_path_mut(&snapshot, &choice.values[0]) or { return insert_child_internal(mut snapshot, config, mut rng) }
	id := snapshot.nodes[n].id
	mut tag := MutationTag.child_color
	match mutation {
		.color {
			snapshot.nodes[n].style.background = random_color(mut rng)
			tag = .child_color
		}
		.opacity {
			snapshot.nodes[n].style.opacity = random_opacity(mut rng)
			tag = .child_opacity
		}
		.border {
			style_randomize_border(mut snapshot.nodes[n].style, mut rng)
			tag = .child_border
		}
		.bounds {
			snapshot.nodes[n].style.width = if random_bool(mut rng, 0.02) {
				0
			} else {
				random_f32(mut rng, 36, 220)
			}
			snapshot.nodes[n].style.height = if random_bool(mut rng, 0.02) {
				0
			} else {
				random_f32(mut rng, 28, 180)
			}
			tag = .child_bounds
		}
		.clipping {
			snapshot.nodes[n].style.clipped = !snapshot.nodes[n].style.clipped
			tag = .child_clipping
		}
		.visibility {
			snapshot.nodes[n].style.visible = !snapshot.nodes[n].style.visible
			tag = .child_visibility
		}
		.text {
			snapshot.nodes[n].style.label = (snapshot.nodes[n].style.label + random_usize(mut rng, 1, labels.len)) % labels.len
			tag = .child_text
		}
		.display {
			snapshot.nodes[n].style.rich.display_none = !snapshot.nodes[n].style.rich.display_none
			tag = .child_display
		}
		.layout {
			style_mutate_layout(mut snapshot.nodes[n].style, mut rng)
			tag = .child_layout
		}
		.text_style {
			snapshot.nodes[n].style.rich.text_override = true
			text_mutate(mut snapshot.nodes[n].style.rich.text, mut rng)
			tag = .child_text_style
		}
		.measured_content {
			rich_mutate_measured(mut snapshot.nodes[n].style.rich, mut rng)
			tag = .child_measured_content
		}
		.popup {
			rich_mutate_popup(mut snapshot.nodes[n].style.rich, mut rng)
			tag = .child_popup
		}
	}
	return Applied{ mutation: Mutation{ kind: tag, element_id: id }, owner_entity_id: owner }
}

fn reorder_child(mut snapshot Snapshot, config &Config, mut rng OwnedRng) Applied {
	parents := parent_paths_with_multiple_children(&snapshot)
	if parents.values.len == 0 { return insert_child_internal(mut snapshot, config, mut rng) }
	selected := random_usize(mut rng, 0, parents.values.len)
	path := parents.values[selected].clone()
	mut parent_id := ?u64(none)
	if n := node_at_path(&snapshot, &path) { parent_id = snapshot.nodes[n].id }
	owner := nearest_entity_id(&snapshot, &path)
	siblings := children_at_path(&snapshot, &path)
	if siblings.values.len < 2 { return insert_child_internal(mut snapshot, config, mut rng) }
	old := random_usize(mut rng, 0, siblings.values.len)
	mut new_index := random_usize(mut rng, 0, siblings.values.len - 1)
	if new_index >= old { new_index += 1 }
	parent := children_at_path_mut(&snapshot, &path) or { return insert_child_internal(mut snapshot, config, mut rng) }
	id := siblings.values[old]
	if parent < 0 {
		snapshot.roots.delete(old)
		snapshot.roots.insert(new_index, id)
	} else {
		snapshot.nodes[parent].children.delete(old)
		snapshot.nodes[parent].children.insert(new_index, id)
	}
	snapshot_rebuild_element_paths(mut snapshot)
	return Applied{ mutation: Mutation{ kind: .reordered, element_id: id, parent_id: parent_id, old_index: old, new_index: new_index }, owner_entity_id: owner }
}
