// SPDX-License-Identifier: Apache-2.0
module webwindow

import math
import sync.arc

struct CanvasStyle {
	property string
	value    string
}

pub fn prepare_canvas(browser_window &NativeHandle, host &Host) !NativeHandle {
	document := host.document(browser_window)
	if document.is_empty() { return error('No `document` found on window') }
	canvas_tag := 'canvas'
	element := host.create_element(&document, &canvas_tag) or {
		return error('Failed to create canvas element: ${err.msg()}')
	}
	canvas := host.as_canvas(element) or {
		return error('Created element is not a canvas: ${err.msg()}')
	}
	host.set_tab_index(&canvas, -1)
	styles := [
		CanvasStyle{'width', '100%'},
		CanvasStyle{'height', '100%'},
		CanvasStyle{'display', 'block'},
		CanvasStyle{'outline', 'none'},
		CanvasStyle{'touch-action', 'none'},
		CanvasStyle{'-webkit-touch-callout', 'none'},
		CanvasStyle{'user-select', 'none'},
		CanvasStyle{'-webkit-user-select', 'none'},
	]
	for style in styles {
		host.set_style_property(&canvas, &style.property, &style.value) or {
			return error('Failed to set canvas ${style.property} style: ${err.msg()}')
		}
	}
	body := host.body(&document)
	if body.is_empty() { return error('No `body` found on document') }
	host.append_child(&body, &canvas) or { return error('Failed to append canvas to body: ${err.msg()}') }
	return canvas
}

pub fn new_window(_handle u64, _params WindowParams, context &NativeHandle, canvas NativeHandle, surface NativeHandle, browser_window NativeHandle, lifecycle Lifecycle, active_window ActiveWindow, host Host) !WebWindow {
	document := host.document(&browser_window)
	if document.is_empty() { return error('No `document` found on window') }
	body := host.body(&document)
	if body.is_empty() { return error('No `body` found on document') }
	dpr := f32(host.device_pixel_ratio(&browser_window))
	max_dimension := host.max_texture_dimension(context)
	device_pixels := check_device_pixel_support(&host)
	renderer := host.renderer_new(context, surface, SurfaceConfig{ size: DrawableSize{}, transparent: false, preferred_present_mode: none })!
	coarse_query := '(pointer: coarse)'
	coarse := host.match_media(&browser_window, &coarse_query) or { NativeHandle{} }
	touch_input := !coarse.is_empty() && host.media_matches(&coarse)
	ime_mirror := host.ime_new(&document, &body, touch_input)!
	viewport := host.viewport_new(&document)!
	_ = host.viewport_update(&viewport, &browser_window, &canvas)!
	display := host.display_new(browser_window.clone())
	active := document_is_active(&browser_window, &host)
	visibility := document_visibility(&browser_window, &host)
	is_mac := host.is_mac_platform(&browser_window)
	inner := WindowRef{
		inner: arc.new(WindowInner{
			host:                     host
			browser_window:           browser_window
			canvas:                   canvas
			ime_mirror:               ime_mirror
			viewport:                 viewport
			has_device_pixel_support: device_pixels
			is_mac:                   is_mac
			touch_input:              touch_input
			state:                    MutableState{
				renderer:              renderer
				bounds:                Bounds{}
				scale_factor:          dpr
				max_texture_dimension: max_dimension
				title:                 ''
				is_active:             active
				visibility:            visibility
			}
			callbacks:                Callbacks{}
			control:                  ControlState{}
			click_state:              ClickState{ native: host.default_click_state() }
			touch_ids:                TouchIds{ native: host.default_touch_ids() }
		})
	}
	raf_closure := inner.create_raf_closure()
	inner.wake_frame_loop()
	resize_closure := create_resize_observer_closure(inner.clone())
	resize_observer := host.resize_observer_new(&resize_closure) or { NativeHandle{} }
	if !resize_observer.is_empty() {
		inner.observe_canvas(&resize_observer)
		inner.watch_dpr_changes(&resize_observer)
	}
	event_listeners := host.register_event_listeners(inner.clone())
	safe_closure := host.make_closure(WindowClosure{ kind: .safe_area, weak: [inner.downgrade()] })
	safe_observer := host.resize_observer_new(&safe_closure) or {
		message := 'Failed to observe safe area: ${err.msg()}'
		host.warn(&message)
		NativeHandle{}
	}
	if !safe_observer.is_empty() {
		host.observe_safe_area(&inner.inner.get().viewport, &safe_observer)
	}
	return WebWindow{
		inner:                      inner
		display:                    display
		lifecycle:                  lifecycle
		active_window:              active_window
		raf_closure:                raf_closure
		resize_observer:            resize_observer
		resize_observer_closure:    resize_closure
		safe_area_observer:         safe_observer
		safe_area_observer_closure: safe_closure
		event_listeners:            event_listeners
	}
}

