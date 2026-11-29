// SPDX-License-Identifier: Apache-2.0
module gpuiwindow

fn test_frame_pacer_keeps_cadence_with_tolerance_and_restarts_after_large_delays() {
	mut pacer := FramePacer{}
	assert !pacer.should_defer(0, 20_000_000)
	assert pacer.should_defer(18_999_999, 20_000_000)
	assert pacer.last_frame_ns == ?i64(0)
	assert !pacer.should_defer(19_000_000, 20_000_000)
	assert pacer.last_frame_ns == ?i64(20_000_000)
	assert !pacer.should_defer(45_000_000, 20_000_000)
	assert pacer.last_frame_ns == ?i64(40_000_000)
	assert !pacer.should_defer(65_000_001, 20_000_000)
	assert pacer.last_frame_ns == ?i64(65_000_001)
	assert !pacer.should_defer(66_000_000, none)
	assert pacer.last_frame_ns == ?i64(66_000_000)
}

fn test_minimum_frame_interval_uses_longest_eligible_constraint() {
	assert minimum_frame_interval(false, true, 30, 40, 50, true, true) == none
	assert minimum_frame_interval(true, false, 60, 40, 50, false, false) == none
	assert minimum_frame_interval(true, true, 60, 40, 50, true, true) == ?i64(60)
	assert minimum_frame_interval(true, false, 60, 40, 50, true, true) == ?i64(50)
	assert minimum_frame_interval(true, false, 60, 40, 50, false, true) == ?i64(40)
}

fn test_input_rate_threshold_pruning_and_sustain_boundary() {
	mut tracker := InputRateTracker.new(0)
	for index in 0 .. 5 { tracker.record_input(i64(index) * 10_000_000) }
	assert !tracker.is_high_rate(40_000_000)
	tracker.record_input(100_000_000)
	assert tracker.timestamps.len == 6
	assert tracker.is_high_rate(1_099_999_999)
	assert !tracker.is_high_rate(1_100_000_000)
	tracker.prune_old_timestamps(100_000_001)
	assert tracker.timestamps == [i64(10_000_000), 20_000_000, 30_000_000, 40_000_000, 100_000_000]
	tracker.record_input(1_200_000_000)
	assert tracker.timestamps == [i64(1_200_000_000)]
	assert !tracker.is_high_rate(1_200_000_000)
}

fn test_pending_timeout_pause_resume_cancels_displaced_owners_and_timers() {
	mut cx := App{}
	mut timeout := PendingInputTimeout{
		duration_ns:  100
		remaining_ns: 100
		state:        PendingInputTimeoutState{ started_at_ns: 10, task_id: 81 }
	}
	assert timeout.status().remaining(35) == 75
	assert timeout.pause(PendingInputTimeoutPause{ owner_id: 7, release_subscription: 91 }, 35, mut cx)
	assert timeout.remaining_ns == 75
	assert timeout.pause_owner_id() == ?u64(7)
	assert timeout.status().remaining(1000) == 75
	assert !timeout.pause(PendingInputTimeoutPause{ owner_id: 8, release_subscription: 92 }, 40, mut cx)
	assert !timeout.resume(8, 50, 82, mut cx)
	assert timeout.pause_owner_id() == ?u64(7)
	assert timeout.resume(7, 60, 83, mut cx)
	assert !timeout.is_paused()
	assert timeout.status().remaining(100) == 35
	assert timeout.status().remaining(200) == 0
	assert model_effects_of_kind(&cx, 'task.cancel') == [u64(81), 82]
	assert model_effects_of_kind(&cx, 'subscription.cancel') == [u64(92), 91]
	timeout.reset_duration(250)
	assert timeout.status().duration() == 250
	assert timeout.remaining_ns == 250
	assert timeout.state.started_at_ns == 60
}

fn model_effects_of_kind(cx &App, kind string) []u64 {
	mut ids := []u64{}
	for effect in cx.effects { if effect.kind == kind { ids << effect.id } }
	return ids
}

