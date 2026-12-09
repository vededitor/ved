// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/gpui_windows/src/direct_manipulation.rs.
module windowsmanipulation

import math
import sync
import sync.arc

// Default viewport size in pixels. The actual content size doesn't matter
// because we're using the viewport only for gesture recognition, not for
// visual output.
pub const default_viewport_size = 1000

pub enum Operation {
	create_manager get_update_manager create_viewport activate_configuration
	set_viewport_options set_viewport_rect activate enable update pointer_type
	set_contact stop abandon deactivate cursor_position screen_to_client
	current_modifiers zoom_to_rect release
}
pub enum ObjectKind { manager update_manager viewport }
pub enum PointerType { unknown mouse touch pen touchpad }
pub enum TouchPhase { started moved ended }
pub enum GestureKind { none scroll pinch }
pub enum ViewportStatus { other running inertia ready }
pub enum InputKind { scroll pinch }
pub enum ScrollSource { pointer }

pub struct Point {
pub:
	x f32
	y f32
}
pub struct PlatformInput {
pub:
	kind InputKind
	position Point
	delta Point
	pinch_delta f32
	modifiers u32
	phase TouchPhase
	source ScrollSource = .pointer
}

pub struct Request {
pub:
	op Operation
	object u64
	window u64
	pointer_id u32
	point Point
	rect [4]f32
	flags []string
	kind ObjectKind
}
pub struct Reply {
pub:
	object u64
	pointer_type PointerType
	point Point
	modifiers u32
}

// Snapshot returned by the native content-transform read. A read failure is
// propagated before any gesture state changes, as GetContentTransform does.
pub struct Content {
pub:
	transform [6]f32
	failure ?string
}

// A host lease outlives every COM object and callback retaining it. The native
// adapter performs the exact requested operation and must return native errors.
pub struct HostLease implements Drop {
pub:
	id u64
	release fn (u64) = noop_release
}
fn (mut lease HostLease) drop() { lease.release(lease.id) }

pub struct Backend implements IClone {
pub:
	owner arc.Arc[HostLease]
	invoke fn (&HostLease, &Request) !Reply = unavailable_call
	register fn (&HostLease, u64, u64, EventHandler) !u32 = unavailable_register
	log fn (&HostLease, &string) = noop_log
}
fn noop_release(_ u64) {}
fn noop_log(_ &HostLease, _ &string) {}
fn (backend &Backend) call(request Request) !Reply { return backend.invoke(backend.owner.get(), &request) }
fn (backend &Backend) log_call(request Request) {
	backend.call(request) or { message := err.msg(); backend.log(backend.owner.get(), &message) }
}

struct NativeObject implements Drop {
mut:
	backend Backend
	id u64
	kind ObjectKind
}
fn (mut object NativeObject) drop() {
	object.backend.log_call(Request{op: .release, object: object.id, kind: object.kind})
	object.backend.owner.drop()
}

struct SharedState implements Drop {
mut:
	lock sync.Mutex
	scale_factor f32
	gesture_kind GestureKind
	last_scale f32 = 1
	last_x_offset f32
	last_y_offset f32
	scroll_phase TouchPhase = .started
	pending_events []PlatformInput
}

fn (mut state SharedState) drop() {
	unsafe { state.pending_events.free() }
	state.lock.destroy()
}

pub struct DirectManipulationHandler implements Drop {
mut:
	backend Backend
	manager NativeObject
	update_manager NativeObject
	viewport NativeObject
	window u64
	handler_cookie u32
	event_handler EventHandler
}

pub struct EventHandler implements IClone {
	mut:
	window u64
	backend Backend
	state arc.Arc[SharedState]
}

