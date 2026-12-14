// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct NativeLineLayoutRange implements IClone {
pub mut:
	start NativeLineLayoutIndex
	end   NativeLineLayoutIndex
}

pub fn (window &Window) prepaint_index(mut cx App) !PrepaintStateIndex {
	index := cx.native_value[NativeLineLayoutIndex](HostRequest{ kind: 'window_text_system.layout_index', window_id: window.window_id_value() })!
	return PrepaintStateIndex{ hitboxes_index: window.next_frame.hitboxes.len, tooltips_index: window.next_frame.tooltip_requests.len, deferred_draws_index: window.next_frame.deferred_draws.len, dispatch_tree_index: window.next_frame.dispatch_tree.len(), accessed_element_states_index: window.next_frame.accessed_element_states.len, line_layout_index: index }
}

pub fn (mut window Window) reuse_prepaint(range PrepaintRange, mut cx App) ! {
	window.next_frame.hitboxes << window.rendered_frame.hitboxes[range.start.hitboxes_index..range.end.hitboxes_index]
	for index in range.start.tooltips_index .. range.end.tooltips_index {
		request := window.rendered_frame.tooltip_requests[index]
		window.rendered_frame.tooltip_requests[index] = none
		window.next_frame.tooltip_requests << request
	}
	window.next_frame.accessed_element_states << window.rendered_frame.accessed_element_states[range.start.accessed_element_states_index..range.end.accessed_element_states_index].clone()
	cx.native_call(HostRequest{ kind: 'window_text_system.reuse_layouts', window_id: window.window_id_value(), payload: json2.encode(NativeLineLayoutRange{ start: range.start.line_layout_index.clone(), end: range.end.line_layout_index.clone() }) })!
	reused := window.next_frame.dispatch_tree.reuse_subtree(range.start.dispatch_tree_index, range.end.dispatch_tree_index, mut window.rendered_frame.dispatch_tree, window.state.focus, mut cx)!
	if reused.contains_focus { window.next_frame.focus = window.state.focus }
	for original in (&window.rendered_frame).deferred_draws[range.start.deferred_draws_index..range.end.deferred_draws_index] {
		mut draw := original.clone()
		parent := reused.node_mapping[draw.parent_node] or { return error('reused dispatch subtree omitted a deferred parent node') }
		draw.parent_node = parent
		draw.element = none
		window.next_frame.deferred_draws << draw
	}
}

pub fn (window &Window) paint_index(mut cx App) !PaintIndex {
	index := cx.native_value[NativeLineLayoutIndex](HostRequest{ kind: 'window_text_system.layout_index', window_id: window.window_id_value() })!
	return PaintIndex{ scene_index: window.next_frame.scene.len(), mouse_listeners_index: window.next_frame.mouse_listeners.len, input_handlers_index: window.next_frame.input_handlers.len, cursor_styles_index: window.next_frame.cursor_styles.len, accessed_element_states_index: window.next_frame.accessed_element_states.len, tab_handle_index: window.next_frame.tab_stops.paint_index(), line_layout_index: index }
}

pub fn (mut window Window) reuse_paint(range PaintRange, mut cx App) ! {
	window.next_frame.cursor_styles << window.rendered_frame.cursor_styles[range.start.cursor_styles_index..range.end.cursor_styles_index].clone()
	for index in range.start.input_handlers_index .. range.end.input_handlers_index {
		handler := window.rendered_frame.input_handlers[index]
		window.rendered_frame.input_handlers[index] = none
		window.next_frame.input_handlers << handler
	}
	for index in range.start.mouse_listeners_index .. range.end.mouse_listeners_index {
		listener := window.rendered_frame.mouse_listeners[index]
		window.rendered_frame.mouse_listeners[index] = none
		window.next_frame.mouse_listeners << listener
	}
	window.next_frame.accessed_element_states << window.rendered_frame.accessed_element_states[range.start.accessed_element_states_index..range.end.accessed_element_states_index].clone()
	window.next_frame.tab_stops.replay(range.start.tab_handle_index, range.end.tab_handle_index, &window.rendered_frame.tab_stops)
	cx.native_call(HostRequest{ kind: 'window_text_system.reuse_layouts', window_id: window.window_id_value(), payload: json2.encode(NativeLineLayoutRange{ start: range.start.line_layout_index.clone(), end: range.end.line_layout_index.clone() }) })!
	window.next_frame.scene.replay(range.start.scene_index, range.end.scene_index, &window.rendered_frame.scene)
}

