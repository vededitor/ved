// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

pub struct TaskPoll {
pub:
	pending bool
pub mut:
	items []ItemHandle
}

pub struct Task implements Owned, Drop {
mut:
	operations []Entity
	items      []ItemHandle
	errors     []IError
	complete   bool
}

pub fn native_task(operation Entity) Task { return Task{ operations: [operation] } }

pub fn ready_task(items []ItemHandle) Task { return Task{ items: items } }

pub fn failed_task(failure IError) Task { return Task{ errors: [failure] } }

pub fn (mut task Task) poll() !TaskPoll {
	if task.complete { return error('task already completed or canceled') }
	if task.errors.len > 0 {
		failure := task.errors.pop()
		task.drop()
		return failure
	}
	if task.operations.len > 0 {
		result := task.operations[0].host().poll_task(task.operations[0].id()) or {
			task.drop()
			return err
		}
		if !result.pending { task.drop() }
		return result
	}
	mut values := []ItemHandle{}
	for task.items.len > 0 { values << task.items.pop() }
	values.reverse_in_place()
	task.drop()
	return TaskPoll{ items: values }
}

@[markused]
pub fn (mut task Task) drop() {
	task.complete = true
	for task.operations.len > 0 {
		mut operation := task.operations.pop()
		operation.drop()
	}
	task.operations = []Entity{}
	for task.items.len > 0 {
		mut item := task.items.pop()
		item.drop()
	}
	task.items = []ItemHandle{}
	for task.errors.len > 0 {
		failure := task.errors.pop()
		drop_owned(failure)
	}
	task.errors = []IError{}
}
