// SPDX-License-Identifier: Apache-2.0
module gpuiwindow

import json2

fn core_fixture_snapshot() PlatformWindowSnapshot {
	return PlatformWindowSnapshot{
		available:              true
		id:                     77
		title:                  'fixture'
		bounds:                 Bounds{ size: Size{ width: 800, height: 600 } }
		window_bounds:          WindowBounds{ bounds: Bounds{ size: Size{ width: 800, height: 600 } } }
		visual_viewport_bounds: Bounds{ size: Size{ width: 800, height: 600 } }
		content_size:           Size{ width: 800, height: 600 }
		scale_factor:           2
		display_id:             1
		active:                 true
		hovered:                true
		sprite_atlas_id:        71
		frame_waker:            72
		gpu:                    GpuSpecs{ payload: '{"device":"fixture"}' }
		debug_payload:          '{"native":true}'
	}
}

fn core_fixture_native(request &HostRequest, mut cx App) !HostReply {
	match request.kind {
		'entity.is_alive' { return HostReply{ payload: json2.encode(NativeBool{ value: true }) } }
		'platform.open_window', 'platform_window.snapshot' {
			return cx.reply(9001) or { error('missing fixture snapshot') }
		}
		'window_text_system.new', 'window_profiler.new' {
			return HostReply{ payload: json2.encode(NativeId{ value: 73 }) }
		}
		'dispatch_tree.new' {
			return HostReply{ payload: json2.encode(DispatchTree{ nodes: [DispatchNode{}], keymap_id: 74, actions_id: 75 }) }
		}
		'touch_gesture_recognizer.new_with_platform_tuning' {
			return HostReply{ payload: json2.encode(GestureState{ id: 76 }) }
		}
		'app.power_state' { return HostReply{ payload: json2.encode(NativePowerState{}) } }
		'platform_window.prepare_frame' {
			return HostReply{ payload: json2.encode(RenderBoolResult{}) }
		}
		'platform_window.take_input_handler' {
			return HostReply{ payload: json2.encode(NativePlatformInputHandlerResult{}) }
		}
		'scene.advance_animations' {
			input := json2.decode[NativeSceneAnimation](request.payload)!
			return HostReply{ payload: json2.encode(input.scene.clone()) }
		}
		'text_style.default' {
			return HostReply{ payload: json2.encode(TextStyle{ payload: 'base' }) }
		}
		'text_style.refine' {
			input := json2.decode[NativeStyleRefinement](request.payload)!
			return HostReply{ payload: json2.encode(TextStyle{ payload: input.style.payload + '/' + input.refinement.payload }) }
		}
		'platform.displays', 'app.displays_changed' {
			return HostReply{ payload: json2.encode(NativeDisplays{ displays: [DisplaySnapshot{ id: 2, refresh_interval_ns: 8_333_333 }], primary_display_id: 2 }) }
		}
		'tab_stop_map.next', 'tab_stop_map.prev' {
			return HostReply{ payload: json2.encode(NativeOptionalId{ value: 555 }) }
		}
		'native.execute_effects', 'native_view.end_composition_before_focusing',
		'native_view.sync_focus', 'taffy.clear_layout_cache', 'app.sync_window_update_entry',
		'platform_window.map_window', 'taffy.new', 'layout_engine.clear',
		'window_text_system.finish_frame', 'app.record_entities_accessed', 'platform_window.draw' {
			return HostReply{}
		}
		'app.notify' {
			cx.emit(HostEffect{ kind: 'fixture.notified', entity_id: request.entity_id })
			return HostReply{}
		}
		else { return error('unhandled fixture request ' + request.kind) }
	}
}

fn core_fixture_app() App {
	mut cx := App{ native_handler: core_fixture_native, core: CoreHost{ skip_drawing: true, accessibility_force_disabled: true, platform: .linux } }
	initialize_models(mut cx)
	cx.complete(9001, HostReply{ payload: json2.encode(core_fixture_snapshot()) })
	return cx
}

fn core_fixture_window(mut cx App) Window {
	return Window{
		state:          WindowState{ handle: AnyWindowHandle{ id: 7, type_key: 'Editor' }, viewport_size: Size{ width: 800, height: 600 }, active: true }
		invalidator:    WindowInvalidator.new(7, mut cx)
		rendered_frame: Frame{ dispatch_tree: DispatchTree{ nodes: [DispatchNode{}] } }
		next_frame:     Frame{ dispatch_tree: DispatchTree{ nodes: [DispatchNode{}] } }
	}
}

