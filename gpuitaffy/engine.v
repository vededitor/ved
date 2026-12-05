// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitaffy

pub fn new_engine() TaffyLayoutEngine { return TaffyLayoutEngine{} }

pub fn box_measure(specialization u64, key MeasureKey, measure MeasureCallback) MeasureContext {
	return MeasureContext{ specialization: specialization, key: key, callback: measure }
}

pub fn (mut context MeasureContext) measure(known KnownSize, available SpaceSize, final_layout bool, mut window Window, mut app App) Size {
	return context.callback.measure(&context.key, known, available, final_layout, mut window, mut app)
}

pub fn replace_measure_in_place(mut previous MeasureContext, candidate MeasureContext, reuse ReuseFn) (bool, MeasureContext) {
	if previous.specialization != candidate.specialization { return false, candidate }
	mut next := candidate
	reused := reuse(mut next.key, mut previous.key)
	// Return the complete owner for replacement in the existing map slot.
	// Moving individual interface fields from a heap-promoted local is not
	// safely lowered by the current compiler; a root move is unambiguous.
	return reused, next
}

pub fn (mut tree Tree) new_leaf(style TaffyStyle) LayoutId {
	id := tree.next_id
	tree.next_id++
	tree.nodes[id] = TreeNode{ style: style }
	return LayoutId(id)
}

pub fn (mut tree Tree) mark_dirty(id LayoutId) {
	if u64(id) !in tree.nodes { panic('unknown layout node') }
	tree.nodes[u64(id)].dirty = true
	if parent := tree.nodes[u64(id)].parent { tree.mark_dirty(parent) }
}

pub fn (mut tree Tree) set_style(id LayoutId, style TaffyStyle) {
	tree.nodes[u64(id)].style = style
	tree.mark_dirty(id)
}

pub fn (mut tree Tree) remove_child(parent LayoutId, child LayoutId) {
	index := tree.nodes[u64(parent)].children.index(child)
	if index >= 0 { tree.nodes[u64(parent)].children.delete(index) }
	if u64(child) in tree.nodes { tree.nodes[u64(child)].parent = none }
	tree.mark_dirty(parent)
}

pub fn (mut tree Tree) set_children(id LayoutId, children &[]LayoutId) {
	old_children := tree.nodes[u64(id)].children.clone()
	for child in old_children {
		if u64(child) in tree.nodes { tree.nodes[u64(child)].parent = none }
	}
	for child in children {
		if previous := tree.nodes[u64(child)].parent { tree.remove_child(previous, child) }
		tree.nodes[u64(child)].parent = id
	}
	tree.nodes[u64(id)].children = children.clone()
	tree.mark_dirty(id)
}

pub fn (mut tree Tree) remove(id LayoutId) {
	if parent := tree.nodes[u64(id)].parent { tree.remove_child(parent, id) }
	empty := []LayoutId{}
	tree.set_children(id, &empty)
	tree.nodes.delete(u64(id))
}

pub fn (mut engine TaffyLayoutEngine) clear_layout_cache() {
	engine.tree.nodes.clear()
	engine.contexts.clear()
	engine.cache = LayoutCache{}
	engine.absolute_layout_bounds.clear()
	engine.absolute_outer_origins.clear()
	engine.computed_layouts.clear()
}

pub fn (mut engine TaffyLayoutEngine) clear_if_scale_factor_changed(scale f32) {
	if previous := engine.cache.scale_factor {
		if previous != scale { engine.clear_layout_cache() }
	}
	engine.cache.scale_factor = scale
}

pub fn (mut engine TaffyLayoutEngine) clear() {
	engine.cache.evict_unrequested(mut engine.tree, mut engine.contexts)
	engine.absolute_layout_bounds.clear()
	engine.absolute_outer_origins.clear()
	engine.computed_layouts.clear()
}

pub fn (mut engine TaffyLayoutEngine) request_layout(scope u64, style &Style, rem_size f32, scale f32, children &[]LayoutId) LayoutId {
	id := engine.acquire_node(scope, style, rem_size, scale, children)
	if u64(id) in engine.contexts {
		engine.contexts.delete(u64(id))
		engine.tree.mark_dirty(id)
	}
	return id
}

