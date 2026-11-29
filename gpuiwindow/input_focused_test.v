// SPDX-License-Identifier: Apache-2.0
module gpuiwindow

import json2

fn input_fixture(mut cx App) Window {
	invalidator := WindowInvalidator.new(100, mut cx)
	invalidator.set_dirty(false, mut cx)
	tree := DispatchTree{ nodes: [DispatchNode{}] }
	return Window{
		state:          WindowState{ handle: AnyWindowHandle{ id: 100 }, viewport_size: Size{ width: 1000, height: 800 } }
		invalidator:    invalidator
		rendered_frame: Frame.new(tree.clone())
		next_frame:     Frame.new(tree.clone())
		input:          InputState{ last_input_modality: .keyboard }
	}
}

fn input_log_callback(input &CallbackInput, capture string, mut window Window, mut cx App) !CallbackReply {
	phase := input.phase.str()
	cx.emit(HostEffect{ kind: 'test.input', text: capture.clone(), message: phase })
	if capture == 'stop-capture' && input.phase == .capture { cx.stop_propagation() }
	if capture.ends_with('-p') && input.phase == .bubble { cx.propagate() }
	if capture == 'register-p' && input.phase == .capture {
		late := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'late-p' })
		cx.input.global_action_listeners['act'] = [late]
	}
	if capture == 'claim' {
		window.input.default_prevented = true
		window.input.long_press_capture = 99
	}
	return CallbackReply{}
}

fn input_test_log(cx &App) []string {
	mut log := []string{}
	for effect in cx.effects {
		if effect.kind == 'test.input' { log << '${effect.text}:${effect.message}' }
	}
	return log
}

fn input_native(request &HostRequest, mut cx App) !HostReply {
	match request.kind {
		'native.execute_effects' {
			// Fixture effects are recorded state transitions and trace entries;
			// task/subscription cancellation is applied by App.emit itself.
			return HostReply{}
		}
		'dispatch_tree.dispatch_key' {
			query := json2.decode[NativeKeyMatchInput](request.payload)!
			if query.keystroke.key == 'g' {
				return HostReply{ payload: json2.encode(NativeDispatchKeyResult{ pending: [query.keystroke.clone()], pending_has_binding: true }) }
			}
			if query.keystroke.key == 'h' {
				return HostReply{ payload: json2.encode(NativeDispatchKeyResult{ bindings: [KeyBinding{ action: Action{ type_id: 'act', name: 'Handled' } }], context_stack: [KeyContext{ identifiers: ['Editor'] }] }) }
			}
			return HostReply{ payload: json2.encode(NativeDispatchKeyResult{}) }
		}
		'dispatch_tree.flush_dispatch' {
			query := json2.decode[NativeFlushInput](request.payload)!
			mut replays := []Replay{}
			for key in query.pending { replays << Replay{ keystroke: key.clone() } }
			return HostReply{ payload: json2.encode(NativeReplayResult{ replays: replays }) }
		}
		'input_handler.accepts_text_input' {
			return HostReply{ payload: json2.encode(NativeInputBool{ value: true }) }
		}
		'input_handler.dispatch_input' {
			cx.emit(HostEffect{ kind: 'test.input', text: 'text', message: request.text.clone() })
			return HostReply{}
		}
		'platform.can_start_external_drag' {
			return HostReply{ payload: json2.encode(NativeInputBool{ value: false }) }
		}
		'touch_gestures.handle_event' {
			query := json2.decode[NativeGestureInput](request.payload)!
			if event := query.event {
				assert event.predicted_position == none
			}
			return HostReply{ payload: json2.encode(NativeGestureResult{ state: query.state.clone() }) }
		}
		'touch_gestures.offer_touch_drag' {
			query := json2.decode[NativeGestureInput](request.payload)!
			return HostReply{ payload: json2.encode(NativeGestureResult{ state: query.state.clone() }) }
		}
		'touch_gestures.resolve_long_press', 'touch_gestures.resolve_touch_drag' {
			query := json2.decode[NativeGestureInput](request.payload)!
			cx.emit(HostEffect{ kind: 'test.claim', flag: query.claimed })
			return HostReply{ payload: json2.encode(NativeGestureResult{ state: query.state.clone() }) }
		}
		'touch_gestures.offer_long_press' {
			query := json2.decode[NativeGestureInput](request.payload)!
			return HostReply{ payload: json2.encode(NativeGestureResult{ state: GestureState{ id: query.state.id }, offered: RecognizedTouchGesture{ kind: .long_press, event: PlatformInput{ kind: .long_press, phase: .started } } }) }
		}
		'touch_gestures.tick_momentum' {
			return HostReply{ payload: json2.encode(NativeGestureResult{ state: GestureState{ has_momentum: false }, offered: RecognizedTouchGesture{ kind: .scroll, event: PlatformInput{ kind: .scroll, position: Point{ x: 4, y: 5 } } } }) }
		}
		'platform_window.prompt' {
			return HostReply{ payload: json2.encode(NativePromptReceiver{}) }
		}
		'prompt_builder.default' {
			input := json2.decode[PromptInput](request.payload)!
			assert input.answers.len == 2
			assert input.answers[1].label == 'Save'
			return HostReply{ payload: json2.encode(RenderablePromptHandle{ view_id: 700, receiver_id: input.receiver_id }) }
		}
		'inspector.new' {
			return HostReply{ payload: json2.encode(InspectorState{ entity_id: 77 }) }
		}
		'dispatch_tree.highest_precedence_binding_for_action' {
			return HostReply{ payload: json2.encode(OptionalKeyBinding{}) }
		}
		else { return error('unexpected input native request: ${request.kind}') }
	}
}

