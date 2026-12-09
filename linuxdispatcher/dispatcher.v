// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/gpui_linux/src/linux/dispatcher.rs.
module linuxdispatcher

import sync.arc

pub const min_threads = 2
pub enum Priority { low medium high }
pub enum QueueEventKind { message empty closed }
pub enum PostAction { continue_ remove reregister disable }
pub enum PollOperation { register reregister unregister }
pub enum TimeoutAction { drop }

pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) = noop_native
}
fn (mut owner NativeOwner) drop() { owner.release(owner.id) }

pub struct Handle implements IClone {
pub:
	owner arc.Arc[NativeOwner]
}
pub fn handle(id u64, release fn (u64)) Handle { return Handle{owner: arc.new(NativeOwner{id: id, release: release})} }
pub fn (value &Handle) id() u64 { return value.owner.get().id }

// An owning external async-task runnable. Its native payload owns the closure,
// captures and cancellation state. run_fn polls/runs it; release destroys it.
pub struct Runnable implements Drop {
pub:
	id u64
	location string
	spawned i64
	run_fn fn (u64) = noop_native
	release fn (u64) = noop_native
mut:
	active bool = true
}
pub fn (runnable Runnable) run_once() {
	mut owned := runnable
	owned.run_fn(owned.id)
	owned.drop()
}
pub fn (runnable Runnable) forget() {
	mut owned := runnable
	owned.active = false
	unsafe { owned.location.free() }
}
fn (mut runnable Runnable) drop() {
	if !runnable.active { return }
	runnable.active = false
	runnable.release(runnable.id)
	unsafe { runnable.location.free() }
}

pub struct TimerAfter {
pub:
	duration_ns u64
mut:
	// Exactly one runnable enters the queue; destructive pop transfers its owner.
	runnables []Runnable
}
pub struct QueueEvent[T] {
pub:
	kind QueueEventKind
pub mut:
	values []T
}
pub struct QueueSender[T] implements IClone {
pub:
	owner Handle
	@[required]
	transmit fn (&Handle, Priority, T) []T
}
pub struct QueueReceiver[T] implements IClone {
pub:
	owner Handle
	@[required]
	receive fn (&Handle, bool) QueueEvent[T]
}
pub struct QueuePair[T] {
pub:
	sender QueueSender[T]
	receiver QueueReceiver[T]
}
pub fn (sender &QueueSender[T]) send[T](priority Priority, value T) []T { return sender.transmit(&sender.owner, priority, value) }
pub fn (receiver &QueueReceiver[T]) next[T](blocking bool) QueueEvent[T] { return receiver.receive(&receiver.owner, blocking) }

pub struct Ping implements IClone {
pub:
	owner Handle
	@[required]
	notify fn (&Handle)
}
pub fn (ping &Ping) ping() { ping.notify(&ping.owner) }
pub struct PingResult {
pub:
	fired bool
	action PostAction
}
pub struct NativeError implements IError {
pub:
	message string
	error_code int
}
pub fn (err &NativeError) msg() string { return err.message.clone() }
pub fn (err &NativeError) code() int { return err.error_code }
pub struct ChannelError implements IError {
pub:
	inner NativeError
}
pub fn (err &ChannelError) msg() string { return err.inner.msg() }
pub fn (err &ChannelError) code() int { return err.inner.code() }
pub fn (err &'a ChannelError) source['a]() &'a NativeError { return &err.inner }

pub struct PingSource {
pub:
	owner Handle
	@[required]
	process fn (&Handle, u32, u64) !PingResult
	@[required]
	poll fn (&Handle, PollOperation, u64, u64) !
}
pub struct PingPair {
pub:
	ping Ping
	source PingSource
}
pub struct QueueFactory[T] {
pub:
	owner Handle
	@[required]
	make_ping fn (&Handle) !PingPair
	@[required]
	make_queue fn (&Handle) QueuePair[T]
}

pub struct PriorityQueueCalloopSender[T] implements Drop {
mut:
	sender QueueSender[T]
	ping Ping
}
pub fn new_sender[T](sender QueueSender[T], ping Ping) PriorityQueueCalloopSender[T] { return PriorityQueueCalloopSender[T]{sender: sender, ping: ping} }
pub fn (sender &PriorityQueueCalloopSender[T]) send[T](priority Priority, value T) []T {
	failed := sender.sender.send(priority, value)
	if failed.len == 0 { sender.ping.ping() }
	return failed
}
fn (mut sender PriorityQueueCalloopSender[T]) drop[T]() {
	sender.ping.ping()
	sender.sender.owner.owner.drop()
	sender.ping.owner.owner.drop()
}
pub struct PriorityQueueCalloopReceiver[T] {
mut:
	receiver QueueReceiver[T]
	source PingSource
	ping Ping
}
pub struct CalloopPair[T] {
pub:
	sender PriorityQueueCalloopSender[T]
pub mut:
	receiver PriorityQueueCalloopReceiver[T]
}
pub fn new_calloop_queue[T](factory QueueFactory[T]) CalloopPair[T] {
	ping := factory.make_ping(&factory.owner) or { panic('Failed to create a Ping.') }
	queue := factory.make_queue(&factory.owner)
	return CalloopPair[T]{sender: new_sender(queue.sender.clone(), ping.ping.clone()), receiver: PriorityQueueCalloopReceiver[T]{receiver: queue.receiver.clone(), source: ping.source, ping: ping.ping.clone()}}
}