fn core_effect_count(cx &App, kind string) int {
	mut count := 0
	for effect in cx.effects { if effect.kind == kind { count++ } }
	return count
}

fn core_callback(input &CallbackInput, capture string, mut window Window, mut cx App) !CallbackReply {
	cx.emit(HostEffect{ kind: 'fixture.callback', text: capture.clone(), payload: input.data or { '' } })
	if capture == 'display' {
		assert window.refresh_interval(&cx) == ?i64(8_333_333)
	}
	if capture == 'enqueue' {
		next := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'next' })
		window.on_next_frame(next, mut cx)
	}
	return CallbackReply{ retain: capture != 'remove' }
}

fn test_default_bounds_cascade_handles_all_overflow_branches_and_preserves_kind() {
	display := DisplaySnapshot{ visible_bounds: Bounds{ origin: Point{ x: 100, y: 200 }, size: Size{ width: 1000, height: 800 } } }
	base := WindowBounds{ kind: .maximized, bounds: Bounds{ origin: Point{ x: 120, y: 240 }, size: Size{ width: 300, height: 400 } } }
	assert default_bounds(base, display.clone()).bounds.origin == Point{ x: 145, y: 265 }
	assert default_bounds(WindowBounds{ ...base, bounds: Bounds{ origin: Point{ x: 800, y: 240 }, size: base.bounds.size } }, display.clone()).bounds.origin == Point{ x: 100, y: 240 }
	assert default_bounds(WindowBounds{ ...base, bounds: Bounds{ origin: Point{ x: 120, y: 700 }, size: base.bounds.size } }, display.clone()).bounds.origin == Point{ x: 120, y: 200 }
	last := default_bounds(WindowBounds{ ...base, bounds: Bounds{ origin: Point{ x: 800, y: 700 }, size: base.bounds.size } }, display.clone())
	assert last.kind == .maximized && last.bounds.origin == display.visible_bounds.origin
	assert default_bounds(none, none).bounds == Bounds{ size: default_window_size }
}

fn test_constructor_resolves_display_preserves_native_values_and_registers_before_wake() {
	mut cx := core_fixture_app()
	cx.core.displays[1] = DisplaySnapshot{ id: 1, visible_bounds: Bounds{ size: Size{ width: 1600, height: 1200 } }, default_bounds: Bounds{ origin: Point{ x: 30, y: 40 }, size: Size{ width: 800, height: 600 } } }
	cx.core.primary_display_id = 1
	cx.core.active_window_placement = ActiveWindowPlacement{ display_id: 2, bounds: WindowBounds{ kind: .fullscreen } }
	mut window := Window.new(AnyWindowHandle{ id: 7, type_key: 'Editor' }, WindowOptions{ is_resizable: true, app_id: 'fixture.app' }, mut cx) or { panic(err) }
	open := json2.decode[NativeOpenWindow](cx.requests.filter(it.kind == 'platform.open_window')[0].payload) or { panic(err) }
	assert open.params.display_id == ?u64(1)
	assert open.params.bounds.origin == Point{ x: 55, y: 65 }
	assert open.params.is_resizable && open.params.app_id == ?string('fixture.app')
	assert window.state.scale_factor == 2 && window.state.display_id == ?u64(1)
	assert window.input.default_prevented && window.state.focus_enabled
	assert window.state.text_system_id == 73 && window.input.touch_gestures.id == 76
	assert window.rendered_frame.dispatch_tree.keymap_id == 74
	mut registered := false
	for effect in cx.effects {
		if effect.kind == 'platform_window.register_callback' && effect.text == 'request_frame' {
			registered = true
		}
		if effect.kind == 'callback.invoke' && effect.callback_id == 72 {
			assert registered
		}
	}
	assert registered
	assert window.native_snapshot(mut cx)!.title == 'fixture'
	assert window.native_snapshot(mut cx)!.title == 'fixture'
	assert cx.reply(9001) != none
}