fn test_input_mouse_capture_bubble_order_and_release() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	a := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'a' })
	b := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'b' })
	window.rendered_frame.mouse_listeners = [?u64(a), ?u64(b)]
	window.input.captured_hitbox = 55
	cx.input.active_drag = ActiveDrag{ value_id: 9 }
	window.dispatch_mouse_event(&PlatformInput{ kind: .mouse_up }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['a:capture', 'b:capture', 'b:bubble', 'a:bubble']
	assert window.input.captured_hitbox == none
	assert cx.input.active_drag == none
	assert window.rendered_frame.mouse_listeners == [?u64(a), ?u64(b)]
}

fn test_input_capture_stop_still_releases_pointer() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	stop := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'stop-capture' })
	other := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'other' })
	window.rendered_frame.mouse_listeners = [?u64(stop), ?u64(other)]
	window.input.captured_hitbox = 88
	window.dispatch_mouse_event(&PlatformInput{ kind: .mouse_up }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['stop-capture:capture']
	assert window.input.captured_hitbox == none
}

fn test_input_action_window_bubble_stops_by_default() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	global := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'global' })
	root := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'root' })
	leaf := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'leaf' })
	cx.input.global_action_listeners['act'] = [global]
	window.rendered_frame.dispatch_tree.nodes = [
		DispatchNode{ action_listeners: [DispatchActionListener{ action_type: 'act', callback_id: root }] },
		DispatchNode{ parent: 0, action_listeners: [DispatchActionListener{ action_type: 'act', callback_id: leaf }] },
	]
	window.dispatch_action_on_node(1, &Action{ type_id: 'act' }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['global:capture', 'root:capture', 'leaf:capture', 'leaf:bubble']
	assert !cx.input.propagate_event
	assert cx.input.global_action_listeners['act'] == [global]
}

fn test_input_global_registration_during_capture_is_preserved_for_bubble() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	first := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'register-p' })
	cx.input.global_action_listeners['act'] = [first]
	window.dispatch_action_on_node(0, &Action{ type_id: 'act' }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['register-p:capture', 'late-p:bubble', 'register-p:bubble']
	assert cx.input.global_action_listeners['act'].len == 2
	assert cx.input.propagate_event
}

