// SPDX-License-Identifier: Apache-2.0
// Browser, JavaScript, runnable, and thread adapters for dispatcher.rs.
module webdispatcher

import math
import sync.arc

pub enum Priority { realtime_audio high medium low }
pub enum LogLevel { info warn error }
pub struct BuildOptions implements Copy { pub: multithreaded bool }
pub struct Duration implements Copy { pub: seconds u64 nanoseconds u32 }
pub fn milliseconds(value u64) Duration { return Duration{seconds: value / 1000, nanoseconds: u32(value % 1000) * 1000000} }
fn (duration Duration) clamped_millis(maximum u64) u64 {
	if duration.seconds > maximum / 1000 { return maximum }
	value := duration.seconds * 1000 + duration.nanoseconds / 1000000
	return if value > maximum { maximum } else { value }
}
fn duration_from_seconds(value f64) Duration {
	if value < 0 || value != value || value >= 18446744073709551616.0 { panic('invalid duration from floating point seconds') }
	mut seconds := u64(value)
	mut nanos := u32(math.round_to_even((value - f64(seconds)) * 1000000000.0))
	if nanos == 1000000000 { seconds++; nanos = 0 }
	return Duration{seconds: seconds, nanoseconds: nanos}
}
pub struct Instant implements Copy { pub: nanoseconds u64 }

// The payload owns the captured runnable or FnOnce closure. close releases those
// captures after execution or cancellation; the wrapper invokes it exactly once.
pub interface RunnableAction {
 debug() string
mut:
 run()
 close()
}
pub struct Runnable implements Drop { mut: action RunnableAction @[required] released bool }
pub fn new_runnable(action RunnableAction) Runnable { return Runnable{action: action} }
pub fn (runnable Runnable) run() { mut owned := runnable; defer { owned.drop() }; owned.action.run() }
pub fn (runnable &Runnable) debug() string { return runnable.action.debug() }
pub fn (mut runnable Runnable) drop() { if runnable.released { return }; runnable.released = true; runnable.action.close() }
pub struct EmptyAction {}
pub fn (action &EmptyAction) debug() string { return 'EmptyAction' }
pub fn (mut action EmptyAction) run() {}
pub fn (mut action EmptyAction) close() {}

pub interface DeadlineHost { time_remaining_ms() f64 mut: close() }
pub struct DeadlineState implements Drop { mut: host DeadlineHost @[required] released bool }
pub fn (mut state DeadlineState) drop() { if state.released { return }; state.released = true; state.host.close() }
pub struct IdleDeadline implements IClone, Drop { pub mut: owner arc.Arc[DeadlineState] @[required] }
pub fn new_idle_deadline(host DeadlineHost) IdleDeadline { return IdleDeadline{owner: arc.new(DeadlineState{host: host})} }
pub fn (mut deadline IdleDeadline) drop() { deadline.owner.drop() }
pub fn (deadline &IdleDeadline) time_remaining_ms() f64 { return deadline.owner.get().host.time_remaining_ms() }

