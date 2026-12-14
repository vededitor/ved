// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

import modules.gpui.randomizedelementtree as treecore
import math

pub const tall_max_elements = 256
pub const min_entity_density = 0.05

pub struct TreeFamily implements IClone {
pub:
	name          string
	bounds        treecore.TreeBounds
	mixed_changes int
}

pub struct TreeInput implements IClone {
pub:
	family string
pub mut:
	config treecore.Config
}

pub fn family_name_hash(name &string) u64 {
	mut hash := u64(0xcbf29ce484222325)
	for byte in name.bytes() { hash = (hash ^ u64(byte)) * u64(0x00000100000001b3) }
	return hash
}

pub fn (family &TreeFamily) sample(mut rng Rng, cx &Context) TreeInput {
	seed := rng.draw(treecore.DrawRequest{ kind: .random_u64 }).integer ^ family_name_hash(&family.name)
	mut family_rng := seed_rng(cx, seed)
	config := treecore.bounds_sample(&family.bounds, mut family_rng.values[0])
	family_rng.drop()
	return TreeInput{ family: family.name.clone(), config: config }
}

pub fn (family &TreeFamily) str() string { return family.name.clone() }

pub fn (input &TreeInput) str() string {
	return '${input.family} tree: ${input.config.topology}, ${input.config.element_count} elements, ${int(math.round(input.config.entity_density * 100.0))}% entities, ${int(math.round(input.config.handler_density * 100.0))}% handlers'
}

pub fn families() []TreeFamily {
	return [
		TreeFamily{ name: 'any', mixed_changes: 192, bounds: treecore.TreeBounds{ topologies: [
			.wide,
			.deep,
			.mixed,
			.narrow,
		], element_count: treecore.IntRange{ start: 32, end: 256 }, entity_density: treecore.FloatRange{ start: 0.05, end: 0.5 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.4 } } },
		TreeFamily{ name: 'wide', mixed_changes: 16, bounds: treecore.TreeBounds{ topologies: [.wide], element_count: treecore.IntRange{ start: 128, end: 2048 }, entity_density: treecore.FloatRange{ start: 0.05, end: 0.25 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.4 } } },
		TreeFamily{ name: 'tall', mixed_changes: 512, bounds: treecore.TreeBounds{ topologies: [
			.deep,
			.narrow,
		], element_count: treecore.IntRange{ start: 32, end: 256 }, entity_density: treecore.FloatRange{ start: 0.05, end: 0.25 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.4 } } },
		TreeFamily{ name: 'mixed', mixed_changes: 192, bounds: treecore.TreeBounds{ topologies: [.mixed], element_count: treecore.IntRange{ start: 128, end: 1024 }, entity_density: treecore.FloatRange{ start: 0.05, end: 0.25 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.4 } } },
		TreeFamily{ name: 'dense-entities', mixed_changes: 64, bounds: treecore.TreeBounds{ topologies: [
			.wide,
			.mixed,
		], element_count: treecore.IntRange{ start: 128, end: 1024 }, entity_density: treecore.FloatRange{ start: 0.75, end: 1 }, handler_density: treecore.FloatRange{ start: 0.1, end: 0.4 } } },
	]
}

pub fn sample_without_paths(family &TreeFamily, mut rng Rng, cx &Context) TreeInput {
	mut input := family.sample(mut rng, cx)
	input.config.paths = false
	return input
}

pub fn cached_input(family &TreeFamily, mut rng Rng, cx &Context) TreeInput {
	mut input := family.sample(mut rng, cx)
	input.config.cached_views = true
	return input
}

pub struct ChangingShareInput implements IClone {
pub:
	family        TreeFamily
	share_percent int
	locality      treecore.ChangeLocality
}

pub fn (input &ChangingShareInput) locality_name() string {
	return if input.locality == .localized { 'local' } else { 'spread' }
}

pub fn (input &ChangingShareInput) str() string {
	return '${input.family.name}-f${input.share_percent}-${input.locality_name()}'
}

pub fn changing_share_inputs() []ChangingShareInput {
	mut result := []ChangingShareInput{}
	values := families()
	for family in &values {
		for share in [0, 1, 5, 25, 100] {
			result << ChangingShareInput{ family: family.clone(), share_percent: share, locality: .localized }
		}
		for share in [5, 25] {
			result << ChangingShareInput{ family: family.clone(), share_percent: share, locality: .spread }
		}
	}
	return result
}
