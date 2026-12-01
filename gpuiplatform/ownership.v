// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import sync.arc

// NativeLease preserves Arc/Rc sharing. Cloning retains the same native object;
// the final owner calls its release function exactly once.
pub struct NativeLease implements Drop {
	core arc.Arc[NativeLeaseCore]
pub:
	id u64
}

struct NativeLeaseCore implements Drop {
	id      u64
	release fn (u64) = fn (_ u64) {}
}

pub struct NativeRelease {
	call fn (u64) = unsafe { nil }
}

// Safety: release must be a named/static noncapturing function.
@[unsafe]
pub fn static_native_release(release fn (u64)) NativeRelease {
	return NativeRelease{ call: release }
}

pub fn native_lease(id u64, release NativeRelease) NativeLease {
	$if !ownership ? {
		$compile_error('gpuiplatform requires V -ownership')
	}
	return NativeLease{ core: arc.new(NativeLeaseCore{ id: id, release: release.call }), id: id }
}

pub fn clone_native_lease(value &NativeLease) NativeLease {
	return NativeLease{ core: value.core.clone(), id: value.id }
}

pub fn (value &NativeLease) clone() NativeLease { return clone_native_lease(value) }

@[markused]
fn (mut value NativeLeaseCore) drop() { value.release(value.id) }

@[markused]
pub fn (mut value NativeLease) drop() { value.core.drop() }

pub fn native_lease_count(value &NativeLease) u64 { return value.core.strong_count() }

// Every callback capture has a closed, owning representation. NativeLease can
// retain arbitrary sibling state through its typed native release contract;
// strings, buffers and image handles are owned directly. There are no borrowed
// pointers, interfaces, or captured raw closures in this payload.
pub struct CallbackCapture {
pub mut:
	leases        []NativeLease
	strings       []string
	bytes         []u8
	integers      []i64
	images        []SharedImage
	render_images []SharedRenderImage
	weak_contexts []AsyncWindowContext
}

pub fn capture_native(lease NativeLease) CallbackCapture {
	return CallbackCapture{ leases: [lease] }
}

// The dispatch function is noncapturing. All state travels in the owned payload.
// Array storage provides an explicit one-owner slot and deterministic removal.
pub struct StaticDispatch[A, R] {
	call fn (mut CallbackCapture, A) R = unsafe { nil }
}

// Safety: call must be a named/static function with no closure captures. Put all
// captured values in CallbackCapture, passed to owned_callback outside unsafe.
@[unsafe]
pub fn static_dispatch[A, R](call fn (mut CallbackCapture, A) R) StaticDispatch[A, R] {
	return StaticDispatch[A, R]{ call: call }
}

pub struct OwnedCallback[A, R] implements Owned, Drop {
mut:
	captures []CallbackCapture
	call     fn (mut CallbackCapture, A) R = unsafe { nil }
	closed   bool
}

pub fn owned_callback[A, R](capture CallbackCapture, dispatch StaticDispatch[A, R]) OwnedCallback[A, R] {
	assert !isnil(dispatch.call), 'missing callback dispatcher'
	return OwnedCallback[A, R]{ captures: [capture], call: dispatch.call }
}

pub fn call_callback[A, R](mut callback OwnedCallback[A, R], arg A) R {
	assert !callback.closed && callback.captures.len == 1, 'callback has been closed'
	return callback.call(mut callback.captures[0], arg)
}

pub fn cancel_callback[A, R](callback OwnedCallback[A, R]) {
	mut owner := callback
	owner.drop()
}

@[markused]
pub fn (mut callback OwnedCallback[A, R]) drop() {
	if callback.closed { return }
	callback.closed = true
	callback.captures.clear()
}

pub struct OnceCallback implements Owned, Drop {
mut:
	callback OwnedCallback[Unit, Unit]
	called   bool
}

pub fn once_callback(capture CallbackCapture, dispatch StaticDispatch[Unit, Unit]) OnceCallback {
	return OnceCallback{ callback: owned_callback[Unit, Unit](capture, dispatch) }
}

pub fn once_with_capture(capture CallbackCapture, dispatch StaticDispatch[Unit, Unit]) OnceCallback {
	return once_callback(capture, dispatch)
}

fn invoke_once(mut callback OnceCallback) {
	if !callback.called {
		callback.called = true
		call_callback(mut callback.callback, Unit{})
	}
}

pub fn run_once(callback OnceCallback) {
	mut owner := callback
	invoke_once(mut owner)
}

pub fn cancel_once(callback OnceCallback) {
	mut owner := callback
	owner.drop()
}

@[markused]
pub fn (mut callback OnceCallback) drop() {
	callback.called = true
	callback.callback.drop()
}

pub struct ActivityGuard implements Owned, Drop {
mut:
	release OnceCallback
}

pub fn activity_guard(release OnceCallback) ActivityGuard {
	return ActivityGuard{ release: release }
}

