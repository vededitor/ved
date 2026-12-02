// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

// Builders consume the previous element, exactly as Rust's by-value self.
pub fn div() Div { return Div{ interactivity_value: new_interactivity() } }
pub fn div_at(location string) Div { return Div{ interactivity_value: new_interactivity_at(location) } }
pub fn (d Div) on_mouse_down(button MouseButton, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_down(button, listener)
	return result
}
pub fn (d Div) capture_any_mouse_down(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_any_mouse_down(listener)
	return result
}
pub fn (d Div) on_any_mouse_down(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_any_mouse_down(listener)
	return result
}
pub fn (d Div) on_mouse_pressure(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_pressure(listener)
	return result
}
pub fn (d Div) capture_mouse_pressure(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_mouse_pressure(listener)
	return result
}
pub fn (d Div) on_mouse_up(button MouseButton, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_up(button, listener)
	return result
}
pub fn (d Div) capture_any_mouse_up(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_any_mouse_up(listener)
	return result
}
pub fn (d Div) on_any_mouse_up(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_any_mouse_up(listener)
	return result
}
pub fn (d Div) on_mouse_down_out(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_down_out(listener)
	return result
}
pub fn (d Div) on_mouse_up_out(button MouseButton, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_up_out(button, listener)
	return result
}
pub fn (d Div) on_mouse_move(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_move(listener)
	return result
}
pub fn (d Div) on_mouse_exit(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_mouse_exit(listener)
	return result
}
pub fn (d Div) on_file_drop_exit(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_file_drop_exit(listener)
	return result
}
pub fn (d Div) on_drag_move(type_id u64, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_drag_move(type_id, listener)
	return result
}
pub fn (d Div) on_scroll(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_scroll(listener)
	return result
}
pub fn (d Div) on_pinch(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_pinch(listener)
	return result
}
pub fn (d Div) on_back_gesture(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_back_gesture(listener)
	return result
}
pub fn (d Div) capture_pinch(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_pinch(listener)
	return result
}
pub fn (d Div) capture_action(type_id u64, listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_action(type_id, listener)
	return result
}
pub fn (d Div) on_action(type_id u64, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_action(type_id, listener)
	return result
}
pub fn (d Div) on_key_down(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_key_down(listener)
	return result
}
pub fn (d Div) capture_key_down(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_key_down(listener)
	return result
}
pub fn (d Div) on_key_up(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_key_up(listener)
	return result
}
pub fn (d Div) capture_key_up(listener Listener) Div {
	mut result := d
	result.interactivity_value.capture_key_up(listener)
	return result
}
pub fn (d Div) on_modifiers_changed(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_modifiers_changed(listener)
	return result
}
pub fn (d Div) on_drop(type_id u64, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_drop(type_id, listener)
	return result
}
pub fn (d Div) on_scroll_wheel(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_scroll(listener)
	return result
}
pub fn (d Div) on_boxed_action(type_id u64, action &HostResource, listener Listener) Div {
	mut result := d
	result.interactivity_value.on_boxed_action(type_id, action, listener)
	return result
}
pub fn (d Div) can_drop(predicate Predicate) Div {
	mut result := d
	result.interactivity_value.can_drop(predicate)
	return result
}
pub fn (d Div) on_click(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_click(listener)
	return result
}
pub fn (d Div) on_aux_click(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_aux_click(listener)
	return result
}
pub fn (d Div) on_drag(type_id u64, value HostResource, renderer DragRenderer) Div {
	mut result := d
	result.interactivity_value.on_drag(type_id, value, renderer)
	return result
}
pub fn (d Div) external_drag_payload(type_id u64, resolver PayloadResolver) Div {
	mut result := d
	result.interactivity_value.external_drag_payload(type_id, resolver)
	return result
}
pub fn (d Div) on_hover(listener Listener) Div {
	mut result := d
	result.interactivity_value.on_hover(listener)
	return result
}
pub fn (d Div) hover_listener_mode(mode HoverListenerMode) Div {
	mut result := d
	result.interactivity_value.hover_listener_mode(mode)
	return result
}
pub fn (d Div) tooltip(builder Builder) Div {
	mut result := d
	result.interactivity_value.tooltip(builder)
	return result
}
pub fn (d Div) hoverable_tooltip(builder Builder) Div {
	mut result := d
	result.interactivity_value.hoverable_tooltip(builder)
	return result
}
pub fn (d Div) tooltip_show_delay(delay_ms i64) Div {
	mut result := d
	result.interactivity_value.set_tooltip_show_delay(delay_ms)
	return result
}
pub fn (d Div) occlude() Div {
	mut result := d
	result.interactivity_value.occlude_mouse()
	return result
}
pub fn (d Div) window_control_area(area WindowControlArea) Div {
	mut result := d
	result.interactivity_value.window_control_area(area)
	return result
}
pub fn (d Div) block_mouse_except_scroll() Div {
	mut result := d
	result.interactivity_value.block_mouse_except_scroll()
	return result
}