fn test_constructor_missing_native_adapter_returns_error() {
	mut cx := App{}
	if _ := Window.new(AnyWindowHandle{ id: 7 }, WindowOptions{}, mut cx) {
		assert false
	} else {
		assert err.msg().contains('native adapter unavailable: platform.open_window')
	}
	assert 7 !in cx.core.windows_alive
}

fn test_visibility_queries_keep_cached_and_native_values_distinct() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.state.visibility = .hidden
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'visibility' })
	window.observe_window_visibility(callback, mut cx)
	cx.release_callback(callback)
	assert !window.is_visible()
	window.refresh_visibility(mut cx)!
	assert window.is_visible()
	window.refresh_visibility(mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 1
	debug := json2.decode[json2.Any](window.debug_state(mut cx)!)!
	assert debug.as_map()['scale_factor']!.as_map()['cached']!.f64() == 1
	assert debug.as_map()['scale_factor']!.as_map()['platform']!.f64() == 2
}

fn test_fully_visible_bounds_clamps_insets_and_intersects_visual_viewport() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	mut snapshot := core_fixture_snapshot()
	snapshot.insets = WindowInsets{ safe_area: Edges{ left: -10, top: 20, right: 30, bottom: 0 }, ime: Edges{ bottom: 250 } }
	snapshot.visual_viewport_bounds = Bounds{ origin: Point{ x: 5, y: 0 }, size: Size{ width: 790, height: 300 } }
	cx.complete(9001, HostReply{ payload: json2.encode(snapshot.clone()) })
	assert window.fully_visible_bounds(mut cx)! == Bounds{ origin: Point{ x: 5, y: 20 }, size: Size{ width: 765, height: 280 } }
	snapshot.insets.ime.left = 900
	cx.complete(9001, HostReply{ payload: json2.encode(snapshot.clone()) })
	assert window.fully_visible_bounds(mut cx)!.size.width == 0
}

fn test_focus_restore_skips_dead_or_unrendered_ancestors_and_balances_leases() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	mut ancestor := FocusHandle.new(mut cx)
	mut leaf := FocusHandle.new(mut cx)
	window.rendered_frame.dispatch_tree = DispatchTree{ nodes: [DispatchNode{ focus_id: ancestor.id }] }
	window.state.focus_lost_path = [ancestor.id, u64(999), leaf.id]
	mut restore := window.focus_lost_restore_target(mut cx) or { panic('missing ancestor') }
	assert restore.id == ancestor.id
	assert cx.models.focus_map.handles[ancestor.id].ref_count == 2
	restore.release(mut cx)
	window.focus(&leaf, mut cx)!
	assert window.state.focus_generation == 1
	window.focus(&leaf, mut cx)!
	assert window.state.focus_generation == 1
	window.disable_focus(mut cx)!
	assert window.state.focus == none && window.state.focus_generation == 2
	window.focus(&ancestor, mut cx)!
	assert window.state.focus == none
	ancestor.release(mut cx)
	leaf.release(mut cx)
	assert window.focus_lost_restore_target(mut cx) == none
}

fn test_pending_focus_listener_activation_and_unsubscription_release_callbacks() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'remove' })
	subscription, activation := window.new_focus_listener(callback, mut cx)
	cx.release_callback(callback)
	window.notify_observers('focus', CallbackInput{}, mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 0
	cx.activate_observer(activation)
	window.notify_observers('focus', CallbackInput{}, mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 1
	assert subscription !in cx.core.observers && callback !in cx.input.callbacks
}

fn test_deferred_callbacks_run_after_cycle_and_release_once_even_when_closed() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'defer' })
	window.defer_callback(callback, mut cx)
	assert core_effect_count(&cx, 'fixture.callback') == 0
	window.run_deferred(mut cx)!
	window.run_deferred(mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 1 && callback !in cx.input.callbacks
	closed := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'closed' })
	window.defer_callback(closed, mut cx)
	window.remove_window()
	window.run_deferred(mut cx)!
	assert closed !in cx.input.callbacks && core_effect_count(&cx, 'fixture.callback') == 1
}

fn test_frame_callbacks_are_drained_before_execution_and_new_callbacks_wait() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.invalidator.set_dirty(false, mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'enqueue' })
	window.on_next_frame(callback, mut cx)
	assert window.request_frame(RequestFrameOptions{}, mut cx)! == .idle
	assert core_effect_count(&cx, 'fixture.callback') == 1
	assert window.state.next_frame_callbacks.len == 1 && callback !in cx.input.callbacks
	window.request_frame(RequestFrameOptions{}, mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 2
	assert window.state.next_frame_callbacks.len == 0
}

