// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

import math

struct Fixture {
mut:
	next          u64
	acquired      int
	released      int
	live          map[u64]bool
	states        map[u64]u64
	dependencies  map[u64]u64
	draws         []DrawRequest
	calls         []HostRequest
	kinds         []ResourceKind
	integer_queue []u64
	bool_queue    []bool
	float_queue   []f64
}

__global (
	fixture Fixture
)

fn fixture_reset() {
	assert fixture.acquired == fixture.released
	fixture.next = 0
	fixture.acquired = 0
	fixture.released = 0
	fixture.live.clear()
	fixture.states.clear()
	fixture.dependencies.clear()
	fixture.draws.clear()
	fixture.calls.clear()
	fixture.kinds.clear()
	fixture.integer_queue.clear()
	fixture.bool_queue.clear()
	fixture.float_queue.clear()
}

fn fixture_release(id u64) {
	assert id in fixture.live
	assert fixture.live[id]
	if id in fixture.dependencies {
		assert fixture.dependencies[id] in fixture.live
	}
	fixture.live.delete(id)
	fixture.released += 1
}

fn fixture_native() Native {
	fixture.next += 1
	fixture.acquired += 1
	fixture.live[fixture.next] = true
	return new_native(fixture.next, fixture_release)
}

fn fixture_seed(context u64, seed u64) !Native {
	assert context in fixture.live
	native := fixture_native()
	fixture.states[native.id] = seed
	fixture.dependencies[native.id] = context
	return native
}

// Synthetic test-only stream. Production never substitutes this for rand::StdRng.
fn fixture_draw(id u64, request DrawRequest) !DrawReply {
	assert id in fixture.live
	fixture.draws << request

	mut state := fixture.states[id]
	state = state * u64(6364136223846793005) + u64(1442695040888963407)
	fixture.states[id] = state
	match request.kind {
		.bool {
			if fixture.bool_queue.len > 0 {
				return DrawReply{ boolean: fixture.bool_queue.pop_left() }
			}
			return DrawReply{ boolean: f64(state >> 11) / 9007199254740992.0 < request.probability }
		}
		.f32_exclusive, .f64_inclusive {
			if fixture.float_queue.len > 0 {
				return DrawReply{ real: fixture.float_queue.pop_left() }
			}
			return DrawReply{ real: request.low_float + (request.high_float - request.low_float) * f64((state >> 32) % 1000) / 1000 }
		}
		.random_u64 {
			return DrawReply{ integer: state }
		}
		else {
			if fixture.integer_queue.len > 0 {
				return DrawReply{ integer: fixture.integer_queue.pop_left() }
			}
			inclusive := request.kind == .usize_inclusive || request.kind == .u16_inclusive
			range := request.high_u64 - request.low_u64 + u64(inclusive)
			assert range > 0
			return DrawReply{ integer: request.low_u64 + ((state >> 32) % range) }
		}
	}
}

fn fixture_factory() RngFactory {
	return RngFactory{ owner: fixture_native(), seed: fixture_seed, draw: fixture_draw }
}

fn fixture_create(context u64, kind ResourceKind, id u64, count int) !Native {
	assert context in fixture.live
	fixture.kinds << kind
	native := fixture_native()
	fixture.dependencies[native.id] = context
	return native
}

fn fixture_call(context u64, request HostRequest) !HostReply {
	assert context in fixture.live
	if request.resource > 0 {
		assert request.resource in fixture.live
	}
	fixture.calls << request
	return HostReply{ layout_id: u64(fixture.calls.len) }
}

fn fixture_child_phase(context u64, child &RenderPlan, request HostRequest) !HostReply {
	assert child.elements.len > 0
	return fixture_call(context, request)
}

fn fixture_host() Host {
	return Host{ owner: fixture_native(), create: fixture_create, call: fixture_call, child_phase: fixture_child_phase }
}

fn fixture_done() {
	println('native acquired=${fixture.acquired} released=${fixture.released}')
	assert fixture.acquired == fixture.released
	assert fixture.live.len == 0
}

fn test_config_and_bounds() {
	fixture_reset()
	run_config_and_bounds()
	fixture_done()
}

