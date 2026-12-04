// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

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

pub struct ChatCell implements Owned {
pub:
	id   u64
	host Host
mut:
	mutex NativeMutex
	data  ChatState
}

struct ChatGuard['a] implements Owned, Drop {
mut:
	data   &'a ChatState
	cell   &'a ChatCell
	locked bool = true
}

fn (cell &'a ChatCell) borrow_mut['a]() ChatGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return ChatGuard{ data: &inner.data, cell: cell }
}

@[markused]
fn (mut guard ChatGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct TaskResult implements IClone {
pub mut:
	done          bool
	cancelled     bool
	error_message string
}

struct TaskCell implements Owned {
mut:
	mutex  NativeMutex
	result TaskResult
}

struct TaskGuard['a] implements Owned, Drop {
mut:
	data   &'a TaskResult
	cell   &'a TaskCell
	locked bool = true
}

fn (cell &'a TaskCell) borrow_mut['a]() TaskGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return TaskGuard{ data: &inner.result, cell: cell }
}

@[markused]
fn (mut guard TaskGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

fn new_task_cell() arc.Arc[copilotchat.TaskCell] {
	owner := arc.new(TaskCell{})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return owner
}

fn (cell &TaskCell) cancelled() bool {
	guard := cell.borrow_mut()
	value := guard.data.cancelled
	drop_owned(guard)
	return value
}

fn (cell &TaskCell) finish(message string) {
	mut guard := cell.borrow_mut()
	guard.data.done = true
	guard.data.error_message = message
	drop_owned(guard)
}

// GPUI Task is a unique cancellation owner. The queued continuation owns only
// its control Arc; dropping this handle still cancels that continuation.
pub struct AuthTask implements Owned, Drop {
	control arc.Arc[copilotchat.TaskCell]
mut:
	native   Resource
	released bool
}

@[markused]
fn (mut task AuthTask) drop() {
	if task.released { return }
	{
		mut guard := task.control.get().borrow_mut()
		if !guard.data.done { guard.data.cancelled = true }
		drop_owned(guard)
	}
	task.native.drop()
	task.control.drop()
	task.released = true
}

pub fn (task &AuthTask) result() TaskResult {
	guard := task.control.get().borrow_mut()
	value := guard.data.clone()
	drop_owned(guard)
	return value
}

fn cancel_tasks(mut tasks []AuthTask) {
	for tasks.len > 0 {
		task := tasks.pop()
		drop_owned(task)
	}
}
