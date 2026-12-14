// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct NativePlatformInputHandlerResult {
pub mut:
	handler ?PlatformInputHandler
}

pub struct NativeFrameScene implements IClone {
pub mut:
	scene         Scene
	viewport_size Size
	scale_factor  f32
	mode          DebugFrameOverlayMode
}

pub struct NativeDrawPhases {
pub mut:
	request_layout_ns i64
	prepaint_ns       i64
	paint_ns          i64
}

pub struct NativeFrameDebugInfo {
pub mut:
	viewport_size  Size
	scale_factor   f32
	tab_stop_count int
}

pub struct NativeA11yFrameResult implements IClone {
pub mut:
	state       A11yState
	tree_update string
	node_count  int
}

pub struct NativeStretchLayout {
pub mut:
	layout_id    u64
	size         Size
	scale_factor f32
}

pub struct NativePresentRecord {
pub mut:
	start_ns        i64
	end_ns          i64
	active          bool
	animating       bool
	scene_animating bool
}

pub struct NativeProfilerEndDraw {
pub mut:
	dirty_at_ns   ?i64
	invalidations u64
}

pub struct NativeDurationResult {
pub mut:
	duration_ns i64
}

pub fn (mut window Window) draw(mut cx App) !ArenaClearNeeded {
	// Drain each profiled draw so an earlier frame's first invalidation time
	// cannot accidentally be attributed to this one.
	mut frame_dirty := FrameDirtyAccumulator{}
	if cx.core.profiler_enabled {
		frame_dirty = window.invalidator.take_frame_dirty(mut cx)
		cx.native_call(HostRequest{ kind: 'window_profiler.begin_draw', window_id: window.window_id_value() })!
	}
	// Every draw borrows this App's arena, including nested draws. On an error
	// the scope is balanced without fabricating a successfully completed frame.
	mut scope := ElementArenaScope.enter(cx.models.app_arena_id, mut cx)
	mut completed := false
	defer {
		scope.drop(mut cx, !completed)
		if !completed {
			window.invalidator.set_phase(.none, mut cx)
			window.invalidator.set_dirty(true, mut cx)
			window.state.focus_lost_path.clear()
		}
	}
	prepared := cx.native_value[RenderBoolResult](HostRequest{ kind: 'platform_window.prepare_frame', window_id: window.window_id_value() })!
	if prepared.value { window.refresh(mut cx) }
	window.invalidate_entities(mut cx)
	cx.render.accessed_entities.clear()
	if cx.core.debug_assertions {
		assert window.render.rendered_entity_stack.len == 0
	}
	window.invalidator.set_dirty(false, mut cx)
	window.render.requested_autoscroll = none

	// Restore the platform's previous handler into the last vacant slot. Its
	// index is part of cached paint ranges, so appending is only a fallback.
	taken := cx.native_value[NativePlatformInputHandlerResult](HostRequest{ kind: 'platform_window.take_input_handler', window_id: window.window_id_value() })!
	cx.set_input_handler(window.window_id_value(), none)
	if handler := taken.handler {
		mut restored := false
		for i := window.rendered_frame.input_handlers.len - 1; i >= 0; i-- {
			if window.rendered_frame.input_handlers[i] == none {
				window.rendered_frame.input_handlers[i] = handler
				restored = true
				break
			}
		}
		if !restored { window.rendered_frame.input_handlers << ?PlatformInputHandler(handler) }
	}
	if !cx.core.skip_drawing {
		cx.native_call(HostRequest{ kind: 'layout_engine.clear_if_scale_factor_changed', window_id: window.window_id_value(), number: window.state.scale_factor })!
		window.draw_roots(mut cx)!
		if cx.core.profiler_enabled {
			painted := cx.native_value[NativeFrameScene](HostRequest{ kind: 'debug_frame_overlay.paint', window_id: window.window_id_value(), payload: json2.encode(NativeFrameScene{ scene: window.next_frame.scene.clone(), viewport_size: window.state.viewport_size, scale_factor: window.state.scale_factor, mode: window.render.overlay_mode }) })!
			window.next_frame.scene = painted.scene.clone()
		}
	}
	window.render.dirty_views.clear()
	window.next_frame.window_active = window.state.active

	// Search for the last Some and take it in place. Cached paint ranges may
	// contain earlier None slots; popping would invalidate next frame's indices.
	mut handler := ?PlatformInputHandler(none)
	for i := window.next_frame.input_handlers.len - 1; i >= 0; i-- {
		if present := window.next_frame.input_handlers[i] {
			handler = present
			window.next_frame.input_handlers[i] = none
			break
		}
	}
	mut focused_text_input := ?u64(none)
	if input_handler := handler {
		accepts_callback := cx.render.input_handler_accepts or { return error('native input handler accepts_text_input callback is unavailable') }
		accepts := accepts_callback(input_handler, mut window, mut cx)!
		cx.native_call(HostRequest{ kind: 'platform_window.set_input_handler', window_id: window.window_id_value(), handler_id: input_handler.id, payload: json2.encode(input_handler) })!
		cx.set_input_handler(window.window_id_value(), input_handler)
		if accepts { focused_text_input = window.state.focus }
	}
	window.apply_text_input_configuration(mut cx)!
	previous_text_input := window.input.focused_text_input
	window.input.focused_text_input = focused_text_input
	if (previous_text_input != none) != (focused_text_input != none) {
		cx.emit(HostEffect{
			kind:      'platform_window.text_input_state_changed'
			window_id: window.window_id_value()
			text:      if focused_text_input != none {
				'focus_gained'
			} else {
				'focus_lost'
			}
		})
	}
	cx.native_call(HostRequest{ kind: 'layout_engine.clear', window_id: window.window_id_value() })!
	cx.native_call(HostRequest{ kind: 'window_text_system.finish_frame', window_id: window.window_id_value() })!
	window.next_frame.finish(mut window.rendered_frame)

	window.invalidator.set_phase(.focus, mut cx)
	previous_focus_path := window.rendered_frame.focus_path()
	previous_active := window.rendered_frame.window_active
	previous_frame := window.rendered_frame.clone()
	window.rendered_frame = window.next_frame.clone()
	window.next_frame = previous_frame
	window.render.scene_animation_interval = window.rendered_frame.scene.animation_frame_interval()
	window.next_frame.clear_with_callbacks(mut cx)
	current_focus_path := window.rendered_frame.focus_path()
	current_active := window.rendered_frame.window_active
	mut focus_before_listeners := window.state.focus
	if previous_focus_path != current_focus_path || previous_active != current_active {
		if previous_focus_path.len > 0 && current_focus_path.len == 0 {
			window.state.focus_lost_path = previous_focus_path.clone()
			window.notify_observers('focus_lost', CallbackInput{}, mut cx)!
			window.state.focus_lost_path.clear()
			// A fallback may target a view outside the drawn tree. Only later
			// focus-listener movement should schedule another frame, avoiding
			// repeated focus-lost fallback and an endless draw loop.
			focus_before_listeners = window.state.focus
		}
		event := WindowFocusEvent{
			previous_focus_path: if previous_active {
				previous_focus_path.clone()
			} else {
				[]u64{}
			}
			current_focus_path:  if current_active { current_focus_path.clone() } else { []u64{} }
		}
		window.notify_observers('focus', CallbackInput{ focus_event: event }, mut cx)!
	}
	if cx.core.debug_assertions {
		assert window.render.rendered_entity_stack.len == 0
	}
	window.record_entities_accessed(mut cx)!
	window.reset_cursor_style(mut cx)!
	window.render.refreshing = false
	window.invalidator.set_phase(.none, mut cx)
	// focus() suppresses refresh while drawing. A listener that forwards focus
	// to a panel therefore needs an explicit follow-up frame here.
	if window.state.focus != focus_before_listeners { window.refresh(mut cx) }
	window.state.needs_present = true
	if cx.core.profiler_enabled {
		interval := window.refresh_interval(&cx)
		cx.native_call(HostRequest{ kind: 'window_profiler.set_refresh_interval', window_id: window.window_id_value(), payload: json2.encode(interval) })!
		duration := cx.native_value[NativeDurationResult](HostRequest{ kind: 'window_profiler.end_draw', window_id: window.window_id_value(), payload: json2.encode(NativeProfilerEndDraw{ dirty_at_ns: frame_dirty.dirty_at_ns, invalidations: frame_dirty.invalidations }) })!
		cx.emit(HostEffect{ kind: 'debug_frame_overlay.record_frame', window_id: window.window_id_value(), duration_ns: duration.duration_ns })
	}
	completed = true
	return scope.exit(cx.models.app_arena_id, mut cx)
}

