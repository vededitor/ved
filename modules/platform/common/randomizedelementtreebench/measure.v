// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

import math
import modules.gpui.randomizedelementtree as treecore

pub interface MutationCallback {
mut:
	change(tree &Native, cx &Context)
}

pub interface WindowMutationCallback {
mut:
	change(tree &Native, window &Native, cx &Context)
}

pub interface PreparedMutation {
mut:
	prepare(tree &Native, window &Native, cx &Context)
	change(tree &Native, window &Native, cx &Context)
}

struct SimpleMutation implements Drop {
mut:
	callbacks []MutationCallback
}

fn (mut value SimpleMutation) prepare(_tree &Native, _window &Native, _cx &Context) {}

fn (mut value SimpleMutation) change(tree &Native, _window &Native, cx &Context) {
	value.callbacks[0].change(tree, cx)
}

@[markused]
fn (mut value SimpleMutation) drop() {
	for value.callbacks.len > 0 {
		callback := value.callbacks.pop()
		drop_owned(callback)
	}
	value.callbacks = []MutationCallback{}
}

struct WindowMutation implements Drop {
mut:
	callbacks []WindowMutationCallback
}

fn (mut value WindowMutation) prepare(_tree &Native, _window &Native, _cx &Context) {}

fn (mut value WindowMutation) change(tree &Native, window &Native, cx &Context) {
	value.callbacks[0].change(tree, window, cx)
}

@[markused]
fn (mut value WindowMutation) drop() {
	for value.callbacks.len > 0 {
		callback := value.callbacks.pop()
		drop_owned(callback)
	}
	value.callbacks = []WindowMutationCallback{}
}

struct PreparedCallbacks implements Drop {
mut:
	values []PreparedMutation
}

@[markused]
fn (mut value PreparedCallbacks) drop() {
	for value.values.len > 0 {
		callback := value.values.pop()
		drop_owned(callback)
	}
	value.values = []PreparedMutation{}
}

pub fn measure(group string, input &TreeInput, mut cx Context, callback MutationCallback) {
	measure_prepared(group, input, mut cx, SimpleMutation{ callbacks: [callback] })
}

pub fn measure_in_window(group string, input &TreeInput, mut cx Context, callback WindowMutationCallback) {
	measure_prepared(group, input, mut cx, WindowMutation{ callbacks: [callback] })
}

pub fn measure_prepared(group string, input &TreeInput, mut cx Context, callback PreparedMutation) {
	mut callbacks := PreparedCallbacks{ values: [callback] }
	defer { callbacks.drop() }
	before := cx.host().allocation_stats()
	mut window := cx.new_window()
	defer { window.drop() }
	mut tree := cx.new_tree(&window, input.config)
	defer { tree.drop() }
	cx.host().run_until_idle()
	// Warm both frame buffers and their scratch allocations. A short sample can
	// otherwise measure only the cheaper first buffer after mounting the tree.
	cx.host().refresh(window.id())
	cx.host().run_until_idle()
	describe_once(input, before, cx.host().allocation_stats(), mut cx)
	callbacks.values[0].prepare(&tree, &window, &cx)
	mut summary := SeedTotals{}
	mut previous := ?u64(none)
	mut previous_stats := ?AllocationStats(none)
	mut measurement := renderer_measurement(&cx, &window, &tree)
	for cx.host().renderer_next(measurement.value.id()) {
		// From one iteration's start to the next is one whole iteration, the frame
		// included, as Criterion times it; the reads add well under a microsecond.
		now := cx.host().now_ns()
		stats := cx.host().allocation_stats()
		if started := previous {
			summary.elapsed_ns += now - started
			summary.iterations++
			if first := previous_stats {
				if last := stats { summary.allocations += last.allocations - first.allocations }
			}
		}
		previous = now
		previous_stats = stats
		callbacks.values[0].change(&tree, &window, &cx)
		cx.host().renderer_frame_done(measurement.value.id())
	}
	measurement.drop()
	report_scene_stats(group, input.family, &window, &cx)
	record_for_summary(&group, input, summary, mut cx)
}

enum ChangeKind {
	refresh
	id_churn
	unchanged
	mutation
	insert_remove
	style
	hover
	recolor
}