pub fn (mut engine TaffyLayoutEngine) request_keyed_measure(scope u64, style &Style, rem_size f32, scale f32, candidate MeasureContext, reuse ReuseFn) LayoutId {
	empty := []LayoutId{}
	id := engine.acquire_node(scope, style, rem_size, scale, &empty)
	mut reused := false
	if u64(id) in engine.contexts {
		r, replacement := replace_measure_in_place(mut engine.contexts[u64(id)], candidate, reuse)
		reused = r
		engine.contexts[u64(id)] = replacement
	} else {
		engine.contexts[u64(id)] = candidate
	}
	if !reused { engine.tree.mark_dirty(id) }
	return id
}

pub fn (mut engine TaffyLayoutEngine) acquire_node(scope u64, style &Style, rem_size f32, scale f32, children &[]LayoutId) LayoutId {
	if scope !in engine.cache.scopes { engine.cache.scopes[scope] = LayoutScope{} }
	ordinal := engine.cache.scopes[scope].requested
	engine.cache.scopes[scope].requested++
	frame := engine.cache.frame
	mut id := LayoutId(0)
	if ordinal < engine.cache.scopes[scope].nodes.len {
		id = engine.cache.scopes[scope].nodes[ordinal]
		assert engine.cache.nodes[u64(id)].frame != frame
		mut node := engine.cache.nodes[u64(id)]
		if node.stretched || !node.style.matches(style, rem_size, scale) {
			node.style = new_layout_style(style, rem_size, scale)
			node.stretched = false
			engine.cache.nodes[u64(id)] = node
			taffy_style := node.style.to_taffy()
			if engine.tree.nodes[u64(id)].style != taffy_style {
				engine.tree.set_style(id, taffy_style)
			}
		}
		if engine.tree.nodes[u64(id)].children != *children {
			engine.tree.set_children(id, children)
		}
	} else {
		cached_style := new_layout_style(style, rem_size, scale)
		taffy_style := cached_style.to_taffy()
		if engine.cache.free_nodes.len > 0 {
			id = engine.cache.free_nodes.pop()
			engine.tree.set_style(id, taffy_style)
			engine.cache.nodes[u64(id)].style = cached_style
			engine.cache.nodes[u64(id)].stretched = false
		} else {
			id = engine.tree.new_leaf(taffy_style)
			engine.cache.nodes[u64(id)] = CachedNode{ style: cached_style, frame: frame }
		}
		if children.len > 0 { engine.tree.set_children(id, children) }
		engine.cache.scopes[scope].nodes << id
	}
	engine.cache.nodes[u64(id)].frame = frame
	return id
}

pub fn (mut engine TaffyLayoutEngine) stretch_auto_size_to_fill(id LayoutId, size Size, scale f32) {
	stretch_width := engine.tree.nodes[u64(id)].style.size.width.kind == .auto
	stretch_height := engine.tree.nodes[u64(id)].style.size.height.kind == .auto
	if !stretch_width && !stretch_height { return }
	if u64(id) in engine.cache.nodes { engine.cache.nodes[u64(id)].stretched = true }
	mut style := engine.tree.nodes[u64(id)].style.clone()
	if stretch_width {
		style.size.width = Dimension{ kind: .length, value: round_device(size.width, scale) }
	}
	if stretch_height {
		style.size.height = Dimension{ kind: .length, value: round_device(size.height, scale) }
	}
	engine.tree.set_style(id, style)
}

pub fn (engine &TaffyLayoutEngine) count_all_children(parent LayoutId) !u32 {
	if u64(parent) !in engine.tree.nodes { return error('unknown layout node') }
	mut count := u32(0)
	for child in engine.tree.nodes[u64(parent)].children {
		count += 1 + engine.count_all_children(child)!
	}
	return count
}

pub fn (engine &TaffyLayoutEngine) max_depth(depth u32, parent LayoutId) !u32 {
	if u64(parent) !in engine.tree.nodes { return error('unknown layout node') }
	println('${u64(parent)} at depth ${depth} has ${engine.tree.nodes[u64(parent)].children.len} children')
	mut max_child_depth := u32(0)
	for child in engine.tree.nodes[u64(parent)].children {
		child_depth := engine.max_depth(0, child)!
		if child_depth > max_child_depth { max_child_depth = child_depth }
	}
	return depth + 1 + max_child_depth
}

pub struct Edge {
pub:
	parent LayoutId
	child  LayoutId
}

pub fn (engine &TaffyLayoutEngine) get_edges(parent LayoutId) ![]Edge {
	if u64(parent) !in engine.tree.nodes { return error('unknown layout node') }
	mut edges := []Edge{}
	for child in engine.tree.nodes[u64(parent)].children {
		edges << Edge{ parent: parent, child: child }
		edges << engine.get_edges(child)!
	}
	return edges
}

