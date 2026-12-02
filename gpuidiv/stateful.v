// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

pub fn (s Stateful[T]) on_mouse_down(button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_down(button, listener)
	return result
}
pub fn (s Stateful[T]) capture_any_mouse_down(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_any_mouse_down(listener)
	return result
}
pub fn (s Stateful[T]) on_any_mouse_down(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_any_mouse_down(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_pressure(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_pressure(listener)
	return result
}
pub fn (s Stateful[T]) capture_mouse_pressure(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_mouse_pressure(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_up(button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_up(button, listener)
	return result
}
pub fn (s Stateful[T]) capture_any_mouse_up(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_any_mouse_up(listener)
	return result
}
pub fn (s Stateful[T]) on_any_mouse_up(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_any_mouse_up(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_down_out(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_down_out(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_up_out(button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_up_out(button, listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_move(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_move(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_exit(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_exit(listener)
	return result
}
pub fn (s Stateful[T]) on_file_drop_exit(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_file_drop_exit(listener)
	return result
}
pub fn (s Stateful[T]) on_drag_move(type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_drag_move(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_scroll(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_scroll(listener)
	return result
}
pub fn (s Stateful[T]) on_pinch(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_pinch(listener)
	return result
}
pub fn (s Stateful[T]) on_back_gesture(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_back_gesture(listener)
	return result
}
pub fn (s Stateful[T]) capture_pinch(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_pinch(listener)
	return result
}
pub fn (s Stateful[T]) capture_action(type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_action(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_action(type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_action(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_key_down(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_key_down(listener)
	return result
}
pub fn (s Stateful[T]) capture_key_down(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_key_down(listener)
	return result
}
pub fn (s Stateful[T]) on_key_up(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_key_up(listener)
	return result
}
pub fn (s Stateful[T]) capture_key_up(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_key_up(listener)
	return result
}
pub fn (s Stateful[T]) on_modifiers_changed(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_modifiers_changed(listener)
	return result
}
pub fn (s Stateful[T]) on_drop(type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_drop(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_scroll_wheel(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_scroll_wheel(listener)
	return result
}
pub fn (s Stateful[T]) on_boxed_action(type_id u64, action &HostResource, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_boxed_action(type_id, action, listener)
	return result
}
pub fn (s Stateful[T]) can_drop(predicate Predicate) Stateful[T] {
	mut result := s
	result.element = result.element.can_drop(predicate)
	return result
}
pub fn (s Stateful[T]) on_click(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_click(listener)
	return result
}
pub fn (s Stateful[T]) on_aux_click(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_aux_click(listener)
	return result
}
pub fn (s Stateful[T]) on_drag(type_id u64, value HostResource, renderer DragRenderer) Stateful[T] {
	mut result := s
	result.element = result.element.on_drag(type_id, value, renderer)
	return result
}
pub fn (s Stateful[T]) external_drag_payload(type_id u64, resolver PayloadResolver) Stateful[T] {
	mut result := s
	result.element = result.element.external_drag_payload(type_id, resolver)
	return result
}
pub fn (s Stateful[T]) on_hover(listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_hover(listener)
	return result
}
pub fn (s Stateful[T]) hover_listener_mode(mode HoverListenerMode) Stateful[T] {
	mut result := s
	result.element = result.element.hover_listener_mode(mode)
	return result
}
pub fn (s Stateful[T]) tooltip(builder Builder) Stateful[T] {
	mut result := s
	result.element = result.element.tooltip(builder)
	return result
}
pub fn (s Stateful[T]) hoverable_tooltip(builder Builder) Stateful[T] {
	mut result := s
	result.element = result.element.hoverable_tooltip(builder)
	return result
}
pub fn (s Stateful[T]) tooltip_show_delay(delay_ms i64) Stateful[T] {
	mut result := s
	result.element = result.element.tooltip_show_delay(delay_ms)
	return result
}
pub fn (s Stateful[T]) occlude() Stateful[T] {
	mut result := s
	result.element = result.element.occlude()
	return result
}
pub fn (s Stateful[T]) window_control_area(area WindowControlArea) Stateful[T] {
	mut result := s
	result.element = result.element.window_control_area(area)
	return result
}
pub fn (s Stateful[T]) block_mouse_except_scroll() Stateful[T] {
	mut result := s
	result.element = result.element.block_mouse_except_scroll()
	return result
}
pub fn (s Stateful[T]) group(name string) Stateful[T] {
	mut result := s
	result.element = result.element.group(name)
	return result
}
pub fn (s Stateful[T]) track_focus(handle &FocusHandle) Stateful[T] {
	mut result := s
	result.element = result.element.track_focus(handle)
	return result
}
pub fn (s Stateful[T]) tab_stop(stop bool) Stateful[T] {
	mut result := s
	result.element = result.element.tab_stop(stop)
	return result
}
pub fn (s Stateful[T]) tab_index(index int) Stateful[T] {
	mut result := s
	result.element = result.element.tab_index(index)
	return result
}
pub fn (s Stateful[T]) tab_group() Stateful[T] {
	mut result := s
	result.element = result.element.tab_group()
	return result
}
pub fn (s Stateful[T]) key_context(context string) Stateful[T] {
	mut result := s
	result.element = result.element.key_context(context)
	return result
}
pub fn (s Stateful[T]) hover(f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.hover(f)
	return result
}
pub fn (s Stateful[T]) group_hover(name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_hover(name, f)
	return result
}
pub fn (s Stateful[T]) debug_selector(f fn () string) Stateful[T] {
	mut result := s
	result.element = result.element.debug_selector(f)
	return result
}
pub fn (s Stateful[T]) drag_over(type_id u64, builder StyleBuilder) Stateful[T] {
	mut result := s
	result.element = result.element.drag_over(type_id, builder)
	return result
}
pub fn (s Stateful[T]) group_drag_over(type_id u64, name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_drag_over(type_id, name, f)
	return result
}
pub fn (s Stateful[T]) focus(f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.focus(f)
	return result
}
pub fn (s Stateful[T]) in_focus(f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.in_focus(f)
	return result
}
pub fn (s Stateful[T]) focus_visible(f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.focus_visible(f)
	return result
}
pub fn (s Stateful[T]) active(f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.active(f)
	return result
}
pub fn (s Stateful[T]) group_active(name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_active(name, f)
	return result
}
pub fn (s Stateful[T]) role(role Role) Stateful[T] {
	mut result := s
	result.element = result.element.role(role)
	return result
}
pub fn (s Stateful[T]) accessibility_id(value string) Stateful[T] {
	mut result := s
	result.element = result.element.accessibility_id(value)
	return result
}
pub fn (s Stateful[T]) aria_label(value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_label(value)
	return result
}
pub fn (s Stateful[T]) aria_description(value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_description(value)
	return result
}
pub fn (s Stateful[T]) aria_keyshortcuts(value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_keyshortcuts(value)
	return result
}
pub fn (s Stateful[T]) aria_selected(value bool) Stateful[T] {
	mut result := s
	result.element = result.element.aria_selected(value)
	return result
}
pub fn (s Stateful[T]) aria_expanded(value bool) Stateful[T] {
	mut result := s
	result.element = result.element.aria_expanded(value)
	return result
}
pub fn (s Stateful[T]) aria_toggled(value Toggled) Stateful[T] {
	mut result := s
	result.element = result.element.aria_toggled(value)
	return result
}
pub fn (s Stateful[T]) aria_numeric_value(value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_min_numeric_value(value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_min_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_max_numeric_value(value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_max_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_numeric_value_step(value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_numeric_value_step(value)
	return result
}
pub fn (s Stateful[T]) aria_value(value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_value(value)
	return result
}
pub fn (s Stateful[T]) aria_placeholder(value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_placeholder(value)
	return result
}
pub fn (s Stateful[T]) aria_orientation(value Orientation) Stateful[T] {
	mut result := s
	result.element = result.element.aria_orientation(value)
	return result
}
pub fn (s Stateful[T]) aria_level(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_level(value)
	return result
}
pub fn (s Stateful[T]) aria_position_in_set(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_position_in_set(value)
	return result
}
pub fn (s Stateful[T]) aria_size_of_set(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_size_of_set(value)
	return result
}
pub fn (s Stateful[T]) aria_row_index(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_row_index(value)
	return result
}
pub fn (s Stateful[T]) aria_column_index(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_column_index(value)
	return result
}
pub fn (s Stateful[T]) aria_row_count(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_row_count(value)
	return result
}
pub fn (s Stateful[T]) aria_column_count(value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_column_count(value)
	return result
}
pub fn (s Stateful[T]) aria_active_descendant() Stateful[T] {
	mut result := s
	result.element = result.element.aria_active_descendant()
	return result
}
pub fn (s Stateful[T]) with_a11y_synthetic_children(builder SyntheticChildren) Stateful[T] {
	mut result := s
	result.element = result.element.with_a11y_synthetic_children(builder)
	return result
}
pub fn (s Stateful[T]) on_a11y_action(action A11yAction, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_a11y_action(action, listener)
	return result
}
pub fn (s Stateful[T]) focusable() Stateful[T] {
	mut result := s
	result.element = result.element.focusable()
	return result
}
pub fn (s Stateful[T]) overflow_scroll() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_scroll()
	return result
}
pub fn (s Stateful[T]) overflow_x_scroll() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_x_scroll()
	return result
}
pub fn (s Stateful[T]) overflow_y_scroll() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_y_scroll()
	return result
}
pub fn (s Stateful[T]) restrict_scroll_to_axis() Stateful[T] {
	mut result := s
	result.element = result.element.restrict_scroll_to_axis()
	return result
}
pub fn (s Stateful[T]) track_scroll(handle &ScrollHandle) Stateful[T] {
	mut result := s
	result.element = result.element.track_scroll(handle)
	return result
}
pub fn (s Stateful[T]) anchor_scroll(anchor []ScrollAnchor) Stateful[T] {
	mut result := s
	result.element = result.element.anchor_scroll(anchor)
	return result
}
pub fn (s Stateful[T]) on_children_prepainted(listener PrepaintListener) Stateful[T] {
	mut result := s
	result.element = result.element.on_children_prepainted(listener)
	return result
}
pub fn (s Stateful[T]) image_cache(provider Builder) Stateful[T] {
	mut result := s
	result.element = result.element.image_cache(provider)
	return result
}
pub fn (s Stateful[T]) with_dynamic_prepaint_order(order PrepaintOrder) Stateful[T] {
	mut result := s
	result.element = result.element.with_dynamic_prepaint_order(order)
	return result
}

pub fn (mut s Stateful[T]) style() &StyleRefinement { return s.element.style() }
pub fn (mut s Stateful[T]) interactivity() &Interactivity { return s.element.interactivity() }
pub fn (mut s Stateful[T]) extend(elements []Element) { s.element.extend(elements) }
pub fn (s &Stateful[T]) element_id() ?string { return s.element.element_id() }
pub fn (s &Stateful[T]) source_location() ?string { return s.element.source_location() }
pub fn (s &Stateful[T]) a11y_role() ?Role { return s.element.a11y_role() }
pub fn (s &Stateful[T]) write_a11y_info(mut node A11yNode) { s.element.write_a11y_info(mut node) }
pub fn (mut s Stateful[T]) a11y_synthetic_children(mut node A11yNode, mut window Window, mut app App) {
	s.element.a11y_synthetic_children(mut node, mut window, mut app)
}
pub fn (mut s Stateful[T]) request_layout(state &[]ElementState, inspector_id &string, mut window Window, mut app App) (u64, DivFrameState) {
	return s.element.request_layout(state, inspector_id, mut window, mut app)
}
pub fn (mut s Stateful[T]) prepaint(state &[]ElementState, inspector_id &string, bounds Bounds, frame &DivFrameState, mut window Window, mut app App) ?Hitbox {
	return s.element.prepaint(state, inspector_id, bounds, frame, mut window, mut app)
}
pub fn (mut s Stateful[T]) paint(state &[]ElementState, inspector_id &string, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) {
	s.element.paint(state, inspector_id, bounds, hitbox, mut window, mut app)
}

pub fn (s Stateful[T]) try_key_context(input string, parser fn (string) !string, report fn (&string)) Stateful[T] {
	mut result := s
	result.element = result.element.try_key_context(input, parser, report)
	return result
}