fn test_element_ids_preserve_variants_display_and_cached_prefixes() {
	assert ElementId.from_i32(-1).number == ~u64(0)
	assert ElementId.from_named_child(ElementId.from_named_u64('view', 3), 'child').str() == 'view-3-child'
	assert ElementId.from_location(CodeLocation{ file: 'a.v', line: 12, column: 5 }).str() == 'a.v:12:5'
	assert ElementId.from_uuid([u8(0), 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 255]!).str() == '00010203-0405-0607-0809-0a0b0c0d0eff'
	assert ElementId.from_opaque([u8(0), 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
		17, 254, 255]!).str() == '[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, a, b, c, d, e, f, 10, 11, fe, ff]'
	assert ElementId.from_string('12').key() != ElementId.from_u64(12).key()
	assert ElementId.from_path('x').key() != ElementId.from_string('x').key()
	assert ElementId.from_string('kept').try_into_string()! == 'kept'
	if _ := ElementId.from_u64(1).try_into_string() {
		assert false
	} else {
		assert err.msg() == 'element id is not string'
	}
	mut stack := ElementIdStack{}
	stack.push(ElementId.from_string('a:1'))
	prefix := stack.hash()
	stack.push(ElementId.from_named_u64('b', 2))
	snapshot := stack.global_id()
	assert snapshot.ids.len == 2
	assert snapshot.key() == stack.hash()
	assert (stack.pop() or { panic('missing ID') }).str() == 'b-2'
	assert stack.hash() == prefix
	assert snapshot.ids.len == 2
	assert snapshot.key() != stack.hash()
	stack.clear()
	assert stack.pop() == none
	assert stack.hash() == ''
}

fn test_invalidator_retains_shared_registry_and_records_dirty_transitions() {
	mut cx := App{ now_ns: 100, core: CoreHost{ profiler_enabled: true, debug_assertions: true } }
	invalidator := WindowInvalidator.new(42, mut cx)
	other := invalidator
	assert invalidator.is_dirty(&cx)
	invalidator.set_platform_waker(500, mut cx)
	assert cx.effects.len == 1
	invalidator.set_dirty(false, mut cx)
	assert !other.is_dirty(&cx)
	assert other.invalidate_view(10, mut cx)
	cx.now_ns = 200
	assert other.invalidate_view(11, mut cx)
	assert invalidator.update_count(&cx) == 2
	assert invalidator.is_dirty(&cx)
	assert invalidator.is_dirty(&cx)
	assert cx.effects.filter(it.kind == 'callback.invoke').len == 2
	assert cx.effects.filter(it.kind == 'profiler.frame_pending').len == 1
	invalidator.set_phase(.paint, mut cx)
	invalidator.debug_assert_paint(&cx)
	assert !invalidator.invalidate_view(12, mut cx)
	assert invalidator.update_count(&cx) == 3
	dirty := invalidator.take_frame_dirty(mut cx)
	assert dirty.dirty_at_ns == ?i64(100)
	assert dirty.invalidations == 2
	assert invalidator.take_frame_dirty(mut cx).dirty_at_ns == none
	views := invalidator.take_views(mut cx)
	assert views.len == 3 && u64(10) in views && u64(11) in views && u64(12) in views
	assert invalidator.take_views(mut cx).len == 0
	invalidator.replace_views(views.clone(), mut cx)
	assert invalidator.take_views(mut cx) == views
	invalidator.set_phase(.none, mut cx)
	assert invalidator.not_drawing(&cx)
}

fn test_focus_owned_leases_release_once_and_weak_upgrade_never_resurrects() {
	mut cx := App{}
	mut handle := FocusHandle.new(mut cx)
	id := handle.id
	handle.tab_index(-4, mut cx)
	handle.tab_stop(true, mut cx)
	weak := handle.downgrade()
	mut retained := handle.retain(mut cx)
	assert retained.tab_index_value == -4 && retained.tab_stop_value
	mut snapshot := handle.clone()
	assert !snapshot.owned_lease
	assert cx.models.focus_map.handles[id].ref_count == 2
	snapshot.release(mut cx)
	assert cx.models.focus_map.handles[id].ref_count == 2
	handle.release(mut cx)
	handle.release(mut cx)
	assert cx.models.focus_map.handles[id].ref_count == 1
	mut upgraded := weak.upgrade(mut cx) or { panic('live focus not upgraded') }
	assert cx.models.focus_map.handles[id].ref_count == 2
	upgraded.release(mut cx)
	retained.release(mut cx)
	assert cx.models.focus_map.handles[id].ref_count == 0
	assert cx.models.focus_map.dropped_handles == [id]
	assert weak.upgrade(mut cx) == none
	assert FocusHandle.for_id(id, mut cx) == none
	assert snapshot.equals_weak(&weak)
	assert (WeakFocusHandle{ id: id, registry_id: cx.models.focus_map.registry_id + 1 }).upgrade(mut cx) == none
}