fn run_config_and_bounds() {
	assert normalized_density(2) == 1
	assert normalized_density(-1) == 0

	for i, topology in all_topologies {
		assert topology_from_seed(u64(i)) == topology
	}

	assert topology_is_tall(.deep) && topology_is_tall(.narrow)
	assert !topology_is_tall(.wide)

	c := config_new(9, 32)
	assert c.paths
	assert !c.cached_views
	assert c.topology == .deep

	factory := fixture_factory()
	mut rng := seed_rng(&factory, 10)

	bounds := bounds_with_handler_density(bounds_with_entity_density(bounds_with_topologies(bounds_new(IntRange{2, 6}), [
		Topology.deep,
		.narrow,
	]), FloatRange{0.2, 0.6}), FloatRange{0.4, 0.4})

	sampled := bounds_sample(&bounds, mut rng)
	assert sampled.element_count >= 2 && sampled.element_count <= 6
	assert sampled.handler_density == 0.4

	assert fixture.draws.len == 4
	assert fixture.draws[0].kind == .usize_exclusive
	assert fixture.draws[1].kind == .usize_inclusive
	assert fixture.draws[2].kind == .random_u64
	assert fixture.draws[3].kind == .f64_inclusive

	empty := bounds_with_topologies(bounds_new(IntRange{0, 0}), []Topology{})
	assert empty.topologies.len == 4

	metadata := action_metadata()
	assert !metadata.json && !metadata.register
	assert metadata.namespace == 'randomized_element_tree'
}

fn test_generation_shapes_and_reproducibility() {
	fixture_reset()
	run_generation_shapes()
	fixture_done()
}

fn run_generation_shapes() {
	factory := fixture_factory()
	host := fixture_host()

	for topology in all_topologies {
		config := config_with_entity_density(config_with_topology(config_new(20, 12), topology), 0.4)

		first := tree_from_config(config, &factory, &host)
		second := tree_from_config(config, &factory, &host)

		snapshot := tree_snapshot(&first)
		same := tree_snapshot(&second)

		assert snapshot_descendant_count(&snapshot) == 12
		assert snapshot_equal(&snapshot, &same)

		if topology == .wide {
			assert snapshot_max_depth(&snapshot) == 1
		}

		if topology == .deep {
			assert snapshot_max_depth(&snapshot) == 12
		}

		ids := snapshot_element_ids(&snapshot)
		assert ids.values.len == 12
	}

	empty := tree_new(2, 0, &factory, &host)
	snapshot := tree_snapshot(&empty)
	assert snapshot_descendant_count(&snapshot) == 0
	assert snapshot_max_depth(&snapshot) == 0
}

fn test_mutation_structure_and_notifications() {
	fixture_reset()
	run_mutations()
	fixture_done()
}

fn run_mutations() {
	factory := fixture_factory()
	host := fixture_host()

	config := config_with_entity_density(config_with_topology(config_new(5, 8), .wide), 1)

	mut tree := tree_new_with_config(config, &factory, &host)

	assert tree_entity_count(&tree) == 8

	for kind in all_mutations {
		before := tree_snapshot(&tree)
		applied := tree_apply_mutation(mut tree, kind)
		after := tree_snapshot(&tree)
		if kind == .insert {
			assert after.nodes.len == before.nodes.len + 1
		} else if kind == .remove_leaf {
			assert before.nodes.len == after.nodes.len + 1
			assert applied.removed_element_count == 1
		} else if kind != .remove {
			assert before.nodes.len == after.nodes.len
		}
	}

	assert fixture.calls.len > 0

	id := tree_random_element_id(mut tree) or { panic('nonempty') }

	assert tree_alternate_element_color(mut tree, id)
	first := tree_snapshot(&tree)
	assert tree_alternate_element_color(mut tree, id)
	second := tree_snapshot(&tree)
	a := snapshot_node(&first, id)
	b := snapshot_node(&second, id)
	assert a.values[0].style.background != b.values[0].style.background

	assert !tree_alternate_element_color(mut tree, 999999)

	old := tree_snapshot(&tree)
	tree_churn_element_ids(mut tree)
	changed := tree_snapshot(&tree)
	assert changed.render_options.id_generation == old.render_options.id_generation + 1
}

fn test_empty_fallbacks_and_recolor() {
	fixture_reset()
	run_empty_and_recolor()
	fixture_done()
}

