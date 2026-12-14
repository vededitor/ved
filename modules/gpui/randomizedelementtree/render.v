// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

struct RenderJob {
	node   int
	parent int
	body   bool
}

fn pixel(value f32) Length { return Length{ value: value } }

fn sized(value f32, rem bool) Length {
	return if rem { Length{ unit: .rems, value: value / 16 } } else { pixel(value) }
}

fn apply_text_style(mut spec RenderSpec, text &TextStyle) {
	spec.text_style = TextRefinement{
		enabled:     true
		color:       text.color
		font_size:   Length{
			unit:  if text.size_in_rems {
				.rems
			} else {
				.pixels
			}
			value: text.font_size
		}
		line_height: Length{
			unit:  if text.line_height_relative {
				.relative
			} else {
				.rems
			}
			value: text.line_height
		}
		white_space: text.white_space
		overflow:    text.text_overflow
		ellipsis:    '...'
		line_clamp:  text.line_clamp
		align:       text.text_align
	}
}

fn plan_add(mut plan RenderPlan, spec RenderSpec) int {
	index := plan.elements.len
	plan.elements << spec
	return index
}

// Rendering reads the snapshot while independently assembling its output.
// Copy the style's scalar records without moving a field out of that snapshot.
fn render_style_copy(style &ElementStyle) ElementStyle {
	return ElementStyle{
		background: style.background
		border_color: style.border_color
		opacity: style.opacity
		border_width: style.border_width
		corner_radius: style.corner_radius
		width: style.width
		height: style.height
		padding: style.padding
		gap: style.gap
		clipped: style.clipped
		visible: style.visible
		vertical: style.vertical
		wrap: style.wrap
		label: style.label
		rich: style.rich
	}
}

pub fn tree_render(tree &Tree) RenderPlan {
	snapshot := tree_snapshot(tree)
	registries := Registries{ values: [clone_registry(&tree.registry)] }
	mut counters := WorkCounters{}
	record_root_render(mut counters)
	mut plan := RenderPlan{}
	root := render_style_copy(&snapshot.root)
	mut root_spec := RenderSpec{
		layout:        LayoutSpec{ display: .flex, padding: pixel(root.padding), width: pixel(root.width), height: pixel(root.height), max_width_full: true, max_height_full: true }
		background:    root.background
		border_width:  root.border_width
		border_color:  root.border_color
		corner_radius: root.corner_radius
		opacity:       root.opacity
		clipped:       root.clipped
		visible:       root.visible
		group:         if snapshot.render_options.hover_styles {
			'randomized-tree-root'
		} else {
			''
		}
	}
	apply_text_style(mut root_spec, &root.rich.text)
	root_index := plan_add(mut plan, root_spec)
	scope_name := match snapshot.render_options.root_scope {
		1 { 'randomized-root-scope-a' }
		2 { 'randomized-root-scope-b' }
		else { '' }
	}
	content := plan_add(mut plan, RenderSpec{ parent: root_index, namespace: scope_name, keyed: snapshot.render_options.root_scope != 0, layout: LayoutSpec{ display: .flex, vertical: root.vertical, wrap: root.wrap, gap: pixel(root.gap) } })
	for id in snapshot.roots {
		if n := find_node(&snapshot, id) {
			render_node(&snapshot, n, content, &registries, &tree.data, &tree.host, mut counters, mut plan, false)
		}
	}
	return plan
}

pub fn entity_render(entity &ElementEntity) RenderPlan {
	core := entity.core.get()
	snapshot := data_snapshot(&core.data)
	registries := upgrade_registry(&core.registry)
	mut counters := WorkCounters{}
	record_entity_render(mut counters, core.element_id)
	mut plan := RenderPlan{}
	if n := find_node(&snapshot, core.element_id) {
		render_node(&snapshot, n, -1, &registries, &core.data, &core.host, mut counters, mut plan, true)
	} else {
		plan_add(mut plan, RenderSpec{})
	}
	return plan
}

