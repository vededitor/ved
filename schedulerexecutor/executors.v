// SPDX-License-Identifier: GPL-3.0-or-later
module schedulerexecutor

import sync
import time

pub struct LocalExecutor {
	session u64
	scheduler_handle SchedulerHandle
	dispatch_handle DispatchHandle
	creator_thread u64
}
pub fn new_local_executor(session_id u64, scheduler SchedulerHandle, dispatch DispatchHandle) LocalExecutor {
	return LocalExecutor{ session: session_id, scheduler_handle: scheduler, dispatch_handle: dispatch, creator_thread: current_thread_id() }
}
pub fn (executor &LocalExecutor) clone() LocalExecutor {
	executor.check_thread()
	return LocalExecutor{ session: executor.session, scheduler_handle: executor.scheduler_handle.clone(), dispatch_handle: executor.dispatch_handle.clone(), creator_thread: executor.creator_thread }
}
fn (executor &LocalExecutor) check_thread() {
	assert executor.creator_thread == current_thread_id(), 'LocalExecutor is pinned to its construction thread; use to_send() for cross-thread submissions'
}
pub fn (executor &LocalExecutor) to_send() SendLocalExecutor {
	executor.check_thread()
	return SendLocalExecutor{ scheduler_handle: executor.scheduler_handle.clone(), dispatch_handle: executor.dispatch_handle.clone() }
}
pub fn (executor &LocalExecutor) session_id() u64 { executor.check_thread(); return executor.session }
pub fn (executor &LocalExecutor) scheduler() &SchedulerHandle { return &executor.scheduler_handle }
pub fn (executor &LocalExecutor) is_test() bool { return executor.scheduler_handle.owner.get().native.is_test() }
pub fn (executor &LocalExecutor) schedule() Schedule { return Schedule{ destinations: [executor.dispatch_handle.clone()] } }
pub fn (executor &LocalExecutor) spawn[T](future Future[T], backend TaskFactory[T], location string) Task[T] {
	executor.check_thread()
	schedule := executor.schedule()
	metadata := RunnableMeta{ location: location, spawned: spawn_timestamp() }
	mut pair := spawn_local_with_source_location(future, schedule.clone(), metadata, backend)
	return start_spawned(mut pair, &schedule)
}
pub fn (executor &LocalExecutor) spawn_with_dispatch[T](future Future[T], dispatch DispatchHandle, backend TaskFactory[T], location string) Task[T] {
	executor.check_thread()
	schedule := Schedule{ destinations: [dispatch] }
	metadata := RunnableMeta{ location: location, spawned: spawn_timestamp() }
	mut pair := spawn_local_with_source_location(future, schedule.clone(), metadata, backend)
	return start_spawned(mut pair, &schedule)
}
struct BlockAdapter[T] implements BlockingFuture {
mut:
	futures []Future[T]
	values []T
}
fn (mut wrapper BlockAdapter[T]) poll(context &PollContext) bool {
	mut output := wrapper.futures[0].poll(context)
	if output.kind == .ready {
		wrapper.values << output.values.pop()
		return true
	}
	return false
}
pub struct TimeoutResult[T] {
pub:
	completed bool
pub mut:
	values []T
	futures []Future[T]
}
pub fn (executor &LocalExecutor) block_on[T](future Future[T]) T {
	executor.check_thread()
	mut wrapper := BlockAdapter[T]{ futures: [future] }
	executor.scheduler_handle.owner.get().native.block(executor.session, mut wrapper, none)
	if wrapper.values.len == 0 { panic('block_on future did not complete') }
	return wrapper.values.pop()
}
pub fn (executor &LocalExecutor) block_with_timeout[T](timeout u64, future Future[T]) TimeoutResult[T] {
	executor.check_thread()
	mut wrapper := BlockAdapter[T]{ futures: [future] }
	executor.scheduler_handle.owner.get().native.block(executor.session, mut wrapper, timeout)
	if wrapper.values.len > 0 { return TimeoutResult[T]{ completed: true, values: [wrapper.values.pop()] } }
	return TimeoutResult[T]{ futures: [wrapper.futures.pop()] }
}
pub fn (executor &LocalExecutor) timer(duration u64, location string) Future[Unit] { return executor.scheduler_handle.owner.get().native.timer(duration, location) }
pub fn (executor &LocalExecutor) now() u64 { return executor.scheduler_handle.owner.get().native.now() }
pub fn (executor &LocalExecutor) spawn_dedicated[T](factory DedicatedFactory[T]) Task[T] {
	return downcast[T](executor.scheduler_handle.owner.get().native.spawn_dedicated(executor.scheduler_handle.clone(), box_dedicated(factory)))
}
pub struct SendLocalExecutor {
	scheduler_handle SchedulerHandle
	dispatch_handle DispatchHandle
}
pub fn (executor &SendLocalExecutor) clone() SendLocalExecutor { return SendLocalExecutor{ scheduler_handle: executor.scheduler_handle.clone(), dispatch_handle: executor.dispatch_handle.clone() } }
pub fn (executor &SendLocalExecutor) spawn[T](future Future[T], backend TaskFactory[T], location string) Task[T] {
	schedule := Schedule{ destinations: [executor.dispatch_handle.clone()] }
	mut pair := backend.create(future, schedule.clone(), RunnableMeta{ location: location, spawned: spawn_timestamp() })
	return start_spawned(mut pair, &schedule)
}
struct BoxedFuture[T] implements Drop, Future[AnyOutput] {
mut:
	futures []Future[T]
}
fn (mut future BoxedFuture[T]) poll(context &PollContext) Poll[AnyOutput] {
	mut output := future.futures[0].poll(context)
	if output.kind == .ready { return Poll[AnyOutput]{ kind: .ready, values: [box_output(output.values.pop())] } }
	return Poll[AnyOutput]{ kind: output.kind }
}
fn (mut future BoxedFuture[T]) drop() { future.futures.clear(); unsafe { future.futures.free() } }
struct BoxedDedicated[T] implements Drop, DedicatedClosure {
mut:
	factories []DedicatedFactory[T]
}
fn (mut factory BoxedDedicated[T]) start(executor LocalExecutor) Future[AnyOutput] {
	mut native := factory.factories.pop()
	return Future[AnyOutput](BoxedFuture[T]{ futures: [native.start(executor)] })
}
fn (mut factory BoxedDedicated[T]) drop() { factory.factories.clear(); unsafe { factory.factories.free() } }
pub fn box_dedicated[T](factory DedicatedFactory[T]) DedicatedClosure { return DedicatedClosure(BoxedDedicated[T]{ factories: [factory] }) }
pub struct BackgroundExecutor { scheduler_handle SchedulerHandle }
pub fn new_background_executor(scheduler SchedulerHandle) BackgroundExecutor { return BackgroundExecutor{ scheduler_handle: scheduler } }
pub fn (executor &BackgroundExecutor) clone() BackgroundExecutor { return BackgroundExecutor{ scheduler_handle: executor.scheduler_handle.clone() } }
pub fn (executor &BackgroundExecutor) spawn[T](future Future[T], backend TaskFactory[T], location string) Task[T] { return executor.spawn_with_priority(.normal, future, backend, location) }
pub fn (executor &BackgroundExecutor) spawn_with_priority[T](priority Priority, future Future[T], backend TaskFactory[T], location string) Task[T] {
	schedule := executor.schedule_with_priority(priority)
	mut pair := backend.create(future, schedule.clone(), RunnableMeta{ location: location, spawned: spawn_timestamp() })
	return start_spawned(mut pair, &schedule)
}
pub fn (executor &BackgroundExecutor) spawn_realtime[T](future Future[T], backend TaskFactory[T], location string) Task[T] {
	mut queue := executor.scheduler_handle.owner.get().native.runnable_queue(1)
	executor.scheduler_handle.owner.get().native.spawn_realtime(RealtimeRunner{ receivers: [queue.receivers.pop()] })
	schedule := Schedule{ destinations: [queue.senders.pop()] }
	mut pair := backend.create(future, schedule.clone(), RunnableMeta{ location: location, spawned: spawn_timestamp() })
	return start_spawned(mut pair, &schedule)
}
pub fn (executor &BackgroundExecutor) timer(duration u64, location string) Future[Unit] { return executor.scheduler_handle.owner.get().native.timer(duration, location) }
pub fn (executor &BackgroundExecutor) now() u64 { return executor.scheduler_handle.owner.get().native.now() }
pub fn (executor &BackgroundExecutor) scheduler() &SchedulerHandle { return &executor.scheduler_handle }
pub fn (executor &BackgroundExecutor) is_test() bool { return executor.scheduler_handle.owner.get().native.is_test() }
pub fn (executor &BackgroundExecutor) spawn_dedicated[T](factory DedicatedFactory[T]) Task[T] { return downcast[T](executor.scheduler_handle.owner.get().native.spawn_dedicated(executor.scheduler_handle.clone(), box_dedicated(factory))) }
pub fn (executor &BackgroundExecutor) schedule_with_priority(priority Priority) Schedule { return Schedule{ kind: .background, schedulers: [executor.scheduler_handle.owner.downgrade()], priority: priority } }

