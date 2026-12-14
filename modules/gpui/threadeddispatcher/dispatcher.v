// SPDX-License-Identifier: Apache-2.0
module threadeddispatcher

import modules.gpui.gpuiqueue
import runtime
import sync.arc
import time

#flag -lpthread
#include "@VMODROOT/modules/gpui/threadeddispatcher/native_sync.h"
struct C.td_sync {}
fn C.td_sync_new() &C.td_sync
fn C.td_sync_free(&C.td_sync)
fn C.td_lock(&C.td_sync)
fn C.td_unlock(&C.td_sync)
fn C.td_wait(&C.td_sync)
fn C.td_wait_until(&C.td_sync, u64)
fn C.td_notify_one(&C.td_sync)
fn C.td_notify_all(&C.td_sync)
fn C.td_count(&C.td_sync) u64
fn C.td_increment(&C.td_sync)
fn C.td_decrement(&C.td_sync)
fn C.td_thread_id() u64

const min_threads = 2

// The scheduler's RunnableVariant and profiler are sibling-module adapters.
// The dispatcher owns each runnable until it executes or is cancelled.
pub interface RunnableBody {
	run() !
	cancel()
	profile_start()
	profile_finish()
}

pub struct Runnable implements Owned, Drop {
mut:
    bodies []RunnableBody
}

pub fn new_runnable(body RunnableBody) Runnable { return Runnable{bodies: [body]} }

pub fn (mut runnable Runnable) drop() {
    for runnable.bodies.len > 0 {
        body := runnable.bodies.pop()
        body.cancel()
        drop_owned(body)
    }
    unsafe { runnable.bodies.free() }
}

pub fn (mut runnable Runnable) run() {
    assert runnable.bodies.len == 1
    body := runnable.bodies.pop()
    body.profile_start()
    body.run() or { eprintln('threaded dispatcher task failed: ${err}') }
    body.profile_finish()
    drop_owned(body)
}

struct WaitState implements Owned, Drop {
	ptr &C.td_sync = C.td_sync_new()
}
fn (mut state WaitState) drop() { C.td_sync_free(state.ptr) }

// Tracks queued or running background/timer work. All notifications and the
// waiter's final readiness checks use the same lock, preventing lost wake-ups.
struct IdleTracker {
	native WaitState
}
fn (idle &IdleTracker) increment() {
	C.td_lock(idle.native.ptr)
	C.td_increment(idle.native.ptr)
	C.td_unlock(idle.native.ptr)
}
fn (idle &IdleTracker) decrement() {
	C.td_lock(idle.native.ptr)
	C.td_decrement(idle.native.ptr)
	if C.td_count(idle.native.ptr) == 0 { C.td_notify_all(idle.native.ptr) }
	C.td_unlock(idle.native.ptr)
}
struct InflightGuard['a] implements Owned, Drop {
	idle &'a IdleTracker
}
fn (mut guard InflightGuard['a]) drop['a]() { guard.idle.decrement() }
// Decrements on every normal/error exit. V panics abort, rather than unwind.
fn (idle &'a IdleTracker) decrement_on_drop['a]() InflightGuard['a] { return InflightGuard['a]{idle} }
fn (idle &IdleTracker) notify_under_lock() {
	C.td_lock(idle.native.ptr)
	C.td_notify_all(idle.native.ptr)
	C.td_unlock(idle.native.ptr)
}

pub struct TimerEntry implements Owned {
pub:
	due u64
	seq u64
mut:
	runnable Runnable
}
pub fn (entry &TimerEntry) eq(other &TimerEntry) bool { return entry.due == other.due && entry.seq == other.seq }
pub fn (entry &TimerEntry) partial_cmp(other &TimerEntry) ?int { return entry.cmp(other) }
pub fn (entry &TimerEntry) cmp(other &TimerEntry) int {
	// Reversed: the earliest deadline, then insertion order, wins the max-heap.
	if other.due < entry.due { return -1 }
	if other.due > entry.due { return 1 }
	if other.seq < entry.seq { return -1 }
	if other.seq > entry.seq { return 1 }
	return 0
}
fn compare_entries(a &TimerEntry, b &TimerEntry) int { return a.cmp(b) }

