// SPDX-License-Identifier: GPL-3.0-or-later
// Typed integration boundaries for Scheduler, async_task and flume.
module schedulerexecutor

import sync.arc

pub enum Priority { normal low high }
pub struct Unit {}
pub struct RunnableMeta {
pub:
	location string
	spawned u64
}
pub interface RunnableDriver {
mut:
	run()
	drop()
}
pub struct Runnable implements Drop {
mut:
	drivers []RunnableDriver
}
pub fn runnable(driver RunnableDriver) Runnable { return Runnable{ drivers: [driver] } }
fn take_runnable(value Runnable) Runnable { return value }
pub fn (value Runnable) run() {
	mut owned := take_runnable(value)
	if owned.drivers.len != 1 { panic('runnable already consumed') }
	owned.drivers[0].run()
}
pub fn (mut value Runnable) drop() { value.drivers.clear(); unsafe { value.drivers.free() } }
pub interface Dispatcher { send(runnable Runnable) }
pub struct DispatchState { pub: native Dispatcher }
pub struct DispatchHandle { owner arc.Arc[DispatchState] }
pub fn dispatcher(native Dispatcher) DispatchHandle { return DispatchHandle{ owner: arc.new(DispatchState{ native: native }) } }
pub fn (handle &DispatchHandle) clone() DispatchHandle { return DispatchHandle{ owner: handle.owner.clone() } }
pub fn (handle &DispatchHandle) send(value Runnable) { handle.owner.get().native.send(value) }

pub interface BlockingFuture {
mut:
	poll(context &PollContext) bool
}
pub enum QueueReadKind { item pending closed }
pub struct QueueRead {
pub:
	kind QueueReadKind
pub mut:
	items []Runnable
}
pub interface QueueReceiver {
mut:
	recv_blocking() QueueRead
	recv_async(context &PollContext) QueueRead
	drop()
}
pub struct RunnableQueue {
pub mut:
	senders []DispatchHandle
	receivers []QueueReceiver
}
pub interface DedicatedClosure {
mut:
	start(executor LocalExecutor) Future[AnyOutput]
	drop()
}
pub interface DedicatedFactory[T] {
mut:
	start(executor LocalExecutor) Future[T]
	drop()
}
// Required platform/test-scheduler adapter. Queue creation must implement a
// bounded channel for Some(capacity), or an unbounded channel for none.
pub interface Scheduler {
	now() u64
	is_test() bool
	timer(duration u64, location string) Future[Unit]
	block(session_id ?u64, mut future BlockingFuture, timeout ?u64)
	schedule_background_with_priority(value Runnable, priority Priority)
	runnable_queue(capacity ?int) RunnableQueue
	spawn_realtime(runner RealtimeRunner)
	spawn_dedicated(scheduler SchedulerHandle, closure DedicatedClosure) Task[AnyOutput]
}
pub struct SchedulerState { pub: native Scheduler }
pub struct SchedulerHandle { owner arc.Arc[SchedulerState] }
pub fn scheduler_handle(native Scheduler) SchedulerHandle { return SchedulerHandle{ owner: arc.new(SchedulerState{ native: native }) } }
pub fn (handle &SchedulerHandle) clone() SchedulerHandle { return SchedulerHandle{ owner: handle.owner.clone() } }
pub enum ScheduleKind { destination background }
pub struct Schedule {
	kind ScheduleKind
	destinations []DispatchHandle
	schedulers []arc.Weak[SchedulerState]
	priority Priority
}
pub fn (schedule &Schedule) dispatch(value Runnable) {
	if schedule.kind == .destination {
		schedule.destinations[0].send(value)
		return
	}
	if scheduler := schedule.schedulers[0].upgrade() {
		scheduler.get().native.schedule_background_with_priority(value, schedule.priority)
		return
	}
	drop_owned(value)
	// Failure to upgrade drops the runnable and cancels its native work.
}
pub struct SpawnPair[T] {
pub mut:
	runnables []Runnable
	drivers []TaskDriver[T]
}
// create must pin the supplied future, retain Schedule until work can no longer
// be rescheduled, and expose async_task's cancellation and detach semantics.
// The translated caller schedules the initial runnable exactly once.
pub interface TaskFactory[T] {
	create(future Future[T], schedule Schedule, metadata RunnableMeta) SpawnPair[T]
}
fn start_spawned[T](mut pair SpawnPair[T], schedule &Schedule) Task[T] {
	if pair.runnables.len != 1 || pair.drivers.len != 1 { panic('invalid async_task adapter result') }
	schedule.dispatch(pair.runnables.pop())
	return from_async_task(pair.drivers.pop())
}
pub fn (schedule &Schedule) clone() Schedule {
	if schedule.kind == .destination {
		return Schedule{ destinations: [schedule.destinations[0].clone()] }
	}
	return Schedule{ kind: .background, schedulers: [schedule.schedulers[0].clone()], priority: schedule.priority }
}
pub struct RealtimeRunner implements Drop {
mut:
	receivers []QueueReceiver
}
fn take_realtime(runner RealtimeRunner) RealtimeRunner { return runner }
pub fn (runner RealtimeRunner) run() {
	mut owned := take_realtime(runner)
	for {
		mut received := owned.receivers[0].recv_blocking()
		if received.kind == .closed { return }
		if received.kind == .pending { panic('blocking channel returned pending') }
		received.items.pop().run()
	}
}
pub fn (mut runner RealtimeRunner) drop() { runner.receivers.clear(); unsafe { runner.receivers.free() } }
