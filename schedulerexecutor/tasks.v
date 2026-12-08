// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/scheduler/src/executor.rs: owning task state machines.
module schedulerexecutor

import sync.arc

pub enum PollKind { pending ready cancelled }
pub struct Poll[T] {
pub:
	kind PollKind
pub mut:
	values []T
}
pub interface NativeWaker { wake() }
pub struct WakerState { pub: native NativeWaker }
pub struct Waker { owner arc.Arc[WakerState] }
pub fn waker(native NativeWaker) Waker { return Waker{ owner: arc.new(WakerState{ native: native }) } }
pub fn (waker &Waker) clone() Waker { return Waker{ owner: waker.owner.clone() } }
pub fn (waker &Waker) wake() { waker.owner.get().native.wake() }
pub struct PollContext { pub: waker Waker }
pub interface Future[T] {
mut:
	poll(context &PollContext) Poll[T]
	drop()
}
pub interface TaskDriver[T] {
	is_finished() bool
	debug_name() string
mut:
	poll(context &PollContext) Poll[T]
	detach()
	cancel()
	drop()
}
pub enum TaskKind { ready spawned downcast rendezvous }
pub struct Task[T] implements Drop {
mut:
	kind TaskKind
	ready_result Poll[T]
	drivers []TaskDriver[T]
	receivers []RendezvousReceiver[T]
	detached bool
	dropped bool
}
pub fn ready[T](value T) Task[T] { return Task[T]{ ready_result: Poll[T]{ kind: .ready, values: [value] } } }
pub fn from_async_task[T](driver TaskDriver[T]) Task[T] { return Task[T]{ kind: .spawned, drivers: [driver] } }
pub fn (task &Task[T]) is_ready() bool {
	if task.kind == .ready { return true }
	if task.kind == .rendezvous { return task.receivers.len > 0 && task.receivers[0].is_ready() }
	return task.drivers.len > 0 && task.drivers[0].is_finished()
}
pub fn (mut task Task[T]) drop() {
	if task.dropped { return }
	task.dropped = true
	if !task.detached && task.drivers.len > 0 { task.drivers[0].cancel() }
	task.drivers.clear()
	for mut receiver in task.receivers { receiver.drop() }
	task.receivers.clear()
	task.ready_result.values.clear()
	unsafe { task.drivers.free(); task.ready_result.values.free(); task.receivers.free() }
}
fn take_task[T](task Task[T]) Task[T] { return task }
pub fn (task Task[T]) detach() {
	mut owned := take_task(task)
	owned.detached = true
	if owned.drivers.len > 0 { owned.drivers[0].detach() }
	if owned.receivers.len > 0 { owned.receivers.pop().detach() }
}
pub fn (task &Task[T]) fmt() string {
	return match task.kind { .ready { 'Task::Ready' } .spawned { 'Task::Spawned(${task.drivers[0].debug_name()})' } .downcast { 'Task::Downcast(${task.drivers[0].debug_name()})' } .rendezvous { 'Task::Rendezvous' } }
}
fn (mut task Task[T]) poll_internal(context &PollContext) Poll[T] {
	for task.kind == .rendezvous {
		mut delivery := task.receivers[0].poll_take(context)
		if !delivery.ready { return Poll[T]{} }
		mut delivered := delivery.tasks.pop()
		for mut receiver in task.receivers { receiver.drop() }
		task.receivers.clear()
		task.kind = delivered.kind
		for delivered.ready_result.values.len > 0 { task.ready_result.values << delivered.ready_result.values.pop() }
		for delivered.drivers.len > 0 { task.drivers << delivered.drivers.pop() }
		for delivered.receivers.len > 0 { task.receivers << delivered.receivers.pop() }
	}
	if task.kind == .ready {
		if task.ready_result.values.len == 0 { return Poll[T]{ kind: .ready } }
		return Poll[T]{ kind: .ready, values: [task.ready_result.values.pop()] }
	}
	if task.drivers.len == 0 { return Poll[T]{ kind: .cancelled } }
	return task.drivers[0].poll(context)
}
pub fn (mut task Task[T]) poll(context &PollContext) Poll[T] {
	result := task.poll_internal(context)
	if result.kind == .cancelled { panic('Task::poll: task was cancelled') }
	if result.kind == .ready && result.values.len == 0 { panic('Task::poll: ready value was already consumed') }
	return result
}
pub struct FallibleTask[T] {
mut:
	inner []Task[T]
}
pub fn fallible_ready[T](value T) FallibleTask[T] { return FallibleTask[T]{ inner: [ready(value)] } }
pub fn (task Task[T]) fallible() FallibleTask[T] { return FallibleTask[T]{ inner: [task] } }
pub fn (task FallibleTask[T]) detach() {
	mut owned := take_fallible(task)
	if owned.inner.len > 0 { owned.inner.pop().detach() }
}
fn take_fallible[T](task FallibleTask[T]) FallibleTask[T] { return task }
pub fn (mut task FallibleTask[T]) poll(context &PollContext) Poll[T] {
	if task.inner.len == 0 { return Poll[T]{ kind: .ready } }
	result := task.inner[0].poll_internal(context)
	if result.kind == .cancelled { return Poll[T]{ kind: .ready } }
	return result
}
pub fn (task &FallibleTask[T]) fmt() string {
	if task.inner.len == 0 { return 'FallibleTask::Ready' }
	return task.inner[0].fmt().replace('Task::', 'FallibleTask::')
}
// Type erasure corresponds to Box<dyn Any + Send + Sync>. The generic wrapper
// owns T in a one-slot array so downcast transfers it without requiring Clone.
pub interface AnyOutput { type_name() string }
pub struct BoxOutput[T] {
pub mut:
	values []T
}
pub fn (boxed &BoxOutput[T]) type_name() string { return typeof[T]().name }
pub fn box_output[T](value T) AnyOutput { return BoxOutput[T]{ values: [value] } }
pub fn unbox_output[T](value AnyOutput) T {
	mut owned := [value]
	if mut owned[0] is BoxOutput[T] {
		if owned[0].values.len != 1 { panic('Task::poll: downcast type mismatch') }
		return owned[0].values.pop()
	}
	panic('Task::poll: downcast type mismatch')
}
struct DowncastDriver[T] implements Drop {
mut:
	inner []Task[AnyOutput]
}
fn (driver &DowncastDriver[T]) is_finished() bool { return driver.inner.len == 1 && driver.inner[0].is_ready() }
fn (driver &DowncastDriver[T]) debug_name() string { return if driver.inner.len == 1 { driver.inner[0].fmt() } else { 'consumed' } }
fn (mut driver DowncastDriver[T]) poll(context &PollContext) Poll[T] {
	if driver.inner.len == 0 { return Poll[T]{ kind: .cancelled } }
	mut result := driver.inner[0].poll_internal(context)
	if result.kind == .ready && result.values.len > 0 { return Poll[T]{ kind: .ready, values: [unbox_output[T](result.values.pop())] } }
	return Poll[T]{ kind: result.kind }
}
fn (mut driver DowncastDriver[T]) detach() { if driver.inner.len == 1 { driver.inner.pop().detach() } }
fn (mut driver DowncastDriver[T]) cancel() { driver.inner.clear() }
fn (mut driver DowncastDriver[T]) drop() { driver.inner.clear(); unsafe { driver.inner.free() } }
pub fn downcast[T](task Task[AnyOutput]) Task[T] { return Task[T]{ kind: .downcast, drivers: [TaskDriver[T](DowncastDriver[T]{ inner: [task] })] } }
