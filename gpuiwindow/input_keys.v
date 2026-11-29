// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub fn (mut window Window) dispatch_key_event(event &PlatformInput, mut cx App) ! {
	if window.invalidator.is_dirty(&cx) {
		mut clear := window.draw(mut cx)!
		clear.clear(mut cx)
	}
	node_id := window.focus_node_id_in_rendered_frame(window.state.focus)
	path := window.rendered_frame.dispatch_tree.dispatch_path(node_id)
	mut recognized := ?Keystroke(none)
	if event.kind == .modifiers_changed {
		previous := window.input.pending_modifier.modifiers
		if event.modifiers.number_of_modifiers() == 0 && previous.number_of_modifiers() == 1 && !window.input.pending_modifier.saw_other_input {
			key := if previous.shift {
				'shift'
			} else if previous.control {
				'control'
			} else if previous.alt {
				'alt'
			} else if previous.platform {
				'platform'
			} else if previous.function {
				'function'
			} else {
				''
			}
			if key.len > 0 { recognized = Keystroke{ key: key } }
		}
		if previous.number_of_modifiers() == 0 && event.modifiers.number_of_modifiers() == 1 {
			window.input.pending_modifier.saw_other_input = false
		} else if event.modifiers.number_of_modifiers() > 1 {
			window.input.pending_modifier.saw_other_input = true
		}
		window.input.pending_modifier.modifiers = event.modifiers
	} else if event.kind == .key_down {
		window.input.pending_modifier.saw_other_input = true
		recognized = event.keystroke.clone()
		if event.keystroke.key_char != none && cx.input.cursor_hide_mode in [
			.on_typing,
			.on_typing_and_action,
		] {
			cx.emit(HostEffect{ kind: 'platform.hide_cursor_until_mouse_moves', window_id: window.window_id_value() })
		}
	}
	key := recognized or {
		window.finish_dispatch_key_event(event, none, .key_bindings, path, window.context_stack(), mut cx)!
		return
	}
	preference := window.input_preference(event, mut cx)!
	cx.input.propagate_event = true
	window.dispatch_keystroke_interceptors(&key, preference, window.context_stack(), mut cx)!
	if !cx.input.propagate_event {
		window.finish_dispatch_key_event(event, key.clone(), preference, path, window.context_stack(), mut cx)!
		return
	}
	mut current := (&window.input).pending() or { PendingInput{} }
	window.input.pending_input = none
	if current.focus != none && current.focus != window.state.focus {
		window.drop_pending_timeout(current.timeout, mut cx)
		current = PendingInput{}
	}
	matched := window.rendered_frame.dispatch_tree.dispatch_key(current.keystrokes.clone(), key.clone(), path.clone(), mut cx) or {
		window.drop_pending_timeout(current.timeout, mut cx)
		return err
	}
	if matched.to_replay.len > 0 {
		window.replay_pending_input(matched.to_replay.clone(), mut cx) or {
			window.drop_pending_timeout(current.timeout, mut cx)
			return err
		}
		cx.input.propagate_event = true
	}
	if matched.pending.len > 0 {
		previous_timeout := current.timeout
		current.timeout = none
		current.keystrokes = matched.pending.clone()
		current.focus = window.state.focus
		text_requires_timeout := if event.kind == .key_down && event.keystroke.key_char != none {
			window.accepts_text_input(mut cx) or {
				window.drop_pending_timeout(previous_timeout, mut cx)
				return err
			}
		} else {
			false
		}
		standalone_modifier := current.keystrokes.len == 1 && current.keystrokes[0].is_modifier_key()
		needs_timeout := previous_timeout != none || matched.pending_has_binding || text_requires_timeout || standalone_modifier
		if needs_timeout {
			if previous := previous_timeout {
				if previous.is_paused() {
					mut timeout := previous
					timeout.reset_duration(pending_input_timeout_ns)
					current.timeout = timeout
				} else {
					window.drop_pending_timeout(previous_timeout, mut cx)
					current.timeout = window.new_pending_input_timeout(pending_input_timeout_ns, mut cx)
				}
			} else {
				current.timeout = window.new_pending_input_timeout(pending_input_timeout_ns, mut cx)
			}
		}
		window.input.pending_input = current.clone()
		window.pending_input_changed(mut cx)!
		cx.input.propagate_event = false
		return
	}
	window.drop_pending_timeout(current.timeout, mut cx)
	// Interceptors and replayed actions may change text-input acceptance.
	final_preference := window.input_preference(event, mut cx)!
	if final_preference == .key_bindings {
		for binding in matched.bindings {
			window.dispatch_action_on_node(node_id, &binding.action, mut cx)!
			if !cx.input.propagate_event {
				window.dispatch_keystroke_observers(&key, final_preference, binding.action.clone(), matched.context_stack.clone(), mut cx)!
				window.pending_input_changed(mut cx)!
				return
			}
		}
	}
	window.finish_dispatch_key_event(event, key.clone(), final_preference, path, matched.context_stack.clone(), mut cx)!
	window.pending_input_changed(mut cx)!
}