@[heap]
struct TimerQueue {
	native WaitState
mut:
	heap []TimerEntry
	next_seq u64
}
@[heap]
struct MainQueue {
	native WaitState
mut:
	receiver gpuiqueue.PriorityQueueReceiver[Runnable]
}

// Background work runs concurrently on workers; timers use a real-time timer
// thread. Main work is queued for the creating thread to drain. Unlike the
// deterministic TestDispatcher, this executes with production concurrency.
pub struct ThreadedDispatcher implements Owned {
	background_sender gpuiqueue.PriorityQueueSender[Runnable]
	main_sender gpuiqueue.PriorityQueueSender[Runnable]
	main arc.Arc[MainQueue]
	timers arc.Arc[TimerQueue]
	idle arc.Arc[IdleTracker]
	main_thread_id u64
}

pub fn default_dispatcher() ThreadedDispatcher { return new() }

// Worker and timer threads live for the process lifetime. Create once/reuse.
pub fn new() ThreadedDispatcher {
	background_sender, background_receiver := gpuiqueue.new_priority_queue[Runnable]()
	main_sender, main_receiver := gpuiqueue.new_priority_queue[Runnable]()
	idle := arc.new(IdleTracker{native: WaitState{}})
	thread_count := if runtime.nr_cpus() > min_threads { runtime.nr_cpus() } else { min_threads }
	for _ in 0 .. thread_count { spawn worker(background_receiver.clone(), idle.clone()) }
	timers := arc.new(TimerQueue{native: WaitState{}})
	spawn timer_worker(timers.clone(), idle.clone())
	return ThreadedDispatcher{background_sender, main_sender, arc.new(MainQueue{native: WaitState{}, receiver: main_receiver}), timers, idle, C.td_thread_id()}
}

fn worker(receiver gpuiqueue.PriorityQueueReceiver[Runnable], idle arc.Arc[IdleTracker]) {
	mut owned_receiver := receiver
	for {
		mut runnable := owned_receiver.pop() or { return }
		guard := idle.get().decrement_on_drop()
		runnable.run()
		_ = &guard
	}
}

fn timer_worker(timers arc.Arc[TimerQueue], idle arc.Arc[IdleTracker]) {
	state := timers.get()
	C.td_lock(state.native.ptr)
	for {
		if state.heap.len == 0 { C.td_wait(state.native.ptr); continue }
		due := state.heap[state.heap.len - 1].due
		if due > time.sys_mono_now() { C.td_wait_until(state.native.ptr, due); continue }
		mut shared_state := unsafe { state }
		mut entry := shared_state.heap.pop()
		// Register firing work before unlocking. Lock order is timer then idle;
		// the idle waiter never nests those locks in the opposite direction.
		idle.get().increment()
		C.td_unlock(state.native.ptr)
		run_timer(mut entry, idle.get())
		C.td_lock(state.native.ptr)
	}
}
fn run_timer(mut entry TimerEntry, idle &IdleTracker) {
	guard := idle.decrement_on_drop()
	entry.runnable.run()
	_ = &guard
}

