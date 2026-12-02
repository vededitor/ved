// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

fn (i &Interactivity) paint_hover_group_handler(window &Window, app &App) (?u64, bool) {
	if i.group_hover_style.len > 0 {
		if id := group_get(&i.group_hover_style[0].group, app) { return id, window.hooks.is_hovered(&window.owner, id, false) }
	}
	return none, false
}
fn (i &Interactivity) paint_scroll_listener() []ScrollHandle { return i.scroll_offset.clone() }
fn (i &Interactivity) paint_keyboard_listeners(mut window Window) {
	if context := i.key_context { window.hooks.set_key_context(&window.owner, &context) }
}
pub fn (i &Interactivity) paint_debug_info(hitbox Hitbox, style &Style, mut window Window, app &App) DebugInfo {
	if !window.debug_enabled || !(style.debug || style.debug_below || app.debug_below) || !hitbox.is_hovered(window) { return DebugInfo{} }
	if id := i.element_id {
		if bounds := window.hooks.debug_text(&window.owner, &id, hitbox.bounds.origin, 10) {
			if location := i.source_location {
				if bounds.contains(window.mouse_position) && window.secondary_modifier {
					window.hooks.debug_underline(&window.owner, Bounds{ origin: hitbox.bounds.origin.add(Point{ y: 8 }), size: Size{ width: bounds.size.width, height: 1 } })
					return DebugInfo{ bounds: bounds, source: location.clone() }
				}
			}
		}
	}
	return DebugInfo{}
}
fn (mut i Interactivity) paint_mouse_listeners(state &[]ElementState, hitbox Hitbox, style &Style, mut window Window, mut app App) {
	group_hover, was_hovered := i.paint_hover_group_handler(window, app)
	mut group_active := ?u64(none)
	if i.group_active_style.len > 0 { group_active = group_get(&i.group_active_style[0].group, app) }
	mut focused := false
	if i.tracked_focus_handle.len > 0 { focused = window.hooks.focus_state(&window.owner, &i.tracked_focus_handle[0], false) }
	debug := i.paint_debug_info(hitbox, style, mut window, app)
	if state.len > 0 && i.hover_listener.len > 0 {
		snapshot := state[0].snapshot()
		if snapshot.pending_mouse_down == none {
			value := app.active_drag.len == 0 && i.hover_mode.is_hovered(hitbox, window)
			if value != snapshot.hover_listener_state {
				window.hooks.defer_hover(&window.owner, DeferredHover{ state: state[0].clone(), listener: i.hover_listener[0].clone(), value: value })
			}
		}
	}
	binding := PaintedBindings{
		hitbox: hitbox
		state: state.clone()
		focus: i.tracked_focus_handle.clone()
		listeners: i.listeners.clone()
		click_listeners: i.click_listeners.clone()
		aux_click_listeners: i.aux_click_listeners.clone()
		can_drop_predicate: i.can_drop_predicate.clone()
		hover_listener: i.hover_listener.clone()
		hover_mode: i.hover_mode
		tooltip_builder: i.tooltip_builder.clone()
		tooltip_id: i.tooltip_id
		tooltip_show_delay: i.tooltip_show_delay or { default_tooltip_show_delay_ms }
		scroll: i.paint_scroll_listener()
		style_overflow_x: style.overflow_x
		style_overflow_y: style.overflow_y
		allow_concurrent_scroll: style.allow_concurrent_scroll
		restrict_scroll_to_axis: style.restrict_scroll_to_axis
		current_view: window.current_view
		focused: focused
		stateful_click: i.click_listeners.len > 0 || i.aux_click_listeners.len > 0 || i.drag_listener.len > 0
		group_hover_hitbox: group_hover
		group_active_hitbox: group_active
		hover_style: i.hover_style.len > 0
		group_hover_style: i.group_hover_style.len > 0
		group_was_hovered: was_hovered
		has_mouse_cursor: i.base_style.mouse_cursor != none
		drag_style: app.active_drag.len > 0 && i.drag_over_styles.len > 0
		drag_cursor: i.base_style.mouse_cursor
		drag_listener: i.drag_listener.clone()
		debug_source: debug.source
		debug_bounds: debug.bounds
		debug_was_hovered: hitbox.is_hovered(window)
		secondary_held: window.secondary_modifier
	}
	window.bindings << binding
	// Registration transfers captured callback environments to the frame.
	i.listeners.clear()
	i.click_listeners.clear()
	i.aux_click_listeners.clear()
	i.can_drop_predicate.clear()
	i.hover_listener.clear()
	i.tooltip_builder.clear()
	i.drag_listener.clear()
}
pub fn (mut i Interactivity) paint(state &[]ElementState, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) (Style, bool) {
	i.hovered = if box := hitbox { ?bool(box.is_hovered(window)) } else { none }
	style := i.compute_style_internal(state, hitbox, mut window, mut app)
	group_hover, was_hovered := i.paint_hover_group_handler(window, app)
	if style.visibility == .hidden {
		if group_hover != none {
			window.bindings << PaintedBindings{ group_hover_hitbox: group_hover, group_was_hovered: was_hovered, current_view: window.current_view }
		}
		return style, false
	}
	tab_group := if i.tab_group { i.tab_index } else { none }
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .opacity, opacity: style.opacity })
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .style_paint, bounds: bounds, native: style.native.clone() })
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .text_style, native: style.native.clone() })
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .content_mask, bounds: bounds, mask: window.hooks.overflow_mask(&window.owner, &style, bounds), native: style.native.clone() })
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .tab_group, tab_group: tab_group })
	// A container's own tab stop belongs inside its tab group.
	if i.tracked_focus_handle.len > 0 { window.hooks.tab_stop(&window.owner, &i.tracked_focus_handle[0]) }
	if box := hitbox {
		if app.active_drag.len > 0 {
			if cursor := app.active_drag[0].cursor_style { window.hooks.set_cursor(&window.owner, cursor, box.id, true) }
		} else if cursor := style.mouse_cursor { window.hooks.set_cursor(&window.owner, cursor, box.id, false) }
		if group := i.group { group_push(group.clone(), box.id, mut app) }
		if area := i.window_control { window.hooks.window_control(&window.owner, area, box) }
		i.paint_mouse_listeners(state, box, &style, mut window, mut app)
	} else {
		// Keyboard listeners do not require a hitbox.
		window.bindings << PaintedBindings{ listeners: i.listeners.clone(), current_view: window.current_view }
		i.listeners.clear()
	}
	i.paint_keyboard_listeners(mut window)
	if window.a11y_active {
		if id := i.element_id {
			for index in 0 .. i.a11y_action_listeners.len {
				window.hooks.register_a11y(&window.owner, &id, i.a11y_action_listeners[index].clone())
			}
			i.a11y_action_listeners.clear()
		}
	}
	return style, true
}
pub fn (i &Interactivity) finish_paint(inspector_id &string, hitbox ?Hitbox, mut window Window, mut app App) {
	if box := hitbox {
		if window.debug_enabled { window.hooks.inspector_hitbox(&window.owner, box, inspector_id) }
		if group := i.group { group_pop(&group, mut app) }
	}
	window.hooks.end_scope(&window.owner, .tab_group)
	window.hooks.end_scope(&window.owner, .content_mask)
	window.hooks.end_scope(&window.owner, .text_style)
	window.hooks.end_scope(&window.owner, .style_paint)
	window.hooks.end_scope(&window.owner, .opacity)
}
pub fn (mut d Div) paint(state &[]ElementState, inspector_id &string, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) {
	cache := d.provide_image_cache(mut window, mut app)
	window.hooks.begin_scope(&window.owner, &Scope{ kind: .image_cache, native: cache })
	defer { window.hooks.end_scope(&window.owner, .image_cache) }
	style, visible := d.interactivity_value.paint(state, bounds, hitbox, mut window, mut app)
	if !visible { return }
	defer { d.interactivity_value.finish_paint(inspector_id, hitbox, mut window, mut app) }
	if style.display == .none { return }
	for index in 0 .. d.children.len {
		child := &d.children[index]
		child.paint(&child.owner, mut window, mut app)
	}
}