fn scaled_available(space AvailableSpace, scale f32) AvailableSpace {
	return if space.kind == .definite {
		AvailableSpace{ kind: .definite, pixels: space.pixels * scale }
	} else {
		space
	}
}

// Source-local measurement closure; the solver calls this with device pixels.
pub fn measure_node(mut contexts map[u64]MeasureContext, id LayoutId, known KnownSize, available SpaceSize, final_layout bool, scale f32, mut window Window, mut app App) Size {
	if u64(id) !in contexts { return Size{} }
	logical_known := KnownSize{
		width:  if width := known.width { ?f32(width / scale) } else { none }
		height: if height := known.height { ?f32(height / scale) } else { none }
	}
	logical_available := SpaceSize{ width: scaled_available(available.width, 1 / scale), height: scaled_available(available.height, 1 / scale) }
	measured := contexts[u64(id)].measure(logical_known, logical_available, final_layout, mut window, mut app)
	return snap_measured_size_to_device_pixels(measured, scale)
}

pub fn (mut engine TaffyLayoutEngine) compute_layout(id LayoutId, available SpaceSize, mut window Window, mut app App) ! {
	if parent := engine.tree.nodes[u64(id)].parent {
		if u64(parent) !in engine.cache.nodes || engine.cache.nodes[u64(parent)].frame != engine.cache.frame {
			engine.tree.remove_child(parent, id)
		}
	}
	if u64(id) in engine.computed_layouts {
		engine.layout_bounds_scratch_space << id
		for engine.layout_bounds_scratch_space.len > 0 {
			current := engine.layout_bounds_scratch_space.pop()
			engine.absolute_layout_bounds.delete(u64(current))
			engine.absolute_outer_origins.delete(u64(current))
			engine.layout_bounds_scratch_space << engine.tree.nodes[u64(current)].children
		}
	}
	engine.computed_layouts[u64(id)] = true
	scale := window.scale_factor
	device_available := SpaceSize{ width: scaled_available(available.width, scale), height: scaled_available(available.height, scale) }
	engine.solver.solve(mut engine.tree, id, device_available, scale, mut engine.contexts, mut window, mut app)!
}

pub fn (mut engine TaffyLayoutEngine) layout_bounds(id LayoutId, scale f32) Bounds {
	if bounds := engine.absolute_layout_bounds[u64(id)] { return bounds }
	location := engine.tree.nodes[u64(id)].layout.origin
	size := engine.tree.nodes[u64(id)].layout.size
	mut origin := location
	if parent := engine.tree.nodes[u64(id)].parent {
		engine.layout_bounds(parent, scale)
		parent_origin := engine.absolute_outer_origins[u64(parent)]
		origin = Point{ x: parent_origin.x + location.x, y: parent_origin.y + location.y }
	}
	engine.absolute_outer_origins[u64(id)] = origin
	near := Point{ x: round_half_toward_zero(origin.x), y: round_half_toward_zero(origin.y) }
	far := Point{ x: round_half_toward_zero(origin.x + size.width), y: round_half_toward_zero(origin.y + size.height) }
	bounds := Bounds{ origin: Point{near.x / scale, near.y / scale}, size: Size{(far.x - near.x) / scale, (far.y - near.y) / scale} }
	engine.absolute_layout_bounds[u64(id)] = bounds
	return bounds
}

pub fn (mut cache LayoutCache) evict_unrequested(mut tree Tree, mut contexts map[u64]MeasureContext) {
	for cache.free_nodes.len > 0 {
		id := cache.free_nodes.pop()
		cache.nodes.delete(u64(id))
		tree.remove(id)
	}
	scopes := cache.scopes.keys()
	for scope_id in scopes {
		requested := cache.scopes[scope_id].requested
		cache.scopes[scope_id].requested = 0
		cache.free_nodes << cache.scopes[scope_id].nodes[requested..]
		cache.scopes[scope_id].nodes.trim(requested)
		if requested == 0 { cache.scopes.delete(scope_id) }
	}
	empty := []LayoutId{}
	for id in cache.free_nodes {
		contexts.delete(u64(id))
		if tree.nodes[u64(id)].children.len > 0 { tree.set_children(id, &empty) }
	}
	for id in cache.free_nodes {
		assert tree.nodes[u64(id)].parent == none
	}
	cache.frame++
}