fn test_input_pending_chord_pause_owner_and_timeout_replay() {
	mut cx := App{ native_handler: input_native, now_ns: 100 }
	mut window := input_fixture(mut cx)
	cx.set_input_handler(window.window_id_value(), PlatformInputHandler{ id: 17 })
	window.dispatch_key_event(&PlatformInput{ kind: .key_down, keystroke: Keystroke{ key: 'g', key_char: 'g' } }, mut cx) or { panic(err) }
	assert window.has_pending_keystrokes()
	assert !cx.input.propagate_event
	old := input_timeout(window.input.pending())
	cx.now_ns = 350
	assert window.set_pending_input_timeout_paused(33, true, mut cx) or { panic(err) }
	assert old.state.task_id in cx.cancelled_requests
	assert old.state.task_id !in window.input.operations
	assert !(window.set_pending_input_timeout_paused(44, false, mut cx) or { panic(err) })
	paused := input_timeout(window.input.pending())
	assert paused.remaining_ns == pending_input_timeout_ns - 250
	assert window.set_pending_input_timeout_paused(33, false, mut cx) or { panic(err) }
	resumed := input_timeout(window.input.pending())
	cx.complete(resumed.state.task_id, HostReply{})
	window.advance_input(mut cx) or { panic(err) }
	assert !window.has_pending_keystrokes()
	assert input_test_log(&cx) == ['text:g']
	assert cx.input.input_handler(window.window_id_value()) == ?PlatformInputHandler(PlatformInputHandler{ id: 17 })
}

fn input_timeout(pending ?PendingInput) PendingInputTimeout {
	value := pending or { panic('pending input missing') }
	return value.timeout or { panic('timeout missing') }
}

fn test_input_changed_focus_hides_and_discards_pending_timeout() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.state.focus = 3
	window.input.pending_input = PendingInput{ focus: 2, keystrokes: [Keystroke{ key: 'g' }] }
	assert !window.has_pending_keystrokes()
	window.flush_pending_input(mut cx) or { panic(err) }
	assert window.input.pending_input == none
	assert cx.requests.len == 0
}

fn input_observer(input &CallbackInput, _capture string, mut _window Window, mut cx App) !CallbackReply {
	if event := input.keystroke {
		action := event.action or { return error('handled key observer needs action') }
		assert action.type_id == 'act'
		assert event.context_stack[0].identifiers == ['Editor']
		cx.emit(HostEffect{ kind: 'test.input', text: 'observer', message: event.keystroke.key.clone() })
	}
	return CallbackReply{}
}

fn test_input_key_binding_notifies_with_exact_matched_context() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	listener := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'action' })
	observer := cx.register_callback(RegisteredCallback{ callback: input_observer })
	window.rendered_frame.dispatch_tree.nodes[0].action_listeners = [DispatchActionListener{ action_type: 'act', callback_id: listener }]
	cx.input.keystroke_observers = [observer]
	window.dispatch_key_event(&PlatformInput{ kind: .key_down, keystroke: Keystroke{ key: 'h' } }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['action:capture', 'action:bubble', 'observer:h']
}

fn test_input_pending_notifications_are_deferred_and_window_specific() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	observer := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'pending' })
	window.input.pending_input_observers = [observer]
	window.input.pending_input = PendingInput{ keystrokes: [Keystroke{ key: 'g' }] }
	window.clear_pending_keystrokes(mut cx)
	assert input_test_log(&cx).len == 0
	mut other := input_fixture(mut cx)
	other.state.handle.id = 101
	other.run_deferred(mut cx) or { panic(err) }
	assert input_test_log(&cx).len == 0
	window.run_deferred(mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['pending:bubble']
}

