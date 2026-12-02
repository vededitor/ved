// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

pub fn (s Stateful[T]) on_mouse_down[T](button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_down(button, listener)
	return result
}
pub fn (s Stateful[T]) capture_any_mouse_down[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_any_mouse_down(listener)
	return result
}
pub fn (s Stateful[T]) on_any_mouse_down[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_any_mouse_down(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_pressure[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_pressure(listener)
	return result
}
pub fn (s Stateful[T]) capture_mouse_pressure[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_mouse_pressure(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_up[T](button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_up(button, listener)
	return result
}
pub fn (s Stateful[T]) capture_any_mouse_up[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_any_mouse_up(listener)
	return result
}
pub fn (s Stateful[T]) on_any_mouse_up[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_any_mouse_up(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_down_out[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_down_out(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_up_out[T](button MouseButton, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_up_out(button, listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_move[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_move(listener)
	return result
}
pub fn (s Stateful[T]) on_mouse_exit[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_mouse_exit(listener)
	return result
}
pub fn (s Stateful[T]) on_file_drop_exit[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_file_drop_exit(listener)
	return result
}
pub fn (s Stateful[T]) on_drag_move[T](type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_drag_move(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_scroll[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_scroll(listener)
	return result
}
pub fn (s Stateful[T]) on_pinch[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_pinch(listener)
	return result
}
pub fn (s Stateful[T]) on_back_gesture[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_back_gesture(listener)
	return result
}
pub fn (s Stateful[T]) capture_pinch[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_pinch(listener)
	return result
}
pub fn (s Stateful[T]) capture_action[T](type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_action(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_action[T](type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_action(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_key_down[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_key_down(listener)
	return result
}
pub fn (s Stateful[T]) capture_key_down[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_key_down(listener)
	return result
}
pub fn (s Stateful[T]) on_key_up[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_key_up(listener)
	return result
}
pub fn (s Stateful[T]) capture_key_up[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.capture_key_up(listener)
	return result
}
pub fn (s Stateful[T]) on_modifiers_changed[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_modifiers_changed(listener)
	return result
}
pub fn (s Stateful[T]) on_drop[T](type_id u64, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_drop(type_id, listener)
	return result
}
pub fn (s Stateful[T]) on_scroll_wheel[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_scroll_wheel(listener)
	return result
}
pub fn (s Stateful[T]) on_boxed_action[T](type_id u64, action &HostResource, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_boxed_action(type_id, action, listener)
	return result
}
pub fn (s Stateful[T]) can_drop[T](predicate Predicate) Stateful[T] {
	mut result := s
	result.element = result.element.can_drop(predicate)
	return result
}
pub fn (s Stateful[T]) on_click[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_click(listener)
	return result
}
pub fn (s Stateful[T]) on_aux_click[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_aux_click(listener)
	return result
}
pub fn (s Stateful[T]) on_drag[T](type_id u64, value HostResource, renderer DragRenderer) Stateful[T] {
	mut result := s
	result.element = result.element.on_drag(type_id, value, renderer)
	return result
}
pub fn (s Stateful[T]) external_drag_payload[T](type_id u64, resolver PayloadResolver) Stateful[T] {
	mut result := s
	result.element = result.element.external_drag_payload(type_id, resolver)
	return result
}
pub fn (s Stateful[T]) on_hover[T](listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_hover(listener)
	return result
}
pub fn (s Stateful[T]) hover_listener_mode[T](mode HoverListenerMode) Stateful[T] {
	mut result := s
	result.element = result.element.hover_listener_mode(mode)
	return result
}
pub fn (s Stateful[T]) tooltip[T](builder Builder) Stateful[T] {
	mut result := s
	result.element = result.element.tooltip(builder)
	return result
}
pub fn (s Stateful[T]) hoverable_tooltip[T](builder Builder) Stateful[T] {
	mut result := s
	result.element = result.element.hoverable_tooltip(builder)
	return result
}
pub fn (s Stateful[T]) tooltip_show_delay[T](delay_ms i64) Stateful[T] {
	mut result := s
	result.element = result.element.tooltip_show_delay(delay_ms)
	return result
}
pub fn (s Stateful[T]) occlude[T]() Stateful[T] {
	mut result := s
	result.element = result.element.occlude()
	return result
}
pub fn (s Stateful[T]) window_control_area[T](area WindowControlArea) Stateful[T] {
	mut result := s
	result.element = result.element.window_control_area(area)
	return result
}
pub fn (s Stateful[T]) block_mouse_except_scroll[T]() Stateful[T] {
	mut result := s
	result.element = result.element.block_mouse_except_scroll()
	return result
}
pub fn (s Stateful[T]) group[T](name string) Stateful[T] {
	mut result := s
	result.element = result.element.group(name)
	return result
}
pub fn (s Stateful[T]) track_focus[T](handle &FocusHandle) Stateful[T] {
	mut result := s
	result.element = result.element.track_focus(handle)
	return result
}
pub fn (s Stateful[T]) tab_stop[T](stop bool) Stateful[T] {
	mut result := s
	result.element = result.element.tab_stop(stop)
	return result
}
pub fn (s Stateful[T]) tab_index[T](index int) Stateful[T] {
	mut result := s
	result.element = result.element.tab_index(index)
	return result
}
pub fn (s Stateful[T]) tab_group[T]() Stateful[T] {
	mut result := s
	result.element = result.element.tab_group()
	return result
}
pub fn (s Stateful[T]) key_context[T](context string) Stateful[T] {
	mut result := s
	result.element = result.element.key_context(context)
	return result
}
pub fn (s Stateful[T]) hover[T](f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.hover(f)
	return result
}
pub fn (s Stateful[T]) group_hover[T](name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_hover(name, f)
	return result
}
pub fn (s Stateful[T]) debug_selector[T](f fn () string) Stateful[T] {
	mut result := s
	result.element = result.element.debug_selector(f)
	return result
}
pub fn (s Stateful[T]) drag_over[T](type_id u64, builder StyleBuilder) Stateful[T] {
	mut result := s
	result.element = result.element.drag_over(type_id, builder)
	return result
}
pub fn (s Stateful[T]) group_drag_over[T](type_id u64, name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_drag_over(type_id, name, f)
	return result
}
pub fn (s Stateful[T]) focus[T](f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.focus(f)
	return result
}
pub fn (s Stateful[T]) in_focus[T](f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.in_focus(f)
	return result
}
pub fn (s Stateful[T]) focus_visible[T](f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.focus_visible(f)
	return result
}
pub fn (s Stateful[T]) active[T](f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.active(f)
	return result
}
pub fn (s Stateful[T]) group_active[T](name string, f fn (StyleRefinement) StyleRefinement) Stateful[T] {
	mut result := s
	result.element = result.element.group_active(name, f)
	return result
}
pub fn (s Stateful[T]) role[T](role Role) Stateful[T] {
	mut result := s
	result.element = result.element.role(role)
	return result
}
pub fn (s Stateful[T]) accessibility_id[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.accessibility_id(value)
	return result
}
pub fn (s Stateful[T]) aria_label[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_label(value)
	return result
}
pub fn (s Stateful[T]) aria_description[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_description(value)
	return result
}
pub fn (s Stateful[T]) aria_keyshortcuts[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_keyshortcuts(value)
	return result
}
pub fn (s Stateful[T]) aria_selected[T](value bool) Stateful[T] {
	mut result := s
	result.element = result.element.aria_selected(value)
	return result
}
pub fn (s Stateful[T]) aria_expanded[T](value bool) Stateful[T] {
	mut result := s
	result.element = result.element.aria_expanded(value)
	return result
}
pub fn (s Stateful[T]) aria_toggled[T](value Toggled) Stateful[T] {
	mut result := s
	result.element = result.element.aria_toggled(value)
	return result
}
pub fn (s Stateful[T]) aria_numeric_value[T](value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_min_numeric_value[T](value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_min_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_max_numeric_value[T](value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_max_numeric_value(value)
	return result
}
pub fn (s Stateful[T]) aria_numeric_value_step[T](value f64) Stateful[T] {
	mut result := s
	result.element = result.element.aria_numeric_value_step(value)
	return result
}
pub fn (s Stateful[T]) aria_value[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_value(value)
	return result
}
pub fn (s Stateful[T]) aria_placeholder[T](value string) Stateful[T] {
	mut result := s
	result.element = result.element.aria_placeholder(value)
	return result
}
pub fn (s Stateful[T]) aria_orientation[T](value Orientation) Stateful[T] {
	mut result := s
	result.element = result.element.aria_orientation(value)
	return result
}
pub fn (s Stateful[T]) aria_level[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_level(value)
	return result
}
pub fn (s Stateful[T]) aria_position_in_set[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_position_in_set(value)
	return result
}
pub fn (s Stateful[T]) aria_size_of_set[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_size_of_set(value)
	return result
}
pub fn (s Stateful[T]) aria_row_index[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_row_index(value)
	return result
}
pub fn (s Stateful[T]) aria_column_index[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_column_index(value)
	return result
}
pub fn (s Stateful[T]) aria_row_count[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_row_count(value)
	return result
}
pub fn (s Stateful[T]) aria_column_count[T](value int) Stateful[T] {
	mut result := s
	result.element = result.element.aria_column_count(value)
	return result
}
pub fn (s Stateful[T]) aria_active_descendant[T]() Stateful[T] {
	mut result := s
	result.element = result.element.aria_active_descendant()
	return result
}
pub fn (s Stateful[T]) with_a11y_synthetic_children[T](builder SyntheticChildren) Stateful[T] {
	mut result := s
	result.element = result.element.with_a11y_synthetic_children(builder)
	return result
}
pub fn (s Stateful[T]) on_a11y_action[T](action A11yAction, listener Listener) Stateful[T] {
	mut result := s
	result.element = result.element.on_a11y_action(action, listener)
	return result
}
pub fn (s Stateful[T]) focusable[T]() Stateful[T] {
	mut result := s
	result.element = result.element.focusable()
	return result
}
pub fn (s Stateful[T]) overflow_scroll[T]() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_scroll()
	return result
}
pub fn (s Stateful[T]) overflow_x_scroll[T]() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_x_scroll()
	return result
}
pub fn (s Stateful[T]) overflow_y_scroll[T]() Stateful[T] {
	mut result := s
	result.element = result.element.overflow_y_scroll()
	return result
}
pub fn (s Stateful[T]) restrict_scroll_to_axis[T]() Stateful[T] {
	mut result := s
	result.element = result.element.restrict_scroll_to_axis()
	return result
}
pub fn (s Stateful[T]) track_scroll[T](handle &ScrollHandle) Stateful[T] {
	mut result := s
	result.element = result.element.track_scroll(handle)
	return result
}
pub fn (s Stateful[T]) anchor_scroll[T](anchor []ScrollAnchor) Stateful[T] {
	mut result := s
	result.element = result.element.anchor_scroll(anchor)
	return result
}
pub fn (s Stateful[T]) on_children_prepainted[T](listener PrepaintListener) Stateful[T] {
	mut result := s
	result.element = result.element.on_children_prepainted(listener)
	return result
}
pub fn (s Stateful[T]) image_cache[T](provider Builder) Stateful[T] {
	mut result := s
	result.element = result.element.image_cache(provider)
	return result
}
pub fn (s Stateful[T]) with_dynamic_prepaint_order[T](order PrepaintOrder) Stateful[T] {
	mut result := s
	result.element = result.element.with_dynamic_prepaint_order(order)
	return result
}

pub fn (mut s Stateful[T]) style[T]() &StyleRefinement { return s.element.style() }
pub fn (mut s Stateful[T]) interactivity[T]() &Interactivity { return s.element.interactivity() }
pub fn (mut s Stateful[T]) extend[T](elements []Element) { s.element.extend(elements) }
pub fn (s &Stateful[T]) element_id[T]() ?string { return s.element.element_id() }
pub fn (s &Stateful[T]) source_location[T]() ?string { return s.element.source_location() }
pub fn (s &Stateful[T]) a11y_role[T]() ?Role { return s.element.a11y_role() }
pub fn (s &Stateful[T]) write_a11y_info[T](mut node A11yNode) { s.element.write_a11y_info(mut node) }
pub fn (mut s Stateful[T]) a11y_synthetic_children[T](mut node A11yNode, mut window Window, mut app App) {
	s.element.a11y_synthetic_children(mut node, mut window, mut app)
}
pub fn (mut s Stateful[T]) request_layout[T](state &[]ElementState, inspector_id &string, mut window Window, mut app App) (u64, DivFrameState) {
	return s.element.request_layout(state, inspector_id, mut window, mut app)
}
pub fn (mut s Stateful[T]) prepaint[T](state &[]ElementState, inspector_id &string, bounds Bounds, frame &DivFrameState, mut window Window, mut app App) ?Hitbox {
	return s.element.prepaint(state, inspector_id, bounds, frame, mut window, mut app)
}
pub fn (mut s Stateful[T]) paint[T](state &[]ElementState, inspector_id &string, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) {
	s.element.paint(state, inspector_id, bounds, hitbox, mut window, mut app)
}
