// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub fn (window &Window) is_a11y_enabled() bool { return window.input.a11y.enabled }

pub fn (window &Window) is_a11y_active() bool { return window.input.a11y.active }

pub fn (window &Window) debug_a11y_tree_json() ?string {
	if value := window.input.a11y.debug_tree { return value.clone() }
	return none
}

pub fn (state &A11yState) listeners_for(node u64) ?[]A11yActionListener {
	if listeners := state.action_listeners[node] { return listeners.clone() }
	return none
}

pub fn (state &A11yState) bounds_for(node u64) ?Bounds {
	if bounds := state.node_bounds[node] { return bounds }
	return none
}

pub fn (state &A11yState) focus_for(node u64) ?u64 {
	if focus := state.focus_ids[node] { return focus }
	return none
}

fn (state &A11yState) callback_ids() []u64 {
	mut ids := []u64{}
	for _, listeners in state.action_listeners {
		for listener in listeners { ids << listener.callback_id }
	}
	return ids
}

pub fn (mut window Window) replace_a11y_state(state A11yState, mut cx App) {
	cx.reconcile_callback_owners((&window.input.a11y).callback_ids(), state.callback_ids())
	window.input.a11y = state.clone()
}

pub fn (mut window Window) on_a11y_action(node u64, action string, callback u64, mut cx App) {
	cx.retain_callback(callback)
	mut listeners := (&window.input.a11y).listeners_for(node) or { []A11yActionListener{} }
	listeners << A11yActionListener{ action: action, callback_id: callback }
	window.input.a11y.action_listeners[node] = listeners
}

fn (mut window Window) restore_a11y_listeners(node u64, listeners []A11yActionListener, mut cx App) {
	if replaced := (&window.input.a11y).listeners_for(node) {
		for listener in replaced { cx.release_callback(listener.callback_id) }
	}
	window.input.a11y.action_listeners[node] = listeners
}

pub fn (mut window Window) handle_a11y_action(request A11yActionRequest, mut cx App) ! {
	if cx.core.platform == .web {
		return error('native accessibility action dispatch is unavailable for wasm')
	}
	// Take the listeners so callbacks can borrow Window mutably. Restoration
	// replaces the registry exactly as in Rust, even if a callback inserts one.
	if listeners := (&window.input.a11y).listeners_for(request.target_node) {
		window.input.a11y.action_listeners.delete(request.target_node)
		mut matched := false
		for listener in listeners {
			if listener.action == request.action {
				window.invoke_callback(listener.callback_id, CallbackInput{ data: request.data, entity_id: request.target_node }, mut cx) or {
					window.restore_a11y_listeners(request.target_node, listeners.clone(), mut cx)
					return err
				}
				matched = true
			}
		}
		window.restore_a11y_listeners(request.target_node, listeners.clone(), mut cx)
		if matched { return }
	}
	// Fall back to the window's built-in click, focus and blur actions.
	match request.action {
		'click' {
			if bounds := (&window.input.a11y).bounds_for(request.target_node) {
				center := bounds.center()
				window.dispatch_event(PlatformInput{ kind: .mouse_down, button: .left, position: center, click_count: 1, first_mouse: false }, mut cx)!
				window.dispatch_event(PlatformInput{ kind: .mouse_up, button: .left, position: center, click_count: 1 }, mut cx)!
			}
		}
		'focus' {
			if id := (&window.input.a11y).focus_for(request.target_node) {
				if value := FocusHandle.for_id(id, mut cx) {
					mut handle := value
					window.focus(&handle, mut cx) or {
						handle.release(mut cx)
						return err
					}
					handle.release(mut cx)
				}
			}
		}
		'blur' { window.blur(mut cx)! }
		else {
			cx.emit(HostEffect{ kind: 'log.debug', message: 'Unhandled a11y action: ${request.action} on ${request.target_node}' })
		}
	}
}
