// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync
import sync.arc

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

struct ClientState implements Owned {
mut:
	fs            arc.Arc[copilotclient.Resource]
	node_runtime  arc.Arc[copilotclient.Resource]
	server        []Server
	buffers       []TrackedBuffer
	subscriptions []Resource
}

pub struct ClientCell implements Owned {
pub:
	id   u64
	host Host
mut:
	mutex NativeMutex
	state ClientState
}

struct ClientGuard['a] implements Owned, Drop {
mut:
	data   &'a ClientState
	cell   &'a ClientCell
	locked bool = true
}

fn (cell &'a ClientCell) borrow_mut['a]() ClientGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return ClientGuard{ data: &inner.state, cell: cell }
}

@[markused]
fn (mut guard ClientGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct ReportedSnapshot implements IClone {
pub:
	version  i32
	snapshot BufferSnapshot
}

fn (reported &ReportedSnapshot) clone() ReportedSnapshot {
	return ReportedSnapshot{ version: reported.version, snapshot: reported.snapshot.clone() }
}

pub struct TaskResult implements IClone {
pub:
	done        bool
	cancelled   bool
	snapshots   []ReportedSnapshot
	predictions []EditPrediction
	errors      []arc.Arc[copilotclient.Text]
}

fn (result &TaskResult) clone() TaskResult {
	mut snapshots := []ReportedSnapshot{}
	for i := 0; i < result.snapshots.len; i++ { snapshots << result.snapshots[i].clone() }
	mut predictions := []EditPrediction{}
	for i := 0; i < result.predictions.len; i++ { predictions << result.predictions[i].clone() }
	mut errors := []arc.Arc[copilotclient.Text]{}
	for i := 0; i < result.errors.len; i++ { errors << result.errors[i].clone() }
	return TaskResult{ done: result.done, cancelled: result.cancelled, snapshots: snapshots, predictions: predictions, errors: errors }
}

struct TaskSignal implements Owned {
mut:
	mutex     NativeMutex
	result    TaskResult
	cancelled bool
}

struct SignalGuard['a] implements Owned, Drop {
mut:
	data   &'a TaskSignal
	locked bool = true
}

fn (signal &'a TaskSignal) borrow_mut['a]() SignalGuard['a] {
	mut inner := unsafe { signal }
	inner.mutex.value.lock()
	return SignalGuard{ data: inner }
}

@[markused]
fn (mut guard SignalGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

fn new_signal(result TaskResult) arc.Arc[copilotclient.TaskSignal] {
	owner := arc.new(TaskSignal{ result: result })
	{
		mut data := unsafe { owner.get() }
		data.mutex.value.init()
		data.mutex.initialized = true
	}
	return owner
}

fn (signal &TaskSignal) snapshot() TaskResult {
	guard := signal.borrow_mut()
	value := guard.data.result.clone()
	drop_owned(guard)
	return value
}

fn (signal &TaskSignal) checkpoint() ! {
	guard := signal.borrow_mut()
	cancelled := guard.data.cancelled
	drop_owned(guard)
	if cancelled { return error('Copilot task was cancelled') }
}

fn (signal &TaskSignal) complete(result TaskResult) {
	mut guard := signal.borrow_mut()
	guard.data.result = result
	drop_owned(guard)
}

struct TaskLease implements Owned, Drop {
	signal arc.Arc[copilotclient.TaskSignal]
mut:
	native   Resource
	released bool
}

@[markused]
fn (mut lease TaskLease) drop() {
	if lease.released { return }
	lease.released = true
	{
		mut guard := lease.signal.get().borrow_mut()
		if !guard.data.result.done { guard.data.cancelled = true }
		drop_owned(guard)
	}
	lease.native.drop()
	lease.signal.drop()
}

pub struct SharedTask implements IClone {
	lease arc.Arc[copilotclient.TaskLease]
}

fn (task &SharedTask) clone() SharedTask { return SharedTask{ lease: task.lease.clone() } }

pub struct ClientTask implements Owned {
	shared SharedTask
}

pub fn (task &SharedTask) result() TaskResult { return task.lease.get().signal.get().snapshot() }

pub fn (task &ClientTask) result() TaskResult { return task.shared.result() }

fn ready_task(message string) SharedTask {
	mut errors := []arc.Arc[copilotclient.Text]{}
	if message != '' { errors << arc.new(Text{ value: message }) }
	return SharedTask{ lease: arc.new(TaskLease{ signal: new_signal(TaskResult{ done: true, errors: errors }) }) }
}

fn ready_snapshot(snapshot ReportedSnapshot) ClientTask {
	return ClientTask{ shared: SharedTask{ lease: arc.new(TaskLease{ signal: new_signal(TaskResult{ done: true, snapshots: [snapshot] }) }) } }
}

fn await_shared(task &SharedTask, host &Host) !TaskResult {
	for {
		task.lease.get().signal.get().checkpoint()!
		result := task.result()
		if result.done {
			if result.errors.len > 0 { return error(result.errors[0].get().value.clone()) }
			return result
		}
		host.wait_for_jobs()!
	}
	return error('task wait ended unexpectedly')
}

pub fn (task &ClientTask) await_result(host &Host) !TaskResult {
	return await_shared(&task.shared, host)!
}

fn cancel_pending(mut tasks []ClientTask) {
	for tasks.len > 0 {
		task := tasks.pop()
		drop_owned(task)
	}
}

// The report receiver owns only the result signal, as Rust's oneshot receiver
// does. It does not keep the producer task's cancellation lease alive.
pub struct ReportReceiver implements Owned {
	signal arc.Arc[copilotclient.TaskSignal]
}

fn (receiver &ReportReceiver) await_result(host &Host) !TaskResult {
	for {
		receiver.signal.get().checkpoint()!
		result := receiver.signal.get().snapshot()
		if result.done {
			if result.errors.len > 0 { return error(result.errors[0].get().value.clone()) }
			return result
		}
		host.wait_for_jobs()!
	}
	return error('report wait ended unexpectedly')
}

fn immediate_report(snapshot ReportedSnapshot) ReportReceiver {
	return ReportReceiver{ signal: new_signal(TaskResult{ done: true, snapshots: [snapshot] }) }
}

fn await_completion(task &ClientTask, host &Host) ! {
	for {
		task.shared.lease.get().signal.get().checkpoint()!
		guard := task.shared.lease.get().signal.get().borrow_mut()
		done := guard.data.result.done
		drop_owned(guard)
		if done { return }
		host.wait_for_jobs()!
	}
}