fn run_empty_and_recolor() {
	factory := fixture_factory()
	host := fixture_host()
	mut empty := tree_new(2, 0, &factory, &host)

	assert tree_remove_child(mut empty) == none
	assert tree_random_element_id(mut empty) == none

	before := fixture.draws.len
	result := tree_recolor_children(mut empty, 0, .localized)
	assert result.recolored == 0
	assert result.notified == 0
	assert fixture.draws.len == before + 1

	assert tree_apply_mutation(mut empty, .remove).kind == .inserted

	assert tree_apply_mutation(mut empty, .remove_leaf).removed_element_count == 1

	assert tree_apply_mutation(mut empty, .child_opacity).kind == .inserted

	config := config_with_entity_density(config_with_topology(config_new(3, 10), .deep), 1)

	mut tree := tree_new_with_config(config, &factory, &host)

	result2 := tree_recolor_children(mut tree, 4, .spread)
	assert result2.recolored == 4
	assert result2.notified == 4

	result3 := tree_recolor_children(mut tree, 100, .localized)
	assert result3.recolored == 10
	assert result3.notified == 10
}

fn test_render_captures_outlive_tree() {
	fixture_reset()
	capture_survival()
	fixture_done()
}

fn capture_survival() {
	factory := fixture_factory()
	host := fixture_host()

	captures := make_entity_captures(&factory, &host)

	assert captures.values.len == 1

	plan := entity_render(&captures.values[0])
	assert plan.elements.len >= 2

	assert plan.entities.len == 0 // registry died; child boundaries fall back to elements.
}

fn make_entity_captures(factory &RngFactory, host &Host) Entities {
	config := config_with_entity_density(config_with_topology(config_new(9, 3), .deep), 1)

	tree := tree_new_with_config(config, factory, host)

	return tree_entity(&tree, 0)
}

fn test_measurement_and_callback_geometry() {
	fixture_reset()
	run_geometry()
	fixture_done()
}

fn run_geometry() {
	host := fixture_host()

	leaf := MeasuredLeaf{ width: 80, height: 30, color: Color{ a: 1 }, keyed: true }

	a := measured_leaf_measure(leaf, KnownSize{}, AvailableSize{ width: AvailableSpace{ kind: .min_content }, height: AvailableSpace{ kind: .max_content } })
	assert a == Size{40, 30}

	b := measured_leaf_measure(leaf, KnownSize{ width: f32(120) }, AvailableSize{ width: AvailableSpace{ kind: .definite, value: 10 }, height: AvailableSpace{ kind: .definite, value: 20 } })
	assert b == Size{120, 20}

	assert measured_leaf_id(leaf) == none
	assert measured_leaf_source_location(leaf) == none
	measured_leaf_request_layout(leaf, &host)
	measured_leaf_prepaint(leaf)
	measured_leaf_paint(leaf, Rect{}, &host)

	mut child := RenderPlan{}
	plan_add(mut child, RenderSpec{})
	scope := RemSizeScope{ rem_size: 18, child: child }
	rem_scope_request_layout(&scope, &host)
	rem_scope_prepaint(&scope, &host)
	rem_scope_paint(&scope, &host)

	assert (fixture.calls[2].rem_size or { f32(0) }) == f32(18)
	assert (fixture.calls[3].rem_size or { f32(0) }) == f32(18)
	assert (fixture.calls[4].rem_size or { f32(0) }) == f32(18)

	spec := RenderSpec{ kind: .canvas, paths: true, path_width: 2, path_bend: 4, path_color: Color{ a: 1 } }

	paths := canvas_paths(&spec, Rect{ origin: Point{10, 20}, size: Size{100, 60} })
	assert paths.values.len == 6
	assert paths.values[0].origin == Point{2, 16}
	assert !paths.values[0].stroke
	assert paths.values[1].stroke
	assert paths.values[1].stroke_width == 2.5
	canvas_paint(&spec, Rect{}, &host)
	assert fixture.calls.len == 11

	assert spinner_opacity(0) == 0.25
	assert spinner_opacity(1) == 1

	label := 'Ω'
	style := text_style_default()
	highlights := styled_highlights(&label, &style)
	assert highlights.values[0].end == 2
}

fn test_rng_call_order_and_conditional_draws() {
	fixture_reset()
	run_rng_order()
	fixture_done()
}

