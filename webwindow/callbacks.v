// SPDX-License-Identifier: Apache-2.0
module webwindow

// The generic Rust callback result is specialized to its complete set of local
// result types: unit, DispatchEventResult, bool and optional WindowControlArea.
/// Invokes a registered callback with take/call/restore semantics.
///
/// The callback is removed from the slot for the duration of the call, so
/// the `RefCell` is not borrowed while user code runs: a callback that
/// re-enters the platform window (dispatching input, registering
/// handlers) would otherwise panic with a `BorrowMutError`. A re-entrant
/// invocation of the same callback finds the slot empty and is a no-op.
pub fn (window &WindowRef) with_callback(kind CallbackKind, event CallbackEvent) ?CallbackResult {
	inner := window.inner.get()
	mut selected := CallbackOwner{}
	lock inner.callbacks {
		if inner.callbacks.slots[int(kind)].values.len == 0 { return none }
		selected.values << inner.callbacks.slots[int(kind)].values.pop()
	}
	result := selected.values[0].invoke(&selected.values[0].owner, window, event)
	lock inner.callbacks {
		// Restoration overwrites a handler registered reentrantly, as in Rust.
		inner.callbacks.slots[int(kind)].values.clear()
		inner.callbacks.slots[int(kind)].values << selected.values.pop()
	}
	return result
}

pub fn (window &WindowRef) set_callback(kind CallbackKind, callback Callback) {
	inner := window.inner.get()
	lock inner.callbacks {
		inner.callbacks.slots[int(kind)].values.clear()
		inner.callbacks.slots[int(kind)].values << callback
	}
}

pub fn (window &WindowRef) with_input_handler(operation InputHandlerOperation) InputHandlerResult {
	mut owned_operation := operation
	result := window.invoke_input_handler(&owned_operation)
	owned_operation.drop()
	return result
}

fn (window &WindowRef) invoke_input_handler(operation &InputHandlerOperation) InputHandlerResult {
	inner := window.inner.get()
	mut selected := InputHandlerOwner{}
	lock inner.state {
		if inner.state.input_handlers.len == 0 { return InputHandlerResult{} }
		selected.values << inner.state.input_handlers.pop()
	}
	result := operation.invoke(&operation.owner, window, mut selected.values[0])
	lock inner.state {
		inner.state.input_handlers.clear()
		inner.state.input_handlers << selected.values.pop()
	}
	return InputHandlerResult{ present: true, value: result }
}

fn (window &WindowRef) create_raf_closure() NativeHandle {
	inner := window.inner.get()
	capture := inner.host.make_closure(WindowClosure{ kind: .raf, strong: [window.clone()] })
	lock inner.control {
		inner.control.raf_functions.clear()
		inner.control.raf_functions << capture.clone()
	}
	return capture
}

pub fn (window &WindowRef) wake_frame_loop() {
	inner := window.inner.get()
	lock inner.control {
		if inner.control.raf_id != none { return }
		if inner.control.raf_functions.len == 0 { return }
		id := inner.host.request_animation_frame(&inner.browser_window, &inner.control.raf_functions[0]) or { return }
		inner.control.raf_id = id
	}
}

fn (window &WindowRef) raf_fired() {
	inner := window.inner.get()
	// The request that fired is no longer pending; clear it before
	// running the frame so wakeups issued while the frame executes
	// (e.g. views invalidated during draw) schedule the next request
	// instead of being swallowed.
	lock inner.control {
		inner.control.raf_id = none
	}
	_ = window.with_callback(.request_frame, CallbackEvent{
		kind:  .request_frame
		frame: RequestFrameOptions{
			require_presentation: false
			force_render:         false
			signal_at:            none
			signal_source:        .native_callback
		}
	})
}

fn create_resize_observer_closure(window WindowRef) NativeHandle {
	inner := window.inner.get()
	return inner.host.make_closure(WindowClosure{ kind: .resize, strong: [window] })
}

fn (window &WindowRef) observe_canvas(observer &NativeHandle) {
	inner := window.inner.get()
	inner.host.observer_unobserve(observer, &inner.canvas)
	inner.host.observer_observe(observer, &inner.canvas, inner.has_device_pixel_support)
}

fn (window &WindowRef) watch_dpr_changes(observer &NativeHandle) {
	inner := window.inner.get()
	dpr := inner.host.device_pixel_ratio(&inner.browser_window)
	dpr_text := display_number_f64(dpr)
	query := '(resolution: ${dpr_text}dppx), (-webkit-device-pixel-ratio: ${dpr_text})'
	mql := inner.host.match_media(&inner.browser_window, &query) or { return }
	if mql.is_empty() { return }
	capture := inner.host.make_closure(WindowClosure{ kind: .dpr, strong: [window.clone()], observer: observer.clone() })
	change := 'change'
	inner.host.add_event_listener(&mql, &change, &capture) or {}
	lock inner.control {
		inner.control.mql_handles.clear()
		inner.control.mql_handles << MqlHandle{ host: inner.host, mql: mql, capture: capture }
	}
}

fn (window &WindowRef) dpr_changed(observer &NativeHandle) {
	inner := window.inner.get()
	lock inner.control {
		inner.control.notify_scale = true
	}
	window.observe_canvas(observer)
	window.watch_dpr_changes(observer)
}