fn test_focus_ancestry_and_transition_event_paths() {
	mut cx := App{}
	mut parent := FocusHandle.new(mut cx)
	mut child := FocusHandle.new(mut cx)
	window := Window{
		state:          WindowState{ focus: child.id }
		rendered_frame: Frame{
			focus:         child.id
			dispatch_tree: DispatchTree{
				nodes: [DispatchNode{ focus_id: parent.id },
					DispatchNode{ parent: 0, focus_id: child.id }]
			}
		}
	}
	assert parent.contains_focused(&window, &cx)
	assert child.within_focused(&window, &cx)
	assert parent.contains(&child, &window)
	assert child.is_rendered(&window)
	assert window.rendered_frame.focus_path() == [parent.id, child.id]
	event := WindowFocusEvent{
		previous_focus_path: [parent.id]
		current_focus_path:  [
			parent.id,
			child.id,
		]
	}
	assert event.is_focus_in(child.id)
	assert !event.is_focus_out(parent.id)
	child.release(mut cx)
	assert !parent.contains_focused(&window, &cx)
	parent.release(mut cx)
}

fn model_test_hitbox(id u64, behavior HitboxBehavior) Hitbox {
	return Hitbox{ id: id, behavior: behavior, bounds: Bounds{ size: Size{ width: 20, height: 20 } }, content_mask: ContentMask{ bounds: Bounds{ size: Size{ width: 10, height: 10 } } } }
}

fn test_frame_hit_test_preserves_scroll_below_hover_block_and_stops_mouse_block() {
	mut frame := Frame{
		hitboxes: [model_test_hitbox(1, .normal), model_test_hitbox(2, .block_mouse_except_scroll),
			model_test_hitbox(3, .normal)]
	}
	result := frame.hit_test(Point{ x: 5, y: 5 })
	assert result.ids == [u64(3), 2, 1]
	assert result.hover_hitbox_count == 2
	assert frame.hit_test(Point{ x: 15, y: 5 }).ids.len == 0
	frame.hitboxes[1].behavior = .block_mouse
	blocked := frame.hit_test(Point{ x: 5, y: 5 })
	assert blocked.ids == [u64(3), 2] && blocked.hover_hitbox_count == 2
	mut window := Window{ input: InputState{ mouse_hit_test: result.clone(), last_input_modality: .keyboard } }
	assert !(HitboxId{ value: 3 }).is_hovered(&window)
	assert (HitboxId{ value: 3 }).is_hovered_ignoring_last_input(&window)
	assert !(HitboxId{ value: 1 }).is_hovered_ignoring_last_input(&window)
	assert (HitboxId{ value: 1 }).should_handle_scroll(&window)
	window.input.captured_hitbox = 99
	assert (HitboxId{ value: 99 }).is_hovered(&window)
	assert (HitboxId{ value: ~u64(0) }).next().value == 0
}

fn test_frame_cursor_global_request_overrides_later_hover_candidate() {
	window := Window{ input: InputState{ mouse_hit_test: HitTest{ ids: [u64(9)], hover_hitbox_count: 1 } } }
	mut frame := Frame{
		cursor_styles: [CursorStyleRequest{ style: 'crosshair' },
			CursorStyleRequest{ hitbox_id: 9, style: 'pointer' }]
	}
	assert frame.cursor_style(&window) == ?string('crosshair')
	frame.cursor_styles.delete(0)
	assert frame.cursor_style(&window) == ?string('pointer')
	frame.cursor_styles << CursorStyleRequest{ hitbox_id: 8, style: 'hidden' }
	assert frame.cursor_style(&window) == ?string('pointer')
}