pub fn (d Div) group(name string) Div {
	mut result := d
	result.interactivity_value.group = name
	return result
}

pub fn (d Div) with_id(id string) Stateful[Div] {
	mut result := d
	result.interactivity_value.element_id = id
	return Stateful[Div]{ element: result }
}

pub fn (d Div) track_focus(handle &FocusHandle) Div {
	mut result := d
	result.interactivity_value.focusable = true
	result.interactivity_value.tracked_focus_handle = [handle.clone()]
	return result
}

pub fn (d Div) tab_stop(stop bool) Div {
	mut result := d
	result.interactivity_value.tab_stop = stop
	return result
}

pub fn (d Div) tab_index(index int) Div {
	mut result := d
	result.interactivity_value.focusable = true
	result.interactivity_value.tab_index = index
	result.interactivity_value.tab_stop = true
	return result
}

pub fn (d Div) tab_group() Div {
	mut result := d
	result.interactivity_value.tab_group = true
	if result.interactivity_value.tab_index == none { result.interactivity_value.tab_index = 0 }
	return result
}

pub fn (d Div) key_context(context string) Div {
	mut result := d
	result.interactivity_value.key_context = context
	return result
}

pub fn (d Div) hover(f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	assert result.interactivity_value.hover_style.len == 0, 'hover style already set'
	result.interactivity_value.hover_style = [f(StyleRefinement{})]
	return result
}

pub fn (d Div) group_hover(name string, f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.group_hover_style = [GroupStyle{ group: name, style: f(StyleRefinement{}) }]
	return result
}

pub fn (d Div) debug_selector(f fn () string) Div {
	mut result := d
	_ = f
	return result
}

pub fn (d Div) drag_over(type_id u64, builder StyleBuilder) Div {
	mut result := d
	result.interactivity_value.drag_over_styles << DragStyle{ type_id: type_id, builder: builder }
	return result
}

pub fn (d Div) group_drag_over(type_id u64, name string, f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.group_drag_over_styles << GroupDragStyle{ type_id: type_id, group: GroupStyle{ group: name, style: f(StyleRefinement{}) } }
	return result
}

pub fn (d Div) focus(f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.focus_style = [f(StyleRefinement{})]
	return result
}

pub fn (d Div) in_focus(f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.in_focus_style = [f(StyleRefinement{})]
	return result
}

pub fn (d Div) focus_visible(f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.focus_visible_style = [f(StyleRefinement{})]
	return result
}

pub fn (d Div) active(f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.active_style = [f(StyleRefinement{})]
	return result
}

pub fn (d Div) group_active(name string, f fn (StyleRefinement) StyleRefinement) Div {
	mut result := d
	result.interactivity_value.group_active_style = [GroupStyle{ group: name, style: f(StyleRefinement{}) }]
	return result
}

pub fn (d Div) role(role Role) Div {
	mut result := d
	assert role != .generic_container, 'generic containers do not produce accessibility nodes'
	result.interactivity_value.override_role = role
	return result
}

pub fn (d Div) accessibility_id(value string) Div {
	mut result := d
	result.interactivity_value.aria.author_id = value
	return result
}

pub fn (d Div) aria_label(value string) Div {
	mut result := d
	result.interactivity_value.aria.label = value
	return result
}

pub fn (d Div) aria_description(value string) Div {
	mut result := d
	result.interactivity_value.aria.description = value
	return result
}

pub fn (d Div) aria_keyshortcuts(value string) Div {
	mut result := d
	result.interactivity_value.aria.keyshortcuts = value
	return result
}

pub fn (d Div) aria_selected(value bool) Div {
	mut result := d
	result.interactivity_value.aria.selected = value
	return result
}

pub fn (d Div) aria_expanded(value bool) Div {
	mut result := d
	result.interactivity_value.aria.expanded = value
	return result
}

pub fn (d Div) aria_toggled(value Toggled) Div {
	mut result := d
	result.interactivity_value.aria.toggled = value
	return result
}

pub fn (d Div) aria_numeric_value(value f64) Div {
	mut result := d
	result.interactivity_value.aria.numeric_value = value
	return result
}

pub fn (d Div) aria_min_numeric_value(value f64) Div {
	mut result := d
	result.interactivity_value.aria.min_numeric_value = value
	return result
}

pub fn (d Div) aria_max_numeric_value(value f64) Div {
	mut result := d
	result.interactivity_value.aria.max_numeric_value = value
	return result
}

pub fn (d Div) aria_numeric_value_step(value f64) Div {
	mut result := d
	result.interactivity_value.aria.numeric_value_step = value
	return result
}

pub fn (d Div) aria_value(value string) Div {
	mut result := d
	result.interactivity_value.aria.value = value
	return result
}

pub fn (d Div) aria_placeholder(value string) Div {
	mut result := d
	result.interactivity_value.aria.placeholder = value
	return result
}

