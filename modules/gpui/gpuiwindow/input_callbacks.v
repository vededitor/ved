// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub fn (mut cx App) register_callback(callback RegisteredCallback) u64 {
	id := cx.allocate_id()
	if delegate := callback.delegate { cx.retain_callback(delegate) }
	cx.input.callbacks[id] = callback.clone()
	cx.input.callback_refcounts[id] = 1
	return id
}

// The registry owns closure state; every persistent listener and observer
// retains one reference. Frame snapshots contain nonowning callback IDs.
pub fn (mut cx App) retain_callback(id u64) {
	assert id in cx.input.callbacks, 'cannot retain an unregistered callback'
	count := (&cx.input).callback_refcounts[id] or { u64(0) }
	cx.input.callback_refcounts[id] = count + 1
}

pub fn (mut cx App) release_callback(id u64) {
	count := (&cx.input).callback_refcounts[id] or { return }
	if count > 1 {
		cx.input.callback_refcounts[id] = count - 1
		return
	}
	callback := (&cx.input).callback(id) or { return }
	cx.input.callback_refcounts.delete(id)
	cx.input.callbacks.delete(id)
	if delegate := callback.delegate { cx.release_callback(delegate) }
}

// Callback bodies are V functions. IDs retain the source's shared closure
// identity while each invocation borrows the live Window and App mutably.
pub fn (mut window Window) invoke_callback(id u64, input CallbackInput, mut cx App) !CallbackReply {
	callback := (&cx.input).callback(id) or { return error('unknown window callback ${id}') }
	if kind := callback.event_kind {
		if event := input.event {
			if event.kind != kind { return CallbackReply{} }
		} else {
			return CallbackReply{}
		}
	}
	if entity_id := callback.weak_entity {
		alive := cx.entity_is_alive(entity_id)!
		if !alive { return CallbackReply{ retain: false } }
	}
	mut forwarded := input.clone()
	match callback.internal {
		.activate_observer {
			cx.activate_observer(callback.owner_id)
			return CallbackReply{}
		}
		.focus_in {
			event := input.focus_event or { return CallbackReply{} }
			if !event.is_focus_in(callback.focus_id) { return CallbackReply{} }
		}
		.focus_out {
			event := input.focus_event or { return CallbackReply{} }
			if event.previous_focus_path.len == 0 || !event.is_focus_out(callback.focus_id) {
				return CallbackReply{}
			}
			forwarded.blurred = WeakFocusHandle{ id: event.previous_focus_path.last(), registry_id: cx.models.focus_map.registry_id }
		}
		.resume_pending_timeout {
			window.resume_pending_input_timeout(callback.owner_id, mut cx)!
			return CallbackReply{}
		}
		.pending_input_changed {
			window.pending_input_changed(mut cx)!
			return CallbackReply{}
		}
		.momentum_tick {
			window.tick_touch_momentum(mut cx)!
			return CallbackReply{}
		}
		.invalidate_character_coordinates {
			window.update_character_coordinates(mut cx)!
			return CallbackReply{}
		}
		.none {}
	}
	if entity_id := callback.weak_entity { forwarded.entity_id = entity_id }
	if delegate := callback.delegate {
		mut result := window.invoke_callback(delegate, forwarded, mut cx)!
		// Focus in/out user closures return (), while the persistent source
		// listener returns true regardless of the callback's internal value.
		if callback.internal in [.focus_in, .focus_out] { result.retain = true }
		return result
	}
	function := callback.callback or { return error('window callback ${id} has no body') }
	return function(&forwarded, callback.capture.clone(), mut window, mut cx)!
}

pub fn (mut window Window) on_mouse_event(kind PlatformInputKind, callback_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	wrapped := cx.register_callback(RegisteredCallback{ delegate: callback_id, event_kind: kind })
	window.next_frame.mouse_listeners << ?u64(wrapped)
}

pub fn (mut window Window) on_key_event(kind PlatformInputKind, callback_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	wrapped := cx.register_callback(RegisteredCallback{ delegate: callback_id, event_kind: kind })
	window.next_frame.dispatch_tree.on_key_event(wrapped)
}

pub fn (mut window Window) on_modifiers_changed(callback_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	cx.retain_callback(callback_id)
	window.next_frame.dispatch_tree.on_modifiers_changed(callback_id)
}

pub fn (mut window Window) on_focus_in(handle &FocusHandle, callback_id u64, mut cx App) u64 {
	wrapped := cx.register_callback(RegisteredCallback{ delegate: callback_id, internal: .focus_in, focus_id: handle.id })
	subscription, activation := window.new_focus_listener(wrapped, mut cx)
	cx.release_callback(wrapped)
	window.defer_observer_activation(activation, mut cx)
	return subscription
}

pub fn (mut window Window) on_focus_out(handle &FocusHandle, callback_id u64, mut cx App) u64 {
	wrapped := cx.register_callback(RegisteredCallback{ delegate: callback_id, internal: .focus_out, focus_id: handle.id })
	subscription, activation := window.new_focus_listener(wrapped, mut cx)
	cx.release_callback(wrapped)
	window.defer_observer_activation(activation, mut cx)
	return subscription
}

pub fn (window &Window) listener_for(entity_id u64, callback_id u64, mut cx App) u64 {
	return cx.register_callback(RegisteredCallback{ delegate: callback_id, weak_entity: entity_id })
}

pub fn (window &Window) handler_for(entity_id u64, callback_id u64, mut cx App) u64 {
	return cx.register_callback(RegisteredCallback{ delegate: callback_id, weak_entity: entity_id })
}

pub fn (mut window Window) on_window_should_close(callback_id u64, mut cx App) {
	cx.retain_callback(callback_id)
	if previous := window.input.should_close_callback { cx.release_callback(previous) }
	window.input.should_close_callback = callback_id
	cx.emit(HostEffect{ kind: 'platform.on_should_close', window_id: window.window_id_value(), callback_id: callback_id })
}

// The native should-close bridge supplies whether the weak window still exists.
// A released window allows closing, matching update(...).unwrap_or(true).
pub fn (mut window Window) invoke_window_should_close(callback_id u64, alive bool, mut cx App) !bool {
	if !alive { return true }
	result := window.invoke_callback(callback_id, CallbackInput{}, mut cx) or { return true }
	return result.allow
}

pub fn (mut window Window) on_action(action_type string, callback_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	cx.retain_callback(callback_id)
	window.next_frame.dispatch_tree.on_action(action_type, callback_id)
}

pub fn (mut window Window) on_action_when(condition bool, action_type string, callback_id u64, mut cx App) {
	window.invalidator.debug_assert_paint(&cx)
	if condition {
		cx.retain_callback(callback_id)
		window.next_frame.dispatch_tree.on_action(action_type, callback_id)
	}
}

pub fn (window &Window) observe_global(global_type string, callback_id u64, mut cx App) u64 {
	id := window.add_observer('global', callback_id, none, global_type.clone(), false, false, false, mut cx)
	activation := cx.allocate_id()
	cx.core.pending_observer_activations[activation] = id
	window.defer_observer_activation(activation, mut cx)
	return id
}

fn (window &Window) defer_observer_activation(activation u64, mut cx App) {
	callback := cx.register_callback(RegisteredCallback{ internal: .activate_observer, owner_id: activation })
	window.defer_callback(callback, mut cx)
}