fn test_frame_finish_moves_only_accessed_states_and_snapshots_retain_values() {
	mut previous := Frame{
		element_states: {
			'retained': ElementStateBox{ type_name: 'value', payload: 'old' }
			'unused':   ElementStateBox{ type_name: 'value', payload: 'discard' }
		}
	}
	snapshot := previous.clone()
	mut next := Frame{
		window_active:           true
		focus:                   7
		accessed_element_states: [
			'retained',
			'missing',
		]
		element_states:          {
			'new': ElementStateBox{ type_name: 'value', payload: 'fresh' }
		}
	}
	next.finish(mut previous)
	assert next.scene.finalized
	assert next.element_states.len == 2
	assert next.element_states['retained'].payload == 'old'
	assert previous.element_states.len == 1 && 'unused' in previous.element_states
	assert snapshot.element_states.len == 2 && snapshot.element_states['retained'].payload == 'old'
	next.clear()
	assert next.window_active
	assert next.focus == none && next.element_states.len == 0 && !next.scene.finalized
	assert snapshot.element_states['retained'].payload == 'old'
}

fn model_frame_callback(_input &CallbackInput, capture string, mut window Window, mut cx App) !CallbackReply {
	window.state.focus_generation++
	cx.now_ns++
	return CallbackReply{ data: capture }
}

fn test_frame_callback_clear_releases_real_owners_and_preserves_shared_delegates() {
	mut cx := App{}
	base := cx.register_callback(RegisteredCallback{ callback: model_frame_callback, capture: 'retained closure' })
	wrapped := cx.register_callback(RegisteredCallback{ delegate: base })
	cx.retain_callback(base)
	mut first := Frame{ mouse_listeners: [?u64(wrapped)], dispatch_tree: DispatchTree{ nodes: [DispatchNode{ key_listeners: [base] }] } }
	// A real cached copy owns an additional reference; a captured Frame
	// descriptor alone does not. Clearing the old frame must not kill reuse.
	cx.retain_callback(wrapped)
	cx.retain_callback(base)
	mut second := Frame{ mouse_listeners: [?u64(wrapped)], dispatch_tree: DispatchTree{ nodes: [DispatchNode{ action_listeners: [DispatchActionListener{ callback_id: base }] }] } }
	snapshot := first.clone()
	assert cx.input.callback_refcounts[base] == 4
	assert cx.input.callback_refcounts[wrapped] == 2
	first.clear_with_callbacks(mut cx)
	first.clear_with_callbacks(mut cx)
	assert cx.input.callback_refcounts[base] == 3
	assert cx.input.callback_refcounts[wrapped] == 1
	mut window := Window{}
	assert window.invoke_callback(wrapped, CallbackInput{}, mut cx)!.data == ?string('retained closure')
	assert window.state.focus_generation == 1 && cx.now_ns == 1
	assert snapshot.input_callback_ids() == [wrapped, base]
	second.clear_with_callbacks(mut cx)
	assert wrapped !in cx.input.callbacks
	assert cx.input.callback_refcounts[base] == 1
	assert window.invoke_callback(base, CallbackInput{}, mut cx)!.data == ?string('retained closure')
	cx.release_callback(base)
	assert base !in cx.input.callbacks && cx.input.callback_refcounts.len == 0
}

fn test_frame_native_state_transfer_drops_only_discarded_owners_once() {
	mut cx := App{}
	mut previous := Frame{
		element_states: {
			'kept':   ElementStateBox{ type_name: 'opaque', native_id: 501 }
			'unused': ElementStateBox{ type_name: 'entity', entity_id: 502 }
		}
	}
	mut next := Frame{ accessed_element_states: ['kept'] }
	next.finish(mut previous)
	previous.clear_with_callbacks(mut cx)
	assert cx.effects.len == 1
	assert cx.effects[0].kind == 'entity.release' && cx.effects[0].entity_id == 502
	assert next.element_states['kept'].native_id == ?u64(501)
	next.clear_with_callbacks(mut cx)
	next.clear_with_callbacks(mut cx)
	assert cx.effects.len == 2
	assert cx.effects[1].kind == 'element_state.drop' && cx.effects[1].entity_id == 501
}