fn test_input_touch_prediction_filter_and_long_press_capture_lifetime() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.input.touch_prediction_enabled = false
	window.dispatch_touch_event(&PlatformInput{ kind: .touch, phase: .started, touch_id: 4, predicted_position: Point{ x: 100 } }, mut cx) or { panic(err) }
	claim := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'claim' })
	window.rendered_frame.mouse_listeners = [?u64(claim)]
	window.dispatch_recognized_touch_gesture(RecognizedTouchGesture{ kind: .long_press, event: PlatformInput{ kind: .long_press, phase: .started, start_position: Point{ x: 3, y: 4 } } }, mut cx) or { panic(err) }
	assert window.input.long_press_capture == ?u64(99)
	assert window.input.mouse_position == Point{ x: 3, y: 4 }
	assert cx.effects.any(it.kind == 'test.claim' && it.flag)
	window.dispatch_recognized_touch_gesture(RecognizedTouchGesture{ kind: .long_press, event: PlatformInput{ kind: .long_press, phase: .ended, position: Point{ x: 8, y: 9 } } }, mut cx) or { panic(err) }
	assert window.input.long_press_capture == none
	assert window.input.mouse_position == Point{ x: 8, y: 9 }
}

fn test_input_long_press_replacement_cancels_previous_timer() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.input.touch_gestures.pending_long_press = PendingLongPress{ touch_id: 5, duration_ns: 999 }
	window.schedule_long_press_timer(mut cx)
	first := window.input.long_press_timer or { panic('no first timer') }
	window.schedule_long_press_timer(mut cx)
	second := window.input.long_press_timer or { panic('no second timer') }
	assert first != second
	assert first in cx.cancelled_requests
	assert first !in window.input.operations
	cx.complete(second, HostReply{})
	window.advance_input(mut cx) or { panic(err) }
	assert window.input.long_press_timer == none
	assert window.input.long_press_capture == none
}

fn input_configuration(_handler u64, mut window Window, mut cx App) !TextInputConfiguration {
	assert cx.input.input_handler(window.window_id_value()) == none
	window.input.focused_text_input = 4
	return TextInputConfiguration{ payload: 'sensitive' }
}

fn test_input_configuration_is_restored_and_only_changed_values_forwarded() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	cx.input.input_handler_callbacks[10] = InputHandlerCallbacks{ configuration: input_configuration }
	cx.set_input_handler(window.window_id_value(), PlatformInputHandler{ id: 10 })
	window.apply_text_input_configuration(mut cx) or { panic(err) }
	window.apply_text_input_configuration(mut cx) or { panic(err) }
	assert window.input.focused_text_input == ?u64(4)
	assert cx.input.input_handler(window.window_id_value()) == ?PlatformInputHandler(PlatformInputHandler{ id: 10 })
	assert cx.effects.filter(it.kind == 'platform.set_text_input_configuration').len == 1
	cx.set_input_handler(window.window_id_value(), none)
	window.apply_text_input_configuration(mut cx) or { panic(err) }
	assert cx.effects.filter(it.kind == 'platform.set_text_input_configuration').len == 2
}

fn test_input_prompt_fallback_owns_single_completion() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	receiver := window.prompt(.warning, 'Save changes?', none, [
		PromptButton{ label: 'Cancel' },
		PromptButton{ label: 'Save' },
	], mut cx) or { panic(err) }
	assert window.has_active_prompt()
	assert cx.input.prompt_builder != none
	cx.complete_prompt(receiver, PromptResult{ index: 1 })
	cx.complete_prompt(receiver, PromptResult{ index: 0 })
	result := cx.take_prompt_result(receiver) or { panic('no prompt result') }
	assert result.index == ?int(1)
	assert cx.take_prompt_result(receiver) == none
	cx.complete_prompt(receiver, PromptResult{ index: 0 })
	assert cx.take_prompt_result(receiver) == none
}