pub fn (d Div) aria_orientation(value Orientation) Div {
	mut result := d
	result.interactivity_value.aria.orientation = value
	return result
}

pub fn (d Div) aria_level(value int) Div {
	mut result := d
	result.interactivity_value.aria.level = value
	return result
}

pub fn (d Div) aria_position_in_set(value int) Div {
	mut result := d
	result.interactivity_value.aria.position_in_set = value
	return result
}

pub fn (d Div) aria_size_of_set(value int) Div {
	mut result := d
	result.interactivity_value.aria.size_of_set = value
	return result
}

pub fn (d Div) aria_row_index(value int) Div {
	mut result := d
	result.interactivity_value.aria.row_index = value
	return result
}

pub fn (d Div) aria_column_index(value int) Div {
	mut result := d
	result.interactivity_value.aria.column_index = value
	return result
}

pub fn (d Div) aria_row_count(value int) Div {
	mut result := d
	result.interactivity_value.aria.row_count = value
	return result
}

pub fn (d Div) aria_column_count(value int) Div {
	mut result := d
	result.interactivity_value.aria.column_count = value
	return result
}

pub fn (d Div) aria_active_descendant() Div {
	mut result := d
	result.interactivity_value.report_active_descendant_focus = true
	return result
}

pub fn (d Div) with_a11y_synthetic_children(builder SyntheticChildren) Div {
	mut result := d
	result.interactivity_value.synthetic_children = [builder]
	return result
}

pub fn (d Div) on_a11y_action(action A11yAction, listener Listener) Div {
	mut result := d
	result.interactivity_value.a11y_action_listeners << ListenerBinding{ kind: .a11y_action, type_id: u64(action), a11y_action: action, listener: listener }
	return result
}

pub fn (d Div) focusable() Div {
	mut result := d
	result.interactivity_value.focusable = true
	return result
}

pub fn (d Div) overflow_scroll() Div {
	mut result := d
	result.interactivity_value.base_style.overflow_x = .scroll
	result.interactivity_value.base_style.overflow_y = .scroll
	return result
}

pub fn (d Div) overflow_x_scroll() Div {
	mut result := d
	result.interactivity_value.base_style.overflow_x = .scroll
	return result
}

pub fn (d Div) overflow_y_scroll() Div {
	mut result := d
	result.interactivity_value.base_style.overflow_y = .scroll
	return result
}

pub fn (d Div) restrict_scroll_to_axis() Div {
	mut result := d
	result.interactivity_value.base_style.restrict_scroll_to_axis = true
	return result
}

pub fn (d Div) track_scroll(handle &ScrollHandle) Div {
	mut result := d
	result.interactivity_value.tracked_scroll_handle = [handle.clone()]
	return result
}

pub fn (d Div) anchor_scroll(anchor []ScrollAnchor) Div {
	mut result := d
	assert anchor.len <= 1
	result.interactivity_value.scroll_anchor = anchor
	return result
}

pub fn (d Div) on_children_prepainted(listener PrepaintListener) Div {
	mut result := d
	result.prepaint_listener = [listener]
	return result
}

pub fn (d Div) image_cache(provider Builder) Div {
	mut result := d
	result.image_cache_provider = [provider]
	return result
}

pub fn (d Div) with_dynamic_prepaint_order(order PrepaintOrder) Div {
	mut result := d
	result.prepaint_order = [order]
	return result
}

pub fn (mut d Div) style() &StyleRefinement { return &d.interactivity_value.base_style }
pub fn (mut d Div) interactivity() &Interactivity { return &d.interactivity_value }
pub fn (mut d Div) extend(elements []Element) {
	for index in 0 .. elements.len {
		d.children << Element{ owner: elements[index].owner.clone(), layout: elements[index].layout, prepaint: elements[index].prepaint, paint: elements[index].paint }
	}
}
pub fn (d &Div) element_id() ?string {
	if id := d.interactivity_value.element_id { return id.clone() }
	return none
}
pub fn (d &Div) source_location() ?string { return d.interactivity_value.construction_location() }
pub fn (d &Div) a11y_role() ?Role {
	if role := d.interactivity_value.override_role { if role != .generic_container { return role } }
	return none
}
pub fn (d &Div) write_a11y_info(mut node A11yNode) { d.interactivity_value.write_a11y_info(mut node) }
pub fn (mut d Div) a11y_synthetic_children(mut node A11yNode, mut window Window, mut app App) {
	if d.interactivity_value.synthetic_children.len == 0 { return }
	builder := d.interactivity_value.synthetic_children.pop()
	builder.call(&builder.owner, mut node, mut window, mut app)
}

pub fn (d Div) try_key_context(input string, parser fn (string) !string, report fn (&string)) Div {
	mut result := d
	if context := parser(input) {
		result.interactivity_value.key_context = context
	} else {
		message := err.msg()
		report(&message)
	}
	return result
}