fn run_rng_order() {
	factory := fixture_factory()
	mut rng := seed_rng(&factory, 42)
	fixture.bool_queue = [false, true, false, false, false, false, false, false, false]
	config := config_with_animation_density(config_new(0, 1), 1)
	node := node_random(0, &config, mut rng)
	assert !node.features.animated
	assert fixture.draws.len == 22
	for i in 0 .. 13 {
		assert fixture.draws[i].kind == .f32_exclusive
	}
	for i in 13 .. 22 {
		assert fixture.draws[i].kind == .bool
	}
	assert fixture.draws[1].low_float == f64(f32(0.25)) && fixture.draws[1].high_float == f64(f32(0.9))
	fixture.draws.clear()
	fixture.bool_queue = [false, true, false, false, true, false, false, false, true, false]
	animated_config := config_with_entity_density(config, 1)
	animated := node_random(0, &animated_config, mut rng)
	assert animated.features.animated
	assert fixture.draws.len == 23
	assert fixture.draws[21].probability == 1
	assert fixture.draws[22].probability == 0.35
}

fn test_all_layout_mutation_branches() {
	fixture_reset()
	run_layout_branches()
	fixture_done()
}

fn run_layout_branches() {
	factory := fixture_factory()
	mut rng := seed_rng(&factory, 1)
	for choice in 0 .. 22 {
		mut rich := rich_layout_default()
		fixture.integer_queue = [u64(choice)]
		fixture.draws.clear()
		rich_mutate_one_layout_field(mut rich, mut rng)
		expected := if choice in [0, 1, 2, 4, 5, 9] {
			1
		} else if choice in [10, 11, 12] {
			3
		} else {
			2
		}
		assert fixture.draws.len == expected
		assert fixture.draws[0].kind == .i32_exclusive
		if choice == 10 {
			assert rich.grid != none
		}
		if choice == 12 {
			assert rich.absolute_inset != none
		}
	}
	mut rich := rich_layout_default()
	rich.margin = 1
	fixture.integer_queue = [u64(3)]
	fixture.bool_queue = [false]
	fixture.draws.clear()
	rich_mutate_one_layout_field(mut rich, mut rng)
	assert rich.margin == 0
	assert fixture.draws.len == 2
	for choice in 0 .. 9 {
		mut text := text_style_default()
		fixture.integer_queue = [u64(choice)]
		fixture.bool_queue = [false]
		text_mutate(mut text, mut rng)
	}
}

fn test_measured_versions_and_popup_branches() {
	fixture_reset()
	run_measured_versions()
	fixture_done()
}

fn run_measured_versions() {
	factory := fixture_factory()
	mut rng := seed_rng(&factory, 5)
	for kind in [MeasuredKind.uniform_list, .list] {
		for choice in 0 .. 5 {
			mut rich := rich_layout_default()
			rich.measured = MeasuredContent{ kind: kind, item_count: 4, scroll_index: 3 }
			rich.list_version = 7
			fixture.bool_queue = [false]
			fixture.integer_queue = [u64(choice)]
			rich_mutate_measured(mut rich, mut rng)
			expected := if (kind == .list && choice != 4) || (kind == .uniform_list && choice == 3) {
				u64(8)
			} else {
				u64(7)
			}
			assert rich.list_version == expected
		}
	}
	for choice in 0 .. 6 {
		mut rich := rich_layout_default()
		fixture.integer_queue = [u64(choice)]
		rich_randomize_measured(mut rich, mut rng)
		assert rich.list_version == 1
		if choice >= 4 {
			assert rich.measured.kind == .none
		}
	}
	mut rich := rich_layout_default()
	rich.measured = MeasuredContent{ kind: .list, item_count: 4, scroll_index: 3 }
	fixture.bool_queue = [false]
	fixture.integer_queue = [u64(0), 0]
	rich_mutate_measured(mut rich, mut rng)
	assert rich.measured.item_count == 0
	assert rich.measured.scroll_index == 0
	for choice in 0 .. 6 {
		mut popup := Popup{}
		fixture.integer_queue = [u64(choice)]
		popup_mutate(mut popup, mut rng)
	}
	rich.popup = Popup{}
	fixture.bool_queue = [false]
	rich_mutate_popup(mut rich, mut rng)
	assert rich.popup == none
	fixture.draws.clear()
	rich_mutate_popup(mut rich, mut rng)
	assert rich.popup != none
	assert fixture.draws[0].kind == .usize_exclusive
}