// Iterative expansion replaces the source's optional stacksafe recursion, retaining depth-first order.
fn render_node(snapshot &Snapshot, node int, parent int, registries &Registries, data &SharedData, host &Host, mut counters WorkCounters, mut plan RenderPlan, body bool) {
	mut jobs := [RenderJob{ node: node, parent: parent, body: body }]
	for jobs.len > 0 {
		job := jobs.pop()
		if !job.body && snapshot.nodes[job.node].is_entity && registries.values.len > 0 {
			entities := registry_get(&registries.values[0], snapshot.nodes[job.node].id)
			if entities.values.len > 0 {
				entity := clone_entity(&entities.values[0])
				core := entity.core.get()
				native_index := plan.natives.len
				entity_index := plan.entities.len
				plan.natives << clone_native(&core.native)
				plan.entities << clone_entity(&entity)
				mut spec := RenderSpec{ kind: .entity, parent: job.parent, node_id: snapshot.nodes[job.node].id, native_index: native_index, entity_index: entity_index, cached: snapshot.render_options.cached_views }
				if snapshot.render_options.cached_views {
					spec.layout.width = pixel(snapshot.nodes[job.node].style.width)
					spec.layout.height = pixel(snapshot.nodes[job.node].style.height)
					spec.layout.flex_shrink = 0
				}
				plan_add(mut plan, spec)
				continue
			}
		}
		body_index := render_node_body(snapshot, job.node, job.parent, data, host, mut counters, mut plan)
		for child := snapshot.nodes[job.node].children.len - 1; child >= 0; child-- {
			if child_node := find_node(snapshot, snapshot.nodes[job.node].children[child]) {
				jobs << RenderJob{ node: child_node, parent: body_index, body: registries.values.len == 0 }
			}
		}
	}
}

fn render_node_body(snapshot &Snapshot, node_index int, parent int, data &SharedData, host &Host, mut counters WorkCounters, mut plan RenderPlan) int {
	node := node_clone(&snapshot.nodes[node_index])
	record_element_render(mut counters, features_handler_count(&node.features))
	style := render_style_copy(&node.style)
	rich := style.rich
	options := snapshot.render_options
	keyed := node_is_keyed(&node)
	mut actual_parent := parent
	if rem_size := rich.rem_size_override {
		actual_parent = plan_add(mut plan, RenderSpec{ kind: .rem_scope, parent: parent, rem_size: rem_size })
	}
	mut base := RenderSpec{
		parent:              actual_parent
		node_id:             node.id
		keyed:               keyed
		namespace:           if keyed {
			'randomized-element'
		} else {
			''
		}
		element_id:          if keyed { node.id | (options.id_generation << 32) } else { 0 }
		background:          style.background
		border_width:        style.border_width
		border_color:        style.border_color
		corner_radius:       style.corner_radius
		opacity:             style.opacity
		clipped:             style.clipped
		visible:             style.visible
		hover_enabled:       options.hover_styles
		hover_background:    style.border_color
		hover_border:        style.border_width + 1
		group_hover_opacity: 0.65
		hover_group:         if options.hover_styles {
			'randomized-tree-root'
		} else {
			''
		}
		shadow:              node.id % 2 == 0
		shadow_offset:       Point{-style.gap, style.gap}
		shadow_blur:         style.corner_radius
		shadow_color:        style.border_color
		action_handler:      node.features.action_handler
		key_context:         node.features.key_context
		tab_index:           int(node.id % 5)
		tab_stop:            node.id % 7 != 0
		tab_group:           node.id % 5 == 0
		click_handler:       keyed && node.features.click_handler
		cursor_pointer:      keyed && node.features.click_handler
	}
	base.layout.display = if rich.display_none {
		.none
	} else if rich.grid != none {
		.grid
	} else {
		.flex
	}
	if !rich.display_none { base.layout.grid = rich.grid }
	base.layout.grid_span = rich.grid_span
	if inset := rich.absolute_inset {
		base.layout.absolute = true
		base.layout.top = sized(inset.x, rich.rem_sized)
		base.layout.left = sized(inset.y, rich.rem_sized)
	}
	base.layout.flex_grow = rich.flex_grow
	base.layout.flex_shrink = rich.flex_shrink
	if basis := rich.flex_basis { base.layout.flex_basis = sized(basis, rich.rem_sized) }
	base.layout.scrollbar_width = rich.scrollbar_width
	base.layout.align_items = rich.align_items
	base.layout.align_self = rich.align_self
	base.layout.align_content = rich.align_content
	base.layout.justify_content = rich.justify_content
	base.layout.aspect_ratio = rich.aspect_ratio
	if value := rich.min_width { base.layout.min_width = sized(value, rich.rem_sized) }
	if value := rich.max_width { base.layout.max_width = sized(value, rich.rem_sized) }
	if value := rich.min_height { base.layout.min_height = sized(value, rich.rem_sized) }
	if value := rich.max_height { base.layout.max_height = sized(value, rich.rem_sized) }
	if rich.margin > 0 { base.layout.margin = sized(rich.margin, rich.rem_sized) }
	base.layout.gap = sized(style.gap, rich.rem_sized)
	base.layout.padding = sized(style.padding, rich.rem_sized)
	if !rich.auto_width { base.layout.width = sized(style.width, rich.rem_sized) }
	if !rich.auto_height { base.layout.height = sized(style.height, rich.rem_sized) }
	base.layout.vertical = style.vertical
	base.layout.wrap = style.wrap
	if rich.text_override { apply_text_style(mut base, &rich.text) }
	if keyed && node.id % 3 == 0 { attach_scroll(mut base, mut plan, data, host, node.id) }
	index := plan_add(mut plan, base)
	if node.features.animated {
		plan_add(mut plan, RenderSpec{ kind: .spinner, parent: index, namespace: 'randomized-spinner', element_id: node.id, keyed: true, background: style.border_color, layout: LayoutSpec{ width: pixel(10), height: pixel(10), flex_shrink: 0, rounded_full: true }, animation_duration_ms: 800, animation_repeat: true })
	}
	if node.id % 4 == 1 || style.label != 0 {
		plan.elements[index].underline = true
		render_rich_text(mut plan, index, node.id, labels[style.label % labels.len], &rich.text, options.id_generation)
	}
	match rich.measured.kind {
		.none {}
		.keyed_leaf, .unkeyed_leaf {
			plan_add(mut plan, RenderSpec{ kind: .measured_leaf, parent: index, measured: rich.measured })
		}
		.uniform_list { render_uniform_list(mut plan, index, node.id, options, &rich, data, host) }
		.list { render_list(mut plan, index, &rich, data, host, node.id) }
	}
	if popup := rich.popup {
		plan_add(mut plan, RenderSpec{ kind: .deferred_popup, parent: index, popup_priority: popup.priority, popup_position: Point{popup.offset_x, popup.offset_y}, popup_snap: true, layout: LayoutSpec{ width: pixel(popup.width), height: pixel(popup.height) }, background: popup.color, text: labels[popup.label % labels.len].clone() })
	}
	plan_add(mut plan, RenderSpec{ kind: .canvas, parent: index, layout: LayoutSpec{ absolute: true, size_full: true }, paths: options.paths, path_color: style.border_color, path_width: style.border_width, path_bend: style.corner_radius })
	return index
}

