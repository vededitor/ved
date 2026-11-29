// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

// Rust automatically drops Window's owned fields when App removes it. The V
// host calls this once after processing removed=true; remove_window alone
// deliberately remains the source's deferred removal flag.
pub fn (mut window Window) release(mut cx App) {
	if window.state.released { return }
	window.state.released = true
	window.state.removed = true
	window.release_input_state(mut cx)
	window.rendered_frame.clear_with_callbacks(mut cx)
	window.next_frame.clear_with_callbacks(mut cx)
	for callback in window.state.next_frame_callbacks.clone() {
		if callback.kind == .registered { cx.release_callback(callback.callback_id) }
	}
	window.state.next_frame_callbacks.clear()
	for id in cx.core.observers.keys() {
		observer := (&cx.core).observer(id) or { continue }
		if observer.window_id == window.window_id_value() { cx.remove_observer(id) }
	}
	mut remaining := []CoreOperation{}
	for operation in cx.core.deferred_operations.clone() {
		if operation.waiting == window.window_id_value() {
			if operation.kind == 'callback' { cx.release_callback(operation.callback_id) }
		} else {
			remaining << operation.clone()
		}
	}
	cx.core.deferred_operations = remaining
	if root := window.state.root_view {
		cx.emit(HostEffect{ kind: 'entity.release', entity_id: root })
	}
	window.state.root_view = none
	cx.core.window_roots.delete(window.window_id_value())
	cx.core.windows_alive.delete(window.window_id_value())
	cx.models.invalidators.delete(window.invalidator.id)
	if profiler := (&cx.core).window_profiler_ids[window.window_id_value()] {
		cx.emit(HostEffect{ kind: 'window_profiler.release', window_id: window.window_id_value(), entity_id: profiler })
		cx.core.window_profiler_ids.delete(window.window_id_value())
	}
	if window.state.text_system_id != 0 {
		cx.emit(HostEffect{ kind: 'window_text_system.release', entity_id: window.state.text_system_id })
	}
	if window.state.platform_window_id != 0 {
		cx.emit(HostEffect{ kind: 'platform_window.release', window_id: window.window_id_value(), entity_id: window.state.platform_window_id })
	}
	// Native services associated with this window release their own platform
	// callbacks, Taffy engine, atlas reference, recognizer and OS view objects.
	cx.emit(HostEffect{ kind: 'window_native_state.release', window_id: window.window_id_value() })
}
