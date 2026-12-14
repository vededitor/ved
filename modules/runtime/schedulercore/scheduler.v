// SPDX-License-Identifier: Apache-2.0
// Translated from crates/scheduler/src/scheduler.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 981).
module schedulercore

import modules.runtime.schedulerexecutor
import sync.arc
import time

#flag @VMODROOT/modules/runtime/schedulercore/process_state.c
#include "@VMODROOT/modules/runtime/schedulercore/process_state.h"

fn C.zed_v_test_scheduler_created() bool
fn C.zed_v_mark_test_scheduler_created()

// Whether this process has created a TestScheduler. Executors should prefer
// their own is_test() query, which is correct for that particular executor.
pub fn test_scheduler_created() bool { return C.zed_v_test_scheduler_created() }

// The sibling test_scheduler module sets the source's module-private atomic.
pub fn mark_test_scheduler_created() { C.zed_v_mark_test_scheduler_created() }

// Higher priorities are more likely, but scheduling is not strict: lower
// priority work may be interleaved to prevent starvation.
pub enum Priority { realtime_audio high medium low }

pub fn default_priority() Priority { return .medium }

// Returns the relative probability weight for task selection.
pub fn (priority Priority) weight() u32 {
	return match priority {
		.high { 60 }
		.medium { 30 }
		.low { 10 }
		// realtime priorities are not considered for probability scheduling
		.realtime_audio { 0 }
	}
}

pub struct SpawnTime {
pub:
	instant u64
}

@[params]
pub struct CallerLocation {
pub:
	file string = @FILE
	line int = @LINE.int()
	function string
}

// Metadata attached to runnables for debugging and profiling.
pub struct RunnableMeta {
pub:
	// The source location where the task was spawned.
	location CallerLocation
	// The moment the task was spawned.
	spawned SpawnTime
}

pub fn new_with_callers_location(caller CallerLocation) RunnableMeta {
	return RunnableMeta{location: caller, spawned: SpawnTime{u64(time.sys_mono_now())}}
}

pub struct SessionId {
pub:
	id u16
}

pub fn new_session_id(id u16) SessionId { return SessionId{id} }

pub interface Clock {
	now() u64
}

pub struct ClockState { pub: native Clock }
pub struct ClockHandle { owner arc.Arc[ClockState] }
pub fn clock_handle(native Clock) ClockHandle { return ClockHandle{arc.new(ClockState{native})} }
pub fn (clock &ClockHandle) clone() ClockHandle { return ClockHandle{clock.owner.clone()} }
pub fn (clock &ClockHandle) now() u64 { return clock.owner.get().native.now() }

pub enum ChannelPoll { pending delivered cancelled }
pub enum Poll { pending ready }

pub interface OneshotReceiver {
mut:
	poll(context &schedulerexecutor.PollContext) ChannelPoll
	drop()
}

pub struct Timer implements Owned {
mut:
	receivers []OneshotReceiver
}

pub fn new_timer(receiver OneshotReceiver) Timer { return Timer{receivers: [receiver]} }

pub fn (mut timer Timer) poll(context &schedulerexecutor.PollContext) Poll {
	// Both a delivered unit and cancellation are Ready(()), exactly as the
	// Rust Poll::Ready(_) arm. Only a pending receiver stays pending.
	return if timer.receivers[0].poll(context) == .pending { .pending } else { .ready }
}

// The source trait's required native/test scheduler methods. Runnables own
// their captures. block borrows the future so timeout never consumes it.
pub interface Scheduler {
	block(session_id ?SessionId, mut future schedulerexecutor.BlockingFuture, timeout ?u64) bool
	schedule_local(session_id SessionId, runnable schedulerexecutor.Runnable)
	schedule_background_with_priority(runnable schedulerexecutor.Runnable, priority Priority)
	spawn_realtime(runner schedulerexecutor.RealtimeRunner)
	timer(timeout u64) Timer
	clock() ClockHandle
	spawn_dedicated(scheduler schedulerexecutor.SchedulerHandle, job schedulerexecutor.DedicatedClosure) schedulerexecutor.Task[schedulerexecutor.AnyOutput]
}

pub fn schedule_background(scheduler &Scheduler, runnable schedulerexecutor.Runnable) {
	scheduler.schedule_background_with_priority(runnable, .medium)
}

pub fn scheduler_block(scheduler &Scheduler, session_id ?SessionId, mut future schedulerexecutor.BlockingFuture, timeout ?u64) bool {
	return scheduler.block(session_id, mut future, timeout)
}
pub fn schedule_local(scheduler &Scheduler, session_id SessionId, runnable schedulerexecutor.Runnable) {
	scheduler.schedule_local(session_id, runnable)
}
pub fn schedule_background_with_priority(scheduler &Scheduler, runnable schedulerexecutor.Runnable, priority Priority) {
	scheduler.schedule_background_with_priority(runnable, priority)
}
pub fn spawn_realtime(scheduler &Scheduler, runner schedulerexecutor.RealtimeRunner) { scheduler.spawn_realtime(runner) }
pub fn scheduler_timer(scheduler &Scheduler, timeout u64) Timer { return scheduler.timer(timeout) }
pub fn scheduler_clock(scheduler &Scheduler) ClockHandle { return scheduler.clock() }
pub fn scheduler_spawn_dedicated(scheduler &Scheduler, owner schedulerexecutor.SchedulerHandle, job schedulerexecutor.DedicatedClosure) schedulerexecutor.Task[schedulerexecutor.AnyOutput] {
	return scheduler.spawn_dedicated(owner, job)
}