fn manual_snapshot() Snapshot {
	mut rich := rich_layout_default()
	rich.grid = Pair16{2, 3}
	rich.grid_span = Pair16{1, 2}
	rich.absolute_inset = Point{16, 32}
	rich.rem_sized = true
	rich.rem_size_override = f32(18)
	rich.min_width = f32(16)
	rich.max_height = f32(80)
	rich.margin = 4
	rich.text_override = true
	rich.text.kind = .interactive
	rich.measured = MeasuredContent{ kind: .uniform_list, item_count: 4, item_width: 40, item_height: 20, scroll_offset: 12, color: Color{ a: 1 } }
	rich.list_version = 1
	rich.popup = Popup{ width: 40, height: 25, label: 3, priority: 2 }
	mut snapshot := Snapshot{ root: ElementStyle{ visible: true, rich: rich_layout_default() }, roots: [u64(0)], nodes: [Node{ id: 0, style: ElementStyle{ width: 160, height: 80, visible: true, rich: rich, label: 3, gap: 4 }, features: Features{ action_handler: true, click_handler: true, key_context: true, animated: true } }], next_element_id: 1, render_options: RenderOptions{ paths: true, hover_styles: true, id_generation: 2, root_scope: 1 } }
	snapshot_rebuild_element_paths(mut snapshot)
	return snapshot
}

fn test_render_policy_and_cache_versions() {
	fixture_reset()
	run_render_policy()
	fixture_done()
}

fn run_render_policy() {
	factory := fixture_factory()
	host := fixture_host()
	snapshot := manual_snapshot()
	mut tree := tree_from_snapshot(snapshot, &factory, &host)
	first := tree_render(&tree)
	assert first.elements[1].namespace == 'randomized-root-scope-a'
	assert first.elements[2].kind == .rem_scope
	base := first.elements[3].clone()
	assert base.layout.display == .grid
	assert (base.layout.top or { Length{} }).value == 1
	assert (base.layout.left or { Length{} }).value == 2
	assert base.element_id == u64(2) << 32
	assert base.click_handler && base.action_handler && base.key_context
	assert base.scroll && base.hover_enabled && base.shadow
	assert first.elements[4].kind == .spinner && first.elements[4].element_id == 0
	assert first.elements[5].text == 'Ω'
	assert first.elements[5].highlights[0].end == 2
	assert first.elements[6].kind == .uniform_list
	assert (first.elements[6].list_max_height or { f32(0) }) == 32
	assert first.elements[7].kind == .deferred_popup
	assert first.elements[8].kind == .canvas
	assert fixture.calls.len == 1
	second := tree_render(&tree)
	assert second.elements.len == first.elements.len
	assert fixture.calls.len == 1
	mut changed := tree_snapshot(&tree)
	changed.nodes[0].style.rich.measured.item_count = 0
	data_replace(&tree.data, &changed)
	third := tree_render(&tree)
	assert third.elements[6].measured.item_count == 0
	assert fixture.calls.len == 1
	changed.nodes[0].style.rich.list_version += 1
	data_replace(&tree.data, &changed)
	fourth := tree_render(&tree)
	assert fourth.elements.len == third.elements.len
	assert fixture.calls.len == 2
	changed.nodes[0].style.rich.measured = MeasuredContent{ kind: .list, item_count: 5, scroll_index: 3 }
	changed.nodes[0].style.rich.list_version += 1
	data_replace(&tree.data, &changed)
	fifth := tree_render(&tree)
	assert fifth.elements[6].kind == .list
	assert fixture.calls[2].op == .scroll_list
	changed.nodes[0].style.rich.list_version += 1
	data_replace(&tree.data, &changed)
	sixth := tree_render(&tree)
	assert sixth.elements.len == fifth.elements.len
	assert fixture.calls[3].op == .reset_list
	assert fixture.calls[4].op == .scroll_list
	result := tree_apply_mutation(mut tree, .remove_leaf)
	assert result.removed_element_count == 1
	core := tree.data.core.get()
	rlock core.state {
		assert core.state.scroll_handles.len == 0
		assert core.state.list_states.len == 1
		assert core.state.uniform_handles.len == 1
	}
}