fn test_idle_frame_does_not_consume_pacing_slot_or_schedule_more_frames() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.invalidator.set_dirty(false, mut cx)
	before := core_effect_count(&cx, 'platform_window.schedule_frame')
	assert window.request_frame(RequestFrameOptions{}, mut cx)! == .idle
	assert window.state.frame_pacer.last_frame_ns == none
	assert core_effect_count(&cx, 'platform_window.schedule_frame') == before
}

fn test_throttle_preserves_forced_render_and_required_presentation_bypasses_limit() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.state.active = false
	window.state.inactive_frame_interval = 100_000_000
	window.state.frame_pacer.last_frame_ns = 0
	cx.now_ns = 10_000_000
	assert window.request_frame(RequestFrameOptions{ force_render: true }, mut cx)! == .throttled
	assert window.state.deferred_force_render
	assert window.request_frame(RequestFrameOptions{ require_presentation: true }, mut cx)! == .drawn
	assert !window.state.deferred_force_render && !window.state.needs_present
	assert cx.models.arenas.current_arena == none
	arena := cx.models.arenas.arena(cx.models.app_arena_id) or { panic('missing arena') }
	assert arena.clear_requests == 1
}

fn test_high_rate_input_presents_clean_frame_and_respects_power_limits() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.invalidator.set_dirty(false, mut cx)
	window.state.input_rate_tracker.sustain_until_ns = 1_000_000
	assert window.request_frame(RequestFrameOptions{}, mut cx)! == .presented
	assert cx.requests.filter(it.kind == 'platform_window.draw').len == 1
	assert !window.state.needs_present
}

fn test_reentrant_ingress_preserves_force_without_accessing_app_and_takes_it_once() {
	mut ingress := PlatformCallbackIngress{ window_id: 7 }
	assert ingress.receive(PlatformEvent{ kind: 'request_frame', frame: RequestFrameOptions{ force_render: true } }, true).reentrant
	assert ingress.deferred_force_render
	first := ingress.receive(PlatformEvent{ kind: 'request_frame', frame: RequestFrameOptions{ force_render: true } }, false).forward or { panic('missing frame') }
	assert first.frame.force_render && !ingress.deferred_force_render
	next := ingress.receive(PlatformEvent{ kind: 'request_frame' }, false).forward or { panic('missing frame') }
	assert !next.frame.force_render
}

fn test_platform_close_and_accessibility_ingress_preserve_deferred_boundaries() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	cx.core.windows_alive[7] = true
	mut ingress := window.platform_ingress()
	assert ingress.receive(PlatformEvent{ kind: 'close' }, false).deferred
	assert !window.state.removed
	window.drain_platform_ingress(mut ingress, mut cx)!
	assert !window.state.removed
	window.run_deferred(mut cx)!
	assert window.state.removed && core_effect_count(&cx, 'system_tabs.remove_tab') == 1
	activation := ingress.receive(PlatformEvent{ kind: 'a11y_activate' }, false)
	assert activation.initial_tree != none && ingress.a11y_active
	assert ingress.receive(PlatformEvent{ kind: 'a11y_deactivate' }, false).deferred
	assert !ingress.a11y_active
}

fn test_display_observers_see_refreshed_app_display_state() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.state.display_id = 1
	mut native := core_fixture_snapshot()
	native.display_id = 2
	cx.complete(9001, HostReply{ payload: json2.encode(native) })
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'display' })
	window.observe_window_display(callback, mut cx)
	cx.release_callback(callback)
	window.display_changed(mut cx)!
	assert window.state.display_id == ?u64(2)
	assert core_effect_count(&cx, 'fixture.callback') == 1
	window.display_changed(mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 1
}

fn test_native_input_region_distinguishes_none_from_empty_and_snapshot_absence_is_error() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.set_input_region(none, mut cx)
	window.set_input_region([]Bounds{}, mut cx)
	regions := cx.effects.filter(it.kind == 'platform_window.set_input_region')
	assert regions[0].payload == '{"region":null}'
	assert regions[1].payload == '{"region":[]}'
	cx.native_handler = none
	if _ := window.bounds(mut cx) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}

