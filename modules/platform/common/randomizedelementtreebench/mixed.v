// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

import modules.gpui.randomizedelementtree as treecore

pub struct MixedWorkload implements Drop {
pub:
	initial_size int
pub mut:
	size int
mut:
	rng        Rng @[required]
	input_rng  Rng @[required]
	root_kinds []treecore.MutationKind
}

pub fn new_mixed_workload(seed u64, initial_size int, cached_views bool, cx &Context) MixedWorkload {
	assert initial_size >= 0
	mut kinds := [treecore.MutationKind.root_color, .root_opacity, .root_border, .root_bounds,
		.root_clipping]
	// Hiding an ancestor of `.cached()` views reuses stale output, and can panic, on
	// `main` today; the cached mix leaves it out until that's fixed.
	if !cached_views { kinds << .root_visibility }
	return MixedWorkload{ rng: seed_rng(cx, seed ^ u64(0x6d6978656421)), input_rng: seed_rng(cx, seed ^ u64(0x696e70757473)), initial_size: initial_size, size: initial_size, root_kinds: kinds }
}

pub fn (mut workload MixedWorkload) pointer_position() Point {
	return Point{ x: workload.input_rng.real(0, 1000), y: workload.input_rng.real(0, 800) }
}

pub fn (mut workload MixedWorkload) apply(tree &Native, kind treecore.MutationKind, cx &Context) {
	change := cx.host().tree_apply_mutation(tree.id(), kind)
	if change.kind == .inserted {
		workload.size++
	} else if change.kind == .removed {
		workload.size = if change.removed_element_count >= workload.size {
			0
		} else {
			workload.size - change.removed_element_count
		}
	}
}

pub fn (mut workload MixedWorkload) change(tree &Native, window &Native, cx &Context) ?Size {
	// The unannotated Rust range defaults to i32. Its distribution must remain
	// distinct from the usize distributions used for array indexes below.
	roll := int(workload.rng.draw(treecore.DrawRequest{ kind: .i32_exclusive, low_u64: 0, high_u64: 100 }).integer)
	if roll < 30 {
		kinds := [treecore.MutationKind.child_color, .child_opacity, .child_border]
		workload.apply(tree, kinds[workload.rng.integer(0, 3)], cx)
	} else if roll < 40 {
		workload.apply(tree, .child_bounds, cx)
	} else if roll < 45 {
		workload.apply(tree, .child_clipping, cx)
	} else if roll < 48 {
		workload.apply(tree, .child_visibility, cx)
	} else if roll < 52 {
		workload.apply(tree, workload.root_kinds[workload.rng.integer(0, workload.root_kinds.len)], cx)
	} else if roll < 64 {
		// Inserts add one element and removals take a leaf or a whole subtree, so
		// grow back toward the initial size after a large removal.
		kind := if workload.size < workload.initial_size {
			treecore.MutationKind.insert
		} else if workload.rng.boolean(0.5) {
			treecore.MutationKind.remove
		} else {
			treecore.MutationKind.remove_leaf
		}
		workload.apply(tree, kind, cx)
	} else if roll < 70 {
		workload.apply(tree, .reorder, cx)
	} else if roll < 74 {
		count := if workload.size / 20 > 0 { workload.size / 20 } else { 1 }
		cx.host().tree_recolor_children(tree.id(), count, .spread)
	} else if roll < 84 {
		cx.host().mouse_move(window.id(), workload.pointer_position())
	} else if roll < 92 {
		position := workload.pointer_position()
		distance := workload.input_rng.real(-160, 160)
		delta := if workload.input_rng.boolean(0.8) {
			Point{ x: 0, y: distance }
		} else {
			Point{ x: distance, y: 0 }
		}
		cx.host().scroll_event(window.id(), position, delta)
	} else if roll < 95 {
		cx.host().focus_next(window.id())
	} else if roll < 98 {
		return Size{ width: workload.input_rng.real(480, 1600), height: workload.input_rng.real(360, 1000) }
	} else {
		cx.host().notify(tree.id())
	}
	return none
}

@[markused]
pub fn (mut workload MixedWorkload) drop() {
	workload.rng.drop()
	workload.input_rng.drop()
	workload.root_kinds = []treecore.MutationKind{}
}

pub struct MixedRun implements Drop {
mut:
	window   Native        @[required]
	tree     Native        @[required]
	workload MixedWorkload @[required]
	closed   bool
}

@[markused]
pub fn (mut run MixedRun) drop() {
	if !run.closed {
		run.closed = true
		run.window.host().remove_window(run.window.id()) or { panic(err) }
	}
	run.workload.drop()
	run.tree.drop()
	run.window.drop()
}

pub fn measure_mixed(family &TreeFamily, input &TreeInput, cached_views bool, mut cx Context) {
	mut config := input.config
	config.cached_views = cached_views
	config.hover_styles = true
	config.animation_density = 0.15
	mut measurement := batched_measurement(&cx, 'mixed')
	defer { measurement.drop() }
	for cx.host().batched_next(measurement.value.id()) {
		// Every iteration starts from the same freshly built tree and RNG state, so every
		// iteration applies exactly the same changes, however many Criterion runs.
		mut window := cx.new_window()
		mut tree := cx.new_tree(&window, config)
		cx.host().run_until_idle()
		cx.host().refresh(window.id())
		cx.host().run_until_idle()
		initial := cx.host().tree_descendant_count(tree.id())
		mut run := MixedRun{ window: window.clone(), tree: tree.clone(), workload: new_mixed_workload(config.seed, initial, cached_views, &cx) }
		window.drop()
		tree.drop()
		cx.host().batched_measure_start(measurement.value.id())
		// A change that leaves the window clean draws nothing, as in a real window, so
		// this counts changes, not frames. Animated entities make most changes draw.
		for _ in 0 .. family.mixed_changes {
			if size := run.workload.change(&run.tree, &run.window, &cx) {
				cx.host().simulate_resize(run.window.id(), size)
			}
			cx.host().run_until_idle()
		}
		cx.host().batched_measure_ready(measurement.value.id())
		run.drop()
	}
}

pub fn mixed(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_mixed(family, &input, false, mut cx)
}

pub fn cached_mixed(family &TreeFamily, rng Rng, mut cx Context) {
	mut owners := [rng]
	input := family.sample(mut owners[0], &cx)
	owners = []Rng{}
	measure_mixed(family, &input, true, mut cx)
}