fn test_input_native_absence_is_error_and_successful_no_binding_uses_name() {
	mut cx := App{}
	window := input_fixture(mut cx)
	mut failed := false
	window.bindings_for_action(Action{ type_id: 'act' }, mut cx) or { failed = true }
	assert failed
	cx.native_handler = input_native
	assert window.keystroke_text_for(Action{ type_id: 'act', name: 'Save' }, mut cx) or { panic(err) } == 'Save'
}

fn input_inspector(command &InspectorCommand, mut _window Window, mut cx App) !InspectorState {
	mut result := command.state.clone()
	result.active_element_id = command.element_id.clone()
	cx.emit(HostEffect{ kind: 'test.input', text: command.kind.clone(), message: command.element_id.path.clone() })
	return result
}

fn test_input_inspector_depth_skips_unmapped_hitboxes_and_clamps() {
	mut cx := App{ input: InputHost{ inspector_handler: input_inspector } }
	mut window := input_fixture(mut cx)
	window.input.inspector = InspectorState{ entity_id: 15, picking: true, pick_depth: f32(0) }
	window.input.mouse_hit_test = HitTest{ ids: [u64(1), 2, 3], hover_hitbox_count: 3 }
	window.rendered_frame.inspector_hitboxes[2] = InspectorElementId{ path: 'middle' }
	window.rendered_frame.inspector_hitboxes[3] = InspectorElementId{ path: 'bottom' }
	window.handle_inspector_mouse_event(&PlatformInput{ kind: .scroll, delta: Point{ y: 1000 } }, mut cx) or { panic(err) }
	inspector := window.input.inspector_snapshot() or { panic('inspector absent') }
	assert inspector.pick_depth == ?f32(2.5)
	assert inspector.active_element_id == ?InspectorElementId(InspectorElementId{ path: 'bottom' })
	assert input_test_log(&cx) == ['set_active_element_id:bottom']
}

fn test_input_a11y_matching_listeners_all_run_without_fallback() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	first := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'first' })
	second := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'second' })
	window.on_a11y_action(5, 'click', first, mut cx)
	window.on_a11y_action(5, 'click', second, mut cx)
	window.input.a11y.node_bounds[5] = Bounds{ size: Size{ width: 10, height: 10 } }
	window.handle_a11y_action(A11yActionRequest{ target_node: 5, action: 'click', data: 'payload' }, mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['first:bubble', 'second:bubble']
	assert window.input.a11y.action_listeners[5].len == 2
	assert window.input.mouse_position == Point{}
}

fn test_input_frame_wrappers_release_delegate_lease() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: input_log_callback })
	window.on_mouse_event(.mouse_down, callback, mut cx)
	assert cx.input.callback_refcounts[callback] == 2
	cx.release_callback(callback)
	assert cx.input.callbacks.len == 2
	window.next_frame.clear_with_callbacks(mut cx)
	assert cx.input.callbacks.len == 0
	assert cx.input.callback_refcounts.len == 0
}

fn test_input_standalone_modifier_recognized_only_without_other_input() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed, modifiers: Modifiers{ control: true } }, mut cx) or { panic(err) }
	assert cx.requests.len == 0
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed }, mut cx) or { panic(err) }
	assert cx.requests.len == 1
	first := json2.decode[NativeKeyMatchInput](cx.requests[0].payload) or { panic(err) }
	assert first.keystroke.key == 'control'
	assert first.keystroke.modifiers.number_of_modifiers() == 0
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed, modifiers: Modifiers{ shift: true, alt: true } }, mut cx) or { panic(err) }
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed }, mut cx) or { panic(err) }
	assert cx.requests.len == 1
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed, modifiers: Modifiers{ shift: true } }, mut cx) or { panic(err) }
	window.dispatch_key_event(&PlatformInput{ kind: .key_down, keystroke: Keystroke{ key: 'z' } }, mut cx) or { panic(err) }
	window.dispatch_key_event(&PlatformInput{ kind: .modifiers_changed }, mut cx) or { panic(err) }
	assert cx.requests.len == 2
}

