// SPDX-License-Identifier: GPL-3.0-or-later
// Owned continuation of format_with_prettier, preserving every await boundary.
module prettierstore

import sync.arc

pub enum FormatStage {
	select
	ignore
	start
	format
	spawn_failed
	done
}

pub struct FormatTask {
mut:
	store          WeakEntity @[required]
	buffer         Entity     @[required]
	range          ?Utf16Range
	stage          FormatStage
	state          TaskState
	selection_task []SelectionTask
	ignore_task    []IgnoreTask
	selected       ?Selection
	ignore_dir     ?string
	description    string
	spawn_failure  string
	timeout_ms     i64
	prettier       ?arc.Arc[Prettier]
	request        ?Entity
	result         ?FormatResult
}

pub fn format_with_prettier(weak &WeakEntity, buffer &Entity, range ?Utf16Range, mut store PrettierStore, mut host Host) FormatTask {
	mut task := FormatTask{ store: weak.clone(), buffer: buffer.clone(), range: range }
	if !weak.matches(&store) {
		task.state = .ready
		task.stage = .done
		return task
	}
	task.selection_task << store.prettier_instance_for_buffer(buffer, mut host)
	return task
}

fn (diff &Diff) clone() Diff {
	mut edits := []TextEdit{}
	for edit in diff.edits {
		edits << TextEdit{ start: edit.start, end: edit.end, text: edit.text.clone() }
	}
	return Diff{ edits: edits }
}

pub fn (task &FormatTask) format_result() ?FormatResult {
	if result := task.result {
		mut diff := ?Diff(none)
		if value := result.diff { diff = value.clone() }
		return FormatResult{ failure: result.error_message(), diff: diff }
	}
	return none
}

fn (task &FormatTask) selection() ?Selection {
	if selected := task.selected { return selected.clone() }
	return none
}

fn (mut task FormatTask) finish(result ?FormatResult) TaskState {
	task.result = result
	task.request = none
	task.prettier = none
	task.selection_task = []SelectionTask{}
	task.ignore_task = []IgnoreTask{}
	task.selected = none
	task.stage = .done
	task.state = .ready
	return .ready
}

pub fn (mut task FormatTask) poll(mut store PrettierStore, mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .select {
		if task.selection_task.len > 0 {
			if task.selection_task[0].poll(mut store, mut host) == .pending { return .pending }
			task.selected = task.selection_task[0].selection()
		}
		task.selection_task = []SelectionTask{}
		if !task.store.matches(&store) { return task.finish(none) }
		// The Rust continuation locates the ignore file even when selection was None.
		task.ignore_task << store.prettier_ignore_for_buffer(&task.buffer, mut host)
		task.stage = .ignore
	}
	if task.stage == .ignore {
		if task.ignore_task.len > 0 {
			if task.ignore_task[0].poll(mut store, mut host) == .pending { return .pending }
			task.ignore_dir = task.ignore_task[0].ignore_directory()
		}
		if !task.after_ignore(mut host) { return task.state }
	}
	state := task.poll_native(mut host)
	if task.stage == .spawn_failed {
		if task.store.matches(&store) {
			if mut selected := task.selection() {
				defer { selected.release() }
				if path := selected.selected_path() {
					if mut instance := store.instance_owner(&path) {
						instance.attempt++
						instance.task = none
						store.instances[path] = instance
					}
				} else if store.default_prettier.installed {
					store.default_prettier.instance_value.attempt++
					store.default_prettier.instance_value.task = none
				}
			}
		}
		return task.finish_spawn_failure()
	}
	return state
}

fn (mut task FormatTask) after_ignore(mut host Host) bool {
	task.ignore_task = []IgnoreTask{}
	mut selected := task.selection() or {
		task.finish(none)
		return false
	}
	defer { selected.release() }
	task.description = if path := selected.selected_path() {
		'prettier at ${debug_path(&path)}'
	} else {
		'default prettier instance'
	}
	task.timeout_ms = host.request_timeout_ms()
	task.stage = .start
	return true
}

fn (mut task FormatTask) finish_spawn_failure() TaskState {
	return task.finish(FormatResult{ failure: '${task.description} failed to spawn: ${task.spawn_failure}' })
}

fn (mut task FormatTask) poll_native(mut host Host) TaskState {
	if task.stage == .start {
		mut selected := task.selection() or { return task.finish(none) }
		defer { selected.release() }
		mut started := selected.task.poll_result(mut host)
		defer { started.release() }
		if started.state == .pending { return .pending }
		if started.state == .failed {
			task.spawn_failure = started.failure.clone()
			task.stage = .spawn_failed
			return .pending
		}
		mut prettier := started.prettier() or {
			task.spawn_failure = 'missing result'
			task.stage = .spawn_failed
			return .pending
		}
		defer { prettier.drop() }
		info := host.buffer_info(&task.buffer)
		mut path := ?string(none)
		if file := info.file { path = file.absolute_path.clone() }
		task.request = host.begin_format(prettier.get(), &task.buffer, path, task.ignore_directory(), task.range, task.timeout_ms)
		task.prettier = prettier.clone()
		task.stage = .format
	}
	mut request := task.request_owner() or { return task.finish(FormatResult{ failure: '${task.description} failed to format buffer: request missing' }) }
	defer { request.release() }
	result := host.poll_diff(&request)
	if result.state == .pending { return .pending }
	if result.state == .failed {
		return task.finish(FormatResult{ failure: '${task.description} failed to format buffer: ${result.failure}' })
	}
	if diff := result.value { return task.finish(FormatResult{ diff: diff.clone() }) }
	return task.finish(FormatResult{ failure: '${task.description} failed to format buffer: missing diff' })
}

pub fn (mut task FormatTask) poll_orphaned(mut host Host) TaskState {
	if task.state != .pending { return task.state }
	if task.stage == .select {
		if task.selection_task.len > 0 {
			if task.selection_task[0].poll_orphaned(mut host) == .pending { return .pending }
		}
		// Initializing ignore lookup requires the second weak update in Rust.
		return task.finish(none)
	}
	if task.stage == .ignore {
		if task.ignore_task.len > 0 {
			if task.ignore_task[0].poll_orphaned(mut host) == .pending { return .pending }
			task.ignore_dir = task.ignore_task[0].ignore_directory()
		}
		if !task.after_ignore(mut host) { return task.state }
	}
	state := task.poll_native(mut host)
	if task.stage == .spawn_failed {
		host.log('error', 'PrettierStore was dropped while recording prettier spawn failure')
		return task.finish_spawn_failure()
	}
	return state
}

fn (value &FormatTask) request_owner() ?Entity {
	if request := value.request { return request.clone() }
	return none
}

fn (result &FormatResult) error_message() ?string {
	if failure := result.failure { return failure.clone() }
	return none
}

fn (task &FormatTask) ignore_directory() ?string {
	if path := task.ignore_dir { return path.clone() }
	return none
}