pub fn new(backend Backend, window u64, scale_factor f32) !DirectManipulationHandler {
	manager_id := backend.call(Request{op: .create_manager})!.object
	manager := NativeObject{backend: backend.clone(), id: manager_id, kind: .manager}
	update_id := backend.call(Request{op: .get_update_manager, object: manager_id})!.object
	update_manager := NativeObject{backend: backend.clone(), id: update_id, kind: .update_manager}
	viewport_id := backend.call(Request{op: .create_viewport, object: manager_id, window: window})!.object
	viewport := NativeObject{backend: backend.clone(), id: viewport_id, kind: .viewport}
	backend.call(Request{op: .activate_configuration, object: viewport_id, flags: ['interaction', 'translation_x', 'translation_y', 'translation_inertia', 'rails_x', 'rails_y', 'scaling']})!
	backend.call(Request{op: .set_viewport_options, object: viewport_id, flags: ['manual_update', 'disable_pixel_snapping']})!
	backend.call(Request{op: .set_viewport_rect, object: viewport_id, rect: [f32(0), 0, default_viewport_size, default_viewport_size]!})!
	backend.call(Request{op: .activate, object: manager_id, window: window})!
	backend.call(Request{op: .enable, object: viewport_id})!
	events := new_event_handler(backend.clone(), window, scale_factor)
	cookie := backend.register(backend.owner.get(), viewport_id, window, events.clone())!
	backend.call(Request{op: .update, object: update_id})!
	return DirectManipulationHandler{backend: backend, manager: manager, update_manager: update_manager, viewport: viewport, window: window, handler_cookie: cookie, event_handler: events}
}

