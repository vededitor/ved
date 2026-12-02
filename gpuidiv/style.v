// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

pub fn (mut style Style) refine(refinement &StyleRefinement) {
	for index in 0 .. refinement.native.len { style.native << refinement.native[index].clone() }
	if value := refinement.display { style.display = value }
	if value := refinement.visibility { style.visibility = value }
	if value := refinement.overflow_x { style.overflow_x = value }
	if value := refinement.overflow_y { style.overflow_y = value }
	if value := refinement.padding { style.padding = value }
	if value := refinement.opacity { style.opacity = value }
	if value := refinement.mouse_cursor { style.mouse_cursor = value }
	if value := refinement.allow_concurrent_scroll { style.allow_concurrent_scroll = value }
	if value := refinement.restrict_scroll_to_axis { style.restrict_scroll_to_axis = value }
	if value := refinement.debug { style.debug = value }
	if value := refinement.debug_below { style.debug_below = value }
}

pub fn (i &Interactivity) compute_style(state &[]ElementState, hitbox ?Hitbox, mut window Window, mut app App) Style {
	return i.compute_style_internal(state, hitbox, mut window, mut app)
}
fn (i &Interactivity) compute_style_internal(state &[]ElementState, hitbox ?Hitbox, mut window Window, mut app App) Style {
	mut style := Style{}
	style.refine(&i.base_style)
	if i.tracked_focus_handle.len > 0 {
		handle := &i.tracked_focus_handle[0]
		if i.in_focus_style.len > 0 && window.hooks.focus_state(&window.owner, handle, true) { style.refine(&i.in_focus_style[0]) }
		if window.hooks.focus_state(&window.owner, handle, false) {
			if i.focus_style.len > 0 { style.refine(&i.focus_style[0]) }
			if i.focus_visible_style.len > 0 && window.last_input_keyboard { style.refine(&i.focus_visible_style[0]) }
		}
	}
	snapshot := if state.len > 0 { state[0].snapshot() } else { StateSnapshot{} }
	if app.active_drag.len == 0 {
		if i.group_hover_style.len > 0 {
			group := &i.group_hover_style[0]
			mut hovered := snapshot.hover.group
			if group_hitbox := group_get(&group.group, app) { hovered = window.hooks.is_hovered(&window.owner, group_hitbox, false) }
			if hovered && !window.last_input_touch { style.refine(&group.style) }
		}
		if i.hover_style.len > 0 {
			mut hovered := snapshot.hover.element
			if box := hitbox { hovered = box.is_hovered(window) }
			if hovered && !window.last_input_touch { style.refine(&i.hover_style[0]) }
		}
	}
	if box := hitbox {
		if app.active_drag.len > 0 {
			// Take the drag while calling predicates, as in Rust, so callbacks
			// do not overlap an immutable borrow of App's active_drag slot.
			drag := app.active_drag.pop()
			mut allowed := true
			if i.can_drop_predicate.len > 0 {
				predicate := &i.can_drop_predicate[0]
				allowed = predicate.call(&predicate.owner, &drag.value, mut window, mut app)
			}
			if allowed {
				for index in 0 .. i.group_drag_over_styles.len {
					entry := &i.group_drag_over_styles[index]
					if id := group_get(&entry.group.group, app) {
						if entry.type_id == drag.type_id && window.hooks.is_hovered(&window.owner, id, false) { style.refine(&entry.group.style) }
					}
				}
				for index in 0 .. i.drag_over_styles.len {
					entry := &i.drag_over_styles[index]
					if entry.type_id == drag.type_id && box.is_hovered(window) {
						refinement := entry.builder.call(&entry.builder.owner, &drag.value, mut window, mut app)
						style.refine(&refinement)
					}
				}
			}
			style.mouse_cursor = drag.cursor_style
			app.active_drag.clear()
			app.active_drag << drag
		}
	}
	if snapshot.clicked.group && i.group_active_style.len > 0 { style.refine(&i.group_active_style[0].style) }
	if snapshot.clicked.element && i.active_style.len > 0 { style.refine(&i.active_style[0]) }
	return style
}
pub fn (i &Interactivity) should_insert_hitbox(style &Style, window &Window) bool {
	if i.hitbox_behavior != .normal || i.window_control != none || style.mouse_cursor != none ||
		i.group != none || i.scroll_offset.len > 0 || i.tracked_focus_handle.len > 0 ||
		i.hover_style.len > 0 || i.group_hover_style.len > 0 || i.hover_listener.len > 0 ||
		i.click_listeners.len > 0 || i.aux_click_listeners.len > 0 || i.drag_listener.len > 0 ||
		i.drag_over_styles.len > 0 || i.tooltip_builder.len > 0 || window.inspector_picking { return true }
	for index in 0 .. i.listeners.len {
		if i.listeners[index].kind in [.mouse_down, .mouse_up, .mouse_pressure, .mouse_move, .mouse_exit, .file_drop_exit, .scroll, .pinch, .back_gesture, .drop] { return true }
	}
	return false
}
pub fn (i &Interactivity) write_a11y_info(mut node A11yNode) {
	if value := i.aria.author_id { node.properties.author_id = value.clone() }
	if value := i.aria.label { node.properties.label = value.clone() }
	if value := i.aria.description { node.properties.description = value.clone() }
	if value := i.aria.keyshortcuts { node.properties.keyshortcuts = value.clone() }
	if value := i.aria.value { node.properties.value = value.clone() }
	if value := i.aria.placeholder { node.properties.placeholder = value.clone() }
	if value := i.aria.selected { node.properties.selected = value }
	if value := i.aria.expanded { node.properties.expanded = value }
	if value := i.aria.toggled { node.properties.toggled = value }
	if value := i.aria.numeric_value { node.properties.numeric_value = value }
	if value := i.aria.min_numeric_value { node.properties.min_numeric_value = value }
	if value := i.aria.max_numeric_value { node.properties.max_numeric_value = value }
	if value := i.aria.numeric_value_step { node.properties.numeric_value_step = value }
	if value := i.aria.orientation { node.properties.orientation = value }
	if value := i.aria.level { node.properties.level = value }
	if value := i.aria.position_in_set { node.properties.position_in_set = value }
	if value := i.aria.size_of_set { node.properties.size_of_set = value }
	if value := i.aria.row_index { node.properties.row_index = value }
	if value := i.aria.column_index { node.properties.column_index = value }
	if value := i.aria.row_count { node.properties.row_count = value }
	if value := i.aria.column_count { node.properties.column_count = value }
	if i.click_listeners.len > 0 && A11yAction.click !in node.actions { node.actions << .click }
	if (i.tracked_focus_handle.len > 0 || i.focusable) && A11yAction.focus !in node.actions { node.actions << .focus }
	for index in 0 .. i.a11y_action_listeners.len {
		action := i.a11y_action_listeners[index].a11y_action
		if action !in node.actions { node.actions << action }
	}
}