// Drain main work and wait for work already due/running. Future timers are
// idle: real time cannot jump ahead. Must run on the creating thread.
pub fn (dispatcher &ThreadedDispatcher) run_until_idle() {
	dispatcher.run_until_idle_with(fn [dispatcher]() bool { return dispatcher.drain_main_queue() })
}
pub fn (dispatcher &ThreadedDispatcher) run_until_idle_with(run_turn fn () bool) {
	assert dispatcher.is_main_thread(), 'run_until_idle must be called on the threaded dispatcher main thread'
	for {
		if run_turn() { continue }
		// Check before taking idle lock: nesting would invert timer-worker order.
		if dispatcher.has_due_timer() {
			ptr := dispatcher.idle.get().native.ptr
			C.td_lock(ptr)
			C.td_wait_until(ptr, time.sys_mono_now() + u64(time.millisecond))
			C.td_unlock(ptr)
			continue
		}
		ptr := dispatcher.idle.get().native.ptr
		C.td_lock(ptr)
		// Main sends notify under this lock, before background decrements, so
		// no completion can slip between this recheck and the following wait.
		if dispatcher.main_queue_has_work() { C.td_unlock(ptr); continue }
		if C.td_count(ptr) == 0 { C.td_unlock(ptr); return }
		C.td_wait(ptr)
		C.td_unlock(ptr)
	}
}

// Unlike run_until_idle, wait across temporary quiescence and untracked
// external wakes. Check readiness between every task, including self-requeues.
pub fn (dispatcher &ThreadedDispatcher) run_until[T](ready fn () ?T) T {
	return dispatcher.run_until_with_frames[T](ready, fn () bool { return false })
}
pub fn (dispatcher &ThreadedDispatcher) run_one_main_task() bool {
	assert dispatcher.is_main_thread(), 'main tasks must run on the main thread'
	state := dispatcher.main.get()
	C.td_lock(state.native.ptr)
	mut shared_state := unsafe { state }
	result := shared_state.receiver.try_pop()
	C.td_unlock(state.native.ptr)
	if result.status != .item { return false }
	mut runnable := result.item or { return false }
	runnable.run()
	return true
}

// Snapshot count, not identities: higher-priority new work may overtake it.
pub fn (dispatcher &ThreadedDispatcher) run_ready_main_tasks() bool {
	return dispatcher.run_ready_main_tasks_with(fn () bool { return true }, fn () {})
}
pub fn (dispatcher &ThreadedDispatcher) run_ready_main_tasks_with(should_continue fn () bool, after_poll fn ()) bool {
	assert dispatcher.is_main_thread(), 'run_ready_main_tasks must run on the main thread'
	state := dispatcher.main.get()
	C.td_lock(state.native.ptr)
	pending := state.receiver.len()
	C.td_unlock(state.native.ptr)
	mut ran_any := false
	for _ in 0 .. pending {
		if !should_continue() || !dispatcher.run_one_main_task() { break }
		ran_any = true
		// Callback runs after the runnable returns and outside the queue lock.
		after_poll()
	}
	return ran_any
}
pub fn (dispatcher &ThreadedDispatcher) run_until_with_frames[T](ready fn () ?T, dispatch_frames fn () bool) T {
	assert dispatcher.is_main_thread(), 'main tasks must run on the main thread'
	for {
		if result := ready() { return result }
		ran_task := dispatcher.run_one_main_task()
		// A completion poll must not pull an unrelated frame into measurement.
		if result := ready() { return result }
		dispatched_frames := dispatch_frames()
		if ran_task || dispatched_frames { continue }
		ptr := dispatcher.idle.get().native.ptr
		C.td_lock(ptr)
		if dispatcher.main_queue_has_work() { C.td_unlock(ptr); continue }
		C.td_wait(ptr)
		C.td_unlock(ptr)
	}
}

