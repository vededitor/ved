module platformscheduler

import sync.arc

// Native allocations enter this boundary with an explicit destructor. Every
// callback retains a clone of this owner, so callback state cannot outlive it.
pub struct NativeResource implements Owned, Drop {
pub:
	payload voidptr
	destroy fn (voidptr) = no_native_payload
}

fn no_native_payload(_ voidptr) {}
fn (mut resource NativeResource) drop() { resource.destroy(resource.payload) }

pub struct NativeHandle implements Owned, Drop {
pub:
	resource arc.Arc[NativeResource]
}

pub fn native_handle(payload voidptr, destroy fn (voidptr)) NativeHandle {
	return NativeHandle{resource: arc.new(NativeResource{payload: payload, destroy: destroy})}
}

pub fn empty_handle() NativeHandle { return native_handle(unsafe { nil }, no_native_payload) }
pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{resource: handle.resource.clone()} }
fn (mut handle NativeHandle) drop() { handle.resource.drop() }
pub fn (handle &NativeHandle) payload() voidptr { return handle.resource.get().payload }

pub enum Priority { low normal high }

pub struct RunnableMeta {
pub:
	location string
	spawned i64
}

pub type RunnableInvoke = fn (&NativeHandle)

pub struct Runnable implements Owned, Drop {
pub:
	capture NativeHandle
	invoke RunnableInvoke = missing_runnable
	metadata RunnableMeta
}

fn missing_runnable(_ &NativeHandle) { panic('native runnable is not connected') }
pub fn (runnable Runnable) run() { runnable.invoke(&runnable.capture) }

pub struct RealtimeCallback implements Owned, Drop {
pub:
	capture NativeHandle
	invoke RunnableInvoke = missing_runnable
}
pub fn (callback RealtimeCallback) run() { callback.invoke(&callback.capture) }

pub struct TimerResolutionGuard implements Owned, Drop {
pub:
	owner NativeHandle
}

pub type DispatchFn = fn (&NativeHandle, Runnable, Priority)
pub type DispatchAfterFn = fn (&NativeHandle, i64, Runnable)
pub type RealtimeFn = fn (&NativeHandle, RealtimeCallback)
// Monotonic instants are signed nanoseconds from one backend-selected epoch.
// All now/instant_now/park_deadline callbacks must share that epoch. Durations
// are nonnegative nanoseconds; only their difference is portable between hosts.
pub type NowFn = fn (&NativeHandle) i64

// Chrono DateTime<Utc> boundary: signed Unix whole seconds plus the original
// nanosecond component. Keeping both fields preserves subsecond precision and
// leap-second encodings (Chrono can represent nanoseconds >= 1_000_000_000).
pub struct UtcDateTime implements Copy {
pub:
	seconds i64
	nanoseconds u32
}

pub type UtcNowFn = fn (&NativeHandle) UtcDateTime
pub type ResolutionFn = fn (&NativeHandle) TimerResolutionGuard

pub struct DispatcherFunctions {
pub:
	dispatch DispatchFn = missing_dispatch
	dispatch_main DispatchFn = missing_dispatch
	dispatch_after DispatchAfterFn = missing_dispatch_after
	spawn_realtime RealtimeFn = missing_realtime
	now NowFn = missing_now
	increase_resolution ResolutionFn = missing_resolution
}

pub struct PlatformDispatcher implements Owned, Drop {
pub:
	owner NativeHandle
	api DispatcherFunctions
}

fn missing_dispatch(_ &NativeHandle, _ Runnable, _ Priority) { panic('native platform dispatch is not connected') }
fn missing_dispatch_after(_ &NativeHandle, _ i64, _ Runnable) { panic('native delayed dispatch is not connected') }
fn missing_realtime(_ &NativeHandle, _ RealtimeCallback) { panic('native realtime thread is not connected') }
fn missing_now(_ &NativeHandle) i64 { panic('native clock is not connected') }
fn missing_resolution(_ &NativeHandle) TimerResolutionGuard { panic('native timer resolution is not connected') }