fn rust_u32(value f64) u32 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= f64(u32(0xffffffff)) { return u32(0xffffffff) }
	return u32(value)
}

fn (window &WindowRef) resize_observed(entries &[]ResizeEntry) {
	if entries.len == 0 || !entries[0].valid { return }
	inner := window.inner.get()
	dpr := inner.host.device_pixel_ratio(&inner.browser_window)
	dpr_f32 := f32(dpr)
	entry := entries[0]
	mut physical := PhysicalSize{}
	mut logical := Size{}
	if inner.has_device_pixel_support {
		physical = PhysicalSize{ width: rust_u32(entry.device_inline), height: rust_u32(entry.device_block) }
		logical = Size{ width: f32(f64(physical.width) / dpr), height: f32(f64(physical.height) / dpr) }
	} else {
		// Safari fallback: use contentRect (always CSS px).
		logical = Size{ width: f32(entry.content_width), height: f32(entry.content_height) }
		physical = PhysicalSize{ width: rust_u32(math.round(f64(logical.width) * dpr)), height: rust_u32(math.round(f64(logical.height) * dpr)) }
	}
	mut scale_changed := false
	mut size_changed := false
	lock inner.control {
		scale_changed = inner.control.notify_scale
		inner.control.notify_scale = false
		size_changed = inner.control.last_physical_size != physical
		if !scale_changed && !size_changed { return }
		inner.control.last_physical_size = physical
	}
	// Skip rendering to a zero-size canvas (e.g. display:none).
	if physical.width == 0 || physical.height == 0 {
		lock inner.state {
			inner.state.bounds = Bounds{ origin: inner.state.bounds.origin, size: Size{} }
			inner.state.scale_factor = dpr_f32
		}
		// Still fire the callback so GPUI knows the window is gone.
		_ = window.with_callback(.resize, CallbackEvent{ kind: .resize, size: Size{}, scale: dpr_f32 })
		return
	}
	mut max_dimension := u32(0)
	rlock inner.state {
		max_dimension = inner.state.max_texture_dimension
	}
	clamped := PhysicalSize{ width: u32_min(physical.width, max_dimension), height: u32_min(physical.height, max_dimension) }
	// Recompute the logical size from the clamped physical size so
	// that scale_factor still maps GPUI's logical bounds exactly onto
	// the surface; otherwise clamping would silently distort the
	// effective scale.
	if clamped != physical {
		logical = Size{ width: f32(f64(clamped.width) / dpr), height: f32(f64(clamped.height) / dpr) }
	}
	lock inner.control {
		inner.control.pending_physical_size = clamped
	}
	lock inner.state {
		inner.state.bounds = Bounds{ origin: inner.state.bounds.origin, size: logical }
		inner.state.scale_factor = dpr_f32
	}
	_ = window.with_callback(.resize, CallbackEvent{ kind: .resize, size: logical, scale: dpr_f32 })
	// ResizeObserver runs after layout but before the browser paints.
	// Render synchronously here so the newly resized CSS canvas is
	// never presented with its previous backing image stretched into
	// the new viewport dimensions.
	_ = window.with_callback(.request_frame, CallbackEvent{
		kind:  .request_frame
		frame: RequestFrameOptions{
			require_presentation: true
			force_render:         true
			signal_at:            none
			signal_source:        .native_callback
		}
	})
}