pub fn activity_guard_with_capture(capture CallbackCapture, release StaticDispatch[Unit, Unit]) ActivityGuard {
	return ActivityGuard{ release: once_with_capture(capture, release) }
}

fn noop_callback_dispatch(mut _ CallbackCapture, _ Unit) Unit { return Unit{} }

pub fn activity_guard_noop() ActivityGuard {
	dispatch := unsafe { static_dispatch[Unit, Unit](noop_callback_dispatch) }
	return activity_guard(once_callback(CallbackCapture{}, dispatch))
}

fn release_activity_guard(mut guard ActivityGuard) {
	invoke_once(mut guard.release)
	guard.release.drop()
}

@[markused]
pub fn (mut guard ActivityGuard) drop() { release_activity_guard(mut guard) }

pub type TimerResolutionGuard = ActivityGuard

// Arc<Fn> uses an immutable capture borrow. Cloning shares that capture rather
// than copying it, and the final strong owner destroys the payload.
struct SharedCallbackData[A, R] {
	capture CallbackCapture
	call    fn (&CallbackCapture, A) R = unsafe { nil }
}

pub struct StaticSharedDispatch[A, R] {
	call fn (&CallbackCapture, A) R = unsafe { nil }
}

// Safety: call must be a named/static noncapturing function. It borrows capture.
@[unsafe]
pub fn static_shared_dispatch[A, R](call fn (&CallbackCapture, A) R) StaticSharedDispatch[A, R] {
	return StaticSharedDispatch[A, R]{ call: call }
}

pub struct SharedCallback[A, R] implements Drop {
	owner arc.Arc[SharedCallbackData[A, R]]
}

pub fn shared_callback[A, R](capture CallbackCapture, dispatch StaticSharedDispatch[A, R]) SharedCallback[A, R] {
	assert !isnil(dispatch.call), 'missing shared callback dispatcher'
	return SharedCallback[A, R]{ owner: arc.new(SharedCallbackData[A, R]{ capture: capture, call: dispatch.call }) }
}

pub fn clone_shared_callback[A, R](value &SharedCallback[A, R]) SharedCallback[A, R] {
	return SharedCallback[A, R]{ owner: value.owner.clone() }
}

pub fn (value &SharedCallback[A, R]) clone() SharedCallback[A, R] {
	return clone_shared_callback(value)
}

pub fn call_shared_callback[A, R](callback &SharedCallback[A, R], arg A) R {
	data := callback.owner.get()
	return data.call(&data.capture, arg)
}

@[markused]
pub fn (mut callback SharedCallback[A, R]) drop() { callback.owner.drop() }

pub struct SharedImage implements Drop {
	owner arc.Arc[Image]
}

pub fn share_image(value Image) SharedImage { return SharedImage{ owner: arc.new(value) } }

pub fn (value &SharedImage) clone() SharedImage { return clone_shared_image(value) }

pub fn clone_shared_image(value &SharedImage) SharedImage {
	return SharedImage{ owner: value.owner.clone() }
}

pub fn copy_shared_image(value &SharedImage) Image { return clone_image(value.owner.get()) }

// A reader receives a scoped immutable borrow and returns no escaping value.
pub fn read_shared_image[R](value &SharedImage, mut reader R) { reader.read(value.owner.get()) }

@[markused]
pub fn (mut value SharedImage) drop() { value.owner.drop() }

pub struct SharedRenderImage implements Drop {
	owner arc.Arc[RenderImage]
}

pub fn share_render_image(value RenderImage) SharedRenderImage {
	return SharedRenderImage{ owner: arc.new(value) }
}

pub fn clone_render_image(value &SharedRenderImage) SharedRenderImage {
	return SharedRenderImage{ owner: value.owner.clone() }
}

pub fn (value &SharedRenderImage) clone() SharedRenderImage { return clone_render_image(value) }

pub fn copy_render_image(value &SharedRenderImage) RenderImage {
	image := value.owner.get()
	mut frames := []Frame{}
	for frame in image.frames {
		frames << Frame{ width: frame.width, height: frame.height, left: frame.left, top: frame.top, delay_numerator: frame.delay_numerator, delay_denominator: frame.delay_denominator, bytes: frame.bytes.clone() }
	}
	return RenderImage{ frames: frames }
}

pub fn read_render_image[R](value &SharedRenderImage, mut reader R) {
	reader.read(value.owner.get())
}

@[markused]
pub fn (mut value SharedRenderImage) drop() { value.owner.drop() }

pub struct SharedRgbaImage implements Drop {
	owner arc.Arc[Frame]
}

pub fn share_rgba_image(value Frame) SharedRgbaImage {
	return SharedRgbaImage{ owner: arc.new(value) }
}

pub fn (value &SharedRgbaImage) clone() SharedRgbaImage {
	return SharedRgbaImage{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value SharedRgbaImage) drop() { value.owner.drop() }
