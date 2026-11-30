// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

import sync.arc

struct OwnerId {
	present bool
	id      u64
}

fn owner_value(value ?u64) OwnerId {
	if id := value { return OwnerId{ present: true, id: id } }
	return OwnerId{}
}

fn owner_option(value OwnerId) ?u64 {
	if value.present { return value.id }
	return none
}

pub fn tree_recolor_children(mut tree Tree, count int, locality ChangeLocality) RecoloredChildren {
	assert count >= 0
	mut snapshot := tree_snapshot(&tree)
	mut paths := node_paths(&snapshot)
	selected_count := imin(count, paths.values.len)
	if locality == .localized {
		mut entities := []Path{}
		for i in 0 .. paths.values.len {
			if n := node_at_path(&snapshot, &paths.values[i]) {
				if snapshot.nodes[n].is_entity { entities << paths.values[i].clone() }
			}
		}
		selected := random_usize(mut tree.rng, 0, imax(entities.len, 1))
		if selected < entities.len {
			entity_path := entities[selected].clone()
			mut ordered := []Path{}
			for i in 0 .. paths.values.len {
				if path_starts_with(&paths.values[i], &entity_path) {
					ordered << paths.values[i].clone()
				}
			}
			for i in 0 .. paths.values.len {
				if !path_starts_with(&paths.values[i], &entity_path) {
					ordered << paths.values[i].clone()
				}
			}
			paths.values = ordered
		}
	}
	sample_from := if locality == .spread { paths.values.len } else { selected_count }
	for i in 0 .. selected_count {
		other := random_usize(mut tree.rng, i, imax(sample_from, i + 1))
		first := paths.values[i].clone()
		second := paths.values[other].clone()
		paths.values[i] = second.clone()
		paths.values[other] = first.clone()
	}
	mut owners := []OwnerId{}
	for i in 0 .. selected_count {
		owner := owner_value(nearest_entity_id(&snapshot, &paths.values[i]))
		if owner !in owners { owners << owner }
		if n := node_at_path_mut(&snapshot, &paths.values[i]) {
			snapshot.nodes[n].style.background = random_color(mut tree.rng)
		}
	}
	data_replace(&tree.data, &snapshot)
	for owner in owners { tree_notify_owner(&tree, owner_option(owner)) }
	return RecoloredChildren{ recolored: selected_count, notified: owners.len }
}

pub fn tree_synchronize_entities(mut tree Tree) {
	snapshot := tree_snapshot(&tree)
	ids := snapshot_element_ids(&snapshot)
	mut entity_ids := []u64{}
	for id in ids.values {
		if n := find_node(&snapshot, id) {
			if snapshot.nodes[n].is_entity { entity_ids << id }
		}
	}
	registry := tree.registry.core.get()
	lock registry.state {
		previous := registry.state.entities.keys()
		for id in previous { if id !in entity_ids { registry.state.entities.delete(id) } }
	}
	mut missing := []u64{}
	rlock registry.state {
		for id in entity_ids { if id !in registry.state.entities { missing << id } }
	}
	for id in missing {
		native := host_create(&tree.host, .entity, id, 0)
		entity := ElementEntity{ core: arc.new(EntityCore{ element_id: id, data: clone_data(&tree.data), registry: downgrade_registry(&tree.registry), host: clone_host(&tree.host), native: native }) }
		lock registry.state {
			registry.state.entities[id] = clone_entity(&entity)
		}
	}
}

fn registry_get(registry &Registry, id u64) Entities {
	core := registry.core.get()
	rlock core.state {
		if id in core.state.entities {
			return Entities{ values: [core.state.entities[id].clone()] }
		}
	}
	return Entities{}
}

pub fn tree_entity(tree &Tree, id u64) Entities { return registry_get(&tree.registry, id) }

fn tree_notify_owner(tree &Tree, owner ?u64) {
	if id := owner {
		entities := registry_get(&tree.registry, id)
		if entities.values.len > 0 {
			core := entities.values[0].core.get()
			host_call(&tree.host, HostRequest{ op: .notify_entity, resource: core.native.id, element_id: id })
			return
		}
	}
	host_call(&tree.host, HostRequest{ op: .notify_root })
}

pub fn tree_entity_count(tree &Tree) int {
	core := tree.registry.core.get()
	rlock core.state {
		return core.state.entities.len
	}
}

pub fn entity_element_id(entity &ElementEntity) u64 { return entity.core.get().element_id }

pub fn entity_strong_count(entity &ElementEntity) u64 { return entity.core.strong_count() }