pub fn (mut window Window) record_entities_accessed(mut cx App) ! {
	entities := cx.render.accessed_entities.clone()
	cx.render.accessed_entities = map[u64]bool{}
	defer { cx.render.accessed_entities = entities.clone() }
	cx.native_call(HostRequest{ kind: 'app.record_entities_accessed', window_id: window.window_id_value(), entity_id: window.invalidator.id, ids: entities.keys() })!
}

pub fn (mut window Window) invalidate_entities(mut cx App) {
	views := window.invalidator.take_views(mut cx)
	for entity, _ in views { window.mark_view_dirty(entity) }
	window.invalidator.replace_views(map[u64]bool{}, mut cx)
}

pub fn (mut window Window) present(mut cx App) ! {
	start := cx.now_ns
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.foreground_turn.begin', window_id: window.window_id_value() })
	}
	defer {
		if cx.core.profiler_enabled {
			cx.emit(HostEffect{ kind: 'profiler.foreground_turn.end', window_id: window.window_id_value() })
		}
	}
	cx.native_call(HostRequest{ kind: 'platform_window.draw', window_id: window.window_id_value(), payload: json2.encode(window.rendered_frame.scene.clone()) })!
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'window_profiler.record_present', window_id: window.window_id_value(), payload: json2.encode(NativePresentRecord{ start_ns: start, end_ns: cx.now_ns, active: window.state.active, animating: window.state.next_frame_callbacks.len > 0 || window.render.scene_animation_interval != none, scene_animating: window.render.scene_animation_interval != none }) })
	}
	window.state.needs_present = false
	cx.emit(HostEffect{ kind: 'profiling.finish_frame', window_id: window.window_id_value() })
}

