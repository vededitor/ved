// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub struct Frame implements IClone {
pub mut:
	focus                       ?u64
	window_active               bool
	element_states              map[string]ElementStateBox
	accessed_element_states     []string
	mouse_listeners             []?u64
	dispatch_tree               DispatchTree
	scene                       Scene
	hitboxes                    []Hitbox
	window_control_hitboxes     []WindowControlHitbox
	deferred_draws              []DeferredDraw
	input_handlers              []?PlatformInputHandler
	tooltip_requests            []?TooltipRequest
	cursor_styles               []CursorStyleRequest
	next_inspector_instance_ids map[string]u64
	inspector_hitboxes          map[u64]InspectorElementId
	tab_stops                   TabStopMap
}

pub fn Frame.new(dispatch_tree DispatchTree) Frame { return Frame{ dispatch_tree: dispatch_tree } }

// Each stored registration owns one callback reference. Cached mouse listeners
// transferred into another frame have already been replaced by None; native
// dispatch-tree reuse balances copies in its adapter before these are dropped.
pub fn (frame &Frame) input_callback_ids() []u64 {
	mut ids := []u64{}
	for listener in frame.mouse_listeners {
		if id := listener { ids << id }
	}
	for node in frame.dispatch_tree.nodes {
		ids << node.key_listeners.clone()
		ids << node.modifiers_changed_listeners.clone()
		for listener in node.action_listeners { ids << listener.callback_id }
	}
	return ids
}

pub fn (mut frame Frame) release_input_callbacks(mut cx App) {
	for id in frame.input_callback_ids() { cx.release_callback(id) }
	frame.mouse_listeners.clear()
	for mut node in frame.dispatch_tree.nodes {
		node.key_listeners.clear()
		node.modifiers_changed_listeners.clear()
		node.action_listeners.clear()
	}
}

pub fn (mut frame Frame) clear_with_callbacks(mut cx App) {
	for _, state in (&frame).element_states { drop_element_state(state.clone(), mut cx) }
	frame.element_states.clear()
	frame.accessed_element_states.clear()
	frame.release_input_callbacks(mut cx)
	frame.dispatch_tree.clear()
	frame.scene.clear()
	// The native/platform-selected handler and cached paint ranges have
	// already moved their owners out, leaving None. Only remaining boxes are
	// destroyed here, after element state, mouse listeners and scene state.
	for handler in (&frame).input_handlers {
		if value := handler { cx.release_input_handler(value.id) }
	}
	frame.input_handlers.clear()
	frame.clear()
}

pub fn (mut frame Frame) clear() {
	frame.element_states.clear()
	frame.accessed_element_states.clear()
	frame.mouse_listeners.clear()
	frame.dispatch_tree.clear()
	frame.scene.clear()
	frame.input_handlers.clear()
	frame.tooltip_requests.clear()
	frame.cursor_styles.clear()
	frame.hitboxes.clear()
	frame.window_control_hitboxes.clear()
	frame.deferred_draws.clear()
	frame.tab_stops.clear()
	frame.focus = none
	frame.next_inspector_instance_ids.clear()
	frame.inspector_hitboxes.clear()
}

pub fn (frame &Frame) cursor_style(window &Window) ?string {
	mut style := ?string(none)
	for i := frame.cursor_styles.len - 1; i >= 0; i-- {
		request := &frame.cursor_styles[i]
		if id := request.hitbox_id {
			if style == none && (HitboxId{ value: id }).is_hovered_ignoring_last_input(window) {
				style = request.style.clone()
			}
		} else {
			// A window-wide request terminates the source fold even if a
			// later hitbox request was already found to be hovered.
			return request.style.clone()
		}
	}
	return style
}

pub fn (frame &Frame) hit_test(position Point) HitTest {
	mut fixed_hover_count := false
	mut result := HitTest{}
	for i := frame.hitboxes.len - 1; i >= 0; i-- {
		hitbox := frame.hitboxes[i]
		bounds := hitbox.bounds.intersect(hitbox.content_mask.bounds)
		if !bounds.contains(position) { continue }
		result.ids << hitbox.id
		if !fixed_hover_count && hitbox.behavior == .block_mouse_except_scroll {
			result.hover_hitbox_count = result.ids.len
			fixed_hover_count = true
		}
		if hitbox.behavior == .block_mouse { break }
	}
	if !fixed_hover_count { result.hover_hitbox_count = result.ids.len }
	return result
}

pub fn (frame &Frame) focus_path() []u64 {
	if focus := frame.focus { return frame.dispatch_tree.focus_path(focus) }
	return []u64{}
}

pub fn (mut frame Frame) finish(mut previous Frame) {
	for key in (&frame).accessed_element_states {
		if state := (&previous).element_states[key] {
			frame.element_states[key] = state.clone()
			previous.element_states.delete(key)
		}
	}
	frame.scene.finish()
}

pub fn (id HitboxId) is_hovered(window &Window) bool {
	if window.input.captured_hitbox == ?u64(id.value) { return true }
	if window.input.last_input_modality == .keyboard { return false }
	return id.hit_test(window)
}

pub fn (id HitboxId) is_hovered_ignoring_last_input(window &Window) bool {
	if window.input.captured_hitbox == ?u64(id.value) { return true }
	return id.hit_test(window)
}

pub fn (id HitboxId) hit_test(window &Window) bool {
	for index, hit in window.input.mouse_hit_test.ids {
		if index >= window.input.mouse_hit_test.hover_hitbox_count { break }
		if hit == id.value { return true }
	}
	return false
}

pub fn (id HitboxId) should_handle_scroll(window &Window) bool {
	return id.value in window.input.mouse_hit_test.ids
}

pub fn (id HitboxId) next() HitboxId { return HitboxId{ value: id.value + u64(1) } }

pub fn (hitbox &Hitbox) is_hovered(window &Window) bool {
	return (HitboxId{ value: hitbox.id }).is_hovered(window)
}

pub fn (hitbox &Hitbox) is_hovered_at(position Point, window &Window) bool {
	result := window.rendered_frame.hit_test(position)
	for i, id in result.ids {
		if i >= result.hover_hitbox_count { break }
		if id == hitbox.id { return true }
	}
	return false
}

pub fn (hitbox &Hitbox) should_handle_scroll(window &Window) bool {
	return (HitboxId{ value: hitbox.id }).should_handle_scroll(window)
}

pub fn (id TooltipId) is_hovered(window &Window) bool {
	if bounds := window.render.tooltip_bounds {
		return bounds.id == id.value && bounds.bounds.contains(window.input.mouse_position)
	}
	return false
}
