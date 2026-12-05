// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

struct RowTasks implements Owned, IClone {
	row   u32
	tasks RunnableTasks
}

struct BufferTasks implements Owned, IClone {
	id u64
mut:
	version Global
	rows    []RowTasks
}

struct StatusEntry implements Copy {
	key    TaskKey
	status RunnableTaskStatus
}

pub struct RunnableData implements Owned {
mut:
	buffers                []BufferTasks
	statuses               []StatusEntry
	invalidate_buffer_data []u64
	update_task            []ScheduledTask
}

pub fn new_runnable_data() RunnableData { return RunnableData{} }

pub fn (data &'a RunnableData) runnables['a](key TaskKey) ?&'a RunnableTasks {
	for buffer in &data.buffers {
		if buffer.id == key.buffer_id {
			for row in &buffer.rows { if row.row == key.row { return &row.tasks } }
		}
	}
	return none
}

pub struct RunnableIterator['a] {
	data &'a RunnableData
mut:
	buffer_index int
	row_index    int
}

pub fn (data &'a RunnableData) all_runnables['a]() RunnableIterator['a] {
	return RunnableIterator['a]{ data: data }
}

pub fn (mut iter RunnableIterator['a]) next['a]() ?&'a RunnableTasks {
	for iter.buffer_index < iter.data.buffers.len {
		bi := iter.buffer_index
		ri := iter.row_index
		if ri < iter.data.buffers[bi].rows.len {
			iter.row_index++
			return &iter.data.buffers[bi].rows[ri].tasks
		}
		iter.buffer_index++
		iter.row_index = 0
	}
	return none
}

pub fn (data &RunnableData) task_status(key TaskKey) ?RunnableTaskStatus {
	for entry in &data.statuses { if entry.key == key { return entry.status } }
	return none
}

pub fn (mut data RunnableData) set_task_status(key TaskKey, status RunnableTaskStatus) {
	for i in 0 .. data.statuses.len {
		if data.statuses[i].key == key {
			data.statuses[i] = StatusEntry{key, status}
			return
		}
	}
	data.statuses << StatusEntry{key, status}
}

pub fn (mut data RunnableData) clear_task_status(key TaskKey) {
	for i in 0 .. data.statuses.len {
		if data.statuses[i].key == key {
			data.statuses.delete(i)
			return
		}
	}
}

pub fn (data &RunnableData) task_key_for_offset(buffer_id u64, offset u64) ?TaskKey {
	for buffer in &data.buffers {
		if buffer.id == buffer_id {
			for row in &buffer.rows {
				if row.tasks.context_range.contains(offset) { return TaskKey{buffer_id, row.row} }
			}
			for row in &buffer.rows {
				if row.tasks.context_range.start >= offset { return TaskKey{buffer_id, row.row} }
			}
		}
	}
	return none
}

pub fn (data &RunnableData) has_cached(buffer_id u64, version &Global) bool {
	for buffer in &data.buffers {
		if buffer.id == buffer_id { return !version.changed_since(&buffer.version) }
	}
	return false
}

pub fn (mut editor Editor) insert_runnables(buffer_id u64, version Global, row u32, tasks RunnableTasks) {
	mut index := -1
	for i in 0 .. editor.runnables.buffers.len {
		if editor.runnables.buffers[i].id == buffer_id {
			index = i
			break
		}
	}
	if index < 0 {
		editor.runnables.buffers << BufferTasks{ id: buffer_id }
		index = editor.runnables.buffers.len - 1
	}
	if editor.runnables.buffers[index].version.changed_since(&version) { return }
	editor.runnables.buffers[index].version = version
	mut position := editor.runnables.buffers[index].rows.len
	for i in 0 .. editor.runnables.buffers[index].rows.len {
		if editor.runnables.buffers[index].rows[i].row >= row {
			position = i
			break
		}
	}
	if position < editor.runnables.buffers[index].rows.len && editor.runnables.buffers[index].rows[position].row == row {
		editor.runnables.buffers[index].rows[position] = RowTasks{row, tasks.clone()}
	} else {
		editor.runnables.buffers[index].rows.insert(position, RowTasks{row, tasks.clone()})
	}
}

pub fn (mut editor Editor) clear_runnables(for_buffer ?u64) {
	if id := for_buffer {
		for i in 0 .. editor.runnables.buffers.len {
			if editor.runnables.buffers[i].id == id {
				editor.runnables.buffers.delete(i)
				break
			}
		}
		mut i := 0
		for i < editor.runnables.statuses.len {
			if editor.runnables.statuses[i].key.buffer_id == id {
				editor.runnables.statuses.delete(i)
			} else {
				i++
			}
		}
	} else {
		editor.runnables.buffers.clear()
		editor.runnables.statuses.clear()
	}
	editor.runnables.invalidate_buffer_data.clear()
	editor.runnables.update_task.clear()
}

pub fn (editor &Editor) runnable_task_status(buffer_id u64, row u32) ?RunnableTaskStatus {
	return editor.runnables.task_status(TaskKey{buffer_id, row})
}

pub fn (mut editor Editor) set_runnable_task_status(buffer_id u64, row u32, status RunnableTaskStatus) {
	editor.runnables.set_task_status(TaskKey{buffer_id, row}, status)
	editor.services.get().api.notify()
}

pub fn (mut editor Editor) clear_runnable_task_status(buffer_id u64, row u32) {
	editor.runnables.clear_task_status(TaskKey{buffer_id, row})
	editor.services.get().api.notify()
}

pub fn (editor &Editor) runnable_task_key_for_offset(buffer_id u64, offset u64) ?TaskKey {
	return editor.runnables.task_key_for_offset(buffer_id, offset)
}
