// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

// These callbacks receive App explicitly instead of hiding its Rust borrow in
// a closure environment. Stack entries are owned snapshots, restored on exit.
pub fn (mut window Window) with_global_id[T](id ElementId, callback fn (GlobalElementId, mut Window, mut App) !T, mut cx App) !T {
	window.render.element_id_stack.push(id)
	defer { window.render.element_id_stack.pop() }
	global_id := window.render.element_id_stack.global_id()
	return callback(global_id, mut window, mut cx)!
}

pub fn (mut window Window) with_id[T](id ElementId, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.render.element_id_stack.push(id)
	defer { window.render.element_id_stack.pop() }
	return callback(mut window, mut cx)!
}

// This scope is heavily recursive in editor prepaint; the stack contains only
// the overridden rem size, and no entry is added for an absent override.
@[inline]
pub fn (mut window Window) with_rem_size[T](size ?f32, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	if value := size {
		window.render.rem_size_override_stack << value
		defer { window.render.rem_size_override_stack.pop() }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

pub struct NativeLineHeightInput implements IClone {
pub mut:
	style    TextStyle
	rem_size f32
}

pub fn (mut window Window) line_height(mut cx App) !f32 {
	style := window.text_style(mut cx)!
	result := cx.native_value[RenderFloatResult](HostRequest{ kind: 'text_style.line_height_in_pixels', payload: json2.encode(NativeLineHeightInput{ style: style, rem_size: window.rem_size() }) })!
	return result.value
}

pub fn (mut window Window) with_text_style[T](style ?TextStyleRefinement, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	if value := style {
		window.render.text_style_stack << value.clone()
		defer { window.render.text_style_stack.pop() }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) set_cursor_style(style string, hitbox Hitbox, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	window.next_frame.cursor_styles << CursorStyleRequest{ hitbox_id: hitbox.id, style: style }
}

pub fn (mut window Window) set_window_cursor_style(style string, cx &App) {
	window.invalidator.debug_assert_paint(cx)
	window.next_frame.cursor_styles << CursorStyleRequest{ style: style }
}

pub fn (mut window Window) set_tooltip(tooltip NativeTooltip, cx &App) TooltipId {
	window.invalidator.debug_assert_prepaint(cx)
	id := window.render.next_tooltip_id
	window.render.next_tooltip_id++
	window.next_frame.tooltip_requests << ?TooltipRequest(TooltipRequest{ id: id, tooltip: tooltip })
	return TooltipId{ value: id }
}

@[inline]
pub fn (mut window Window) with_content_mask[T](mask ?ContentMask, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	if value := mask {
		window.render.content_mask_stack << value.intersect(window.content_mask(&cx))
		defer { window.render.content_mask_stack.pop() }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) with_element_offset[T](offset Point, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_prepaint(&cx)
	if offset.x == 0 && offset.y == 0 { return callback(mut window, mut cx)! }
	return window.with_absolute_element_offset[T](window.element_offset(&cx).add(offset), callback, mut cx)!
}

pub fn (mut window Window) with_absolute_element_offset[T](offset Point, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_prepaint(&cx)
	window.render.element_offset_stack << offset
	defer { window.render.element_offset_stack.pop() }
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) with_element_opacity[T](opacity ?f32, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_paint_or_prepaint(&cx)
	if value := opacity {
		previous := window.render.element_opacity
		window.render.element_opacity *= value
		defer { window.render.element_opacity = previous }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

// Roll back only the source prepaint side effects. State values and native
// measurement caches are not indiscriminately reset when autoscroll retries.
pub fn (mut window Window) transact[T](callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_prepaint(&cx)
	index := window.prepaint_index(mut cx)!
	result := callback(mut window, mut cx) or {
		window.next_frame.hitboxes.trim(index.hitboxes_index)
		window.next_frame.tooltip_requests.trim(index.tooltips_index)
		window.next_frame.deferred_draws.trim(index.deferred_draws_index)
		window.next_frame.dispatch_tree.truncate_with_callbacks(index.dispatch_tree_index, mut cx)
		window.next_frame.accessed_element_states.trim(index.accessed_element_states_index)
		cx.native_call(HostRequest{ kind: 'window_text_system.truncate_layouts', window_id: window.window_id_value(), payload: json2.encode(index.line_layout_index) })!
		return err
	}
	return result
}

pub fn (mut window Window) request_autoscroll(bounds Bounds, cx &App) {
	window.invalidator.debug_assert_prepaint(cx)
	window.render.requested_autoscroll = bounds
}

pub fn (mut window Window) take_autoscroll(cx &App) ?Bounds {
	window.invalidator.debug_assert_prepaint(cx)
	result := window.render.requested_autoscroll
	window.render.requested_autoscroll = none
	return result
}

pub fn (window &Window) element_offset(cx &App) Point {
	window.invalidator.debug_assert_prepaint(cx)
	if window.render.element_offset_stack.len > 0 {
		return window.render.element_offset_stack.last()
	}
	return Point{}
}

pub fn (window &Window) element_opacity(cx &App) f32 {
	window.invalidator.debug_assert_paint_or_prepaint(cx)
	return window.render.element_opacity
}

pub fn (window &Window) content_mask(cx &App) ContentMask {
	window.invalidator.debug_assert_paint_or_prepaint(cx)
	if window.render.content_mask_stack.len > 0 { return window.render.content_mask_stack.last() }
	return ContentMask{ bounds: Bounds{ size: window.state.viewport_size } }
}

pub fn (mut window Window) with_element_namespace[T](id ElementId, callback fn (mut Window, mut App) !T, mut cx App) !T {
	return window.with_id[T](id, callback, mut cx)!
}

pub fn (mut window Window) with_tab_group[T](index ?int, callback fn (mut Window, mut App) !T, mut cx App) !T {
	if value := index {
		window.next_frame.tab_stops.begin_group(value)
		defer { window.next_frame.tab_stops.end_group() }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) defer_draw(element NativeElement, offset Point, priority int, mask ?ContentMask, cx &App) {
	window.invalidator.debug_assert_prepaint(cx)
	parent_node := window.next_frame.dispatch_tree.active_node_id()
	assert parent_node < u64(window.next_frame.dispatch_tree.nodes.len), 'deferred draw requires an active dispatch node'
	window.next_frame.deferred_draws << DeferredDraw{ current_view: window.current_view(cx), parent_node: parent_node, element_id_stack: window.render.element_id_stack.clone(), text_style_stack: window.render.text_style_stack.clone(), content_mask: mask, rem_size: window.rem_size(), priority: priority, element: element, absolute_offset: offset }
}

// Nested layers remain above all geometry in their parent layer, including
// geometry appended to the parent after the nested callback has returned.
pub fn (mut window Window) paint_layer[T](callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.invalidator.debug_assert_paint(&cx)
	window.next_frame.scene.push_layer()
	defer { window.next_frame.scene.pop_layer() }
	return callback(mut window, mut cx)!
}

pub fn (window &Window) current_view(cx &App) u64 {
	window.invalidator.debug_assert_paint_or_prepaint(cx)
	if window.render.rendered_entity_stack.len == 0 {
		panic('current_view requires a rendered view scope')
	}
	return window.render.rendered_entity_stack.last()
}

pub fn (mut window Window) with_rendered_view[T](view u64, callback fn (mut Window, mut App) !T, mut cx App) !T {
	window.render.rendered_entity_stack << view
	defer { window.render.rendered_entity_stack.pop() }
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) with_image_cache[T](cache ?u64, callback fn (mut Window, mut App) !T, mut cx App) !T {
	if value := cache {
		window.render.image_cache_stack << value
		defer { window.render.image_cache_stack.pop() }
		return callback(mut window, mut cx)!
	}
	return callback(mut window, mut cx)!
}

pub fn (mut window Window) prevent_default() { window.input.default_prevented = true }

pub fn (window &Window) default_prevented() bool { return window.input.default_prevented }

pub fn (window &Window) mouse_position() Point { return window.input.mouse_position }

pub fn (mut window Window) capture_pointer(id HitboxId) { window.input.captured_hitbox = id.value }

pub fn (mut window Window) release_pointer() { window.input.captured_hitbox = none }

pub fn (window &Window) captured_hitbox() ?HitboxId {
	if id := window.input.captured_hitbox { return HitboxId{ value: id } }
	return none
}

pub fn (mut window Window) capture_long_press(entity u64) {
	window.input.long_press_capture = entity
}

pub fn (window &Window) has_long_press_capture(entity u64) bool {
	return window.input.long_press_capture == ?u64(entity)
}

pub fn (window &Window) modifiers() Modifiers { return window.input.modifiers }

pub fn (window &Window) last_input_was_keyboard() bool {
	return window.input.last_input_modality == .keyboard
}

pub fn (window &Window) last_input_was_touch() bool {
	return window.input.last_input_modality == .touch
}

pub fn (window &Window) capslock() bool { return window.input.capslock }

pub fn (window &Window) is_action_available(action Action, mut cx App) !bool {
	mut focus_id := ?u64(none)
	if focus := window.focused(mut cx) {
		mut retained := focus
		focus_id = retained.id
		retained.release(mut cx)
	}
	node := window.focus_node_id_in_rendered_frame(focus_id)
	return window.rendered_frame.dispatch_tree.is_action_available(action, node, mut cx)!
}

pub fn (window &Window) is_action_available_in(action Action, handle &FocusHandle, mut cx App) !bool {
	node := window.focus_node_id_in_rendered_frame(handle.id)
	return window.rendered_frame.dispatch_tree.is_action_available(action, node, mut cx)!
}
