// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from git_panel.rs:4558-4565,4657-4701,4761-4980.
module gitpanel

// Included upstream commit_message_prompt.txt, at the same pinned revision.
pub const default_commit_message_prompt = "You are an expert at writing Git commits. Your job is to write a short clear commit message that summarizes the changes.\n\nIf you can accurately express the change in just the subject line, don't include anything in the message body. Only use the body when it is providing *useful* information.\n\nDon't repeat information from the subject line in the message body.\n\nOnly return the commit message in your response. Do not include any additional meta-commentary about the task. Do not include the raw diff output in the commit message.\n\nFollow good Git style:\n\n- Separate the subject from the body with a blank line\n- Try to limit the subject line to 50 characters\n- Capitalize the subject line\n- Do not end the subject line with any punctuation\n- Use the imperative mood in the subject line\n- Wrap the body at 72 characters\n- Keep the body short and concise (omit it entirely if not useful)\n"

pub fn (mut p GitPanel) generate_commit_message_action(mut cx PanelContext) {
	p.generate_commit_message(mut cx)
}

// Select the first rules file in worktree order and RULES_FILE_NAMES order.
// The external prompt_store ordering is represented by ordered rule snapshots.
// Opening the buffer remains a pending project request, never an invented read.
pub fn GitPanel.load_project_rules(project &Project, repo_work_dir string, rules []ProjectRuleSnapshot, mut cx PanelContext) ?u64 {
	prefix := repo_work_dir.trim_right('/') + '/'
	for tree in project.worktrees {
		if tree.abs_path != repo_work_dir && !tree.abs_path.starts_with(prefix) { continue }
		for rule in rules {
			if rule.worktree_id != tree.id || !rule.is_file { continue }
			return cx.emit(HostEffect{ kind: 'project.open_buffer_for_rules', project_paths: [ProjectPath{ worktree_id: tree.id, path: rule.path.clone() }] })
		}
	}
	return none
}

// Generates a commit message using an LLM. Diff/recent-message requests begin
// first; authentication runs concurrently, and its failure is logged while the
// provider's eventual streaming error remains authoritative.
pub fn (mut p GitPanel) generate_commit_message(mut cx PanelContext) {
	if !p.can_commit() || !p.ops.ai.enabled { return }
	if p.ops.ai.model.len == 0 { return }
	if p.ops.ai.provider_error.len > 0 {
		p.show_commit_message_error(p.ops.ai.provider_error.clone(), mut cx)
		return
	}
	repo := p.active_repository or { return }
	if previous := p.generate_commit_message_task {
		p.cancel_generated_commit_message(previous, mut cx)
	}
	cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Commit Message Generated' })
	p.ops.generation++
	id := p.queue_operation(OperationContinuation{ kind: 'generation', phase: 'collect', repo_id: repo.id, generation: p.ops.generation, ai: p.ops.ai.clone(), detail: repo.work_directory_abs_path.clone() }, HostEffect{
		kind:    'repository.diff'
		repo_id: repo.id
		message: if p.has_staged_changes() { 'head_to_index' } else { 'head_to_worktree' }
	}, mut cx)
	p.generate_commit_message_task = id
	mut waiting := []u64{}
	for index in 0 .. recent_commit_count {
		revision := if index == 0 { 'HEAD' } else { 'HEAD~${index}' }
		waiting << p.queue_operation(OperationContinuation{ kind: 'generation_recent', parent_id: id, part_index: index }, HostEffect{ kind: 'repository.show', repo_id: repo.id, message: revision }, mut cx)
	}
	if !p.ops.ai.authenticated {
		waiting << p.queue_operation(OperationContinuation{ kind: 'generation_auth', parent_id: id }, HostEffect{ kind: 'language_model.authenticate', message: p.ops.ai.provider.clone() }, mut cx)
	}
	if old := operation_snapshot(&p, id) {
		mut request := old.clone()
		request.waiting = waiting
		p.ops.requests[id] = request
	}
}

pub fn (mut p GitPanel) complete_generation_diff(request_id u64, text ?string, failure ?string, mut cx PanelContext) {
	old := operation_snapshot(&p, request_id) or { return }
	if old.kind != 'generation' || old.phase != 'collect' { return }
	if p.generate_commit_message_task != ?u64(request_id) { return }
	if message := failure {
		p.show_commit_message_error(message.clone(), mut cx)
		p.finish_generation(request_id, mut cx)
		return
	}
	diff := text or {
		p.show_commit_message_error('Git diff request was cancelled', mut cx)
		p.finish_generation(request_id, mut cx)
		return
	}
	mut request := old.clone()
	request.diff = GitPanel.compress_commit_diff(diff, 20000)
	request.stage = true
	p.ops.requests[request_id] = request
	p.continue_generation_after_inputs(request_id, mut cx)
}

pub fn (mut p GitPanel) complete_generation_recent(request_id u64, commit ?CommitData, failure ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'generation_recent' { return }
	p.ops.requests.delete(request_id)
	old := operation_snapshot(&p, part.parent_id) or { return }
	mut request := old.clone()
	request.waiting = request.waiting.filter(it != request_id)
	if value := commit {
		request.recent_results[part.part_index] = value.message.clone()
	} else if part.part_index == 0 {
		if message := failure {
			cx.emit(HostEffect{ kind: 'log.debug', message: 'failed to load recent commit messages: ${message}' })
		}
	}
	p.ops.requests[part.parent_id] = request
	p.continue_generation_after_inputs(part.parent_id, mut cx)
}