pub fn (window &WindowRef) register_visibility_change() NativeHandle {
	inner := window.inner.get()
	document := inner.host.document(&inner.browser_window)
	if document.is_empty() { return NativeHandle{} }
	name := 'visibilitychange'
	return inner.host.listen(document, &name, WindowClosure{ kind: .visibility, strong: [window.clone()] })
}

fn (window &WindowRef) visibility_changed() {
	inner := window.inner.get()
	visibility := document_visibility(&inner.browser_window, &inner.host)
	mut changed := false
	lock inner.state {
		changed = inner.state.visibility != visibility
		inner.state.visibility = visibility
	}
	window.refresh_active_status()
	if changed {
		_ = window.with_callback(.visibility_change, CallbackEvent{ kind: .visibility_change, visibility: visibility })
	}
}

/// Tracks `fullscreenchange` instead of toggling a local flag: the user
/// can exit fullscreen with Esc, and `requestFullscreen` can be rejected,
/// so the document is the only reliable source of truth.
pub fn (window &WindowRef) register_fullscreen_change() NativeHandle {
	inner := window.inner.get()
	document := inner.host.document(&inner.browser_window)
	if document.is_empty() { return NativeHandle{} }
	name := 'fullscreenchange'
	return inner.host.listen(document, &name, WindowClosure{ kind: .fullscreen, strong: [window.clone()] })
}

fn (window &WindowRef) fullscreen_changed() {
	inner := window.inner.get()
	mut document := inner.host.document(&inner.browser_window)
	is_fullscreen := !document.is_empty() && inner.host.document_fullscreen(&document)
	lock inner.state {
		inner.state.is_fullscreen = is_fullscreen
	}
	document.release()
}

pub fn (window &WindowRef) register_appearance_change() NativeHandle {
	inner := window.inner.get()
	query := '(prefers-color-scheme: dark)'
	mql := inner.host.match_media(&inner.browser_window, &query) or { return NativeHandle{} }
	if mql.is_empty() { return NativeHandle{} }
	name := 'change'
	return inner.host.listen(mql, &name, WindowClosure{ kind: .appearance, strong: [window.clone()] })
}

pub fn (window &WindowRef) notify_viewport_changed() {
	_ = window.with_callback(.visual_viewport_changed, CallbackEvent{ kind: .visual_viewport_changed })
}

pub fn (window &WindowRef) refresh_active_status() {
	inner := window.inner.get()
	active := document_is_active(&inner.browser_window, &inner.host)
	mut changed := false
	lock inner.state {
		changed = inner.state.is_active != active
		inner.state.is_active = active
	}
	if changed {
		_ = window.with_callback(.active_status_change, CallbackEvent{ kind: .active_status_change, flag: active })
	}
}

fn (window &WindowRef) sample_viewport() bool {
	inner := window.inner.get()
	return inner.host.viewport_update(&inner.viewport, &inner.browser_window, &inner.canvas) or {
		message := 'Failed to update browser viewport: ${err.msg()}'
		inner.host.warn(&message)
		false
	}
}

// The dispatcher consumes a native clone before invoking it, retaining an
// executing callback even when it unregisters/replaces its own listener.
pub fn invoke_native_callback(callback NativeHandle, entries &[]ResizeEntry) {
	assert !callback.is_empty()
	lease := callback.owners[0].get()
	assert lease.closures.len == 1, 'native object is not a window callback'
	lease.closures[0].invoke(entries)
}

fn (capture &WindowClosure) invoke(entries &[]ResizeEntry) {
	if capture.strong.len > 0 {
		capture.invoke_on(&capture.strong[0], entries)
	} else if capture.weak.len > 0 {
		if strong := capture.weak[0].upgrade() {
			invoke_upgraded(WindowRef{ inner: strong }, capture.kind)
		}
	}
}

fn invoke_upgraded(window WindowRef, kind ClosureKind) {
	if kind == .safe_area { window.notify_viewport_changed() }
	if kind == .restore_keyboard { window.restore_keyboard_receiver() }
}

fn (capture &WindowClosure) invoke_on(window &WindowRef, entries &[]ResizeEntry) {
	match capture.kind {
		.raf { window.raf_fired() }
		.resize { window.resize_observed(entries) }
		.dpr { window.dpr_changed(&capture.observer) }
		.visibility { window.visibility_changed() }
		.fullscreen { window.fullscreen_changed() }
		.appearance {
			_ = window.with_callback(.appearance_changed, CallbackEvent{ kind: .appearance_changed })
		}
		.safe_area { window.notify_viewport_changed() }
		.restore_keyboard { window.restore_keyboard_receiver() }
	}
}

pub fn (waker &FrameWaker) wake() {
	if strong := waker.inner.upgrade() {
		wake_upgraded(WindowRef{ inner: strong })
	}
}

fn wake_upgraded(window WindowRef) { window.wake_frame_loop() }

@[markused]
fn (mut handle MqlHandle) drop() {
	if handle.released { return }
	handle.released = true
	change := 'change'
	handle.host.remove_event_listener(&handle.mql, &change, &handle.capture) or {}
	handle.mql.release()
	handle.capture.release()
}
