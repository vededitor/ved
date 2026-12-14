// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn (mut self Thread) accumulate_token_usage(update TokenUsage) {
	previous := self.current_request_token_usage
	current := TokenUsage{ input_tokens: max(previous.input_tokens, update.input_tokens), output_tokens: max(previous.output_tokens, update.output_tokens), cache_creation_input_tokens: max(previous.cache_creation_input_tokens, update.cache_creation_input_tokens), cache_read_input_tokens: max(previous.cache_read_input_tokens, update.cache_read_input_tokens) }
	self.current_request_token_usage = current
	self.cumulative_usage.input_tokens = self.cumulative_usage.input_tokens + saturating_sub(current.input_tokens, previous.input_tokens)
	self.cumulative_usage.output_tokens = self.cumulative_usage.output_tokens + saturating_sub(current.output_tokens, previous.output_tokens)
	self.cumulative_usage.cache_creation_input_tokens = self.cumulative_usage.cache_creation_input_tokens + saturating_sub(current.cache_creation_input_tokens, previous.cache_creation_input_tokens)
	self.cumulative_usage.cache_read_input_tokens = self.cumulative_usage.cache_read_input_tokens + saturating_sub(current.cache_read_input_tokens, previous.cache_read_input_tokens)
}

pub fn (mut self Thread) update_token_usage(update TokenUsage, mut cx ThreadRuntime) {
	self.accumulate_token_usage(update)
	self.record_request_usage(update, mut cx)
}

pub fn (mut self Thread) mark_token_limit_exceeded(tokens ?u64, mut cx ThreadRuntime) {
	model := self.model() or { return }
	self.record_request_usage(TokenUsage{ input_tokens: max(tokens or { u64(0) }, model.max_tokens) }, mut cx)
}

pub fn (mut self Thread) record_request_usage(usage TokenUsage, mut cx ThreadRuntime) {
	self.context_usage = usage
	user := self.last_user_message() or { return }
	self.request_token_usage[user.id] = usage
	cx.effect(HostEffect{ kind: .token_usage_updated, thread_id: self.thread_id.clone(), usage: self.latest_token_usage() })
	self.notify(mut cx)
}

pub fn (self &Thread) latest_request_token_usage() ?TokenUsage {
	user := self.last_user_message() or { return none }
	if usage := self.request_token_usage[user.id] { return usage }
	return none
}

pub fn (self &Thread) cumulative_token_usage() TokenUsage { return self.cumulative_usage }

pub fn (self &Thread) input_token_capacity() ?u64 {
	model := self.model() or { return none }
	combined := if model.max_total_tokens > 0 { ?u64(model.max_total_tokens) } else { ?u64(none) }
	output := if model.max_output_tokens > 0 { ?u64(model.max_output_tokens) } else { ?u64(none) }
	return compaction_input_capacity(model.max_input_tokens, combined, output)
}

pub fn (self &Thread) latest_token_usage() ?DisplayTokenUsage {
	usage := self.latest_request_token_usage() or { return none }
	model := self.model() or { return none }
	return DisplayTokenUsage{ max_tokens: model.max_tokens, max_output_tokens: model.max_output_tokens, used_tokens: usage.total_tokens(), input_tokens: total_input_tokens(usage), output_tokens: usage.output_tokens }
}

pub fn (self &Thread) tokens_before_message(target_id string) ?u64 {
	mut previous := ?string(none)
	for message in self.messages {
		if message.kind != .user { continue }
		if message.user.id == target_id {
			id := previous or { return none }
			usage := self.request_token_usage[id] or { return none }
			return total_input_tokens(usage)
		}
		previous = message.user.id.clone()
	}
	return none
}

pub fn (mut self Thread) remove_messages_from(index int) {
	ix := min(index, self.messages.len)
	for message in self.messages[ix..] {
		if message.kind == .user { self.request_token_usage.delete(message.user.id) }
	}
	self.messages = self.messages[..ix].clone()
	self.context_usage = context_usage_from_history(self.messages, self.request_token_usage)
}

pub fn (mut self Thread) truncate(id string, mut cx ThreadRuntime) ! {
	self.cancel(mut cx)
	self.advance_prompt_id()
	self.pending_message_value = none
	mut index := -1
	for ix, message in self.messages {
		if message.kind == .user && message.user.id == id {
			index = ix
			break
		}
	}
	if index < 0 { return error('Message not found') }
	self.remove_messages_from(index)
	self.clear_summary(mut cx)
	self.notify(mut cx)
}