pub fn (mut receiver PriorityQueueCalloopReceiver[T]) process_events[T](readiness u32, token u64, callback fn (QueueEvent[T])) !PostAction {
	result := receiver.source.process(&receiver.source.owner, readiness, token) or { return ChannelError{inner: NativeError{message: err.msg(), error_code: err.code()}} }
	mut clear_readiness := false
	mut disconnected := false
	if result.fired {
		mut is_empty := true
		iterator := receiver.receiver.clone()
		for {
			event := iterator.next(false)
			match event.kind {
				.message { callback(event); is_empty = false }
				.closed { disconnected = true; break }
				.empty { break }
			}
		}
		if disconnected { callback(QueueEvent[T]{kind: .closed}) }
		if is_empty { clear_readiness = true }
	}
	if disconnected { return .remove }
	if clear_readiness { return result.action }
	// Re-notify the ping source so we can try again.
	receiver.ping.ping()
	return .continue_
}
pub fn (mut receiver PriorityQueueCalloopReceiver[T]) register[T](poll u64, token_factory u64) ! { receiver.source.poll(&receiver.source.owner, .register, poll, token_factory)! }
pub fn (mut receiver PriorityQueueCalloopReceiver[T]) reregister[T](poll u64, token_factory u64) ! { receiver.source.poll(&receiver.source.owner, .reregister, poll, token_factory)! }
pub fn (mut receiver PriorityQueueCalloopReceiver[T]) unregister[T](poll u64) ! { receiver.source.poll(&receiver.source.owner, .unregister, poll, 0)! }

// Typed placeholders for the missing calloop/gpui queue, profiler and native
// thread scheduler modules. Spawn calls consume their callback owners; a runtime
// must retain them until execution or cancellation. Thread-handle release detaches.
pub struct Runtime implements IClone {
pub:
	owner Handle
	@[required]
	parallelism fn (&Handle) ?int
	@[required]
	thread_id fn (&Handle) u64
	@[required]
	background_queue fn (&Handle) QueuePair[Runnable]
	@[required]
	timer_queue fn (&Handle) QueuePair[TimerAfter]
	@[required]
	spawn_worker fn (&Handle, &string, Worker) !Handle
	@[required]
	spawn_timer fn (&Handle, &string, TimerThread) !Handle
	@[required]
	schedule fn (&Handle, TimerTask) !
	@[required]
	stop_timers fn (&Handle)
	@[required]
	spawn_realtime fn (&Handle, RealtimeTask) !Handle
	@[required]
	set_fifo fn (&Handle, int) !
	@[required]
	profile_start fn (&Handle, i64, &string)
	@[required]
	profile_end fn (&Handle)
	@[required]
	log fn (&Handle, &string)
}

pub struct Worker {
	runtime Runtime
	receiver QueueReceiver[Runnable]
}
fn execute_profiled(runtime &Runtime, runnable Runnable) {
	runtime.profile_start(&runtime.owner, runnable.spawned, &runnable.location)
	runnable.run_once()
	runtime.profile_end(&runtime.owner)
}
pub fn (worker Worker) run() {
	run_worker(worker)
}
// Transfer consumed receivers into ordinary owning parameters so their native
// runtime and receiver leases are released on every returning path.
fn run_worker(worker Worker) {
	for {
		mut event := worker.receiver.next(true)
		match event.kind {
			.message { for event.values.len > 0 { execute_profiled(&worker.runtime, event.values.pop_left()) } }
			.closed { return }
			.empty {}
		}
	}
}