struct ThreadIdleState implements Drop {
	thread_id u64
mut:
	/// The deadline of the idle callback currently running; read by
	/// [`PlatformDispatcher::idle_time_remaining`] from inside the runnable.
	deadline []IdleDeadline
	/// Whether `requestIdleCallback` exists (it is absent on Safari), probed
	/// on first use.
	supported ?bool
	released bool
}
fn (mut state ThreadIdleState) clear_deadline() { for state.deadline.len > 0 { mut value := state.deadline.pop(); value.drop() } }
fn (mut state ThreadIdleState) drop() { if state.released { return }; state.released = true; state.clear_deadline(); unsafe { state.deadline.free() } }
struct ThreadLocals { mut: entries []ThreadIdleState released bool }
pub struct WindowState implements Drop { mut: host BrowserHost @[required] locals shared ThreadLocals }
pub fn (mut state WindowState) drop() {
	lock state.locals {
		if state.locals.released { return }; state.locals.released = true
		for state.locals.entries.len > 0 { mut entry := state.locals.entries.pop(); entry.drop() }
		unsafe { state.locals.entries.free() }
	}
	state.host.close()
}
pub struct Window implements IClone, Drop { pub mut: owner arc.Arc[WindowState] @[required] }
pub fn new_window(host BrowserHost) Window { return Window{owner: arc.new(WindowState{host: host})} }
pub fn (mut window Window) drop() { window.owner.drop() }
fn (window &Window) set_deadline(deadline IdleDeadline) {
	state := window.owner.get(); thread_id := state.host.current_thread_id()
	lock state.locals {
		for index in 0 .. state.locals.entries.len {
			if state.locals.entries[index].thread_id == thread_id {
				state.locals.entries[index].clear_deadline(); state.locals.entries[index].deadline << deadline; return
			}
		}
		state.locals.entries << ThreadIdleState{thread_id: thread_id, deadline: [deadline]}
	}
}
fn (window &Window) clear_deadline() {
	state := window.owner.get(); thread_id := state.host.current_thread_id()
	lock state.locals { for index in 0 .. state.locals.entries.len { if state.locals.entries[index].thread_id == thread_id { state.locals.entries[index].clear_deadline(); return } } }
}
pub fn (window &Window) current_idle_time_remaining() ?Duration {
	state := window.owner.get(); thread_id := state.host.current_thread_id()
	rlock state.locals { for index in 0 .. state.locals.entries.len { entry := &state.locals.entries[index]; if entry.thread_id == thread_id && entry.deadline.len > 0 { return duration_from_seconds(entry.deadline[0].time_remaining_ms() / 1000.0) } } }
	return none
}

pub struct ScheduledCallback implements Drop {
mut:
	runnables []Runnable
	idle_windows []Window
	released bool
}
fn callback_for(runnable Runnable) ScheduledCallback { return ScheduledCallback{runnables: [runnable]} }
fn idle_callback_for(window Window, runnable Runnable) ScheduledCallback { return ScheduledCallback{runnables: [runnable], idle_windows: [window]} }
pub fn (callback ScheduledCallback) invoke() {
	mut owned := callback; defer { owned.drop() }
	assert owned.idle_windows.len == 0
	owned.runnables.pop().run()
}
pub fn (callback ScheduledCallback) invoke_idle(deadline IdleDeadline) {
	mut owned := callback; defer { owned.drop() }
	mut window := owned.idle_windows[0].clone(); defer { window.drop() }
	window.set_deadline(deadline)
	owned.runnables.pop().run()
	window.clear_deadline()
}
pub fn (mut callback ScheduledCallback) drop() {
	if callback.released { return }; callback.released = true
	for callback.runnables.len > 0 { mut runnable := callback.runnables.pop(); runnable.drop() }
	for callback.idle_windows.len > 0 { mut window := callback.idle_windows.pop(); window.drop() }
	unsafe { callback.runnables.free(); callback.idle_windows.free() }
}

pub interface WaitPromise {
mut:
 wait() !
 close()
}
pub struct Promise implements Drop { mut: host WaitPromise @[required] released bool }
pub fn new_promise(host WaitPromise) Promise { return Promise{host: host} }
pub fn (promise Promise) wait() ! { mut owned := promise; defer { owned.drop() }; owned.host.wait()! }
pub fn (mut promise Promise) drop() { if promise.released { return }; promise.released = true; promise.host.close() }
pub struct WaitResult implements Drop { pub: is_async bool mut: promises []Promise released bool }
pub fn synchronous_wait() WaitResult { return WaitResult{} }
pub fn asynchronous_wait(promise Promise) WaitResult { return WaitResult{is_async: true, promises: [promise]} }
pub fn missing_async_value() WaitResult { return WaitResult{is_async: true} }
fn (mut result WaitResult) take_promise() Promise { if result.promises.len == 0 { panic("waitAsync result missing 'value'") }; return result.promises.pop() }
pub fn (mut result WaitResult) drop() { if result.released { return }; result.released = true; for result.promises.len > 0 { mut promise := result.promises.pop(); promise.drop() }; unsafe { result.promises.free() } }