fn scroll_handle(data &SharedData, host &Host, id u64) Native {
	core := data.core.get()
	lock core.state {
		if id !in core.state.scroll_handles {
			core.state.scroll_handles[id] = CacheEntry{ owner: host_create(host, .scroll, id, 0) }
		}
		cache := core.state.scroll_handles[id].clone()
		return clone_native(&cache.owner)
	}
}

fn uniform_list_handle(data &SharedData, host &Host, id u64, rich &RichLayout) Native {
	core := data.core.get()
	lock core.state {
		if id !in core.state.uniform_handles {
			handle := host_create(host, .uniform_list, id, 0)
			host_call(host, HostRequest{ op: .set_scroll_offset, resource: handle.id, offset: Point{0, -rich.measured.scroll_offset} })
			core.state.uniform_handles[id] = CacheEntry{ owner: clone_native(&handle), version: rich.list_version }
		}
		mut cache := core.state.uniform_handles[id].clone()
		if cache.version != rich.list_version {
			host_call(host, HostRequest{ op: .set_scroll_offset, resource: cache.owner.id, offset: Point{0, -rich.measured.scroll_offset} })
			cache.version = rich.list_version
			core.state.uniform_handles[id] = cache.clone()
		}
		return clone_native(&cache.owner)
	}
}

fn list_handle(data &SharedData, host &Host, id u64, rich &RichLayout) Native {
	core := data.core.get()
	lock core.state {
		if id !in core.state.list_states {
			handle := host_create(host, .list, id, rich.measured.item_count)
			list_scroll(host, &handle, rich.measured.item_count, rich.measured.scroll_index)
			core.state.list_states[id] = CacheEntry{ owner: clone_native(&handle), version: rich.list_version }
		}
		mut cache := core.state.list_states[id].clone()
		if cache.version != rich.list_version {
			host_call(host, HostRequest{ op: .reset_list, resource: cache.owner.id, count: rich.measured.item_count })
			list_scroll(host, &cache.owner, rich.measured.item_count, rich.measured.scroll_index)
			cache.version = rich.list_version
			core.state.list_states[id] = cache.clone()
		}
		return clone_native(&cache.owner)
	}
}

fn list_scroll(host &Host, native &Native, count int, index int) {
	if index > 0 && count > 0 {
		host_call(host, HostRequest{ op: .scroll_list, resource: native.id, index: imin(index, count - 1), offset: Point{} })
	}
}