struct DedicatedLoop implements Drop {
mut:
	receivers []QueueReceiver
}
fn (mut future DedicatedLoop) poll(context &PollContext) Poll[Unit] {
	for {
		mut received := future.receivers[0].recv_async(context)
		match received.kind {
			.item { received.items.pop().run() }
			.pending { return Poll[Unit]{} }
			.closed { return Poll[Unit]{ kind: .ready, values: [Unit{}] } }
		}
	}
	return Poll[Unit]{}
}
fn (mut future DedicatedLoop) drop() { future.receivers.clear(); unsafe { future.receivers.free() } }
struct DedicatedLoopFactory implements Drop {
mut:
	receivers []QueueReceiver
}
fn (mut factory DedicatedLoopFactory) start(executor LocalExecutor) Future[Unit] { return DedicatedLoop{ receivers: [factory.receivers.pop()] } }
fn (mut factory DedicatedLoopFactory) drop() { factory.receivers.clear(); unsafe { factory.receivers.free() } }
pub struct DedicatedExecutor {
	sender DispatchHandle
	sessions []Task[Unit]
}
pub fn new_dedicated_executor(executor &BackgroundExecutor) DedicatedExecutor {
	mut queue := executor.scheduler_handle.owner.get().native.runnable_queue(none)
	session := executor.spawn_dedicated[Unit](DedicatedLoopFactory{ receivers: [queue.receivers.pop()] })
	return DedicatedExecutor{ sender: queue.senders.pop(), sessions: [session] }
}
pub fn (executor &DedicatedExecutor) spawn[T](future Future[T], backend TaskFactory[T], location string) Task[T] {
	schedule := Schedule{ destinations: [executor.sender.clone()] }
	mut pair := backend.create(future, schedule.clone(), RunnableMeta{ location: location, spawned: spawn_timestamp() })
	return start_spawned(mut pair, &schedule)
}

pub fn spawn_timestamp() u64 { return u64(time.sys_mono_now()) }

pub fn current_thread_id() u64 { return sync.thread_id() }
struct CheckedFuture[T] implements Drop {
	affinity ThreadAffinityGuard
mut:
	futures []Future[T]
	dropped bool
}
fn (mut future CheckedFuture[T]) poll(context &PollContext) Poll[T] {
	future.affinity.check_poll()
	return future.futures[0].poll(context)
}
fn (mut future CheckedFuture[T]) drop() {
	if future.dropped { return }
	future.dropped = true
	future.affinity.drop()
	future.futures.clear()
	unsafe { future.futures.free() }
}
pub fn spawn_local_with_source_location[T](future Future[T], schedule Schedule, metadata RunnableMeta, backend TaskFactory[T]) SpawnPair[T] {
	checked := CheckedFuture[T]{ affinity: new_thread_affinity_guard(metadata.location.clone()), futures: [future] }
	return backend.create(Future[T](checked), schedule, metadata)
}