pub fn (window &Window) input_latency_snapshot(mut cx App) !RenderNativePayload {
	if !cx.core.profiler_enabled { return error('input latency profiling is disabled') }
	return cx.native_value[RenderNativePayload](HostRequest{ kind: 'window_profiler.input_latency_snapshot', window_id: window.window_id_value() })!
}

pub fn (window &Window) frame_duration_snapshot(mut cx App) !RenderNativePayload {
	if !cx.core.profiler_enabled { return error('frame duration profiling is disabled') }
	return cx.native_value[RenderNativePayload](HostRequest{ kind: 'window_profiler.frame_duration_snapshot', window_id: window.window_id_value() })!
}

pub fn (window &Window) debug_frame_overlay_mode() DebugFrameOverlayMode {
	return window.render.overlay_mode
}

pub fn (mut window Window) set_debug_frame_overlay_mode(mode DebugFrameOverlayMode, mut cx App) {
	window.render.overlay_mode = mode
	cx.emit(HostEffect{ kind: 'debug_frame_overlay.set_mode', window_id: window.window_id_value(), text: mode.str() })
	window.refresh(mut cx)
}

pub fn (mut window Window) cycle_debug_frame_overlay_mode(mut cx App) {
	window.set_debug_frame_overlay_mode(window.render.overlay_mode.next(), mut cx)
}