pub fn (self &Thread) streaming_save_key(cx &ThreadRuntime) StreamingSaveKey {
	return StreamingSaveKey{ message_count: self.messages.len, retained_history_revision: self.retained_history_revision, title: self.title_value, summary: self.summary_value, model: self.selected_model.to_db_model(), profile_id: self.profile_id.clone(), speed: self.speed_value, thinking_enabled: self.thinking_enabled_value, thinking_effort: self.thinking_effort_value, thread_only: self.thread_only, profile_downgraded_for_restricted_workspace: self.profile_downgraded_for_restricted_workspace, sandboxed_terminal_temp_dir: self.sandboxed_terminal_temp_dir_value, sandbox_grants: cx.permissions.grant_snapshot(self.sandbox_grants_id) or { panic(err) } }
}

fn (self &Thread) db_snapshot(cx &ThreadRuntime) DbThread {
	return DbThread{
		title:                                       self.title_value or { '' }
		messages:                                    self.messages.clone()
		updated_at:                                  self.updated_at
		detailed_summary:                            self.summary_value
		initial_project_snapshot:                    self.initial_project_snapshot
		cumulative_token_usage:                      self.cumulative_usage
		request_token_usage:                         self.request_token_usage.clone()
		model:                                       self.selected_model.to_db_model()
		profile:                                     self.profile_id.clone()
		subagent_context:                            self.subagent_context
		speed:                                       self.speed_value
		thinking_enabled:                            self.thinking_enabled_value
		thinking_effort:                             self.thinking_effort_value
		thread_only:                                 self.thread_only
		profile_downgraded_for_restricted_workspace: self.profile_downgraded_for_restricted_workspace
		draft_prompt:                                self.draft_prompt_value
		ui_scroll_position:                          self.scroll_position
		sandboxed_terminal_temp_dir:                 self.sandboxed_terminal_temp_dir_value
		sandbox_grants:                              cx.permissions.grant_snapshot(self.sandbox_grants_id) or { panic(err) }
	}
}

pub fn (mut self Thread) to_db(mut cx ThreadRuntime) SaveTask {
	task := SaveTask{ id: cx.allocate_id(), snapshot: self.db_snapshot(&cx), done: self.initial_snapshot_ready }
	self.save_tasks << task.clone()
	cx.save_results[task.id] = task.clone()
	if !task.done { cx.snapshot_save_waiters[self.initial_snapshot_task] << task.id }
	return task
}

pub fn (self &Thread) poll_save(task_id u64, cx &ThreadRuntime) !SaveTask {
	return cx.poll_save(task_id)
}

pub fn (cx &ThreadRuntime) poll_save(task_id u64) !SaveTask {
	if task := cx.save_results[task_id] { return task.clone() }
	return error('unknown save task')
}

pub fn (mut cx ThreadRuntime) complete_snapshot_saves(snapshot_task_id u64, snapshot ?ProjectSnapshot) {
	waiters := cx.snapshot_save_waiters[snapshot_task_id].clone()
	for id in waiters {
		mut task := cx.poll_save(id) or { continue }
		task.snapshot.initial_project_snapshot = snapshot
		task.done = true
		cx.save_results[id] = task
	}
	cx.snapshot_save_waiters.delete(snapshot_task_id)
}

pub fn (mut self Thread) complete_project_snapshot(task_id u64, snapshot ?ProjectSnapshot, mut cx ThreadRuntime) ! {
	if task_id != self.initial_snapshot_task || self.initial_snapshot_ready {
		return error('unexpected project snapshot completion')
	}
	self.initial_project_snapshot = snapshot
	cx.complete_snapshot_saves(task_id, self.initial_project_snapshot)
	self.initial_snapshot_ready = true
	for mut task in self.save_tasks {
		if !task.done {
			task.snapshot.initial_project_snapshot = self.initial_project_snapshot
			task.done = true
		}
	}
}

pub fn (self &Thread) project_snapshot(mut cx ThreadRuntime) u64 {
	return cx.effect(HostEffect{ kind: .snapshot, thread_id: self.thread_id.clone(), generation: self.generation })
}

// TelemetrySnapshot is a sibling service; the source-local continuation stamps
// the completed worktree snapshot at completion time, rather than request time.
pub fn project_snapshot_from_telemetry(worktrees []string, now i64) ProjectSnapshot {
	return ProjectSnapshot{ worktree_snapshots: worktrees, timestamp: now }
}

pub fn (mut self Thread) complete_project_telemetry_snapshot(task_id u64, worktrees []string, mut cx ThreadRuntime) ! {
	self.complete_project_snapshot(task_id, project_snapshot_from_telemetry(worktrees, cx.now_ms), mut cx)!
}