struct TreeChange implements Drop {
	kind     ChangeKind
	mutation treecore.MutationKind
	count    int
	locality treecore.ChangeLocality
mut:
	insert     bool = true
	element_id ?u64
	targets    []Point
	frame      u64
}

fn (mut change TreeChange) prepare(tree &Native, window &Native, cx &Context) {
	match change.kind {
		.style { change.element_id = cx.host().tree_random_element_id(tree.id()) }
		.hover { change.targets = hover_targets(window, cx) }
		else {}
	}
}

fn (mut change TreeChange) change(tree &Native, window &Native, cx &Context) {
	match change.kind {
		.refresh { cx.host().refresh(window.id()) }
		.id_churn { cx.host().tree_churn_element_ids(tree.id()) }
		.unchanged { cx.host().notify(tree.id()) }
		.mutation { cx.host().tree_apply_mutation(tree.id(), change.mutation) }
		.insert_remove {
			cx.host().tree_apply_mutation(tree.id(), if change.insert {
				.insert
			} else {
				.remove_leaf
			})
			change.insert = !change.insert
		}
		.style {
			if id := change.element_id { cx.host().tree_alternate_element_color(tree.id(), id) }
		}
		.hover {
			if change.targets.len > 0 {
				cx.host().mouse_move(window.id(), change.targets[int(change.frame % u64(change.targets.len))])
			}
			change.frame++
		}
		.recolor {
			if change.count == 0 {
				cx.host().notify(tree.id())
			} else {
				cx.host().tree_recolor_children(tree.id(), change.count, change.locality)
			}
		}
	}
}

@[markused]
fn (mut change TreeChange) drop() { change.targets = []Point{} }

pub fn measure_element_style(group string, input &TreeInput, mut cx Context) {
	measure_prepared(group, input, mut cx, TreeChange{ kind: .style })
}

pub fn measure_hover(group string, input &TreeInput, mut cx Context) {
	measure_prepared(group, input, mut cx, TreeChange{ kind: .hover })
}

fn total_cmp(a f32, b f32) int {
	a_bits := math.f32_bits(a)
	b_bits := math.f32_bits(b)
	a_key := i32(if a_bits & u32(0x80000000) != 0 { a_bits ^ u32(0x7fffffff) } else { a_bits })
	b_key := i32(if b_bits & u32(0x80000000) != 0 { b_bits ^ u32(0x7fffffff) } else { b_bits })
	return if a_key < b_key {
		-1
	} else if a_key > b_key {
		1
	} else {
		0
	}
}

fn compare_targets(a &Point, b &Point) int {
	order := total_cmp(a.y, b.y)
	return if order == 0 { total_cmp(a.x, b.x) } else { order }
}

// ScaledPixels orders the raw f32 bits, including signed zero and NaN. Bounds
// intersection also clamps its bottom-right corner to the upper-left corner.
fn scaled_min(a f32, b f32) f32 { return if total_cmp(a, b) <= 0 { a } else { b } }

fn scaled_max(a f32, b f32) f32 { return if total_cmp(a, b) > 0 { a } else { b } }

pub fn hover_targets(window &Native, cx &Context) []Point {
	scale := cx.host().scale_factor(window.id())
	quads := cx.host().scene_quads(window.id())
	mut targets := []Point{}
	for quad in quads {
		x := scaled_max(quad.bounds.x, quad.content_mask.x)
		y := scaled_max(quad.bounds.y, quad.content_mask.y)
		width := scaled_max(scaled_min(quad.bounds.x + quad.bounds.width, quad.content_mask.x + quad.content_mask.width), x) - x
		height := scaled_max(scaled_min(quad.bounds.y + quad.bounds.height, quad.content_mask.y + quad.content_mask.height), y) - y
		if total_cmp(width, 4 * scale) < 0 || total_cmp(height, 4 * scale) < 0 { continue }
		targets << Point{ x: (x + width / 2) / scale, y: (y + height / 2) / scale }
	}
	targets.sort_with_compare(compare_targets)
	mut unique := []Point{}
	for target in targets { if unique.len == 0 || unique.last() != target { unique << target } }
	return unique
}
