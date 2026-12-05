// vtest vflags: -ownership -gc none -enable-globals
module gpuitaffy

__global key_drops int
__global callback_drops int

struct CapturedMeasure implements Drop {
pub:
	width   f32
	payload string
}

fn (mut callback CapturedMeasure) drop() { callback_drops++ }

fn (mut callback CapturedMeasure) measure(key &MeasureKey, known KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size {
	return Size{ width: callback.width }
}

fn test_callback_environment_is_owned_and_released() {
	callback_drops = 0
	mut engine := new_engine()
	style := Style{}
	engine.request_keyed_measure(1, &style, 16, 1, box_measure(1, EmptyMeasureKey{}, CapturedMeasure{ width: 5, payload: 'captured'.to_owned() }), reuse_key)
	engine.clear()
	engine.request_keyed_measure(1, &style, 16, 1, box_measure(1, EmptyMeasureKey{}, CapturedMeasure{ width: 6, payload: 'new captured'.to_owned() }), reuse_key)
	assert callback_drops == 1
	engine.clear_layout_cache()
	assert callback_drops == 2
}

struct ProbeKey implements Drop {
pub mut:
	value int
	text  string
}

fn (key &ProbeKey) measure_key_marker() {}

fn (mut key ProbeKey) drop() { key_drops++ }

fn reuse_key(mut new_key MeasureKey, mut old_key MeasureKey) bool {
	if mut new_key is ProbeKey {
		if mut old_key is ProbeKey { return new_key.value == old_key.value }
	}
	return false
}

fn probe_measure(key &MeasureKey, known KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size {
	assert final_layout
	assert available.width.kind == .definite
	assert available.width.pixels == 100
	assert known.width or { f32(-1) } == 10
	if key is ProbeKey { return Size{ width: f32(key.value) + 0.1, height: -1 } }
	return Size{}
}

fn context(value int, specialization u64) MeasureContext {
	return box_measure(specialization, ProbeKey{ value: value, text: 'owned'.to_owned() }, StaticMeasureCallback{ callback: probe_measure })
}

struct ProbeSolver {}

fn (mut solver ProbeSolver) solve(mut tree Tree, root LayoutId, available SpaceSize, scale f32, mut contexts map[u64]MeasureContext, mut window Window, mut app App) ! {
	result := measure_node(mut contexts, root, KnownSize{ width: f32(10) * scale }, available, true, scale, mut window, mut app)
	tree.nodes[u64(root)].layout = Bounds{ size: result }
	tree.nodes[u64(root)].dirty = false
}

fn test_absolute_length_and_midpoint_rounding() {
	assert round_half_toward_zero(1.5) == 1
	assert round_half_toward_zero(-1.5) == -1
	assert round_half_toward_zero(1.6) == 2
	assert round_half_toward_zero(-1.6) == -2
	assert absolute_to_taffy(Length{ kind: .rems, value: 2.5 }, 13, 1.5) == 49
	assert definite_to_dimension(Length{ kind: .fraction, value: 0.3 }, 16, 2).value == 0.3
	assert length_to_auto(Length{}, 16, 2).kind == .auto
}

fn test_strokes_and_measurement_rounding() {
	edges := border_widths_to_taffy(LengthEdges{ right: Length{ kind: .pixels, value: 0.4 }, bottom: Length{ kind: .pixels, value: 0.5 }, left: Length{ kind: .pixels, value: 1.6 } }, 16, 1)
	assert edges.top.value == 0
	assert edges.right.value == 1
	assert edges.bottom.value == 1
	assert edges.left.value == 2
	assert snap_measured_size_to_device_pixels(Size{ width: 2.1, height: -1 }, 1.5) == Size{ width: 4, height: 0 }
}

fn test_grid_conversion_and_complete_style_comparison() {
	style := Style{ grid_rows: GridTemplate{ repeat: 3, min_size: .min_content }, grid_cols: GridTemplate{ repeat: 2, min_size: .max_content }, grid_location: GridLocation{ row: GridLine{ start: GridPlacement{ kind: .line, value: 2 } } }, flex_grow: 2, flex_shrink: 3, align_items: Alignment.center }
	cache := new_layout_style(&style, 16, 2)
	assert cache.matches(&style, 16, 2)
	assert !cache.matches(&style, 15, 2)
	converted := cache.to_taffy()
	assert converted.grid_rows[0].minimum == .min_content
	assert converted.grid_columns[0].max_content
	assert converted.grid_row.start.value == 2
	assert converted.flex_grow == 2 && converted.flex_shrink == 3
	assert converted.align_items == .center
}

fn test_repeated_scope_reuses_ordinal_and_cache() {
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	id := engine.request_layout(12, &style, 16, 1, &empty)
	engine.tree.nodes[u64(id)].dirty = false
	engine.clear()
	next := engine.request_layout(12, &style, 16, 1, &empty)
	assert id == next
	assert !engine.tree.nodes[u64(id)].dirty
	assert engine.tree.nodes.len == 1
}

fn test_measure_key_reuse_and_prompt_payload_release() {
	key_drops = 0
	mut engine := new_engine()
	style := Style{}
	id := engine.request_keyed_measure(1, &style, 16, 1, context(7, 1), reuse_key)
	assert key_drops == 0
	engine.clear()
	engine.tree.nodes[u64(id)].dirty = false
	assert engine.request_keyed_measure(1, &style, 16, 1, context(7, 1), reuse_key) == id
	assert key_drops == 1
	assert !engine.tree.nodes[u64(id)].dirty
	engine.clear()
	engine.request_keyed_measure(1, &style, 16, 1, context(8, 1), reuse_key)
	assert engine.tree.nodes[u64(id)].dirty
	assert key_drops == 2
	engine.clear_layout_cache()
	assert key_drops == 3
}

fn test_measure_specialization_change_replaces_owned_context() {
	key_drops = 0
	mut engine := new_engine()
	style := Style{}
	id := engine.request_keyed_measure(1, &style, 16, 1, context(7, 1), reuse_key)
	engine.clear()
	engine.tree.nodes[u64(id)].dirty = false
	engine.request_keyed_measure(1, &style, 16, 1, context(7, 2), reuse_key)
	assert key_drops == 1
	assert engine.tree.nodes[u64(id)].dirty
	assert engine.contexts[u64(id)].specialization == 2
	engine.clear_layout_cache()
	assert key_drops == 2
}

fn test_ordinary_layout_releases_measure_and_marks_dirty() {
	key_drops = 0
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	id := engine.request_keyed_measure(1, &style, 16, 1, context(7, 1), reuse_key)
	engine.clear()
	engine.tree.nodes[u64(id)].dirty = false
	assert engine.request_layout(1, &style, 16, 1, &empty) == id
	assert engine.contexts.len == 0 && key_drops == 1
	assert engine.tree.nodes[u64(id)].dirty
}

fn test_free_nodes_live_one_extra_frame_then_reuse_or_remove() {
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	id := engine.request_layout(1, &style, 16, 1, &empty)
	engine.clear()
	engine.clear()
	assert engine.cache.free_nodes == [id]
	assert engine.tree.nodes.len == 1
	assert engine.request_layout(2, &style, 16, 1, &empty) == id
	engine.clear()
	engine.clear()
	engine.clear()
	assert engine.tree.nodes.len == 0
}

fn test_stretched_root_restores_original_style() {
	mut engine := new_engine()
	style := Style{ size: LengthSize{ width: Length{ kind: .pixels, value: 20 } } }
	empty := []LayoutId{}
	id := engine.request_layout(1, &style, 16, 1.5, &empty)
	engine.stretch_auto_size_to_fill(id, Size{ width: 100, height: 50 }, 1.5)
	assert engine.tree.nodes[u64(id)].style.size.width.value == 30
	assert engine.tree.nodes[u64(id)].style.size.height.value == 75
	engine.clear()
	engine.request_layout(1, &style, 16, 1.5, &empty)
	assert engine.tree.nodes[u64(id)].style.size.height.kind == .auto
}

fn test_scale_changes_invalidate_tree_and_contexts() {
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	engine.clear_if_scale_factor_changed(1)
	engine.request_layout(1, &style, 16, 1, &empty)
	engine.clear_if_scale_factor_changed(1)
	assert engine.tree.nodes.len == 1
	engine.clear_if_scale_factor_changed(2)
	assert engine.tree.nodes.len == 0
	assert engine.cache.scale_factor or { f32(0) } == 2
}

fn test_measurement_transforms_known_available_and_result() {
	mut engine := new_engine()
	engine.solver = ProbeSolver{}
	style := Style{}
	id := engine.request_keyed_measure(1, &style, 16, 2, context(7, 1), reuse_key)
	mut window := Window{ scale_factor: 2 }
	mut app := App{}
	engine.compute_layout(id, available_from_size(Size{ width: 100, height: 100 }), mut window, mut app)!
	assert engine.tree.nodes[u64(id)].layout.size == Size{ width: 15, height: 0 }
	assert engine.layout_bounds(id, 2).size.width == 7.5
}

fn test_shared_absolute_edges_snap_identically_and_cache() {
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	a := engine.request_layout(1, &style, 16, 1, &empty)
	b := engine.request_layout(2, &style, 16, 1, &empty)
	children := [a, b]
	root := engine.request_layout(3, &style, 16, 1, &children)
	engine.tree.nodes[u64(root)].layout = Bounds{ origin: Point{ x: 0.3 } }
	engine.tree.nodes[u64(a)].layout = Bounds{ origin: Point{ x: 0.1 }, size: Size{ width: 10.4 } }
	engine.tree.nodes[u64(b)].layout = Bounds{ origin: Point{ x: 10.5 }, size: Size{ width: 5 } }
	first := engine.layout_bounds(a, 1)
	second := engine.layout_bounds(b, 1)
	assert first.origin.x + first.size.width == second.origin.x
	assert engine.absolute_outer_origins[u64(b)].x == 10.8
	assert engine.layout_bounds(a, 1) == first
	assert engine.count_all_children(root)! == 2
	assert engine.get_edges(root)!.len == 2
	assert engine.max_depth(0, root)! == 2
}

fn test_child_moves_detach_previous_parent() {
	mut tree := Tree{}
	child := tree.new_leaf(TaffyStyle{})
	a := tree.new_leaf(TaffyStyle{})
	b := tree.new_leaf(TaffyStyle{})
	children := [child]
	tree.set_children(a, &children)
	tree.set_children(b, &children)
	assert tree.nodes[u64(a)].children.len == 0
	assert tree.nodes[u64(child)].parent or { LayoutId(0) } == b
}

fn test_missing_solver_is_explicit() {
	mut engine := new_engine()
	style := Style{}
	empty := []LayoutId{}
	id := engine.request_layout(1, &style, 16, 1, &empty)
	mut window := Window{}
	mut app := App{}
	engine.compute_layout(id, min_size(), mut window, mut app) or {
		assert err.msg().contains('not installed')
		return
	}
	assert false
}