fn (mut window Window) finish_dispatch_key_event(event &PlatformInput, recognized ?Keystroke, preference InputPreference, path []u64, context []KeyContext, mut cx App) ! {
	window.dispatch_key_down_up_event(event, path.clone(), mut cx)!
	if !cx.input.propagate_event { return }
	window.dispatch_modifiers_changed_event(event, path, mut cx)!
	if !cx.input.propagate_event { return }
	if key := recognized {
		window.dispatch_keystroke_observers(&key, preference, none, context, mut cx)!
	}
}

fn (mut window Window) dispatch_key_down_up_event(event &PlatformInput, path []u64, mut cx App) ! {
	// Capture phase visits the root before the focused dispatch node.
	for node_id in path {
		node := window.rendered_frame.dispatch_tree.node(node_id)
		for callback in node.key_listeners {
			window.invoke_callback(callback, CallbackInput{ event: event.clone(), phase: .capture }, mut cx)!
			if !cx.input.propagate_event { return }
		}
	}
	for i := path.len - 1; i >= 0; i-- {
		// Bubble low-level key events back toward the root.
		node := window.rendered_frame.dispatch_tree.node(path[i])
		for callback in node.key_listeners {
			window.invoke_callback(callback, CallbackInput{ event: event.clone(), phase: .bubble }, mut cx)!
			if !cx.input.propagate_event { return }
		}
	}
}

fn (mut window Window) dispatch_modifiers_changed_event(event &PlatformInput, path []u64, mut cx App) ! {
	if event.kind != .modifiers_changed { return }
	for i := path.len - 1; i >= 0; i-- {
		node := window.rendered_frame.dispatch_tree.node(path[i])
		for callback in node.modifiers_changed_listeners {
			window.invoke_callback(callback, CallbackInput{ event: event.clone() }, mut cx)!
			if !cx.input.propagate_event { return }
		}
	}
}

pub fn (mut window Window) pending_input_changed(mut cx App) ! {
	callbacks := (&window.input).pending_input_observers.clone()
	for id in callbacks {
		result := window.invoke_callback(id, CallbackInput{}, mut cx)!
		if !result.retain {
			window.input.pending_input_observers = window.input.pending_input_observers.filter(it != id)
			cx.release_callback(id)
		}
	}
}

fn (window &Window) defer_pending_input_changed(mut cx App) {
	callback := cx.register_callback(RegisteredCallback{ internal: .pending_input_changed })
	// End-of-effect-cycle notification avoids a reentrant entity update and
	// retains the originating window identity through the core deferred queue.
	window.defer_callback(callback, mut cx)
}

pub fn (window &Window) has_pending_keystrokes() bool { return window.pending_input() != none }

pub fn (window &Window) pending_input() ?PendingInputStatus {
	current := window.input.pending()?
	if current.focus != window.state.focus { return none }
	return PendingInputStatus{
		keystroke_values: current.keystrokes.clone()
		timeout_value:    if timeout := current.timeout {
			?PendingInputTimeoutStatus(timeout.status())
		} else {
			none
		}
	}
}

pub fn (window &Window) pending_input_keystrokes() ?[]Keystroke {
	status := window.pending_input()?
	return status.keystrokes()
}

pub fn (mut window Window) clear_pending_keystrokes(mut cx App) {
	if pending := (&window.input).pending() {
		window.input.pending_input = none
		window.drop_pending_timeout(pending.timeout, mut cx)
		window.defer_pending_input_changed(mut cx)
	}
}

fn (mut window Window) new_pending_input_timeout(duration_ns i64, mut cx App) PendingInputTimeout {
	started_at, task := window.start_pending_input_timeout(duration_ns, mut cx)
	return PendingInputTimeout{ duration_ns: duration_ns, remaining_ns: duration_ns, state: PendingInputTimeoutState{ kind: .running, started_at_ns: started_at, task_id: task } }
}

fn (mut window Window) start_pending_input_timeout(remaining_ns i64, mut cx App) (i64, u64) {
	started_at := cx.now_ns
	id := cx.request(HostRequest{ kind: 'timer', window_id: window.window_id_value(), duration_ns: remaining_ns })
	window.input.operations[id] = InputOperation{ id: id, waiting: id, kind: 'pending_input_timeout' }
	return started_at, id
}