fn test_frame_clear_drops_remaining_input_handlers_and_preserves_transferred_owners() {
	mut cx := App{}
	for id in [u64(11), 22, 33] { cx.input.input_handler_callbacks[id] = InputHandlerCallbacks{} }
	mut old := Frame{
		element_states: {
			'state': ElementStateBox{ type_name: 'opaque', native_id: 44 }
		}
		input_handlers: [?PlatformInputHandler(PlatformInputHandler{ id: 11 }), ?PlatformInputHandler(PlatformInputHandler{ id: 22 }),
			?PlatformInputHandler(PlatformInputHandler{ id: 33 })]
	}
	mut next := Frame{ input_handlers: [old.input_handlers[1]] }
	old.input_handlers[1] = none
	cx.set_input_handler(7, old.input_handlers[2])
	old.input_handlers[2] = none
	old.clear_with_callbacks(mut cx)
	old.clear_with_callbacks(mut cx)
	assert cx.effects.len == 2
	assert cx.effects[0].kind == 'element_state.drop' && cx.effects[0].entity_id == 44
	assert cx.effects[1].kind == 'input_handler.release' && cx.effects[1].handler_id == 11
	assert u64(11) !in cx.input.input_handler_callbacks
	assert u64(22) in cx.input.input_handler_callbacks && u64(33) in cx.input.input_handler_callbacks
	assert (cx.input.input_handler(7) or { panic('native owner disappeared') }).id == 33
	next.clear_with_callbacks(mut cx)
	assert cx.effects.len == 3 && cx.effects[2].handler_id == 22
	assert u64(22) !in cx.input.input_handler_callbacks
	assert u64(33) in cx.input.input_handler_callbacks
}

fn model_arena_callback(id u64, mut cx App) u64 {
	cx.now_ns++
	return id
}

fn test_arena_nested_distinct_ids_restore_active_identity_and_clear_own_arena() {
	mut cx := App{}
	initialize_models(mut cx)
	first := cx.models.app_arena_id
	second := cx.allocate_id()
	cx.models.arenas.records[second] = ArenaState{ id: second }
	assert !draw_in_progress(&cx)
	assert with_element_arena[u64](model_arena_callback, mut cx) == cx.models.arenas.fallback_arena_id
	mut outer := ElementArenaScope.enter(first, mut cx)
	assert draw_in_progress(&cx)
	mut inner := ElementArenaScope.enter(second, mut cx)
	assert with_element_arena[u64](model_arena_callback, mut cx) == second
	mut inner_clear := inner.exit(second, mut cx)
	assert cx.models.arenas.current_arena == ?u64(first)
	assert cx.models.arenas.records[first].scope_depth == 1
	assert cx.models.arenas.records[second].scope_depth == 0
	cx.models.app_arena_id = second
	inner_clear.clear(mut cx)
	cx.models.app_arena_id = first
	mut outer_clear := outer.exit(first, mut cx)
	assert !draw_in_progress(&cx)
	outer_clear.clear(mut cx)
	assert cx.models.arenas.records[first].clear_requests == 1
	assert cx.models.arenas.records[second].clear_requests == 1
	assert cx.now_ns == 2
}

fn test_arena_nested_same_id_defers_clear_and_error_cleanup_balances_depth() {
	mut cx := App{}
	initialize_models(mut cx)
	id := cx.models.app_arena_id
	mut outer := ElementArenaScope.enter(id, mut cx)
	mut inner := ElementArenaScope.enter(id, mut cx)
	mut inner_clear := inner.exit(id, mut cx)
	inner_clear.clear(mut cx)
	assert cx.models.arenas.records[id].deferred_clear
	assert cx.models.arenas.records[id].scope_depth == 1
	mut outer_clear := outer.exit(id, mut cx)
	outer_clear.clear(mut cx)
	assert !cx.models.arenas.records[id].deferred_clear
	mut failed := ElementArenaScope.enter(id, mut cx)
	failed.drop(mut cx, true)
	failed.drop(mut cx, true)
	assert !draw_in_progress(&cx)
	assert cx.models.arenas.records[id].scope_depth == 0
	assert model_effects_of_kind(&cx, 'arena.begin_scope').len == 3
	assert model_effects_of_kind(&cx, 'arena.end_scope').len == 3
}

fn model_handle_native(request &HostRequest, mut cx App) !HostReply {
	if request.kind == 'native.execute_effects' { return HostReply{} }
	if request.kind == 'app.window_is_active' { return HostReply{ payload: '{"value":true}' } }
	if request.kind in ['app.update_window_root', 'app.read_window_root'] {
		root := cx.core.window_root(request.window_id) or { return error('window not found') }
		if root.type_key != request.properties['expected_type'] {
			return error('native type mismatch')
		}
		return HostReply{ payload: '${request.callback_id}:${root.id}' }
	}
	return error('unsupported test callback')
}