fn core_root_builder(mut _window Window, mut _cx App) !NativeEntitySnapshot {
	return NativeEntitySnapshot{ id: 999, type_key: 'Editor', type_name: 'EditorView' }
}

fn test_root_lookup_distinguishes_absent_root_wrong_type_and_repeated_live_reads() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	assert !window.root('Editor', mut cx).has_root
	mut created_root := window.replace_root(core_root_builder, mut cx)!
	created_root.release(mut cx)
	assert window.root('Other', mut cx).has_root && window.root('Other', mut cx).entity == none
	mut first := window.root('Editor', mut cx).entity or { panic('missing root') }
	mut second := window.root('Editor', mut cx).entity or { panic('missing root') }
	assert first.id == 999 && second.id == 999
	first.release(mut cx)
	second.release(mut cx)
	assert cx.core.entities.len == 1 && cx.core.window_roots.len == 1
}

fn test_text_refinement_and_rem_overrides_preserve_stack_for_repeated_reads() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.render.text_style_stack = [TextStyleRefinement{ payload: 'a' },
		TextStyleRefinement{ payload: 'b' }]
	assert window.text_style(mut cx)!.payload == 'base/a/b'
	assert window.text_style(mut cx)!.payload == 'base/a/b'
	assert window.render.text_style_stack.len == 2
	window.set_rem_size(18)
	window.render.rem_size_override_stack = [f32(22), 24]
	assert window.rem_size() == 24
	window.render.rem_size_override_stack.clear()
	assert window.rem_size() == 18
}

fn test_animation_callback_notifies_exactly_once() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.invalidator.set_dirty(false, mut cx)
	window.render.rendered_entity_stack = [u64(987)]
	window.request_animation_frame(mut cx)
	window.render.rendered_entity_stack.clear()
	window.request_frame(RequestFrameOptions{}, mut cx)!
	assert cx.requests.filter(it.kind == 'app.notify').len == 1
	assert core_effect_count(&cx, 'app.notify') == 0
	assert core_effect_count(&cx, 'fixture.notified') == 1
}

fn test_event_subscriptions_filter_type_and_query_liveness_for_native_nonroot_entities() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'event' })
	window.subscribe(901, 'FirstEvent', callback, mut cx)
	window.subscribe(901, 'SecondEvent', callback, mut cx)
	cx.release_callback(callback)
	window.notify_observers('event', CallbackInput{ entity_id: 901, message: 'SecondEvent' }, mut cx)!
	assert core_effect_count(&cx, 'fixture.callback') == 1
	assert cx.core.observers.len == 2 && cx.core.entities.len == 0
	assert cx.requests.filter(it.kind == 'entity.is_alive').len == 1
}

fn core_queue_other_window(_input &CallbackInput, _capture string, mut _window Window, mut cx App) !CallbackReply {
	other := Window{ state: WindowState{ handle: AnyWindowHandle{ id: 8 } } }
	new_callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'new-other' })
	other.defer_callback(new_callback, mut cx)
	return CallbackReply{}
}

fn test_deferred_global_order_preserves_older_work_for_other_windows() {
	mut cx := core_fixture_app()
	mut first := core_fixture_window(mut cx)
	mut other := core_fixture_window(mut cx)
	other.state.handle.id = 8
	queue_new := cx.register_callback(RegisteredCallback{ callback: core_queue_other_window })
	old_other := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'old-other' })
	first.defer_callback(queue_new, mut cx)
	other.defer_callback(old_other, mut cx)
	first.run_deferred(mut cx)!
	assert cx.core.deferred_operations.len == 2
	assert cx.core.deferred_operations[0].callback_id == old_other
	other.run_deferred(mut cx)!
	callbacks := cx.effects.filter(it.kind == 'fixture.callback')
	assert callbacks.len == 2 && callbacks[0].text == 'old-other' && callbacks[1].text == 'new-other'
}

fn test_failed_deferred_appearance_does_not_discard_later_callbacks() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	window.queue_deferred(CoreOperation{ kind: 'appearance' }, mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback, capture: 'after-error' })
	window.defer_callback(callback, mut cx)
	cx.native_handler = none
	window.run_deferred(mut cx)!
	assert core_effect_count(&cx, 'log.error') == 1
	assert core_effect_count(&cx, 'fixture.callback') == 1
	assert cx.core.deferred_operations.len == 0 && callback !in cx.input.callbacks
}