pub fn (mut window Window) element_from_view(view_id u64, mut cx App) !NativeElement {
	return cx.native_value[NativeElement](HostRequest{ kind: 'view.into_any_element', window_id: window.window_id_value(), entity_id: view_id })!
}

pub fn (mut window Window) element_request_layout(element NativeElement, mut cx App) !u64 {
	callbacks := cx.render.element_callbacks(element.id) or { return error('native element ${element.id} has no lifecycle callbacks') }
	callback := callbacks.request_layout or { return error('native element request_layout callback is unavailable') }
	return callback(element.id, mut window, mut cx)!
}

pub fn (mut window Window) element_prepaint_root(element NativeElement, origin Point, available AvailableSize, mut cx App) ! {
	callbacks := cx.render.element_callbacks(element.id) or { return error('native element ${element.id} has no lifecycle callbacks') }
	callback := callbacks.prepaint_root or { return error('native element prepaint_as_root callback is unavailable') }
	callback(element.id, origin, available, mut window, mut cx)!
}

pub fn (mut window Window) element_layout_root(element NativeElement, available AvailableSize, mut cx App) !Size {
	callbacks := cx.render.element_callbacks(element.id) or { return error('native element ${element.id} has no lifecycle callbacks') }
	callback := callbacks.layout_root or { return error('native element layout_as_root callback is unavailable') }
	return callback(element.id, available, mut window, mut cx)!
}

pub fn (mut window Window) element_prepaint(element NativeElement, mut cx App) ! {
	callbacks := cx.render.element_callbacks(element.id) or { return error('native element ${element.id} has no lifecycle callbacks') }
	callback := callbacks.prepaint or { return error('native element prepaint callback is unavailable') }
	callback(element.id, mut window, mut cx)!
}

pub fn (mut window Window) element_paint(element NativeElement, mut cx App) ! {
	callbacks := cx.render.element_callbacks(element.id) or { return error('native element ${element.id} has no lifecycle callbacks') }
	callback := callbacks.paint or { return error('native element paint callback is unavailable') }
	callback(element.id, mut window, mut cx)!
}

struct DeferredPriority {
	index    int
	priority int
}

fn compare_deferred_priority(a &DeferredPriority, b &DeferredPriority) int {
	if a.priority < b.priority { return -1 }
	if a.priority > b.priority { return 1 }
	if a.index < b.index { return -1 }
	if a.index > b.index { return 1 }
	return 0
}

fn (window &Window) deferred_round_order(start int, end int) []int {
	mut entries := []DeferredPriority{}
	for index in start .. end {
		entries << DeferredPriority{ index: index, priority: window.next_frame.deferred_draws[index].priority }
	}
	// Stable ordering for equal priorities is represented explicitly by index.
	entries.sort_with_compare(compare_deferred_priority)
	return entries.map(it.index)
}

pub fn (window &Window) deferred_draw_traversal_order() []int {
	return window.deferred_round_order(0, window.next_frame.deferred_draws.len)
}

fn (mut window Window) run_deferred_prepaint(draw DeferredDraw, element NativeElement, mut cx App) !map[u64]bool {
	previous_accesses := cx.render.accessed_entities.clone()
	cx.render.accessed_entities = map[u64]bool{}
	defer {
		for entity, _ in previous_accesses { cx.render.accessed_entities[entity] = true }
	}
	window.render.rendered_entity_stack << draw.current_view
	window.render.rem_size_override_stack << draw.rem_size
	window.render.element_offset_stack << draw.absolute_offset
	defer {
		window.render.element_offset_stack.pop()
		window.render.rem_size_override_stack.pop()
		window.render.rendered_entity_stack.pop()
	}
	if mask := draw.content_mask {
		window.render.content_mask_stack << mask.intersect(window.content_mask(&cx))
		defer { window.render.content_mask_stack.pop() }
		window.element_prepaint(element, mut cx)!
	} else {
		window.element_prepaint(element, mut cx)!
	}
	return cx.render.accessed_entities.clone()
}