pub fn (handler &DirectManipulationHandler) set_scale_factor(scale_factor f32) {
	mut state := unsafe { handler.event_handler.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	state.scale_factor = scale_factor
}

pub fn (handler &DirectManipulationHandler) on_pointer_hit_test(wparam u64) {
	pointer_id := u32(wparam & 0xffff)
	type_reply := handler.backend.call(Request{op: .pointer_type, pointer_id: pointer_id}) or { return }
	if type_reply.pointer_type == .touchpad {
		handler.backend.log_call(Request{op: .set_contact, object: handler.viewport.id, pointer_id: pointer_id})
	}
}

pub fn (handler &DirectManipulationHandler) update() { handler.backend.log_call(Request{op: .update, object: handler.update_manager.id}) }
pub fn (handler &DirectManipulationHandler) drain_events() []PlatformInput { return handler.event_handler.drain_events() }
pub fn (handler &DirectManipulationHandler) events() EventHandler { return handler.event_handler.clone() }

fn (mut handler DirectManipulationHandler) drop() {
	handler.backend.log_call(Request{op: .stop, object: handler.viewport.id})
	handler.backend.log_call(Request{op: .abandon, object: handler.viewport.id})
	handler.backend.log_call(Request{op: .deactivate, object: handler.manager.id, window: handler.window})
	// A V custom destructor owns recursive cleanup of its fields.
	handler.viewport.drop()
	handler.update_manager.drop()
	handler.manager.drop()
	handler.event_handler.state.drop()
	handler.event_handler.backend.owner.drop()
	handler.backend.owner.drop()
}

pub fn new_event_handler(backend Backend, window u64, scale_factor f32) EventHandler {
	return EventHandler{backend: backend, window: window, state: arc.new(SharedState{scale_factor: scale_factor})}
}

pub fn (handler &EventHandler) drain_events() []PlatformInput {
	mut state := unsafe { handler.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut result := []PlatformInput{}
	for state.pending_events.len > 0 { result << state.pending_events.pop_left() }
	return result
}

fn (handler &EventHandler) mouse_position_with_scale(scale_factor f32) Point {
	position := handler.backend.call(Request{op: .cursor_position}) or { Reply{} }
	client := handler.backend.call(Request{op: .screen_to_client, window: handler.window, point: position.point}) or { position }
	return Point{x: client.point.x / scale_factor, y: client.point.y / scale_factor}
}

pub fn (handler &EventHandler) mouse_position() Point {
	mut state := unsafe { handler.state.get() }
	state.lock.lock()
	scale := state.scale_factor
	state.lock.unlock()
	return handler.mouse_position_with_scale(scale)
}

fn (handler &EventHandler) end_gesture_locked(mut state SharedState) {
	position := handler.mouse_position_with_scale(state.scale_factor)
	modifiers := handler.backend.call(Request{op: .current_modifiers}) or { Reply{} }
	match state.gesture_kind {
		.scroll { state.pending_events << PlatformInput{kind: .scroll, position: position, modifiers: modifiers.modifiers, phase: .ended} }
		.pinch { state.pending_events << PlatformInput{kind: .pinch, position: position, modifiers: modifiers.modifiers, phase: .ended} }
		.none {}
	}
	state.gesture_kind = .none
}

pub fn (handler &EventHandler) end_gesture() {
	mut state := unsafe { handler.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	handler.end_gesture_locked(mut state)
}

pub fn (handler &EventHandler) on_viewport_status_changed(viewport ?u64, current ViewportStatus, previous ViewportStatus) ! {
	if current == previous { return }
	mut reset_viewport := false
	mut viewport_id := u64(0)
	mut state := unsafe { handler.state.get() }
	state.lock.lock()
	// A new gesture interrupted inertia, so end the old sequence.
	if current == .running && previous == .inertia { handler.end_gesture_locked(mut state) }
	if current == .ready {
		handler.end_gesture_locked(mut state)
		// Reset the content transform so the viewport is ready for the next gesture.
		// ZoomToRect triggers a second RUNNING -> READY cycle, so prevent an infinite loop here.
		if state.last_scale != 1 || state.last_x_offset != 0 || state.last_y_offset != 0 {
			if id := viewport { reset_viewport = true; viewport_id = id }
		}
		// Publish the reset before calling native code. A synchronous reset
		// callback then sees the identity transform, exactly as a queued callback
		// does after Rust's reset. Later gesture updates must not be overwritten.
		state.last_scale = 1
		state.last_x_offset = 0
		state.last_y_offset = 0
	}
	state.lock.unlock()
	// COM may reenter the handler: never hold the state mutex across ZoomToRect.
	if reset_viewport {
		handler.backend.log_call(Request{op: .zoom_to_rect, object: viewport_id, rect: [f32(0), 0, default_viewport_size, default_viewport_size]!})
	}
}

pub fn (handler &EventHandler) on_viewport_updated(_ ?u64) ! {}

pub fn (handler &EventHandler) on_content_updated(content ?Content) ! {
	// Get the 6-element content transform: [scale, 0, 0, scale, tx, ty].
	current := content or { return error('E_POINTER') }
	if failure := current.failure { return error(failure) }
	xform := current.transform
	mut state := unsafe { handler.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	scale := xform[0]
	x_offset := xform[4] / state.scale_factor
	y_offset := xform[5] / state.scale_factor
	if scale == 0 { return }
	last_scale := state.last_scale
	last_x := state.last_x_offset
	last_y := state.last_y_offset
	if float_equals(scale, last_scale) && float_equals(x_offset, last_x) && float_equals(y_offset, last_y) { return }
	position := handler.mouse_position_with_scale(state.scale_factor)
	modifiers := handler.backend.call(Request{op: .current_modifiers}) or { Reply{} }
	// Direct Manipulation reports both translation and scale in every content update.
	// Translation values can shift during a pinch due to the zoom center shifting.
	// We classify each gesture as either scroll or pinch and only emit one type of event.
	// We allow Scroll -> Pinch (a pinch can start with a small pan) but not the reverse.
	if !float_equals(scale, 1) {
		if state.gesture_kind != .pinch {
			handler.end_gesture_locked(mut state)
			state.gesture_kind = .pinch
			state.pending_events << PlatformInput{kind: .pinch, position: position, modifiers: modifiers.modifiers, phase: .started}
		}
	} else if state.gesture_kind == .none {
		state.gesture_kind = .scroll
		state.scroll_phase = .started
	}
	match state.gesture_kind {
		.scroll {
			phase := state.scroll_phase
			state.scroll_phase = .moved
			state.pending_events << PlatformInput{kind: .scroll, position: position, delta: Point{x: x_offset - last_x, y: y_offset - last_y}, modifiers: modifiers.modifiers, phase: phase}
		}
		.pinch {
			state.pending_events << PlatformInput{kind: .pinch, position: position, pinch_delta: scale / last_scale - 1, modifiers: modifiers.modifiers, phase: .moved}
		}
		.none {}
	}
	state.last_scale = scale
	state.last_x_offset = x_offset
	state.last_y_offset = y_offset
}

pub fn float_equals(first f32, second f32) bool {
	epsilon := f32(0.00001)
	return math.abs(first - second) < epsilon * math.max(math.max(math.abs(first), math.abs(second)), epsilon)
}

fn unavailable_call(_ &HostLease, _ &Request) !Reply { return error('Win32 DirectManipulation adapter is not installed') }
fn unavailable_register(_ &HostLease, _ u64, _ u64, _ EventHandler) !u32 { return error('Win32 event handler adapter is not installed') }
