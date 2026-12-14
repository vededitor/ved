// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

import sync.arc

pub struct ResolvedIterator['a] {
	tasks    &'a RunnableTasks
	context  &'a TaskContext
	services &'a ServiceBox
mut:
	index int
}

pub fn (tasks &'a RunnableTasks) resolve['a](context &'a TaskContext, services &'a ServiceBox) ResolvedIterator['a] {
	return ResolvedIterator['a]{ tasks: tasks, context: context, services: services }
}

pub fn (mut iter ResolvedIterator['a]) next['a]() ?ResolvedBinding {
	for iter.index < iter.tasks.templates.len {
		index := iter.index
		iter.index++
		binding := &iter.tasks.templates[index]
		id_base := iter.services.api.source_id_base(&binding.kind)
		if task := iter.services.api.resolve_template(&binding.template, &id_base, iter.context) {
			return ResolvedBinding{ kind: binding.kind.clone(), task: task }
		}
	}
	return none
}

pub fn (editor &Editor) runnable_task_key_for_display_row(row u32) ?TaskKey {
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or { return none }
	defer { snapshot.drop() }
	line := editor.services.get().api.display_row_to_buffer_line(&snapshot, row) or { return none }
	return TaskKey{line.buffer_id, line.start.row}
}

pub fn (editor &Editor) lsp_task_sources(visible_only bool, skip_cached bool) map[string][]u64 {
	mut result := map[string][]u64{}
	if !editor.lsp_data_enabled { return result }
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or { return result }
	defer { snapshot.drop() }
	for buffer in &snapshot.buffers {
		if visible_only && (!buffer.visible || !buffer.lsp_relevant) { continue }
		source := buffer.lsp_source or { continue }
		if !(editor.lsp_enabled[source] or { true }) { continue }
		if skip_cached && editor.runnables.has_cached(buffer.id, &buffer.version) { continue }
		if source !in result { result[source] = []u64{} }
		result[source] << buffer.id
	}
	return result
}

pub struct FoundTask implements Owned {
pub:
	buffer BufferInfo @[required]
	row    u32
	tasks  arc.Arc[RunnableTasks] @[required]
}

pub fn (editor &Editor) find_enclosing_node_task() ?FoundTask {
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or { return none }
	defer { snapshot.drop() }
	position := editor.services.get().api.buffer_position(&snapshot, snapshot.cursor) or { return none }
	defer { drop_owned(position) }
	mut cursor := editor.services.get().api.syntax_cursor(&position.buffer, position.offset) or { return none }
	// Try to find a closest, enclosing node using tree-sitter that has a task
	for cursor.goto_first_child_for_byte(position.offset) {
		if cursor.node().range.end == position.offset { cursor.goto_next_sibling() }
	}
	// Ascend to the smallest ancestor that contains the range and has a task.
	for {
		node := cursor.node()
		start := editor.services.get().api.offset_to_point(&position.buffer, node.range.start)
		// Check if this node contains our offset
		if node.range.start <= position.offset && node.range.end >= position.offset {
			// If it contains offset, check for task
			if tasks := editor.runnables.runnables(TaskKey{position.buffer.id, start.row}) {
				buffer := editor.services.get().api.buffer_for_id(&editor.buffer, position.buffer.id) or { return none }
				return FoundTask{ buffer: buffer, row: start.row, tasks: arc.new(tasks.clone()) }
			}
		}
		if !cursor.goto_parent() { break }
	}
	return none
}

pub fn (editor &Editor) find_closest_task() ?FoundTask {
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or { return none }
	defer { snapshot.drop() }
	mut distance := u64(18446744073709551615)
	mut candidate := ?TaskKey(none)
	for buffer in &editor.runnables.buffers {
		for row in &buffer.rows {
			diff := if snapshot.cursor_row >= row.row {
				u64(snapshot.cursor_row - row.row)
			} else {
				u64(row.row - snapshot.cursor_row)
			}
			if diff < distance {
				distance = diff
				candidate = TaskKey{buffer.id, row.row}
			}
		}
	}
	key := candidate or { return none }
	buffer := editor.services.get().api.buffer_for_id(&editor.buffer, key.buffer_id) or { return none }
	tasks := editor.runnables.runnables(key) or { return none }
	return FoundTask{ buffer: buffer, row: key.row, tasks: arc.new(tasks.clone()) }
}

pub struct TaskContextTask implements Owned {
mut:
	pending []ContextFuture
	done    bool
}

pub fn (editor &Editor) task_context() TaskContextTask {
	if editor.project.len == 0 { return TaskContextTask{ done: true } }
	mut snapshot := editor.services.get().api.snapshot(&editor.buffer) or { return TaskContextTask{ done: true } }
	defer { snapshot.drop() }
	location := editor.services.get().api.selected_location(&snapshot) or { return TaskContextTask{ done: true } }
	mut variables := map[string]string{}
	for buffer in &editor.runnables.buffers {
		if buffer.id == location.buffer.id {
			for row in &buffer.rows {
				if row.row > location.start.row { break }
				if !row.tasks.context_range.contains(location.range.start) { continue }
				for key, value in row.tasks.extra_variables { variables[key] = value.clone() }
			}
		}
	}
	pending := editor.services.get().api.task_context_for_location(editor.project[0].clone(), variables, location)
	return TaskContextTask{ pending: [pending] }
}

pub fn (mut task TaskContextTask) poll() ContextPoll {
	if task.done { return ContextPoll{} }
	result := task.pending[0].poll()
	if result.pending { return result }
	task.pending.clear()
	task.done = true
	if result.failed { return ContextPoll{} }
	return result
}