fn test_input_focus_in_activation_is_deferred_and_filters_internal_moves() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	callback := cx.register_callback(RegisteredCallback{ callback: input_log_callback, capture: 'focus' })
	subscription := window.on_focus_in(&FocusHandle{ id: 7 }, callback, mut cx)
	cx.release_callback(callback)
	event := CallbackInput{
		focus_event: WindowFocusEvent{
			current_focus_path: [
				u64(7),
				8,
			]
		}
	}
	window.notify_observers('focus', event.clone(), mut cx) or { panic(err) }
	assert input_test_log(&cx).len == 0
	window.run_deferred(mut cx) or { panic(err) }
	window.notify_observers('focus', event.clone(), mut cx) or { panic(err) }
	assert input_test_log(&cx) == ['focus:bubble']
	window.notify_observers('focus', CallbackInput{
		focus_event: WindowFocusEvent{
			previous_focus_path: [
				u64(7),
				8,
			]
			current_focus_path:  [u64(7), 9]
		}
	}, mut cx) or { panic(err) }
	assert input_test_log(&cx).len == 1
	cx.remove_observer(subscription)
	assert cx.input.callbacks.len == 0
}

fn test_input_momentum_tick_runs_once_and_stops_rescheduling() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.input.touch_gestures.has_momentum = true
	window.schedule_touch_momentum_tick(mut cx)
	assert window.state.next_frame_callbacks.len == 1
	callback := window.state.next_frame_callbacks[0].callback_id
	window.state.next_frame_callbacks.clear()
	window.invoke_callback(callback, CallbackInput{}, mut cx) or { panic(err) }
	cx.release_callback(callback)
	assert window.state.next_frame_callbacks.len == 0
	assert !window.input.touch_gestures.has_momentum
	assert window.input.mouse_position == Point{ x: 4, y: 5 }
	assert callback !in cx.input.callbacks
}

fn input_selected_bounds(_handler u64, mut window Window, mut cx App) !NativeInputBounds {
	assert cx.input.input_handler(window.window_id_value()) == none
	window.input.focused_text_input = 12
	return NativeInputBounds{ value: Bounds{ origin: Point{ x: 9, y: 4 }, size: Size{ width: 2, height: 10 } } }
}

fn test_input_ime_coordinates_update_on_queued_frame_and_restore_handler() {
	mut cx := App{}
	mut window := input_fixture(mut cx)
	cx.set_input_handler(window.window_id_value(), PlatformInputHandler{ id: 8 })
	cx.input.input_handler_callbacks[8] = InputHandlerCallbacks{ selected_bounds: input_selected_bounds }
	window.invalidate_character_coordinates(mut cx)
	assert window.input.focused_text_input == none
	assert window.state.next_frame_callbacks.len == 1
	callback := window.state.next_frame_callbacks[0].callback_id
	window.state.next_frame_callbacks.clear()
	window.invoke_callback(callback, CallbackInput{}, mut cx) or { panic(err) }
	cx.release_callback(callback)
	assert window.input.focused_text_input == ?u64(12)
	assert cx.input.input_handler(window.window_id_value()) == ?PlatformInputHandler(PlatformInputHandler{ id: 8 })
	assert cx.effects.filter(it.kind == 'platform_window.update_ime_position').len == 1
}

fn input_configuration_window(_handler u64, mut window Window, mut cx App) !TextInputConfiguration {
	assert cx.input.input_handler(window.window_id_value()) == none
	return TextInputConfiguration{ payload: window.window_id_value().str() }
}