pub fn (mut window Window) reset_debug_frame_overlay_stats(mut cx App) {
	cx.emit(HostEffect{ kind: 'debug_frame_overlay.reset_stats', window_id: window.window_id_value() })
	window.refresh(mut cx)
}

fn (mut window Window) sync_a11y_active_flag(mut cx App) ! {
	active := cx.native_value[RenderBoolResult](HostRequest{ kind: 'a11y.sync_active_flag', window_id: window.window_id_value() })!
	window.input.a11y.active = active.value
}

fn (mut window Window) stretch_layout(layout_id u64, size Size, mut cx App) ! {
	cx.native_call(HostRequest{ kind: 'layout_engine.stretch_auto_size_to_fill', window_id: window.window_id_value(), payload: json2.encode(NativeStretchLayout{ layout_id: layout_id, size: size, scale_factor: window.state.scale_factor }) })!
}

pub fn (mut window Window) draw_roots(mut cx App) ! {
	window.invalidator.set_phase(.prepaint, mut cx)
	window.render.tooltip_bounds = none
	window.sync_a11y_active_flag(mut cx)!
	if window.input.a11y.active {
		begun := cx.native_value[NativeA11yFrameResult](HostRequest{ kind: 'a11y.begin_frame', window_id: window.window_id_value() })!
		window.replace_a11y_state(begun.state.clone(), mut cx)
	}
	inspector_width := 30 * window.rem_size()
	inspector_enabled := cx.core.inspector_enabled || cx.core.debug_assertions
	mut root_size := window.state.viewport_size
	if inspector_enabled && window.input.inspector != none {
		root_size.width = f32_max(0, root_size.width - inspector_width)
	}
	// Like a web root, an auto-sized window root stretches to the viewport.
	request_layout_start := cx.now_ns
	root_view := window.state.root_view or { return error('window has no root view') }
	root_element := window.element_from_view(root_view, mut cx)!
	root_layout := window.element_request_layout(root_element.clone(), mut cx)!
	prepaint_start := cx.now_ns
	window.stretch_layout(root_layout, root_size, mut cx)!
	window.element_prepaint_root(root_element.clone(), Point{}, AvailableSize.definite(root_size), mut cx)!
	mut inspector_element := ?NativeElement(none)
	if inspector_enabled {
		inspector := window.prepaint_inspector(inspector_width, mut cx)!
		inspector_element = inspector.value
	}
	window.prepaint_deferred_draws(mut cx)!
	mut prompt_element := ?NativeElement(none)
	mut drag_element := ?NativeElement(none)
	mut tooltip_element := ?NativeElement(none)
	if prompt := window.input.prompt {
		prompt_element = window.prepaint_root_prompt(prompt, root_size, mut cx)!
	} else if drag := cx.take_active_drag() {
		drag_element = window.prepaint_root_drag(drag, mut cx)!
	} else {
		tooltip := window.prepaint_tooltip(mut cx)!
		tooltip_element = tooltip.value
	}
	window.input.mouse_hit_test = window.next_frame.hit_test(window.input.mouse_position)
	paint_start := cx.now_ns
	window.invalidator.set_phase(.paint, mut cx)
	window.element_paint(root_element, mut cx)!
	if inspector_enabled { window.paint_inspector(inspector_element, mut cx)! }
	window.paint_deferred_draws(mut cx)!
	if element := prompt_element {
		window.element_paint(element, mut cx)!
	} else if element := drag_element {
		window.element_paint(element, mut cx)!
	} else if element := tooltip_element {
		window.element_paint(element, mut cx)!
	}
	if inspector_enabled { window.paint_inspector_hitbox(mut cx)! }
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'window_profiler.record_draw_phases', window_id: window.window_id_value(), payload: json2.encode(NativeDrawPhases{ request_layout_ns: prepaint_start - request_layout_start, prepaint_ns: paint_start - prepaint_start, paint_ns: cx.now_ns - paint_start }) })
	}
	// Accessibility can be activated or deactivated during a frame. Always
	// finish an active builder; only send its update if it is still active.
	was_active := window.input.a11y.active
	window.sync_a11y_active_flag(mut cx)!
	if was_active {
		update := cx.native_value[NativeA11yFrameResult](HostRequest{ kind: 'a11y.end_frame', window_id: window.window_id_value(), payload: json2.encode(NativeFrameDebugInfo{ viewport_size: window.state.viewport_size, scale_factor: window.state.scale_factor, tab_stop_count: window.next_frame.tab_stops.tab_stop_count() }) })!
		should_send := window.input.a11y.active
		window.replace_a11y_state(update.state.clone(), mut cx)
		if should_send {
			cx.emit(HostEffect{ kind: 'log.debug', message: 'Sending a11y tree update: ${update.node_count} nodes' })
			cx.emit(HostEffect{ kind: 'platform_window.a11y_tree_update', window_id: window.window_id_value(), payload: update.tree_update.clone() })
		}
	}
}

