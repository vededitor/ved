// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

// Counterpart of Rust dropping Window's input-owned fields. Frame callbacks,
// core subscriptions and one-shot frame/deferred queues are released by the
// enclosing Window.release boundary. This helper emits no new notifications.
pub fn (mut window Window) release_input_state(mut cx App) {
	if pending := (&window.input).pending() {
		window.drop_pending_timeout(pending.timeout, mut cx)
	}
	window.input.pending_input = none
	window.cancel_long_press_timer(mut cx)
	for _, operation in (&window.input).operations {
		cx.emit(HostEffect{ kind: 'task.cancel', id: operation.waiting })
	}
	window.input.operations.clear()
	for callback in (&window.input).pending_input_observers {
		cx.release_callback(callback)
	}
	window.input.pending_input_observers.clear()
	if callback := window.input.should_close_callback { cx.release_callback(callback) }
	window.input.should_close_callback = none
	for callback in (&window.input.a11y).callback_ids() { cx.release_callback(callback) }
	window.input.a11y.action_listeners.clear()
	window.input.a11y.node_bounds.clear()
	window.input.a11y.focus_ids.clear()
	window.input.a11y.debug_tree = none
	if handler := cx.take_input_handler(window.window_id_value()) {
		// Clearing the native platform slot drops its currently owned handler.
		cx.emit(HostEffect{ kind: 'platform_window.clear_input_handler', window_id: window.window_id_value(), handler_id: handler.id })
		cx.forget_input_handler_callbacks_if_uninstalled(handler.id)
	}
	window.release_rendered_prompt(mut cx)
	for receiver in cx.input.prompt_owners.keys() {
		if owner := (&cx.input).prompt_owners[receiver] {
			if owner == window.window_id_value() { cx.cancel_prompt_sender(receiver) }
		}
	}
	if inspector := (&window.input).inspector_snapshot() {
		cx.emit(HostEffect{ kind: 'entity.release', entity_id: inspector.entity_id })
	}
	window.input.inspector = none
	window.input.captured_hitbox = none
	window.input.long_press_capture = none
	window.input.touch_gestures = GestureState{}
}