fn test_input_native_handlers_are_isolated_between_windows() {
	mut cx := App{}
	mut first := input_fixture(mut cx)
	mut second := input_fixture(mut cx)
	second.state.handle.id = 200
	cx.set_input_handler(first.window_id_value(), PlatformInputHandler{ id: 31 })
	cx.set_input_handler(second.window_id_value(), PlatformInputHandler{ id: 32 })
	cx.input.input_handler_callbacks[31] = InputHandlerCallbacks{ configuration: input_configuration_window }
	cx.input.input_handler_callbacks[32] = InputHandlerCallbacks{ configuration: input_configuration_window }
	first.apply_text_input_configuration(mut cx) or { panic(err) }
	assert (cx.input.input_handler(200) or { panic('second handler lost') }).id == 32
	second.apply_text_input_configuration(mut cx) or { panic(err) }
	assert (cx.input.input_handler(100) or { panic('first handler lost') }).id == 31
	assert (first.input.last_text_input_configuration or { panic('first config missing') }).payload == '100'
	assert (second.input.last_text_input_configuration or { panic('second config missing') }).payload == '200'
}

fn test_input_inspector_toggle_clears_both_frames() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	window.toggle_inspector(mut cx) or { panic(err) }
	assert window.inspector_enabled()
	window.rendered_frame.next_inspector_instance_ids['a'] = 1
	window.next_frame.next_inspector_instance_ids['b'] = 2
	window.rendered_frame.inspector_hitboxes[1] = InspectorElementId{ path: 'a' }
	window.next_frame.inspector_hitboxes[2] = InspectorElementId{ path: 'b' }
	window.toggle_inspector(mut cx) or { panic(err) }
	assert !window.inspector_enabled()
	assert window.rendered_frame.inspector_hitboxes.len == 0
	assert window.next_frame.inspector_hitboxes.len == 0
	assert window.rendered_frame.next_inspector_instance_ids.len == 0
	assert window.next_frame.next_inspector_instance_ids.len == 0
}

fn test_input_release_cancels_owned_work_and_preserves_completed_receiver() {
	mut cx := App{ native_handler: input_native }
	mut window := input_fixture(mut cx)
	timeout := window.new_pending_input_timeout(900, mut cx)
	timeout_id := timeout.state.task_id
	window.input.pending_input = PendingInput{ keystrokes: [Keystroke{ key: 'g' }], timeout: timeout }
	window.input.touch_gestures.pending_long_press = PendingLongPress{ touch_id: 1, duration_ns: 500 }
	window.schedule_long_press_timer(mut cx)
	long_press := window.input.long_press_timer or { panic('missing long press') }
	observer := cx.register_callback(RegisteredCallback{ callback: input_log_callback })
	window.input.pending_input_observers = [observer]
	a11y := cx.register_callback(RegisteredCallback{ callback: input_log_callback })
	window.on_a11y_action(1, 'click', a11y, mut cx)
	cx.release_callback(a11y)
	cx.set_input_handler(window.window_id_value(), PlatformInputHandler{ id: 90 })
	receiver := window.prompt(.info, 'Prompt', none, [PromptButton{ label: 'Cancel' },
		PromptButton{ label: 'Save' }], mut cx) or { panic(err) }
	completed := cx.new_prompt_receiver()
	cx.input.prompt_owners[completed] = window.window_id_value()
	cx.complete_prompt(completed, PromptResult{ index: 1 })
	window.input.inspector = InspectorState{ entity_id: 77 }
	window.release_input_state(mut cx)
	assert timeout_id in cx.cancelled_requests
	assert long_press in cx.cancelled_requests
	assert window.input.operations.len == 0
	assert window.input.pending_input == none
	assert window.input.long_press_timer == none
	assert window.input.inspector == none
	assert !window.has_active_prompt()
	assert cx.input.input_handler(window.window_id_value()) == none
	assert cx.input.callbacks.len == 0
	cancelled := cx.take_prompt_result(receiver) or { panic('dropped sender was not cancelled') }
	assert cancelled.failure != none
	ready := cx.take_prompt_result(completed) or { panic('completed receiver was dropped with window') }
	assert ready.index == ?int(1)
	before := cx.effects.len
	window.release_input_state(mut cx)
	assert cx.effects.len == before
}