fn (mut window Window) prepaint_root_prompt(prompt RenderablePromptHandle, root_size Size, mut cx App) !NativeElement {
	window.input.prompt = none
	defer { window.input.prompt = prompt }
	element := window.element_from_view(prompt.view_id, mut cx)!
	layout_id := window.element_request_layout(element.clone(), mut cx)!
	window.stretch_layout(layout_id, root_size, mut cx)!
	window.element_prepaint_root(element.clone(), Point{}, AvailableSize.definite(root_size), mut cx)!
	return element
}

fn (mut window Window) prepaint_root_drag(drag ActiveDrag, mut cx App) !NativeElement {
	defer { cx.set_active_drag(drag.clone()) }
	element := window.element_from_view(drag.view_id, mut cx)!
	window.element_prepaint_root(element.clone(), window.input.mouse_position.sub(drag.cursor_offset), AvailableSize.minimum(), mut cx)!
	return element
}

pub fn (mut window Window) prepaint_tooltip(mut cx App) !OptionalNativeElement {
	// Index the requests rather than borrowing the vector across callbacks.
	for index := window.next_frame.tooltip_requests.len - 1; index >= 0; index-- {
		request := window.next_frame.tooltip_requests[index] or {
			cx.log_error('Unexpectedly absent TooltipRequest')
			continue
		}
		element := window.element_from_view(request.tooltip.view_id, mut cx)!
		mouse := request.tooltip.mouse_position
		size := window.element_layout_root(element.clone(), AvailableSize.minimum(), mut cx)!
		mut bounds := Bounds{ origin: mouse.add(Point{ x: 1, y: 1 }), size: size }
		window_bounds := Bounds{ size: window.state.viewport_size }
		if bounds.right() > window_bounds.right() {
			x := mouse.x - bounds.size.width - 1
			bounds.origin.x = if x >= 0 {
				x
			} else {
				f32_max(0, bounds.origin.x - bounds.right() - window_bounds.right())
			}
		}
		if bounds.bottom() > window_bounds.bottom() {
			y := mouse.y - bounds.size.height - 1
			bounds.origin.y = if y >= 0 {
				y
			} else {
				f32_max(0, bounds.origin.y - bounds.bottom() - window_bounds.bottom())
			}
		}
		// A tooltip may remain active while its owner is not painted and has no
		// mouse listeners. Update visibility here using the actual callback.
		callback := cx.render.tooltip_callbacks[request.tooltip.visibility_callback] or { return error('tooltip visibility callback is unavailable') }
		if !callback(request.tooltip.visibility_callback, bounds, mut window, mut cx)! { continue }
		window.render.element_offset_stack << bounds.origin
		window.element_prepaint(element.clone(), mut cx) or {
			window.render.element_offset_stack.pop()
			return err
		}
		window.render.element_offset_stack.pop()
		window.render.tooltip_bounds = TooltipBounds{ id: request.id, bounds: bounds }
		return OptionalNativeElement{ value: element }
	}
	return OptionalNativeElement{}
}