fn render_rich_text(mut plan RenderPlan, parent int, node_id u64, label string, text_style &TextStyle, generation u64) {
	mut spec := RenderSpec{ kind: .text, parent: parent, text: label.clone(), text_kind: text_style.kind }
	if text_style.kind != .plain {
		highlights := styled_highlights(&label, text_style)
		spec.highlights = highlights.values.clone()
	}
	if text_style.kind == .interactive {
		spec.namespace = 'randomized-interactive-text'
		spec.element_id = node_id | (generation << 32)
		spec.keyed = true
		spec.interactive_hover = true
	}
	plan_add(mut plan, spec)
}

fn styled_highlights(label &string, style &TextStyle) HighlightList {
	if label.len == 0 { return HighlightList{} }
	first := (*label)[0]
	end := if first < 0x80 {
		1
	} else if first < 0xe0 {
		2
	} else if first < 0xf0 {
		3
	} else {
		4
	}
	return HighlightList{ values: [Highlight{ start: 0, end: end, color: style.highlight_color, background: style.highlight_bg, underline_color: style.highlight_color, underline_thickness: 1, wavy: false, strike_color: style.color, strike_thickness: 1 }] }
}

pub fn spinner_opacity(delta f32) f32 { return 0.25 + 0.75 * delta }

pub fn action_handler(_ Action) {}

pub fn click_handler() {}

pub fn interactive_hover_handler() {}

pub fn canvas_prepaint() {}

pub fn uniform_list_rows(spec &RenderSpec, range IntRange) RenderPlan {
	mut plan := RenderPlan{}
	for _ in range.start .. range.end { plan_add(mut plan, list_row(spec)) }
	return plan
}

pub fn list_row(spec &RenderSpec) RenderSpec {
	return RenderSpec{ layout: LayoutSpec{ width: pixel(spec.measured.item_width), height: pixel(spec.measured.item_height) }, background: spec.measured.color }
}

pub fn canvas_paths(spec &RenderSpec, bounds Rect) PathList {
	mut paths := []PathGeometry{}
	if !spec.paths { return PathList{} }
	for i in 0 .. 6 {
		origin := Point{bounds.origin.x + f32(i) * 3 - 8, bounds.origin.y - 4}
		paths << PathGeometry{ stroke: i % 2 != 0, stroke_width: spec.path_width + 0.5, origin: origin, curve_end: Point{origin.x + bounds.size.width, origin.y + bounds.size.height}, control: Point{origin.x + spec.path_bend, origin.y - spec.path_bend}, line_end: Point{origin.x - spec.path_bend, origin.y + bounds.size.height}, closed: true }
	}
	return PathList{ values: paths }
}

pub fn canvas_paint(spec &RenderSpec, bounds Rect, host &Host) {
	paths := canvas_paths(spec, bounds)
	for path in paths.values {
		host_call(host, HostRequest{ op: .paint_path, bounds: bounds, color: spec.path_color, path: path })
	}
}

fn attach_scroll(mut base RenderSpec, mut plan RenderPlan, data &SharedData, host &Host, id u64) {
	native := scroll_handle(data, host, id)
	base.scroll = true
	base.native_index = plan.natives.len
	plan.natives << clone_native(&native)
}

fn render_uniform_list(mut plan RenderPlan, parent int, id u64, options RenderOptions, rich &RichLayout, data &SharedData, host &Host) {
	native := uniform_list_handle(data, host, id, rich)
	native_index := plan.natives.len
	plan.natives << clone_native(&native)
	mut spec := RenderSpec{ kind: .uniform_list, parent: parent, node_id: id, namespace: 'randomized-uniform-list', element_id: id | (options.id_generation << 32), keyed: true, measured: rich.measured, native_index: native_index, list_infer: true, list_version: rich.list_version }
	if rich.measured.scroll_offset > 0 { spec.list_max_height = f32(32) }
	plan_add(mut plan, spec)
}

fn render_list(mut plan RenderPlan, parent int, rich &RichLayout, data &SharedData, host &Host, id u64) {
	native := list_handle(data, host, id, rich)
	native_index := plan.natives.len
	plan.natives << clone_native(&native)
	mut spec := RenderSpec{ kind: .list, parent: parent, measured: rich.measured, native_index: native_index, list_infer: true, list_version: rich.list_version }
	if rich.measured.scroll_index > 0 { spec.list_max_height = f32(32) }
	plan_add(mut plan, spec)
}
