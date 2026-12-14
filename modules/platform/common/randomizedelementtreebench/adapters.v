// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

import sync.arc
import modules.gpui.randomizedelementtree as treecore

pub enum ResourceKind {
	window
	tree
	text_panel
	text_root
	churn_panel
	churn_root
	scroll_pane
	scroll_static
	scroll_root
	scroll_handle
	uniform_list_handle
	measurement
	text_system
}

pub enum Platform {
	linux
	macos
	windows
	other
}

pub struct BuildFeatures implements Copy {
pub:
	platform Platform
	x11      bool
	wayland  bool
	font_kit bool
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct Rect implements Copy {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct Quad implements Copy {
pub:
	bounds       Rect
	content_mask Rect
}

pub struct SceneStats implements Copy {
pub:
	batches  u64
	paths    u64
	surfaces u64
}

pub struct AllocationStats implements Copy {
pub:
	allocations u64
	live_bytes  i64
}

// Required native boundaries: Criterion/GPUI frame driving, platform text,
// allocation instrumentation and the Entity<RandomizedElementTree> bridge.
// The sibling tree's algorithms remain in randomizedelementtree; these methods
// expose its native entity read/update operations and return its real types.
// renderer_next and batched_next drive only the native harness's finite run.
// batched_measure_ready delivers pending production frame callbacks before
// completing the ready task, so callers release outputs after timing ends.
// mouse_move uses default modifiers and no pressed button. scroll_event uses
// a pixel delta and the remaining ScrollEvent defaults from the native API.
pub interface Host {
	release_native(kind ResourceKind, id u64)
	release_host()
	build_features() BuildFeatures
	rng_factory() treecore.RngFactory
	create_window() u64
	create_entity(kind ResourceKind) u64
	remove_window(id u64) !
	refresh(window u64)
	run_until_idle()
	mount(window u64, root u64, element Element)
	publish_entity(entity u64, element Element)
	tree_new(window u64, config treecore.Config) u64
	tree_apply_mutation(tree u64, kind treecore.MutationKind) treecore.Mutation
	tree_random_element_id(tree u64) ?u64
	tree_alternate_element_color(tree u64, id u64)
	tree_churn_element_ids(tree u64)
	tree_descendant_count(tree u64) int
	tree_recolor_children(tree u64, count int, locality treecore.ChangeLocality)
	notify(entity u64)
	mouse_move(window u64, position Point)
	scroll_event(window u64, position Point, delta Point)
	focus_next(window u64)
	simulate_resize(window u64, size Size)
	scale_factor(window u64) f32
	scene_quads(window u64) []Quad
	scene_stats(window u64) SceneStats
	scene_stats_enabled() bool
	allocation_stats() ?AllocationStats
	now_ns() u64
	print_line(line &string)
	renderer_begin(window u64, root u64) u64
	renderer_next(run u64) bool
	renderer_frame_done(run u64)
	batched_begin(label &string) u64
	batched_next(run u64) bool
	batched_measure_start(run u64)
	batched_measure_ready(run u64)
	bench_end(run u64)
	text_system() u64
	resolve_font_family(system u64, family &string) ?string
	new_scroll_handle() u64
	new_uniform_list_handle() u64
	base_scroll_handle(list u64) u64
	set_scroll_offset(handle u64, offset Point)
	register_suite(config BenchmarkConfig, targets []BenchmarkTarget)
	run_suite()
}

pub struct Runtime implements Drop {
mut:
	apis []Host
}

pub fn runtime(api Host) arc.Arc[Runtime] { return arc.new(Runtime{ apis: [api] }) }

pub fn (value &'a Runtime) host['a]() &'a Host { return &value.apis[0] }

@[markused]
pub fn (mut value Runtime) drop() {
	for value.apis.len > 0 {
		api := value.apis.pop()
		api.release_host()
		drop_owned(api)
	}
	value.apis = []Host{}
}

struct NativeLease implements Drop {
	kind ResourceKind
	id   u64
mut:
	runtime  arc.Arc[Runtime] @[required]
	released bool
}

@[markused]
fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.runtime.get().host().release_native(lease.kind, lease.id)
	lease.runtime.drop()
}

pub struct Native implements IClone, Drop {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn own_native(runtime &arc.Arc[Runtime], kind ResourceKind, id u64) Native {
	return Native{ owner: arc.new(NativeLease{ runtime: runtime.clone(), kind: kind, id: id }) }
}

pub fn (value &Native) clone() Native { return Native{ owner: value.owner.clone() } }

pub fn (value &Native) id() u64 { return value.owner.get().id }

pub fn (value &Native) kind() ResourceKind { return value.owner.get().kind }

pub fn (value &Native) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a Native) host['a]() &'a Host { return value.owner.get().runtime.get().host() }

@[markused]
pub fn (mut value Native) drop() { value.owner.drop() }

pub struct WeakNative implements IClone, Drop {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (value &Native) downgrade() WeakNative {
	return WeakNative{ owner: value.owner.downgrade() }
}

pub fn (value &WeakNative) clone() WeakNative { return WeakNative{ owner: value.owner.clone() } }

pub fn (value &WeakNative) upgrade() ?Native {
	if owner := value.owner.upgrade() { return Native{ owner: owner } }
	return none
}

@[markused]
pub fn (mut value WeakNative) drop() { value.owner.drop() }

pub struct Context implements Drop {
pub mut:
	reports ReportState
mut:
	runtime arc.Arc[Runtime] @[required]
}

pub fn context(runtime &arc.Arc[Runtime]) Context { return Context{ runtime: runtime.clone() } }

pub fn (cx &'a Context) host['a]() &'a Host { return cx.runtime.get().host() }

pub fn (cx &Context) new_window() Native {
	return own_native(&cx.runtime, .window, cx.host().create_window())
}

fn (cx &Context) new_entity(kind ResourceKind) Native {
	return own_native(&cx.runtime, kind, cx.host().create_entity(kind))
}

fn (cx &Context) new_tree(window &Native, config treecore.Config) Native {
	return own_native(&cx.runtime, .tree, cx.host().tree_new(window.id(), config))
}

fn (cx &Context) print_line(line string) { cx.host().print_line(&line) }

@[markused]
pub fn (mut cx Context) drop() {
	cx.reports.drop()
	cx.runtime.drop()
}

pub struct Rng implements Owned, Drop {
mut:
	values  []treecore.OwnedRng
	runtime arc.Arc[Runtime] @[required]
}

pub fn seed_rng(cx &Context, seed u64) Rng {
	mut factories := [cx.host().rng_factory()]
	rng := treecore.seed_rng(factories[0], seed)
	factories = []treecore.RngFactory{}
	return Rng{ values: [rng], runtime: cx.runtime.clone() }
}

fn (mut rng Rng) draw(request treecore.DrawRequest) treecore.DrawReply {
	return rng.values[0].draw(rng.values[0].state.id, request) or { panic(err) }
}

fn (mut rng Rng) integer(low int, high int) int {
	return int(rng.draw(treecore.DrawRequest{ kind: .usize_exclusive, low_u64: u64(low), high_u64: u64(high) }).integer)
}

fn (mut rng Rng) real(low f32, high f32) f32 {
	return f32(rng.draw(treecore.DrawRequest{ kind: .f32_exclusive, low_float: f64(low), high_float: f64(high) }).real)
}

fn (mut rng Rng) boolean(probability f64) bool {
	return rng.draw(treecore.DrawRequest{ kind: .bool, probability: probability }).boolean
}

@[markused]
pub fn (mut rng Rng) drop() {
	for rng.values.len > 0 {
		value := rng.values.pop()
		drop_owned(value)
	}
	rng.values = []treecore.OwnedRng{}
	rng.runtime.drop()
}

// The measurement owner closes Criterion's run before releasing its native
// token; windows and captured state remain owned independently until teardown.
struct Measurement implements Drop {
mut:
	value Native @[required]
	ended bool
}

fn renderer_measurement(cx &Context, window &Native, root &Native) Measurement {
	return Measurement{ value: own_native(&cx.runtime, .measurement, cx.host().renderer_begin(window.id(), root.id())) }
}

fn batched_measurement(cx &Context, label string) Measurement {
	return Measurement{ value: own_native(&cx.runtime, .measurement, cx.host().batched_begin(&label)) }
}

@[markused]
fn (mut measurement Measurement) drop() {
	if !measurement.ended {
		measurement.ended = true
		measurement.value.host().bench_end(measurement.value.id())
	}
	measurement.value.drop()
}
