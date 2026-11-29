// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (mut agent NativeAgent) save_thread(thread_id string, mut cx NativeContext) {
	session := agent.sessions[thread_id] or { return }
	if session.can_skip_save_while_streaming() { return }
	draft := session.draft_prompt()
	agent.enqueue_save(thread_id, draft, mut cx)
}

pub fn (mut agent NativeAgent) enqueue_save(id string, draft_prompt ?[]ContentBlock, mut cx NativeContext) {
	payload := agent.thread_save_payload(id, draft_prompt, mut cx) or { return }
	saved := agent.sessions[id] or { return }
	mut session := saved.clone()
	session.last_streaming_save_key = session.thread.streaming_save_key.clone()
	session.last_draft_prompt_revision = saved.draft_prompt_revision()
	session.pending_save = payload.clone()
	session.save_wake++
	agent.sessions[id] = session.clone()
	previous_worker := agent.execution.save_workers[id] or { return }
	mut worker := previous_worker.clone()
	worker.pending = payload.clone()
	worker.wake_generation++
	agent.execution.save_workers[id] = worker.clone()
	agent.run_save_worker(id, mut cx)
}

// One worker retains one in-flight write and one replaceable pending snapshot.
// A closed watch receiver drains its last snapshot before completing; release
// detaches this worker so persistence survives removal of the live session.
pub fn (mut agent NativeAgent) run_save_worker(id string, mut cx NativeContext) {
	previous := agent.execution.save_workers[id] or { return }
	mut worker := previous.clone()
	if worker.phase == .closed { return }
	if worker.phase == .writing {
		mut finished := cx.execution_host.database_auto_complete
		mut save_error := ?string(none)
		if response := cx.execution_host.responses[worker.request_id] {
			finished = true
			save_error = execution_optional_string(response.error)
			cx.execution_host.responses.delete(worker.request_id)
		}
		if !finished { return }
		if failure := save_error {
			cx.errors << failure.clone()
		} else if snapshot := worker.in_flight {
			cx.execution_host.database_threads[id] = snapshot.db_thread.clone()
			agent.thread_store.threads[id] = snapshot.db_thread.clone()
		}
		// The source reloads the store after the save attempt, even on error.
		agent.thread_store.reload_count++
		agent.notify_session_lists()
		cx.request(HostRequest{ agent_id: agent.id, kind: 'reload_thread_store', session_id: id.clone() })
		worker.in_flight = none
		worker.phase = .waiting
	}
	if worker.phase == .waiting {
		if worker.wake_consumed == worker.wake_generation && !worker.closed {
			agent.execution.save_workers[id] = worker.clone()
			return
		}
		worker.wake_consumed = worker.wake_generation
		if pending := worker.pending {
			worker.in_flight = pending.clone()
			worker.pending = none
			worker.phase = .serializing
			if saved := agent.sessions[id] {
				mut session := saved.clone()
				session.pending_save = none
				agent.sessions[id] = session.clone()
			}
		} else {
			if worker.closed { worker.phase = .closed }
			agent.execution.save_workers[id] = worker.clone()
			return
		}
	}
	if worker.phase == .serializing {
		mut database_ready := cx.execution_host.database_ready
		mut database_error := execution_optional_string(cx.execution_host.database_error)
		if response := cx.execution_host.responses[worker.database_request] {
			database_ready = response.error == none
			database_error = execution_optional_string(response.error)
		}
		if failure := database_error {
			cx.errors << failure.clone()
			worker.in_flight = none
			worker.phase = if worker.closed { SavePhase.closed } else { SavePhase.waiting }
			agent.execution.save_workers[id] = worker.clone()
			return
		}
		if !database_ready {
			agent.execution.save_workers[id] = worker.clone()
			return
		}
		worker_snapshot := worker.clone()
		saved_payload := worker_snapshot.in_flight or { return }
		mut payload := saved_payload.clone()
		mut serialized := cx.execution_host.auto_serialize
		if response := cx.execution_host.responses[payload.serialization_task] {
			if snapshot := response.db_thread { payload.db_thread = snapshot.clone() }
			serialized = true
			cx.execution_host.responses.delete(payload.serialization_task)
		}
		if !serialized {
			agent.execution.save_workers[id] = worker.clone()
			return
		}
		worker.request_id = cx.execution_request(ExecutionRequest{
			operation:  .save_thread
			agent_id:   agent.id
			session_id: id.clone()
			paths:      payload.folder_paths.clone()
			db_thread:  payload.db_thread.clone()
		})
		worker.in_flight = payload.clone()
		worker.phase = .writing
	}
	agent.execution.save_workers[id] = worker.clone()
	if worker.phase == .writing && cx.execution_host.database_auto_complete {
		agent.run_save_worker(id, mut cx)
	}
}