fn test_window_handles_validate_live_root_identity_and_require_native_operations() {
	mut cx := App{}
	handle := WindowHandle.new(5, 'view-type', 'View')
	if _ := handle.read(&cx) {
		assert false
	} else {
		assert err.msg() == 'window not found'
	}
	cx.core.window_roots[5] = NativeEntitySnapshot{ id: 9, type_key: 'view-type', type_name: 'View' }
	assert handle.read(&cx)!.id == 9
	mut entity := handle.entity(mut cx)!
	assert entity.id == 9 && entity.owned_lease
	entity.release(mut cx)
	assert handle.read(&cx)!.id == 9
	assert handle.any_handle.downcast('other') == none
	assert handle.any_handle.downcast('view-type') != none
	if _ := handle.update(42, mut cx) {
		assert false
	} else {
		assert err.msg().contains('native adapter unavailable')
	}
	cx.native_handler = model_handle_native
	assert handle.update(42, mut cx)!.payload == '42:9'
	assert handle.read_with(43, mut cx)!.payload == '43:9'
	assert handle.is_active(mut cx) == ?bool(true)
	assert cx.core.window_roots[5].type_key == 'view-type'
	cx.core.window_roots[5] = NativeEntitySnapshot{ id: 10, type_key: 'changed', type_name: 'Other' }
	assert handle.any_handle.downcast('view-type') != none
	if _ := handle.read(&cx) {
		assert false
	} else {
		assert err.msg() == "the type of the window's root view has changed"
	}
	assert handle.any_handle.root_entity_type_name() == 'View'
	assert handle.clone_copy().equals(&handle)
	assert handle.hash_key() == handle.any_handle.hash_key()
}

fn test_native_entity_descriptors_do_not_duplicate_owned_window_handle_leases() {
	mut cx := App{}
	mut root_lease := NativeEntitySnapshot{ id: 90, type_key: 'root-type', type_name: 'Root' }
	assert root_lease.owned_lease
	cx.core.window_roots[7] = root_lease.clone()
	handle := WindowHandle.new(7, 'root-type', 'Root')
	borrowed := handle.read(&cx)!
	assert !borrowed.owned_lease && borrowed.id == 90
	assert cx.effects.len == 0
	mut owned := handle.entity(mut cx)!
	assert owned.owned_lease && owned.id == 90
	assert cx.effects.len == 1 && cx.effects[0].kind == 'entity.retain'
	assert cx.effects[0].entity_id == 90
	mut descriptor := owned.clone()
	assert !descriptor.owned_lease && descriptor.type_key == 'root-type'
	descriptor.release(mut cx)
	assert cx.effects.len == 1
	owned.release(mut cx)
	owned.release(mut cx)
	assert cx.effects.len == 2 && cx.effects[1].kind == 'entity.release'
	assert !owned.owned_lease
	assert handle.read(&cx)!.type_name == 'Root'
	root_lease.release(mut cx)
	assert cx.effects.len == 3 && cx.effects[2].kind == 'entity.release'
	assert cx.effects[2].entity_id == 90
}

fn test_paint_quad_constructors_and_modifiers_preserve_other_fields() {
	bounds := Bounds{ origin: Point{ x: 3, y: 4 }, size: Size{ width: 20, height: 30 } }
	color := Hsla{ h: 0.5, s: 1, l: 0.25, a: 1 }
	filled := fill(bounds, Background.from_color(color))
	assert filled.bounds == bounds && filled.background.solid == color
	assert filled.border_widths == Edges{} && filled.border_color.a == 0
	outlined := outline(bounds, color, .dashed).with_corner_radii(Corners{ top_left: 2 })
	assert outlined.bounds == bounds && outlined.border_widths == Edges{ top: 1, right: 1, bottom: 1, left: 1 }
	assert outlined.background.solid.a == 0 && outlined.border_style == .dashed
	assert outlined.corner_radii.top_left == 2
	assert outlined.with_border_color(Hsla{}).border_color.a == 0
	assert outlined.border_color == color
}