pub type ParkFn = fn (&NativeHandle)
pub type ParkDeadlineFn = fn (&NativeHandle, i64) bool

pub struct Parker implements Owned, Drop {
pub:
	owner NativeHandle
	park ParkFn = missing_park
	park_deadline ParkDeadlineFn = missing_park_deadline
	unpark ParkFn = missing_park
}
fn missing_park(_ &NativeHandle) { panic('native parker is not connected') }
fn missing_park_deadline(_ &NativeHandle, _ i64) bool { panic('native timed parker is not connected') }

pub struct Waker implements Owned, Drop {
pub:
	capture NativeHandle
	wake_fn ParkFn = missing_park
}
pub fn (waker &Waker) wake() { waker.wake_fn(&waker.capture) }
pub fn (waker &Waker) clone() Waker { return Waker{capture: waker.capture.clone(), wake_fn: waker.wake_fn} }

pub type FuturePollFn = fn (&NativeHandle, &Waker) bool
pub struct BlockingFuture implements Owned, Drop {
pub:
	owner NativeHandle
	poll FuturePollFn = missing_poll
}
fn missing_poll(_ &NativeHandle, _ &Waker) bool { panic('native pinned future is not connected') }

pub struct DedicatedOutput implements Owned, Drop {
pub:
	value NativeHandle
}

pub type DedicatedCallFn = fn (&NativeHandle, LocalExecutor) DedicatedOutput
pub struct DedicatedCallback implements Owned, Drop {
pub:
	capture NativeHandle
	invoke DedicatedCallFn = missing_dedicated_callback
}
fn missing_dedicated_callback(_ &NativeHandle, _ LocalExecutor) DedicatedOutput { panic('native dedicated future is not connected') }
pub fn (callback DedicatedCallback) call(executor LocalExecutor) DedicatedOutput { return callback.invoke(&callback.capture, executor) }

// The scheduler crate owns thread creation and joining/cancellation. This task
// owns that runtime's task handle, whose destructor performs its native cleanup.
pub struct DedicatedTask implements Owned, Drop {
pub:
	owner NativeHandle
}

pub type NewParkerFn = fn (&NativeHandle) Parker
pub type DedicatedSpawnFn = fn (&NativeHandle, u16, PlatformScheduler, DedicatedCallback) DedicatedTask
pub struct SchedulerServices implements Owned, Drop {
pub:
	owner NativeHandle
	instant_now NowFn = missing_now
	utc_now UtcNowFn = missing_utc_now
	new_parker NewParkerFn = missing_new_parker
	spawn_dedicated DedicatedSpawnFn = missing_dedicated_spawn
}
fn missing_new_parker(_ &NativeHandle) Parker { panic('native parker factory is not connected') }
fn missing_dedicated_spawn(_ &NativeHandle, _ u16, _ PlatformScheduler, _ DedicatedCallback) DedicatedTask { panic('native dedicated scheduler is not connected') }

pub struct TestScheduler {}

fn (mut value Runnable) drop() { value.capture.drop(); unsafe { value.metadata.location.free() } }

fn (mut value RealtimeCallback) drop() { value.capture.drop() }

fn (mut value TimerResolutionGuard) drop() { value.owner.drop() }

fn (mut value PlatformDispatcher) drop() { value.owner.drop() }

fn (mut value Parker) drop() { value.owner.drop() }

fn (mut value Waker) drop() { value.capture.drop() }

fn (mut value BlockingFuture) drop() { value.owner.drop() }

fn (mut value DedicatedOutput) drop() { value.value.drop() }

fn (mut value DedicatedCallback) drop() { value.capture.drop() }

fn (mut value DedicatedTask) drop() { value.owner.drop() }

fn (mut value SchedulerServices) drop() { value.owner.drop() }

fn missing_utc_now(_ &NativeHandle) UtcDateTime { panic('native UTC clock is not connected') }