pub interface ThreadHandle { mut: detach() }
pub struct WorkerHandle implements Drop { mut: host ThreadHandle @[required] released bool }
pub fn new_worker_handle(host ThreadHandle) WorkerHandle { return WorkerHandle{host: host} }
pub fn (mut handle WorkerHandle) drop() { if handle.released { return }; handle.released = true; handle.host.detach() }

// JavaScript reflection, scheduling, Promise suspension, and wasm-thread
// creation are external services. Consuming methods must retain or release their
// owning callbacks/tasks, including on errors. close releases host resources.
pub interface BrowserHost {
	has_global(name &string) !bool
	shared_memory_buffer() bool
	get_atomics() !
	get_wait_async_is_function() !bool
	current_thread_id() u64
	hardware_concurrency() f64
	window_available() bool
	now() Instant
	has_idle_callback() !bool
	set_timeout(callback ScheduledCallback, millis i32) !
	queue_microtask(callback ScheduledCallback)
	request_idle_callback(callback ScheduledCallback, timeout ?u32) !
	atomics_store(view &SignalView, value i32) !
	atomics_notify(view &SignalView) !
	wait_async(view &SignalView, expected i32) !WaitResult
	spawn_local(task WakerTask)
	spawn_worker(name string, task WorkerTask) !WorkerHandle
	log(level LogLevel, message &string)
mut:
	close()
}
pub struct UnavailableBrowser {}
pub fn (host &UnavailableBrowser) has_global(name &string) !bool { return error('JavaScript global reflection unavailable') }
pub fn (host &UnavailableBrowser) shared_memory_buffer() bool { return false }
pub fn (host &UnavailableBrowser) get_atomics() ! { return error('JavaScript Atomics unavailable') }
pub fn (host &UnavailableBrowser) get_wait_async_is_function() !bool { return error('JavaScript waitAsync reflection unavailable') }
pub fn (host &UnavailableBrowser) current_thread_id() u64 { return 0 }
pub fn (host &UnavailableBrowser) hardware_concurrency() f64 { return 0 }
pub fn (host &UnavailableBrowser) window_available() bool { return false }
pub fn (host &UnavailableBrowser) now() Instant { panic('browser clock adapter unavailable') }
pub fn (host &UnavailableBrowser) has_idle_callback() !bool { return error('browser idle-callback reflection unavailable') }
pub fn (host &UnavailableBrowser) set_timeout(callback ScheduledCallback, millis i32) ! { mut owned := callback; defer { owned.drop() }; return error('browser timeout adapter unavailable') }
pub fn (host &UnavailableBrowser) queue_microtask(callback ScheduledCallback) { mut owned := callback; defer { owned.drop() }; panic('browser microtask adapter unavailable') }
pub fn (host &UnavailableBrowser) request_idle_callback(callback ScheduledCallback, timeout ?u32) ! { mut owned := callback; defer { owned.drop() }; return error('browser idle callback adapter unavailable') }
pub fn (host &UnavailableBrowser) atomics_store(view &SignalView, value i32) ! { return error('JavaScript Atomics.store unavailable') }
pub fn (host &UnavailableBrowser) atomics_notify(view &SignalView) ! { return error('JavaScript Atomics.notify unavailable') }
pub fn (host &UnavailableBrowser) wait_async(view &SignalView, expected i32) !WaitResult { return error('JavaScript Atomics.waitAsync unavailable') }
pub fn (host &UnavailableBrowser) spawn_local(task WakerTask) { mut owned := task; defer { owned.drop() }; panic('browser local executor unavailable') }
pub fn (host &UnavailableBrowser) spawn_worker(name string, task WorkerTask) !WorkerHandle { mut owned := task; defer { owned.drop() }; return error('Wasm worker executor unavailable') }
pub fn (host &UnavailableBrowser) log(level LogLevel, message &string) {}
pub fn (mut host UnavailableBrowser) close() {}
fn log_message(window &Window, level LogLevel, message string) { window.owner.get().host.log(level, &message) }
