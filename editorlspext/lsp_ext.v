// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/editor/src/lsp_ext.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module editorlspext

import sync.arc

pub const task_timeout_ms = u64(200)

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	offset    u64
}

pub struct Language {
pub:
	name string
}

// The host stores the live buffer entity behind this shared owner. Cloning its
// Arc retains the entity rather than copying the editor buffer.
pub struct Buffer {
pub:
	id            u64
	language_name ?string
}

pub struct EditorSelection {
pub:
	project_available bool
	heads             []Anchor
}

pub struct ServerMatch {
pub:
	position  Anchor
	language  arc.Arc[Language]
	server_id u64
	buffer    arc.Arc[Buffer]
}

pub struct TaskContext implements IClone {
pub:
	cwd         ?string
	project_env map[string]string
}

pub struct TaskSource implements IClone {
pub:
	server_name string
	buffer_ids  []u64
}

pub struct TaskSourceKind implements IClone {
pub:
	server_id     u64
	language_name string
}

pub struct LocationLink implements IClone {
pub:
	uri   string
	start u64
	end   u64
}

// Runnable resolution belongs to the task module. The payload remains owned
// until that host consumes it and produces a resolved task.
pub struct Runnable implements IClone {
pub:
	location ?LocationLink
	payload  string
}

pub struct ResolvedTask implements IClone {
pub:
	id      string
	command string
}

pub struct LocatedTask {
pub:
	location ?LocationLink
	task     ResolvedTask
}

pub struct TaskGroup {
pub:
	source TaskSourceKind
pub mut:
	tasks []LocatedTask
}

struct SourceBuffers {
	server_id u64
mut:
	buffers []arc.Arc[Buffer]
}

// Selections are visited in their disjoint-anchor order. A buffer is marked
// seen before language filtering, exactly as in the Rust find_map closure.
// Successful results transfer retained language and buffer owners to callers.
pub fn find_specific_language_server_in_selection[H](editor &EditorSelection, mut host H,
	filter_language fn (&Language) bool, language_server_name string) ?ServerMatch {
	if !editor.project_available {
		return none
	}
	mut seen := map[u64]bool{}
	for head in editor.heads {
		position := host.anchor_to_buffer_anchor(head) or { continue }
		buffer := host.buffer_for_id(position.buffer_id) or { continue }
		remote_id := buffer.get().id
		if remote_id in seen {
			continue
		}
		seen[remote_id] = true
		language := host.language_at(buffer.get(), position) or { continue }
		if !filter_language(language.get()) {
			continue
		}
		server_id := host.language_server_id(buffer.get(), &language_server_name) or {
			continue
		}
		return ServerMatch{
			position:  position
			language:  language
			server_id: server_id
			buffer:    buffer
		}
	}
	return none
}

// Async environment lookup is supplied by the host. All host awaits receive
// the outer task's deadline; a missing environment becomes an empty map.
pub fn lsp_task_context[H](buffer &Buffer, deadline u64, mut host H) TaskContext {
	worktree := host.worktree_root(buffer)
	environment := host.buffer_environment(buffer, deadline) or { map[string]string{} }
	return TaskContext{cwd: worktree, project_env: environment}
}

// Preparation borrows the input map/selection and retains buffer owners before
// the asynchronous body starts. A source uses the first available server, then
// queries that server for every surviving buffer in the source.
pub fn lsp_tasks[H](task_sources &[]TaskSource, for_position ?Anchor, mut host H) []TaskGroup {
	mut prepared := []SourceBuffers{}
	for source_index in 0 .. task_sources.len {
		source := &task_sources[source_index]
		mut buffers := []arc.Arc[Buffer]{}
		for buffer_id in source.buffer_ids {
			if position := for_position {
				if position.buffer_id != buffer_id {
					continue
				}
			}
			if buffer := host.buffer_for_id(buffer_id) {
				buffers << buffer
			}
		}
		mut selected_server := ?u64(none)
		for i in 0 .. buffers.len {
			if server := host.language_server_id(buffers[i].get(), &source.server_name) {
				selected_server = server
				break
			}
		}
		if server := selected_server {
			prepared << SourceBuffers{server_id: server, buffers: buffers}
		}
	}
	// UI2's task host enforces this absolute deadline while an operation is
	// suspended. Checking after each await also discards already collected tasks
	// when the Rust outer with_timeout would have returned an empty vector.
	deadline := host.now_millis() + task_timeout_ms
	mut groups := []TaskGroup{}
	for prepared.len > 0 {
		mut source := prepared.pop_left()
		for source.buffers.len > 0 {
			if host.now_millis() >= deadline {
				host.log_timeout()
				return []TaskGroup{}
			}
			buffer := source.buffers.pop_left()
			language := buffer.get().language_name or { continue }
			kind := TaskSourceKind{server_id: source.server_id, language_name: language.clone()}
			id_base := host.source_id_base(&kind)
			context := lsp_task_context(buffer.get(), deadline, mut host)
			mut runnables := host.request_runnables(buffer, source.server_id, for_position,
				deadline) or {
				host.log_request_error(err.msg())
				[]Runnable{}
			}
			if host.now_millis() >= deadline {
				host.log_timeout()
				return []TaskGroup{}
			}
			mut new_tasks := []LocatedTask{}
			for runnables.len > 0 {
				runnable := runnables.pop_left()
				if resolved := host.resolve_task(&runnable.payload, &id_base, &context) {
					new_tasks << LocatedTask{location: runnable.location, task: resolved}
				}
			}
			if new_tasks.len == 0 {
				continue
			}
			mut existing := -1
			for i in 0 .. groups.len {
				if groups[i].source.server_id == kind.server_id
					&& groups[i].source.language_name == kind.language_name {
					existing = i
					break
				}
			}
			if existing >= 0 {
				for new_tasks.len > 0 {
					groups[existing].tasks << new_tasks.pop_left()
				}
			} else {
				groups << TaskGroup{source: kind, tasks: new_tasks}
			}
		}
	}
	return groups
}