// The default Scheduler::as_test implementation returns no test scheduler.
// Concrete adapters may supply their own typed test-scheduler identity.
pub fn as_test(scheduler &Scheduler) ?u64 { return none }

pub interface QueueFactory {
	unbounded() schedulerexecutor.RunnableQueue
}

pub interface ThreadBody {
mut:
	run()
}

pub enum ThreadTarget { native wasm_threads wasm_without_threads }

// The std::thread/wasm_thread boundary must start the body on a new thread or
// web worker and return without waiting for it. A native adapter also applies
// the requested diagnostic name. A failed spawn is propagated as a panic.
pub interface ThreadPlatform {
	target() ThreadTarget
mut:
	spawn_named(name string, body ThreadBody) !
}

pub fn spawn_dedicated_os_thread(session_id SessionId, body ThreadBody, mut platform ThreadPlatform) {
	name := 'spawn_dedicated session SessionId(${session_id.id})'
	if platform.target() == .wasm_without_threads {
		panic("spawn_dedicated on wasm requires the scheduler crate's `wasm-threads` feature")
	}
	platform.spawn_named(name, body) or { panic('failed to spawn dedicated thread: ${err.msg()}') }
}

struct DedicatedThreadBody[T] implements Owned {
	session SessionId
mut:
	schedulers []schedulerexecutor.SchedulerHandle
	jobs []schedulerexecutor.DedicatedFactory[T]
	factories []schedulerexecutor.TaskFactory[T]
	queues []QueueFactory
	deliveries []schedulerexecutor.RendezvousSender[T]
}

fn (mut body DedicatedThreadBody[T]) run() {
	mut queue := body.queues[0].unbounded()
	if queue.senders.len != 1 || queue.receivers.len != 1 { panic('invalid unbounded runnable queue adapter') }
	mut executor := schedulerexecutor.new_local_executor(u64(body.session.id), body.schedulers.pop(), queue.senders.pop())
	mut job := body.jobs.pop()
	future := job.start(executor.clone())
	drop_owned(job)
	root_task := spawn_root_task[T](&executor, future, body.factories.pop())
	// If the caller already dropped or detached the rendezvous task,
	// delivery applies that disposition to the root task here.
	body.deliveries.pop().deliver(root_task)
	// After this drop, every strong reference to the runnable sender
	// lives inside a spawned task or a user-held executor clone. The
	// recv loop exits once all of those are gone.
	drop_owned(executor)
	mut receiver := queue.receivers.pop()
	defer { drop_owned(receiver) }
	for {
		mut received := receiver.recv_blocking()
		if received.kind == .closed { break }
		if received.kind != .item || received.items.len != 1 {
			panic('blocking runnable queue returned an invalid event')
		}
		received.items.pop().run()
	}
}

// This is the imported LocalExecutor.spawn operation with the same thread
// affinity wrapper and initial dispatch. Keeping its Schedule owner in this
// scope makes its release explicit before the receive loop: it must never
// retain the runnable sender after the root task has finished or cancelled.
fn spawn_root_task[T](executor &schedulerexecutor.LocalExecutor, future schedulerexecutor.Future[T],
	factory schedulerexecutor.TaskFactory[T]) schedulerexecutor.Task[T] {
	schedule := executor.schedule()
	metadata := schedulerexecutor.RunnableMeta{location: 'spawn_dedicated_thread',
		spawned: u64(time.sys_mono_now())}
	mut pair := schedulerexecutor.spawn_local_with_source_location[T](future, schedule.clone(), metadata, factory)
	if pair.runnables.len != 1 || pair.drivers.len != 1 { panic('invalid async_task adapter result') }
	schedule.dispatch(pair.runnables.pop())
	task := schedulerexecutor.from_async_task[T](pair.drivers.pop())
	drop_owned(schedule)
	drop_owned(pair)
	return task
}

// Starts an asynchronous rendezvous immediately. The native thread creates
// its local executor and root future, then drains runnables until every sender
// disappears. The reused Task preserves cancellation before/after delivery
// and detached children independently keep the local queue alive.
pub fn spawn_dedicated_thread[T](session_id SessionId, scheduler schedulerexecutor.SchedulerHandle,
	job schedulerexecutor.DedicatedFactory[T], factory schedulerexecutor.TaskFactory[T],
	queue_factory QueueFactory, mut platform ThreadPlatform) schedulerexecutor.Task[T] {
	task, delivery := schedulerexecutor.rendezvous[T]()
	body := DedicatedThreadBody[T]{session: session_id, schedulers: [scheduler],
		jobs: [job], factories: [factory], queues: [queue_factory], deliveries: [delivery]}
	spawn_dedicated_os_thread(session_id, body, mut platform)
	return task
}

pub struct MissingThreadPlatform {}
pub fn (platform &MissingThreadPlatform) target() ThreadTarget { return .native }
pub fn (mut platform MissingThreadPlatform) spawn_named(name string, body ThreadBody) ! {
	return error('missing native thread-spawn adapter for ${name}')
}