// Drop pending runnables outside the timer lock. Their completion senders wake
// tasks; callers can then run_until_idle to drain cancellation follow-up work.
pub fn (dispatcher &ThreadedDispatcher) cancel_pending_timers() int {
	state := dispatcher.timers.get()
	C.td_lock(state.native.ptr)
	mut shared_state := unsafe { state }
	mut cancelled := []TimerEntry{}
	for shared_state.heap.len > 0 { cancelled << shared_state.heap.pop() }
	C.td_notify_all(state.native.ptr)
	C.td_unlock(state.native.ptr)
	count := cancelled.len
	for cancelled.len > 0 { mut entry := cancelled.pop(); entry.runnable.drop() }
	return count
}
pub fn (dispatcher &ThreadedDispatcher) debug_state() string {
	ptr := dispatcher.idle.get().native.ptr
	C.td_lock(ptr)
	inflight := C.td_count(ptr)
	C.td_unlock(ptr)
	state := dispatcher.timers.get()
	C.td_lock(state.native.ptr)
	timers := state.heap.len
	C.td_unlock(state.native.ptr)
	return 'ThreadedDispatcher { inflight: ${inflight}, pending_timers: ${timers}, main_queue_has_work: ${dispatcher.main_queue_has_work()} }'
}
pub fn (dispatcher &ThreadedDispatcher) is_idle() bool {
	if dispatcher.main_queue_has_work() || dispatcher.has_due_timer() { return false }
	ptr := dispatcher.idle.get().native.ptr
	C.td_lock(ptr)
	idle := C.td_count(ptr) == 0
	C.td_unlock(ptr)
	return idle
}
pub fn (dispatcher &ThreadedDispatcher) has_due_timer() bool {
	state := dispatcher.timers.get()
	C.td_lock(state.native.ptr)
	due := state.heap.len > 0 && state.heap[state.heap.len - 1].due <= time.sys_mono_now()
	C.td_unlock(state.native.ptr)
	return due
}
pub fn (dispatcher &ThreadedDispatcher) main_queue_has_work() bool {
	state := dispatcher.main.get()
	C.td_lock(state.native.ptr)
	work := !state.receiver.is_empty()
	C.td_unlock(state.native.ptr)
	return work
}
pub fn (dispatcher &ThreadedDispatcher) drain_main_queue() bool {
	mut ran_any := false
	// Lock only for each pop: tasks may reentrantly dispatch further work.
	for dispatcher.run_one_main_task() { ran_any = true }
	return ran_any
}
pub fn (dispatcher &ThreadedDispatcher) is_main_thread() bool { return C.td_thread_id() == dispatcher.main_thread_id }
pub fn (dispatcher &ThreadedDispatcher) dispatch(runnable Runnable, priority gpuiqueue.Priority) {
	dispatcher.idle.get().increment()
	if _failure := dispatcher.background_sender.send(priority, runnable) { panic('threaded dispatcher workers are no longer running') }
}
pub fn (dispatcher &ThreadedDispatcher) dispatch_on_main_thread(runnable Runnable, priority gpuiqueue.Priority) {
	if failure := dispatcher.main_sender.send(priority, runnable) {
		// During teardown a main task may wrap a thread-affine future. Keep it
		// alive rather than destroy it from a foreign thread (LinuxDispatcher).
		retain_failed_main_send(failure)
		return
	}
	dispatcher.idle.get().notify_under_lock()
}
// A process-lifetime retention slot preserves Rust mem::forget's teardown
// behavior without accidentally running a thread-affine destructor.
fn retain_failed_main_send(failure gpuiqueue.SendError[Runnable]) {
	_ := &gpuiqueue.SendError[Runnable]{item: failure.item}
}
pub fn (dispatcher &ThreadedDispatcher) dispatch_after(duration time.Duration, runnable Runnable) {
	state := dispatcher.timers.get()
	C.td_lock(state.native.ptr)
	mut shared_state := unsafe { state }
	seq := shared_state.next_seq
	shared_state.next_seq++
	shared_state.heap << TimerEntry{due: time.sys_mono_now() + u64(duration), seq: seq, runnable: runnable}
	shared_state.heap.sort_with_compare(compare_entries)
	C.td_notify_one(state.native.ptr)
	C.td_unlock(state.native.ptr)
}
pub fn (dispatcher &ThreadedDispatcher) spawn_realtime(runnable Runnable) {
	// No realtime priority required here; an ordinary dedicated thread is portable.
	spawn run_realtime(runnable)
}
fn run_realtime(runnable Runnable) { mut owned_runnable := runnable; owned_runnable.run() }
pub fn (dispatcher &'a ThreadedDispatcher) as_threaded['a]() ?&'a ThreadedDispatcher { return dispatcher }