fn (mut window Window) drop_pending_timeout(timeout ?PendingInputTimeout, mut cx App) {
	if value := timeout {
		if value.state.kind == .running {
			if value.state.task_id in window.input.operations {
				window.input.operations.delete(value.state.task_id)
				cx.emit(HostEffect{ kind: 'task.cancel', id: value.state.task_id })
			}
		} else {
			cx.emit(HostEffect{ kind: 'subscription.cancel', id: value.state.pause.release_subscription })
		}
	}
}

fn (mut window Window) flush_pending_input(mut cx App) ! {
	current := (&window.input).pending() or { return }
	window.input.pending_input = none
	window.drop_pending_timeout(current.timeout, mut cx)
	if current.focus != window.state.focus { return }
	node_id := window.focus_node_id_in_rendered_frame(window.state.focus)
	path := window.rendered_frame.dispatch_tree.dispatch_path(node_id)
	replays := window.rendered_frame.dispatch_tree.flush_dispatch(current.keystrokes.clone(), path, mut cx)!
	window.pending_input_changed(mut cx)!
	window.replay_pending_input(replays, mut cx)!
}

pub fn (mut window Window) set_pending_input_timeout_paused(owner_id u64, paused bool, mut cx App) !bool {
	if !paused { return window.resume_pending_input_timeout(owner_id, mut cx)! }
	mut pending := (&window.input).pending() or { return false }
	if pending.focus != window.state.focus { return false }
	mut timeout := pending.timeout or { return false }
	if timeout.is_paused() { return false }
	callback := cx.register_callback(RegisteredCallback{ internal: .resume_pending_timeout, owner_id: owner_id })
	subscription := window.observe_release(owner_id, callback, mut cx)
	cx.release_callback(callback)
	old_task := timeout.state.task_id
	changed := timeout.pause(PendingInputTimeoutPause{ owner_id: owner_id, release_subscription: subscription }, cx.now_ns, mut cx)
	if changed { window.input.operations.delete(old_task) }
	pending.timeout = timeout
	window.input.pending_input = pending.clone()
	if changed { window.defer_pending_input_changed(mut cx) }
	return changed
}

fn (mut window Window) resume_pending_input_timeout(owner_id u64, mut cx App) !bool {
	mut pending := (&window.input).pending() or { return false }
	mut timeout := pending.timeout or { return false }
	if timeout.pause_owner_id() != ?u64(owner_id) { return false }
	started_at, task := window.start_pending_input_timeout(timeout.remaining_ns, mut cx)
	changed := timeout.resume(owner_id, started_at, task, mut cx)
	pending.timeout = timeout
	window.input.pending_input = pending.clone()
	if changed { window.defer_pending_input_changed(mut cx) }
	return changed
}

fn (mut window Window) replay_pending_input(replays []Replay, mut cx App) ! {
	node_id := window.focus_node_id_in_rendered_frame(window.state.focus)
	path := window.rendered_frame.dispatch_tree.dispatch_path(node_id)
	for replay in replays {
		event := PlatformInput{ kind: .key_down, keystroke: replay.keystroke.clone(), is_held: false, prefer_character_input: true }
		cx.input.propagate_event = true
		mut handled := false
		for binding in replay.bindings {
			window.dispatch_action_on_node(node_id, &binding.action, mut cx)!
			if !cx.input.propagate_event {
				window.dispatch_keystroke_observers(&replay.keystroke, .key_bindings, binding.action.clone(), []KeyContext{}, mut cx)!
				handled = true
				break
			}
		}
		if handled { continue }
		window.dispatch_key_down_up_event(&event, path.clone(), mut cx)!
		if !cx.input.propagate_event { continue }
		if input := replay.keystroke.key_char {
			if handler := cx.input.input_handler(window.window_id_value()) {
				window.dispatch_handler_input(handler, input, mut cx)!
			}
		}
	}
}

pub fn (window &Window) focus_node_id_in_rendered_frame(focus_id ?u64) u64 {
	return window.rendered_frame.dispatch_tree.focus_node_id(focus_id)
}

pub fn (mut window Window) advance_input(mut cx App) ! {
	for id in window.input.operations.keys() {
		operation := (&window.input).operation(id) or { continue }
		if operation.waiting in cx.cancelled_requests {
			window.input.operations.delete(id)
			continue
		}
		reply := cx.take_reply(operation.waiting) or { continue }
		window.input.operations.delete(id)
		if reply.cancelled { continue }
		if failure := reply.failure {
			cx.log_error('handling ${operation.kind} for window ${window.window_id_value()}: ${failure}')
			continue
		}
		match operation.kind {
			'pending_input_timeout' { window.flush_pending_input(mut cx)! }
			'long_press' {
				window.input.long_press_timer = none
				window.finish_long_press(operation.touch_id, mut cx)!
			}
			else { return error('unknown window input continuation: ${operation.kind}') }
		}
	}
}