fn test_plan_and_rng_retain_expired_factories() {
	fixture_reset()
	run_retained_factory()
	fixture_done()
}

fn make_durable_rng() OwnedRng {
	factory := fixture_factory()
	return seed_rng(&factory, 27)
}

fn make_durable_plan() RenderPlan {
	factory := fixture_factory()
	host := fixture_host()
	tree := tree_from_snapshot(manual_snapshot(), &factory, &host)
	return tree_render(&tree)
}

fn run_retained_factory() {
	mut rng := make_durable_rng()
	assert random_usize(mut rng, 0, 10) < 10
	plan := make_durable_plan()
	assert plan.natives.len == 2
	assert plan.entities.len == 0
	for i in 0 .. plan.natives.len {
		assert plan.natives[i].id in fixture.live
	}
}

fn fixture_debug_f32(context u64, value f32) !string {
	assert context in fixture.live
	if value != value { return 'NaN' }
	if math.f32_bits(value) == 0x80000000 { return '-0.0' }
	if value == f32(int(value)) { return '${int(value)}.0' }
	return value.str()
}

fn fixture_debug_f64(context u64, value f64) !string {
	assert context in fixture.live
	if value == f64(int(value)) { return '${int(value)}.0' }
	return value.str()
}

fn test_derived_color_and_recursive_debug_contracts() {
	fixture_reset()
	run_traits()
	fixture_done()
}

fn run_traits() {
	positive := Color{ h: 0, a: 1 }
	negative := Color{ h: math.f32_from_bits(0x80000000), a: 1 }
	assert !color_equal(positive, negative)
	nan1 := Color{ h: math.f32_from_bits(0x7fc00101), a: 1 }
	nan2 := Color{ h: math.f32_from_bits(0x7fc00102), a: 1 }
	assert color_equal(nan1, nan1)
	assert !color_equal(nan1, nan2)
	first := MeasuredContent{ kind: .keyed_leaf, width: 1, height: 2, color: nan1, scroll_index: 9 }
	second := MeasuredContent{ kind: .keyed_leaf, width: 1, height: 2, color: nan1, scroll_index: 100 }
	assert measured_equal(first, second)
	mut a := rich_layout_default()
	mut b := rich_layout_default()
	a.measured = first
	b.measured = second
	assert rich_equal(a, b)
	a.text.highlight_bg = positive
	b.text.highlight_bg = negative
	assert !rich_equal(a, b)
	format := DebugFormat{ owner: fixture_native(), float32: fixture_debug_f32, float64: fixture_debug_f64 }
	assert color_debug(negative, &format) == 'Hsla { h: -0.0, s: 0.0, l: 0.0, a: 1.0 }'
	assert work_counters_debug(WorkCounters{}) == 'RandomizedElementTreeWorkCounters'
	assert mutation_debug(Mutation{ kind: .child_text, element_id: 7, index: 123 }) == 'ChildText { element_id: 7 }'
	assert measured_debug(first, &format) == 'KeyedLeaf { width: 1.0, height: 2.0, color: Hsla { h: NaN, s: 0.0, l: 0.0, a: 1.0 } }'
	mut snapshot := Snapshot{
		root:            ElementStyle{ rich: rich_layout_default() }
		roots:           [u64(3)]
		nodes:           [
			Node{ id: 3, children: [u64(9)], style: ElementStyle{ rich: rich_layout_default() } },
			Node{ id: 9, style: ElementStyle{ rich: rich_layout_default() } },
		]
		next_element_id: 10
	}
	snapshot_rebuild_element_paths(mut snapshot)
	mut reordered := snapshot_clone(&snapshot)
	left := node_clone(&reordered.nodes[0])
	right := node_clone(&reordered.nodes[1])
	reordered.nodes[0] = node_clone(&right)
	reordered.nodes[1] = node_clone(&left)
	assert snapshot_equal(&snapshot, &reordered)
	debug_a := snapshot_debug(&snapshot, &format)
	debug_b := snapshot_debug(&reordered, &format)
	assert debug_a == debug_b
	assert debug_a.contains('children: [RandomizedElementNode { id: 3')
	assert debug_a.contains('children: [RandomizedElementNode { id: 9')
	assert !debug_a.contains('nodes:')
	assert !debug_a.contains('element_ids:')
}