pub fn thread_from_db(id string, db &DbThread, mut cx ThreadRuntime) Thread {
	profile_id := db.profile or { cx.settings.default_profile.clone() }
	mut model := ThreadModel{}
	if saved := db.model {
		selection := ModelSelection{ provider: saved.provider.clone(), model: saved.model.clone() }
		if ready := resolve_model_from_selection(&selection, &cx) {
			model = ThreadModel{ state: .ready, ready: ready }
		} else {
			model = ThreadModel{ state: .unresolved, selection: selection }
		}
	} else if ready := resolve_profile_model(profile_id.clone(), &cx) {
		model = ThreadModel{ state: .ready, ready: ready }
	} else if ready := cx.default_model_snapshot() {
		model = ThreadModel{ state: .ready, ready: ready.clone() }
	}
	generation := cx.allocate_id()
	cx.alive_threads[id] = generation
	cx.strong_leases[id] = 1
	cx.permissions.register_weak_thread(id.clone(), db.subagent_context != none)
	grant_id := cx.permissions.register_grants(db.sandbox_grants.clone())
	action_log := cx.allocate_id()
	cx.effect(HostEffect{ kind: .notify, thread_id: id.clone(), target: 'create_action_log', input_channel: action_log })
	return Thread{
		thread_id:                                   id
		generation:                                  generation
		prompt_id:                                   new_prompt_id()
		updated_at:                                  db.updated_at
		title_value:                                 if db.title == '' {
			?string(none)
		} else {
			?string(db.title.clone())
		}
		summary_value:                               db.detailed_summary
		messages:                                    db.messages.clone()
		user_store:                                  cx.project.user_store_id
		request_token_usage:                         db.request_token_usage.clone()
		context_usage:                               context_usage_from_history(db.messages, db.request_token_usage)
		cumulative_usage:                            db.cumulative_token_usage
		initial_project_snapshot:                    db.initial_project_snapshot
		initial_snapshot_ready:                      true
		context_server_registry:                     cx.project.context_server_registry_id
		profile_id:                                  profile_id
		profile_downgraded_for_restricted_workspace: db.profile_downgraded_for_restricted_workspace
		project_context_id:                          cx.project.context_id
		templates:                                   cx.project.templates_id
		prompt_capabilities_value:                   prompt_capabilities(model.as_model())
		selected_model:                              model
		thinking_enabled_value:                      db.thinking_enabled
		thinking_effort_value:                       db.thinking_effort
		speed_value:                                 db.speed
		thread_only:                                 db.thread_only
		project_id:                                  cx.project.id
		action_log_id:                               action_log
		subagent_context:                            db.subagent_context
		draft_prompt_value:                          db.draft_prompt
		scroll_position:                             db.ui_scroll_position
		sandboxed_terminal_temp_dir_value:           db.sandboxed_terminal_temp_dir
		sandbox_grants_id:                           grant_id
	}
}

pub struct ThreadSandbox implements IClone {
pub:
	grants          SandboxGrantSnapshot
	protected_paths []string
}

pub struct SandboxStatusKey implements IClone {
pub:
	settings_sandbox        ThreadSandbox
	thread_sandbox          ThreadSandbox
	baseline_writable_paths []string
	git_paths               []string
}

pub struct VerifiedSandboxStatus implements IClone {
pub:
	settings_sandbox        ThreadSandbox
	thread_sandbox          ThreadSandbox
	baseline_writable_paths []string
}

pub struct SandboxStatusRefresh implements IClone {
pub:
	key   SandboxStatusKey
	ready VerifiedSandboxStatus
}

pub fn (self &Thread) sandboxing_enabled(cx &ThreadRuntime) bool {
	return cx.project.sandbox_enabled
}

pub fn (self &Thread) sandboxing_available(cx &ThreadRuntime) bool {
	return cx.project.sandbox_available
}

pub fn (self &Thread) sandbox_baseline_writable_paths(cx &ThreadRuntime) []string {
	return cx.project.baseline_writable_paths.clone()
}

pub fn (self &Thread) sandbox_status(cx &ThreadRuntime) ?VerifiedSandboxStatus {
	if !self.sandboxing_available(cx) { return none }
	grants := cx.permissions.grant_snapshot(self.sandbox_grants_id) or { panic(err) }
	return VerifiedSandboxStatus{ settings_sandbox: ThreadSandbox{ grants: cx.settings_sandbox.clone(), protected_paths: cx.project.git_paths.clone() }, thread_sandbox: ThreadSandbox{ grants: grants, protected_paths: cx.project.git_paths.clone() }, baseline_writable_paths: cx.project.baseline_writable_paths.clone() }
}

pub fn (self &Thread) refresh_verified_sandbox_status(cx &ThreadRuntime) ?SandboxStatusRefresh {
	ready := self.sandbox_status(cx) or { return none }
	key := SandboxStatusKey{ settings_sandbox: ThreadSandbox{ grants: ready.settings_sandbox.grants.clone() }, thread_sandbox: ThreadSandbox{ grants: ready.thread_sandbox.grants.clone() }, baseline_writable_paths: ready.baseline_writable_paths.clone(), git_paths: cx.project.git_paths.clone() }
	return SandboxStatusRefresh{ key: key, ready: ready }
}