pub struct TimerThread {
	runtime Runtime
	receiver QueueReceiver[TimerAfter]
}
pub struct TimerTask {
pub:
	duration_ns u64
mut:
	runtime Runtime
	runnables []Runnable
}
pub fn (mut timer TimerTask) fire() TimeoutAction {
	if timer.runnables.len > 0 { execute_profiled(&timer.runtime, timer.runnables.pop()) }
	return .drop
}
pub fn (timer_thread TimerThread) run() {
	run_timer_thread(timer_thread)
}
fn run_timer_thread(timer_thread TimerThread) {
	for {
		mut event := timer_thread.receiver.next(true)
		match event.kind {
			.closed {
				// The dispatcher owning the sender is gone; timers already
				// scheduled would run tasks nothing can observe.
				timer_thread.runtime.stop_timers(&timer_thread.runtime.owner)
				return
			}
			.message {
				for event.values.len > 0 {
					mut timer := event.values.pop_left()
					timer_thread.runtime.schedule(&timer_thread.runtime.owner, TimerTask{duration_ns: timer.duration_ns, runtime: timer_thread.runtime.clone(), runnables: [timer.runnables.pop()]}) or { panic('Failed to start timer') }
				}
			}
			.empty {}
		}
	}
}

pub struct RealtimeTask {
	runtime Runtime
mut:
	runnables []Runnable
}
pub fn (task RealtimeTask) run() {
	run_realtime(task)
}
fn run_realtime(task RealtimeTask) {
	mut owned := task
	// SAFETY: pthread_self is always safe; the native adapter zero-initializes
	// sched_param and installs SCHED_FIFO with sched_priority 65 on this thread.
	owned.runtime.set_fifo(&owned.runtime.owner, 65) or {
		message := 'failed to set realtime thread priority'
		owned.runtime.log(&owned.runtime.owner, &message)
	}
	owned.runnables.pop().run_once()
}

pub struct LinuxDispatcher {
	main_sender PriorityQueueCalloopSender[Runnable]
	timer_sender QueueSender[TimerAfter]
	background_sender QueueSender[Runnable]
	background_threads []Handle
	main_thread_id u64
	runtime Runtime
}

pub fn new(main_sender PriorityQueueCalloopSender[Runnable], runtime Runtime) LinuxDispatcher {
	background := runtime.background_queue(&runtime.owner)
	available := runtime.parallelism(&runtime.owner) or { min_threads }
	thread_count := if available > min_threads { available } else { min_threads }
	mut threads := []Handle{}
	for index in 0 .. thread_count {
		name := 'Worker-${index}'
		threads << runtime.spawn_worker(&runtime.owner, &name, Worker{runtime: runtime.clone(), receiver: background.receiver.clone()}) or { panic(err) }
	}
	timer := runtime.timer_queue(&runtime.owner)
	name := 'Timer'
	threads << runtime.spawn_timer(&runtime.owner, &name, TimerThread{runtime: runtime.clone(), receiver: timer.receiver.clone()}) or { panic(err) }
	return LinuxDispatcher{main_sender: main_sender, timer_sender: timer.sender.clone(), background_sender: background.sender.clone(), background_threads: threads, main_thread_id: runtime.thread_id(&runtime.owner), runtime: runtime}
}
pub fn (dispatcher &LinuxDispatcher) is_main_thread() bool { return dispatcher.runtime.thread_id(&dispatcher.runtime.owner) == dispatcher.main_thread_id }
pub fn (dispatcher &LinuxDispatcher) dispatch(runnable Runnable, priority Priority) {
	failed := dispatcher.background_sender.send(priority, runnable)
	if failed.len > 0 { panic('blocking sender returned without value') }
}
pub fn (dispatcher &LinuxDispatcher) dispatch_on_main_thread(runnable Runnable, priority Priority) {
	mut failed := dispatcher.main_sender.send(priority, runnable)
	// NOTE: Runnable may wrap a Future that is !Send. It is normally polled only
	// on the main thread. A failed send means the receiver was dropped during
	// shutdown and we are on a background thread. Forget its native payload
	// instead of destroying a !Send future on the wrong thread.
	for failed.len > 0 { failed.pop().forget() }
}
pub fn (dispatcher &LinuxDispatcher) dispatch_after(duration_ns u64, runnable Runnable) {
	mut failed := dispatcher.timer_sender.send(.medium, TimerAfter{duration_ns: duration_ns, runnables: [runnable]})
	// The timer thread has shut down. Dropping a scheduled runnable cancels its
	// task and makes an awaiter's next poll panic. Leaking leaves it pending,
	// which is acceptable during shutdown.
	for failed.len > 0 { mut timer := failed.pop(); timer.runnables.pop().forget() }
}
pub fn (dispatcher &LinuxDispatcher) spawn_realtime(runnable Runnable) {
	_ := dispatcher.runtime.spawn_realtime(&dispatcher.runtime.owner, RealtimeTask{runtime: dispatcher.runtime.clone(), runnables: [runnable]}) or { panic(err) }
}

fn noop_native(_ u64) {}