pub fn (mut p GitPanel) complete_generation_authentication(request_id u64, failure ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'generation_auth' { return }
	p.ops.requests.delete(request_id)
	if message := failure { cx.emit(HostEffect{ kind: 'log.error', message: message.clone() }) }
	old := operation_snapshot(&p, part.parent_id) or { return }
	mut request := old.clone()
	request.waiting = request.waiting.filter(it != request_id)
	p.ops.requests[part.parent_id] = request
	p.continue_generation_after_inputs(part.parent_id, mut cx)
}

fn (mut p GitPanel) continue_generation_after_inputs(request_id u64, mut cx PanelContext) {
	old := operation_snapshot(&p, request_id) or { return }
	if old.phase != 'collect' || !old.stage || old.waiting.len > 0 { return }
	mut request := old.clone()
	request.phase = 'rules'
	for index in 0 .. recent_commit_count {
		if message := request.recent_results[index] { request.recent_messages << message.clone() }
	}
	p.ops.requests[request_id] = request.clone()
	if request.ai.include_project_rules {
		if id := GitPanel.load_project_rules(&p.project, request.detail.clone(), p.ops.rules.clone(), mut cx) {
			p.ops.requests[id] = OperationContinuation{ kind: 'generation_rules', parent_id: request_id }
			return
		}
	}
	p.dispatch_generation_stream(request_id, mut cx)
}

pub fn (mut p GitPanel) complete_generation_rules(request_id u64, content ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'generation_rules' { return }
	p.ops.requests.delete(request_id)
	old := operation_snapshot(&p, part.parent_id) or { return }
	mut request := old.clone()
	if value := content {
		trimmed := value.trim_space()
		if trimmed.len > 0 { request.rules_content = trimmed }
	}
	p.ops.requests[part.parent_id] = request
	p.dispatch_generation_stream(part.parent_id, mut cx)
}

fn (mut p GitPanel) dispatch_generation_stream(request_id u64, mut cx PanelContext) {
	old := operation_snapshot(&p, request_id) or { return }
	if old.phase != 'rules' || p.generate_commit_message_task != ?u64(request_id) { return }
	mut request := old.clone()
	lines := p.commit_editor.text.split_into_lines()
	request.subject = if lines.len > 0 { lines[0].clone() } else { '' }
	request.phase = 'stream'
	base_prompt := if request.ai.prompt.len > 0 {
		request.ai.prompt.clone()
	} else {
		default_commit_message_prompt
	}
	mut user_rules := ?string(none)
	if request.ai.include_project_rules {
		if value := request.ai.user_agents_md { user_rules = value.clone() }
	}
	content := GitPanel.build_commit_message_prompt(base_prompt, user_rules, request.rules_content, request.ai.instructions, request.recent_messages.clone(), request.subject.clone(), request.diff.clone())
	mut metadata := {
		'model':             request.ai.model.clone()
		'provider':          request.ai.provider.clone()
		'intent':            'generate_git_commit_message'
		'role':              'user'
		'cache':             'false'
		'thinking_allowed':  'false'
		'tools':             '[]'
		'stop':              '[]'
		'thread_id':         'none'
		'prompt_cache_key':  'none'
		'prompt_id':         'none'
		'tool_choice':       'none'
		'thinking_effort':   'none'
		'speed':             'none'
		'compact_at_tokens': 'none'
		'max_output_tokens': 'none'
	}
	if temperature := request.ai.temperature { metadata['temperature'] = temperature.str() }
	p.ops.requests[request_id] = request
	p.queue_operation(OperationContinuation{ kind: 'generation_stream', parent_id: request_id }, HostEffect{ kind: 'language_model.stream_completion_text', message: content, metadata: metadata }, mut cx)
}

pub fn (mut p GitPanel) complete_generation_stream_start(request_id u64, failure ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'generation_stream' { return }
	if message := failure {
		p.show_commit_message_error(message.clone(), mut cx)
		p.finish_generation(part.parent_id, mut cx)
		return
	}
	old := operation_snapshot(&p, part.parent_id) or { return }
	if p.generate_commit_message_task != ?u64(part.parent_id) || old.stream_started { return }
	mut request := old.clone()
	request.stream_started = true
	if request.subject.trim_space().len > 0 { p.commit_editor.text += '\n' }
	p.ops.requests[part.parent_id] = request
	cx.notify()
}

pub fn (mut p GitPanel) receive_generation_chunk(request_id u64, text string, failure ?string, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind != 'generation_stream' { return }
	parent := operation_snapshot(&p, part.parent_id) or { return }
	if p.generate_commit_message_task != ?u64(part.parent_id) || !parent.stream_started { return }
	if message := failure {
		p.show_commit_message_error(message.clone(), mut cx)
		p.finish_generation(part.parent_id, mut cx)
		return
	}
	p.commit_editor.text += text
	cx.notify()
}

pub fn (mut p GitPanel) complete_generation_stream(request_id u64, mut cx PanelContext) {
	part := operation_snapshot(&p, request_id) or { return }
	if part.kind == 'generation_stream' { p.finish_generation(part.parent_id, mut cx) }
}

fn (mut p GitPanel) finish_generation(request_id u64, mut cx PanelContext) {
	mut children := []u64{}
	for id, request in p.ops.requests {
		if id == request_id || request.parent_id == request_id { children << id }
	}
	for id in children {
		p.ops.requests.delete(id)
		cx.cancel_task(id)
	}
	if p.generate_commit_message_task == ?u64(request_id) { p.generate_commit_message_task = none }
	cx.notify()
}

pub fn (mut p GitPanel) cancel_generated_commit_message(request_id u64, mut cx PanelContext) {
	p.finish_generation(request_id, mut cx)
}