fn u32_min(left u32, right u32) u32 { return if left < right { left } else { right } }

// Rust Display emits ordinary decimal notation for these CSS numbers.
fn display_number_f64(value f64) string {
	if math.is_nan(value) { return 'NaN' }
	text := value.strlong()
	return if text.ends_with('.0') { text[..text.len - 2] } else { text }
}

fn display_number_f32(value f32) string {
	if math.is_nan(f64(value)) { return 'NaN' }
	text := value.strlong()
	return if text.ends_with('.0') { text[..text.len - 2] } else { text }
}

fn current_appearance(browser_window &NativeHandle, host &Host) WindowAppearance {
	query := '(prefers-color-scheme: dark)'
	mql := host.match_media(browser_window, &query) or { return .light }
	return if !mql.is_empty() && host.media_matches(&mql) { .dark } else { .light }
}

/// The Page Visibility API: `hidden` when the tab is in the background or the
/// browser window is minimized. A missing document reads as visible.
fn document_visibility(browser_window &NativeHandle, host &Host) WindowVisibility {
	document := host.document(browser_window)
	if document.is_empty() { return .visible }
	key := 'visibilityState'
	value := host.reflect_get(&document, &key) or { return .visible }
	state := host.as_string(&value) or { return .visible }
	return if state == 'visible' { .visible } else { .hidden }
}

fn document_is_active(browser_window &NativeHandle, host &Host) bool {
	if document_visibility(browser_window, host) != .visible { return false }
	document := host.document(browser_window)
	if document.is_empty() { return true }
	return host.has_focus(&document) or { true }
}

// Safari does not support `devicePixelContentBoxSize`, so detect whether it's available.
fn check_device_pixel_support(host &Host) bool {
	global := host.global()
	constructor_name := 'ResizeObserverEntry'
	constructor := host.reflect_get(&global, &constructor_name) or { return false }
	prototype_name := 'prototype'
	prototype := host.reflect_get(&constructor, &prototype_name) or { return false }
	property := 'devicePixelContentBoxSize'
	descriptor := host.own_property_descriptor(&prototype, &property)
	return !host.is_undefined(&descriptor)
}

@[markused]
fn (mut window WebWindow) drop() {
	if window.closed { return }
	window.closed = true
	inner := window.inner.inner.get()
	// Cancel the pending requestAnimationFrame callback before
	// `_raf_closure` is freed, and disconnect the resize observer before
	// `_resize_observer_closure` is freed; a late invocation of either
	// would throw "closure invoked after being dropped".
	mut raf_id := ?i32(none)
	lock inner.control {
		raf_id = inner.control.raf_id
		inner.control.raf_id = none
	}
	if id := raf_id { inner.host.cancel_animation_frame(&inner.browser_window, id) or {} }
	// A frame waker that outlives this window must not re-schedule the
	// freed closure; without a stored function, `wake_frame_loop` no-ops.
	lock inner.control {
		inner.control.raf_functions.clear()
	}
	if !window.resize_observer.is_empty() {
		inner.host.observer_disconnect(&window.resize_observer)
	}
	if !window.safe_area_observer.is_empty() {
		inner.host.observer_disconnect(&window.safe_area_observer)
	}
	// The DPR media-query closure captures an `Rc<WebWindowInner>` and is
	// stored inside the inner itself, forming a reference cycle; take it
	// out so the inner can actually be freed.
	lock inner.control {
		inner.control.mql_handles.clear()
	}
	inner.host.remove_element(&inner.canvas)
	inner.host.ime_remove(&inner.ime_mirror)
	window.active_window.clear()
	window.lifecycle.set(.closed)
	window.inner.drop()
	window.display.release()
	window.lifecycle.drop()
	window.active_window.drop()
	window.raf_closure.release()
	window.resize_observer.release()
	window.resize_observer_closure.release()
	window.safe_area_observer.release()
	window.safe_area_observer_closure.release()
	window.event_listeners.release()
}
