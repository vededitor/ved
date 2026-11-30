// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

pub fn topology_is_tall(topology Topology) bool { return topology == .deep || topology == .narrow }

pub fn topology_from_seed(seed u64) Topology {
	return match seed % 4 {
		0 { .wide }
		1 { .deep }
		2 { .mixed }
		else { .narrow }
	}
}

pub fn config_new(seed u64, count int) Config {
	assert count >= 0
	return Config{ seed: seed, element_count: count, topology: topology_from_seed(seed), paths: true }
}

pub fn config_with_cached_views(config Config, cached bool) Config {
	mut result := config
	result.cached_views = cached
	return result
}

pub fn config_with_animation_density(config Config, density f64) Config {
	mut result := config
	result.animation_density = normalized_density(density)
	return result
}

pub fn config_with_hover_styles(config Config, enabled bool) Config {
	mut result := config
	result.hover_styles = enabled
	return result
}

pub fn config_with_paths(config Config, enabled bool) Config {
	mut result := config
	result.paths = enabled
	return result
}

pub fn config_with_topology(config Config, topology Topology) Config {
	mut result := config
	result.topology = topology
	return result
}

pub fn config_with_entity_density(config Config, density f64) Config {
	mut result := config
	result.entity_density = normalized_density(density)
	return result
}

pub fn config_with_handler_density(config Config, density f64) Config {
	mut result := config
	result.handler_density = normalized_density(density)
	return result
}

pub fn config_seed(config &Config) u64 { return config.seed }

pub fn config_element_count(config &Config) int { return config.element_count }

pub fn config_topology(config &Config) Topology { return config.topology }

pub fn config_entity_density(config &Config) f64 { return config.entity_density }

pub fn config_handler_density(config &Config) f64 { return config.handler_density }

pub fn bounds_new(count IntRange) TreeBounds {
	return TreeBounds{ topologies: all_topologies.clone(), element_count: count }
}

pub fn bounds_with_topologies(bounds TreeBounds, topologies []Topology) TreeBounds {
	mut result := bounds_clone(&bounds)
	if topologies.len > 0 { result.topologies = topologies.clone() }
	return result
}

pub fn bounds_with_entity_density(bounds TreeBounds, density FloatRange) TreeBounds {
	mut result := bounds_clone(&bounds)
	result.entity_density = FloatRange{normalized_density(density.start), normalized_density(density.end)}
	return result
}

pub fn bounds_with_handler_density(bounds TreeBounds, density FloatRange) TreeBounds {
	mut result := bounds_clone(&bounds)
	result.handler_density = FloatRange{normalized_density(density.start), normalized_density(density.end)}
	return result
}

pub fn bounds_sample(bounds &TreeBounds, mut rng OwnedRng) Config {
	topology := bounds.topologies[random_usize(mut rng, 0, bounds.topologies.len)]
	count := random_usize_inclusive(mut rng, bounds.element_count.start, bounds.element_count.end)
	seed := draw(mut rng, DrawRequest{ kind: .random_u64 }).integer
	entity := sample_range(bounds.entity_density, mut rng)
	handler := sample_range(bounds.handler_density, mut rng)
	return Config{ seed: seed, element_count: count, topology: topology, entity_density: entity, handler_density: handler, paths: true }
}

fn sample_range(range FloatRange, mut rng OwnedRng) f64 {
	if range.start >= range.end { return range.start }
	return draw(mut rng, DrawRequest{ kind: .f64_inclusive, low_float: range.start, high_float: range.end }).real
}

pub fn normalized_density(density f64) f64 {
	if density != density { return 0.0 }
	return if density < 0.0 {
		0.0
	} else if density > 1.0 {
		1.0
	} else {
		density
	}
}

fn bounds_clone(bounds &TreeBounds) TreeBounds {
	return TreeBounds{ topologies: bounds.topologies.clone(), element_count: bounds.element_count, entity_density: bounds.entity_density, handler_density: bounds.handler_density }
}

pub fn (bounds &TreeBounds) clone() TreeBounds { return bounds_clone(bounds) }

pub fn action_metadata() ActionMetadata {
	return ActionMetadata{ namespace: 'randomized_element_tree', json: false, register: false }
}

pub fn action_clone(_ Action) Action { return Action{} }

pub fn action_default() Action { return Action{} }

pub fn action_equal(_ Action, _ Action) bool { return true }

// In production all three source counters are deliberately zero-cost no-ops.
fn record_root_render(mut counters WorkCounters) {}

fn record_entity_render(mut counters WorkCounters, element_id u64) {}

fn record_element_render(mut counters WorkCounters, handler_count int) {}