// Build everything required to persist a session, capturing its current draft
// prompt. Empty threads or threads whose project disappeared have no payload.
pub fn (mut agent NativeAgent) thread_save_payload(session_id string, draft_prompt ?[]ContentBlock, mut cx NativeContext) ?PendingThreadSave {
	saved := agent.sessions[session_id] or { return none }
	if saved.thread.messages.len == 0 && saved.thread.title == none { return none }
	state := agent.projects[saved.project_id] or { return none }
	project := catalog_project(saved.project_id, cx) or { state.project.clone() }
	mut folder_paths := []string{}
	for worktree in project.worktrees {
		if worktree.visible {
			folder_paths << worktree.abs_path.clone()
		}
	}
	mut session := saved.clone()
	session.thread.draft_prompt = execution_optional_content(draft_prompt)
	// The owned clone freezes every persisted message before the background
	// serializer is scheduled. Streaming chunks only live in ACP until committed.
	snapshot := DbThread{ thread: session.thread.clone(), folder_paths: folder_paths.clone() }
	agent.sessions[session_id] = session.clone()
	serialization_task := cx.execution_request(ExecutionRequest{
		operation:  .serialize_thread
		agent_id:   agent.id
		session_id: session_id.clone()
		db_thread:  snapshot.clone()
	})
	return PendingThreadSave{
		id:                 session_id.clone()
		folder_paths:       folder_paths.clone()
		db_thread:          snapshot.clone()
		serialization_task: serialization_task
	}
}

// Commit every nonempty thread during shutdown, so an asynchronous save that
// loses the shutdown race cannot leave metadata without the thread's content.
pub fn (mut agent NativeAgent) flush_threads_on_quit(mut cx NativeContext) TaskHandle {
	connect_id := cx.execution_request(ExecutionRequest{ operation: .connect_database, agent_id: agent.id })
	mut saves := []PendingThreadSave{}
	for id in agent.sessions.keys() {
		if session := agent.sessions[id] {
			draft := session.draft_prompt()
			if payload := agent.thread_save_payload(id, draft, mut cx) { saves << payload.clone() }
		}
	}
	task := cx.pending_task()
	agent.execution.continuations[task.id] = ExecutionContinuation{
		id:         task.id
		kind:       .quit_flush
		task:       task.clone()
		dependency: connect_id
		saves:      saves.clone()
	}
	agent.poll_execution(mut cx)
	return cx.task(task.id) or { task.clone() }
}

fn (mut agent NativeAgent) poll_quit_flush(input ExecutionContinuation, mut cx NativeContext) {
	mut continuation := input.clone()
	mut database_ready := cx.execution_host.database_ready
	mut database_error := execution_optional_string(cx.execution_host.database_error)
	if response := cx.execution_host.responses[continuation.dependency] {
		database_ready = response.error == none
		database_error = execution_optional_string(response.error)
	}
	if failure := database_error {
		cx.errors << failure.clone()
		agent.complete_execution_task(continuation.task, '', none, mut cx)
		agent.execution.continuations.delete(continuation.id)
		return
	}
	if !database_ready { return }
	// All quit observers share the shutdown timeout. Launch every ready save in
	// this pass before waiting for any one write, matching future::join_all.
	mut waiting_serialization := []PendingThreadSave{}
	for input_payload in continuation.saves {
		mut payload := input_payload.clone()
		mut serialized := cx.execution_host.auto_serialize
		if response := cx.execution_host.responses[payload.serialization_task] {
			if snapshot := response.db_thread { payload.db_thread = snapshot.clone() }
			serialized = true
			cx.execution_host.responses.delete(payload.serialization_task)
		}
		if !serialized {
			waiting_serialization << payload.clone()
			continue
		}
		request_id := cx.execution_request(ExecutionRequest{
			operation:  .save_thread
			agent_id:   agent.id
			session_id: payload.id.clone()
			paths:      payload.folder_paths.clone()
			db_thread:  payload.db_thread.clone()
		})
		continuation.pending_requests << request_id
		if cx.execution_host.database_auto_complete {
			cx.execution_host.database_threads[payload.id] = payload.db_thread.clone()
			cx.deliver_execution_response(ExecutionResponse{ request_id: request_id })
		}
	}
	continuation.saves = waiting_serialization.clone()
	mut waiting_writes := []u64{}
	for request_id in continuation.pending_requests {
		if response := cx.execution_host.responses[request_id] {
			if failure := response.error { cx.errors << failure.clone() }
			cx.execution_host.responses.delete(request_id)
		} else {
			waiting_writes << request_id
		}
	}
	continuation.pending_requests = waiting_writes.clone()
	if continuation.saves.len == 0 && continuation.pending_requests.len == 0 {
		agent.complete_execution_task(continuation.task, '', none, mut cx)
		agent.execution.continuations.delete(continuation.id)
	} else {
		agent.execution.continuations[continuation.id] = continuation.clone()
	}
}