fn (mut window Window) run_deferred_paint(draw DeferredDraw, element NativeElement, mut cx App) !map[u64]bool {
	previous_accesses := cx.render.accessed_entities.clone()
	cx.render.accessed_entities = map[u64]bool{}
	defer {
		for entity, _ in previous_accesses { cx.render.accessed_entities[entity] = true }
	}
	window.render.rendered_entity_stack << draw.current_view
	window.render.rem_size_override_stack << draw.rem_size
	defer {
		window.render.rem_size_override_stack.pop()
		window.render.rendered_entity_stack.pop()
	}
	if mask := draw.content_mask {
		window.render.content_mask_stack << mask.intersect(window.content_mask(&cx))
		defer { window.render.content_mask_stack.pop() }
		window.element_paint(element, mut cx)!
	} else {
		window.element_paint(element, mut cx)!
	}
	return cx.render.accessed_entities.clone()
}

pub fn (mut window Window) prepaint_deferred_draws(mut cx App) ! {
	assert window.render.element_id_stack.ids.len == 0
	defer {
		window.render.element_id_stack.clear()
		window.render.text_style_stack.clear()
	}
	mut round_start := 0
	mut depth := 0
	for {
		round_end := window.next_frame.deferred_draws.len
		if round_start == round_end { break }
		assert depth < 10, 'Exceeded maximum (10) deferred depth'
		depth++
		order := window.deferred_round_order(round_start, round_end)
		// Process in place: all prepaint ranges must continue to index this same
		// vector, including nested draws appended while processing this round.
		for index in order {
			draw := window.next_frame.deferred_draws[index].clone()
			window.next_frame.deferred_draws[index].element = none
			window.render.element_id_stack = draw.element_id_stack.clone()
			window.render.text_style_stack = draw.text_style_stack.clone()
			window.next_frame.dispatch_tree.set_active_node(draw.parent_node)
			start := window.prepaint_index(mut cx)!
			if element := draw.element {
				accessed := window.run_deferred_prepaint(draw.clone(), element.clone(), mut cx)!
				window.next_frame.deferred_draws[index].accessed_entities = accessed
				window.next_frame.deferred_draws[index].element = element
			} else {
				for entity, _ in draw.accessed_entities {
					cx.render.accessed_entities[entity] = true
				}
				window.reuse_prepaint(draw.prepaint_range.clone(), mut cx)!
			}
			end := window.prepaint_index(mut cx)!
			window.next_frame.deferred_draws[index].prepaint_range = PrepaintRange{ start: start, end: end }
		}
		window.render.element_id_stack.clear()
		window.render.text_style_stack.clear()
		round_start = round_end
	}
}

pub fn (mut window Window) paint_deferred_draws(mut cx App) ! {
	assert window.render.element_id_stack.ids.len == 0
	if window.next_frame.deferred_draws.len == 0 { return }
	order := window.deferred_draw_traversal_order()
	mut draws := window.next_frame.deferred_draws.clone()
	window.next_frame.deferred_draws = []DeferredDraw{}
	defer {
		window.next_frame.deferred_draws = draws.clone()
		window.render.element_id_stack.clear()
	}
	for index in order {
		draw := draws[index].clone()
		window.render.element_id_stack = draw.element_id_stack.clone()
		window.next_frame.dispatch_tree.set_active_node(draw.parent_node)
		start := window.paint_index(mut cx)!
		if element := draw.element {
			accessed := window.run_deferred_paint(draw.clone(), element, mut cx)!
			for entity, _ in accessed { draws[index].accessed_entities[entity] = true }
		} else {
			window.reuse_paint(draw.paint_range.clone(), mut cx)!
		}
		end := window.paint_index(mut cx)!
		draws[index].paint_range = PaintRange{ start: start, end: end }
	}
}
