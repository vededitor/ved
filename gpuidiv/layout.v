// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

pub fn (mut i Interactivity) request_layout(state &[]ElementState, inspector_id &string, mut window Window, mut app App) Style {
	if window.debug_enabled && inspector_id.len > 0 {
		info := DivInspectorState{ base_style: i.base_style.clone() }
		override := window.hooks.inspector(&window.owner, inspector_id, &info, true)
		if override.len > 0 { i.base_style = override[0].clone() }
	}
	if state.len > 0 {
		core := state[0].core.get()
		if app.active_drag.len > 0 {
			lock core.state {
				core.state.pending_mouse_down = none
				core.state.clicked = ElementClickedState{}
			}
		}
		if i.focusable && i.tracked_focus_handle.len == 0 {
			mut handles := []FocusHandle{}
			rlock core.state { handles = core.state.focus.clone() }
			if handles.len == 0 {
				handle := FocusHandle{ owner: window.hooks.new_focus(&window.owner) }
				lock core.state { core.state.focus = [handle] }
				rlock core.state { handles = core.state.focus.clone() }
			}
			handles[0].tab_stop = i.tab_stop
			handles[0].tab_index = i.tab_index
			i.tracked_focus_handle = handles
		}
	}
	if i.tracked_scroll_handle.len > 0 {
		i.scroll_offset = [i.tracked_scroll_handle[0].clone()]
	} else if (i.base_style.overflow_x == Overflow.scroll || i.base_style.overflow_y == Overflow.scroll) && state.len > 0 {
		core := state[0].core.get()
		lock core.state {
			if core.state.scroll.len == 0 { core.state.scroll = [new_scroll_handle()] }
			i.scroll_offset = core.state.scroll.clone()
		}
	}
	return i.compute_style_internal(state, none, mut window, mut app)
}
pub fn (mut d Div) request_layout(state &[]ElementState, inspector_id &string, mut window Window, mut app App) (u64, DivFrameState) {
	cache := d.provide_image_cache(mut window, mut app)
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .image_cache, native: cache })
	defer { window.hooks.end_scope(&window.owner, .image_cache) }
	style := d.interactivity_value.request_layout(state, inspector_id, mut window, mut app)
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .text_style, native: style.native.clone() })
	defer { window.hooks.end_scope(&window.owner, .text_style) }
	mut ids := []u64{cap: d.children.len}
	for index in 0 .. d.children.len {
		child := &d.children[index]
		ids << child.layout(&child.owner, mut window, mut app)
	}
	id := window.hooks.request_layout(&window.owner, &style, &ids)
	return id, DivFrameState{ child_layout_ids: ids }
}
fn (d &Div) provide_image_cache(mut window Window, mut app App) []HostResource {
	if d.image_cache_provider.len == 0 { return []HostResource{} }
	provider := &d.image_cache_provider[0]
	return provider.call(&provider.owner, mut window, mut app)
}
pub fn (mut i Interactivity) prepaint(state &[]ElementState, inspector_id &string, bounds Bounds, content Size, mut window Window, mut app App) (Style, Point, ?Hitbox) {
	i.content_size = content
	if window.debug_enabled && inspector_id.len > 0 {
		info := DivInspectorState{ base_style: i.base_style.clone(), bounds: bounds, content_size: content }
		window.hooks.inspector(&window.owner, inspector_id, &info, false)
	}
	if i.tracked_focus_handle.len > 0 {
		handle := &i.tracked_focus_handle[0]
		window.hooks.set_focus_handle(&window.owner, handle)
		if window.a11y_active {
			focused := window.hooks.focus_state(&window.owner, handle, false)
			if id := i.element_id { window.hooks.set_focusable(&window.owner, &id, handle, focused) }
			else if focused { window.hooks.focus_without_node(&window.owner, handle) }
		}
	}
	if window.a11y_active && i.report_active_descendant_focus {
		if id := i.element_id { window.hooks.active_descendant(&window.owner, &id) }
	}
	style := i.compute_style_internal(state, none, mut window, mut app)
	if state.len > 0 {
		i.active = state[0].snapshot().clicked.element
		if i.tooltip_builder.len > 0 {
			i.tooltip_id = set_tooltip_on_window(&state[0].tooltip, mut window)
		} else {
			clear_tooltip_without_refresh(&state[0].tooltip)
		}
	}
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .text_style, native: style.native.clone() })
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .content_mask, bounds: overflow_mask(bounds, &style), native: style.native.clone() })
	mut hitbox := ?Hitbox(none)
	if i.should_insert_hitbox(&style, window) {
		hitbox = Hitbox{ id: window.hooks.insert_hitbox(&window.owner, bounds, i.hitbox_behavior), bounds: bounds }
	}
	mut offset := Point{}
	if i.scroll_offset.len > 0 {
		offset = i.scroll_offset[0].clamp_scroll_position(bounds, content, &style, window.scale_factor)
	}
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .opacity, opacity: style.opacity })
	return style, offset, hitbox
}
// Called after child prepaint, including when display:none suppresses children.
pub fn finish_prepaint(mut window Window) {
	window.hooks.end_scope(&window.owner, .opacity)
	window.hooks.end_scope(&window.owner, .content_mask)
	window.hooks.end_scope(&window.owner, .text_style)
}
fn overflow_mask(bounds Bounds, style &Style) Bounds {
	// The native content-mask adapter intersects this box on clipped axes.
	// An effectively unbounded axis preserves visible overflow.
	return Bounds{
		origin: Point{ x: if style.overflow_x == .visible { -3.0e30 } else { bounds.origin.x }, y: if style.overflow_y == .visible { -3.0e30 } else { bounds.origin.y } }
		size: Size{ width: if style.overflow_x == .visible { 6.0e30 } else { bounds.size.width }, height: if style.overflow_y == .visible { 6.0e30 } else { bounds.size.height } }
	}
}
pub fn (mut d Div) prepaint(state &[]ElementState, inspector_id &string, bounds Bounds, frame &DivFrameState, mut window Window, mut app App) ?Hitbox {
	mut child_bounds := []Bounds{cap: frame.child_layout_ids.len}
	mut child_min := Point{ x: 3.0e30, y: 3.0e30 }
	mut child_max := Point{}
	if d.interactivity_value.scroll_anchor.len > 0 { d.interactivity_value.scroll_anchor[0].record_origin(bounds, window.element_offset) }
	for id in frame.child_layout_ids {
		child := window.hooks.layout_bounds(&window.owner, id)
		child_min.x = if child.origin.x < child_min.x { child.origin.x } else { child_min.x }
		child_min.y = if child.origin.y < child_min.y { child.origin.y } else { child_min.y }
		child_max.x = if child.right() > child_max.x { child.right() } else { child_max.x }
		child_max.y = if child.bottom() > child_max.y { child.bottom() } else { child_max.y }
		child_bounds << child
	}
	content := if frame.child_layout_ids.len == 0 { bounds.size } else { Size{ width: child_max.x - child_min.x, height: child_max.y - child_min.y } }
	tracked := d.interactivity_value.tracked_scroll_handle.len > 0
	if tracked { d.interactivity_value.tracked_scroll_handle[0].set_child_bounds(child_bounds.clone()) }
	style, offset, hitbox := d.interactivity_value.prepaint(state, inspector_id, bounds, content, mut window, mut app)
	defer { finish_prepaint(mut window) }
	if style.display == .none { return hitbox }
	cache := d.provide_image_cache(mut window, mut app)
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .image_cache, native: cache })
	defer { window.hooks.end_scope(&window.owner, .image_cache) }
	old_offset := window.element_offset
	window.element_offset = old_offset.add(offset)
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .element_offset, offset: offset })
	if d.prepaint_order.len > 0 {
		order := &d.prepaint_order[0]
		indices := order.call(&order.owner, mut window, mut app)
		for index in indices {
			if index < 0 || index >= d.children.len { continue }
			child := &d.children[index]
			child.prepaint(&child.owner, mut window, mut app)
		}
	} else {
		for index in 0 .. d.children.len {
			child := &d.children[index]
			child.prepaint(&child.owner, mut window, mut app)
		}
	}
	window.hooks.end_scope(&window.owner, .element_offset)
	window.element_offset = old_offset
	if d.prepaint_listener.len > 0 {
		listener := &d.prepaint_listener[0]
		// The Rust tracked-scroll branch keeps bounds in the handle and sends
		// an empty listener vector; preserve that observable distinction.
		reported := if tracked { []Bounds{} } else { child_bounds.clone() }
		listener.call(&listener.owner, reported, mut window, mut app)
	}
	return hitbox
}