fn core_focus_native(request &HostRequest, mut window Window, mut cx App) !HostReply {
	match request.kind {
		'native_view.end_composition_before_focusing' {
			assert window.state.focus == none
			cx.emit(HostEffect{ kind: 'fixture.composition_finished' })
		}
		'native_view.sync_focus' {
			assert window.state.focus != none
			assert core_effect_count(&cx, 'fixture.composition_finished') == 1
		}
		else { return error('unexpected window native callback') }
	}
	return HostReply{}
}

fn test_native_composition_finishes_before_focus_mutation() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	cx.core.native_window_handler = core_focus_native
	mut handle := FocusHandle.new(mut cx)
	window.focus(&handle, mut cx)!
	assert window.state.focus == ?u64(handle.id)
	assert window.state.focus_generation == 1
	handle.release(mut cx)
}

fn core_effect_barrier_native(request &HostRequest, mut cx App) !HostReply {
	if request.kind == 'native.execute_effects' {
		if _ := cx.flush_native_effects() {
			assert false
		} else {
			assert err.msg().contains('cannot reenter')
		}
		assert request.properties['effect_start'] == '0'
		assert request.properties['effect_end'] == '1'
		batch := json2.decode[[]HostEffect](request.payload)!
		assert batch.len == 1 && batch[0].kind == 'fixture.ordered-effect'
		if cx.core.app_id == 0 {
			cx.core.app_id = 1
			return error('fixture failed before executing batch')
		}
		cx.core.app_id = 2
		return HostReply{}
	}
	assert request.kind == 'fixture.query' && cx.core.app_id == 2
	return HostReply{}
}

fn test_native_effect_barrier_blocks_reentry_and_preserves_failed_batch_position() {
	mut cx := App{ native_handler: core_effect_barrier_native }
	cx.emit(HostEffect{ kind: 'fixture.ordered-effect' })
	if _ := cx.native_call(HostRequest{ kind: 'fixture.query' }) {
		assert false
	} else {
		assert err.msg().contains('failed before executing')
	}
	assert cx.executed_effects == 0 && !cx.executing_effect_batch
	cx.native_call(HostRequest{ kind: 'fixture.query' })!
	assert cx.executed_effects == 1 && !cx.executing_effect_batch
	assert cx.requests.filter(it.kind == 'native.execute_effects').len == 2
	assert cx.requests.filter(it.kind == 'fixture.query').len == 1
}

fn core_failed_constructor_native(request &HostRequest, mut cx App) !HostReply {
	if request.kind == 'window_text_system.new' { return error('fixture text allocation failure') }
	return core_fixture_native(request, mut cx)!
}

fn test_constructor_failure_releases_already_created_native_window() {
	mut cx := core_fixture_app()
	cx.native_handler = core_failed_constructor_native
	if _ := Window.new(AnyWindowHandle{ id: 7 }, WindowOptions{}, mut cx) {
		assert false
	} else {
		assert err.msg() == 'fixture text allocation failure'
	}
	assert core_effect_count(&cx, 'platform_window.release') == 1
	assert core_effect_count(&cx, 'window_native_state.release') == 1
	assert 7 !in cx.core.windows_alive
}

fn test_window_release_drops_owned_root_callbacks_and_native_state_once() {
	mut cx := core_fixture_app()
	mut window := core_fixture_window(mut cx)
	mut root := window.replace_root(core_root_builder, mut cx)!
	root.release(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: core_callback })
	window.on_next_frame(callback, mut cx)
	observer_callback := cx.register_callback(RegisteredCallback{ callback: core_callback })
	window.observe_window_visibility(observer_callback, mut cx)
	cx.release_callback(observer_callback)
	window.release(mut cx)
	window.release(mut cx)
	assert callback !in cx.input.callbacks && observer_callback !in cx.input.callbacks
	assert cx.core.window_roots.len == 0 && window.state.root_view == none
	assert core_effect_count(&cx, 'entity.retain') == 1
	assert core_effect_count(&cx, 'entity.release') == 2
	assert core_effect_count(&cx, 'window_native_state.release') == 1
}
