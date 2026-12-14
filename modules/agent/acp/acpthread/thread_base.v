// SPDX-License-Identifier: GPL-3.0-or-later
// acp_thread.rs:4127-4534 and6322-6421.
module acpthread

pub fn new_acp_thread(parent ?string, title ?string, work_dirs ?[]string, connection AgentConnection,
	project Project, action_log ActionLog, session_id string, capabilities AcpPromptCapabilities, mut cx App) AcpThread {
	transport := connection.transport
	return AcpThread{
		parent_session_id:           parent
		session_info:                AgentSessionInfo{ session_id: session_id, title: title, work_dirs: work_dirs }
		connection:                  connection
		project:                     project
		action_log:                  action_log
		submissions:                 SessionSubmissions{ transport: transport }
		prompt_capabilities:         capabilities
		observe_prompt_capabilities: cx.queue_task('watch.prompt_capabilities.recv')
		idle_sleep_subscriptions:    [cx.queue_task('observe.SettingsStore'),
			cx.queue_task('subscribe.AcpThreadEvent')]
	}
}

// Body of the watch receiver installed by new; the GPUI adapter calls it.
pub fn (mut t AcpThread) receive_prompt_capabilities(caps AcpPromptCapabilities, mut cx App) {
	t.prompt_capabilities = caps
	cx.emit(AcpThreadEvent{ kind: .prompt_capabilities_updated })
}

// Body of new's subscribe_self closure, called by the event-dispatch adapter.
pub fn (mut t AcpThread) observe_thread_event(event &AcpThreadEvent, mut cx App) {
	if event.kind in [.status_changed, .entries_removed, .tool_authorization_requested,
		.tool_authorization_received, .elicitation_requested, .elicitation_responded] {
		if !t.uses_reported_activity() { t.sync_local_action_state(mut cx) }
		t.update_idle_sleep_prevention(mut cx)
	}
}

// Marks an ACP subagent whose work its parent owns. Zed cannot submit prompts
// to it, and its foreground state is unconfirmed until the agent reports one.
// Source rationale (acp_thread.rs:4248-4250):
// Marks an ACP subagent session, whose work its parent agent owns. Zed cannot
// submit prompts to it, and its foreground state is unconfirmed until the agent
// reports one.
pub fn (mut t AcpThread) agent_owned() {
	t.submissions = SessionSubmissions{ transport: .agent_owned }
	t.activity.mark_unconfirmed()
	t.subagent_association = SubagentAssociation{}
}

// A subagent whose parent runs in Zed still accepts prompts submitted by Zed.
// Source rationale (acp_thread.rs:4258-4259):
// Marks a subagent session whose parent runs in Zed, such as a native subagent. Unlike
// `agent_owned`, Zed still submits its prompts.
pub fn (mut t AcpThread) set_subagent_association(association SubagentAssociation) {
	t.subagent_association = association
}

pub fn (t &AcpThread) subagent_association() ?SubagentAssociation {
	if a := t.subagent_association { return a.clone() }
	return none
}

pub fn (mut t AcpThread) update_subagent_association(update &AcpSubagentUpdate, mut cx App) ! {
	mut association := t.subagent_association or { return error('Session is not an ACP subagent') }
	if update.can_cancel.state != .undefined {
		association.can_cancel = update.can_cancel.state == .value && update.can_cancel.value
	}
	association.title = apply_string_patch(association.title, &update.title)
	association.description = apply_string_patch(association.description, &update.description)
	apply_paths_patch(mut association.work_dirs, &update.work_dirs)
	t.subagent_association = association
	cx.emit(AcpThreadEvent{ kind: .subagent_association_updated })
	cx.notify()
}

// Discards child state and cancel grants after a failed resume. Titles and
// transcripts stay.
pub fn (mut t AcpThread) invalidate_replayed_subagent_state(mut cx App) {
	for id in t.subagent_order {
		mut child := t.subagents[id] or { continue }
		if mut association := child.subagent_association {
			association.can_cancel = false
			child.subagent_association = association
			cx.notify()
		}
		child.clear_session_state(mut cx) or { cx.log_error(err.msg()) }
		child.invalidate_replayed_subagent_state(mut cx)
	}
}

pub fn (t &AcpThread) parent_session_id() ?string {
	if id := t.parent_session_id { return id.clone() }
	return none
}

pub fn (t &AcpThread) prompt_capabilities() AcpPromptCapabilities {
	return t.prompt_capabilities.clone()
}

pub fn (t &AcpThread) available_commands() []AcpAvailableCommand {
	return t.available_commands.clone()
}

pub fn (mut t AcpThread) update_available_commands(commands []AcpAvailableCommand, mut cx App) {
	t.available_commands = commands.clone()
	cx.emit(AcpThreadEvent{ kind: .available_commands_updated, commands: commands })
}

pub fn (t &AcpThread) is_draft_thread() bool { return t.entries.len == 0 }

pub fn (t &AcpThread) draft_prompt() ?[]AcpContentBlock {
	if p := t.draft_prompt { return p.clone() }
	return none
}

pub fn (t &AcpThread) draft_prompt_revision() int { return t.draft_prompt_revision }

pub fn (mut t AcpThread) set_draft_prompt(prompt ?[]AcpContentBlock, mut cx App) {
	cx.emit(AcpThreadEvent{ kind: .prompt_updated })
	t.draft_prompt = prompt
	t.draft_prompt_revision++
}

pub fn (t &AcpThread) ui_scroll_position() ?ListOffset { return t.ui_scroll_position }

pub fn (mut t AcpThread) set_ui_scroll_position(position ?ListOffset) {
	t.ui_scroll_position = position
}

pub fn (t &AcpThread) connection() &AgentConnection { return &t.connection }

pub fn (t &AcpThread) action_log() &ActionLog { return &t.action_log }

pub fn (t &AcpThread) project() &Project { return &t.project }

pub fn (t &AcpThread) title() ?string {
	if title := t.session_info.title { return title.clone() }
	if title := t.provisional_title { return title.clone() }
	return none
}

pub fn (t &AcpThread) has_provisional_title() bool { return t.provisional_title != none }

pub fn (t &AcpThread) entries() &[]AgentThreadEntry { return &t.entries }

pub fn (t &AcpThread) notices() &[]NoticeEntry { return &t.notices }

pub fn (mut t AcpThread) push_notice(notice AcpNotice, mut cx App) {
	id := t.next_notice_id
	t.next_notice_id++
	t.notices << NoticeEntry{ id: id, notice: notice }
	cx.emit(AcpThreadEvent{ kind: .notices_updated })
	cx.notify()
}

pub fn (mut t AcpThread) dismiss_notice(id int, mut cx App) {
	old := t.notices.len
	t.notices = t.notices.filter(it.id != id)
	if t.notices.len != old {
		cx.emit(AcpThreadEvent{ kind: .notices_updated })
		cx.notify()
	}
}

// Accepted form elicitations stop rendering; their tool call is the user's
// answer's scroll target. A URL acceptance only consents to opening a link.
// Source rationale (acp_thread.rs:4397-4398):
// Form elicitations stop rendering after accept, so the associated tool
// call is the scroll target for the user's answer.
pub fn (t &AcpThread) is_user_authored_scroll_target(entry &AgentThreadEntry) bool {
	return entry.kind == .user_message || (entry.kind == .tool_call && t.tool_call_has_accepted_user_answer(entry.tool_call.id))
}

// Source rationale (acp_thread.rs:4410-4411):
// Accepting a URL elicitation only consents to opening a link,
// so it isn't an answer.
fn (t &AcpThread) tool_call_has_accepted_user_answer(id string) bool {
	for elicitation in t.elicitations.entries {
		if elicitation.status == .accepted && elicitation.request.mode == .form && elicitation.request.scope == .session && elicitation.request.tool_call_id == ?string(id) {
			return true
		}
	}
	return false
}

pub fn (t &AcpThread) is_compacting() bool {
	for entry in t.entries {
		if entry.kind == .context_compaction && entry.compaction.is_in_progress() { return true }
	}
	return false
}

pub fn (t &AcpThread) invalidate_mermaid_caches(mut cx App) {
	for entry in t.entries {
		if entry.kind != .assistant_message { continue }
		for chunk in entry.assistant.chunks {
			for mut markdown in chunk.block.markdowns() {
				markdown.invalidate_mermaid_cache(mut cx)
			}
		}
	}
}

pub fn (t &AcpThread) session_id() string { return t.session_info.session_id.clone() }

pub fn (t &AcpThread) session_info() &AgentSessionInfo { return &t.session_info }

pub fn (t &AcpThread) supports_truncate(_cx &App) bool { return t.connection.supports_truncate }

// Gates editing user messages and rewinding the thread to them.
pub fn (t &AcpThread) can_rewind_to(id ?string, cx &App) bool {
	return id != none && t.parent_session_id == none && t.supports_truncate(cx)
}

pub fn (t &AcpThread) work_dirs() ?[]string {
	if paths := t.session_info.work_dirs { return paths.clone() }
	return none
}

pub fn (mut t AcpThread) set_work_dirs(paths []string, mut cx App) {
	t.session_info.work_dirs = paths.clone()
	cx.emit(AcpThreadEvent{ kind: .working_directories_updated })
	for id in t.subagent_order {
		mut child := t.subagents[id] or { continue }
		child.inherit_subagent_work_dirs(paths.clone(), mut cx)
	}
}

// Inherit each unreported working-directory field from the parent's paths.
// Source rationale (acp_thread.rs:4481-4482):
// Updates an ACP subagent's working directories from what its parent reported,
// inheriting each unreported field from the parent's working directories.
pub fn (mut t AcpThread) inherit_subagent_work_dirs(parent ?[]string, mut cx App) {
	if t.submissions.transport != .agent_owned { return }
	association := t.subagent_association or { return }
	paths := association.work_dirs or { parent or { return } }
	// PathList equality ignores order, but the first path is the cwd.
	if current := t.session_info.work_dirs {
		if current == paths { return }
	}
	t.set_work_dirs(paths.clone(), mut cx)
}

pub fn (t &AcpThread) status() ThreadStatus {
	return match t.foreground_activity() {
		.unconfirmed, .unknown { .unconfirmed }
		.idle { .idle }
		.running, .requires_action { .generating }
	}
}

// Whether the agent reports foreground state instead of Zed deriving it.
// Source rationale (acp_thread.rs:4523-4524):
// Whether the agent reports this session's foreground state, rather than Zed
// deriving it from its own prompt turns.
pub fn (t &AcpThread) uses_reported_activity() bool {
	return t.submissions.transport != .completion
}

pub fn (t &AcpThread) foreground_state() ?AcpStateUpdate {
	if state := t.activity.state_value { return state.clone() }
	return none
}

// None means the agent has not reported background work, not that none exists.
// Source rationale (acp_thread.rs:4536-4537):
// The work the agent reported as running independently of foreground work in its latest
// state snapshot. `none` means the agent hasn't reported it, not that nothing is running.
pub fn (t &AcpThread) background_work() ?[]AcpBackgroundWork {
	state := t.activity.state_value or { return none }
	if background := state.background { return background.clone() }
	return none
}

pub fn (mut t AcpThread) update_session_info(update &AgentSessionInfoUpdate, mut cx App) {
	previous := optional_string_clone(t.session_info.title)
	had_provisional := update.title.state != .undefined && t.provisional_title != none
	if update.title.state != .undefined { t.provisional_title = none }
	old_info := t.session_info.clone()
	t.session_info.title = apply_string_patch(t.session_info.title, &update.title)
	t.session_info.updated_at = apply_string_patch(t.session_info.updated_at, &update.updated_at)
	MetadataUpdate{ version: update.version, patch: update.meta }.apply(mut t.session_info.meta)
	if t.session_info.title != previous || had_provisional {
		cx.emit(AcpThreadEvent{ kind: .title_updated })
	}
	if t.session_info != old_info || had_provisional { cx.notify() }
}

pub fn (mut t AcpThread) can_set_title(_cx &App) bool { return t.connection.supports_set_title }

pub fn (mut t AcpThread) set_title(title string, mut cx App) Task {
	had_provisional := t.provisional_title != none
	t.provisional_title = none
	if t.session_info.title != ?string(title) {
		t.session_info.title = title.clone()
		cx.emit(AcpThreadEvent{ kind: .title_updated })
		if t.connection.supports_set_title {
			return t.connection.request('session.set_title:${title}', mut cx) or { failed_task(err.msg()) }
		}
	} else if had_provisional {
		cx.emit(AcpThreadEvent{ kind: .title_updated })
	}
	return ready_task()
}

// Sets a preview title without propagating to the agent. It can be the first
// 20 characters of a user message, displayed until set_title supplies a title.
// Source rationale (acp_thread.rs:6350-6354):
// Sets a provisional display title without propagating back to the
// underlying agent connection. This is used for quick preview titles
// (e.g. first 20 chars of the user message) that should be shown
// immediately but replaced once the LLM generates a proper title via
// `set_title`.
pub fn (mut t AcpThread) set_provisional_title(title string, mut cx App) {
	t.provisional_title = title
	cx.emit(AcpThreadEvent{ kind: .title_updated })
}

// Takes ownership of a child. Duplicate IDs retain the existing thread. Do not
// register this session or ancestors: the registry holds its children strongly.
// Source rationale (acp_thread.rs:6360-6362):
// Takes ownership of a child session. A session ID that is already registered
// keeps its existing thread. Callers must not register this session or one of its
// ancestors, since the registry holds children strongly.
pub fn (mut t AcpThread) register_subagent(child &AcpThread, mut cx App) {
	id := child.session_id()
	if id in t.subagents { return }
	t.subagent_order << id.clone()
	t.subagents[id.clone()] = child
	cx.emit(AcpThreadEvent{ kind: .subagent_spawned, id: id })
}

pub fn (t &AcpThread) subagent(id string) ?&AcpThread { return t.subagents[id] or { return none } }

pub fn (t &AcpThread) subagents() []&AcpThread {
	mut result := []&AcpThread{}
	for id in t.subagent_order { if child := t.subagents[id] { result << child } }
	return result
}

pub fn (mut t AcpThread) update_token_usage(usage ?TokenUsage, mut cx App) {
	if usage == none {
		t.cost = none
		t.usage_meta = none
	}
	output := if u := usage {
		OutputTokensUpdate{ kind: .legacy_add, activity_generation: t.activity.generation(), output_tokens: u.output_tokens }
	} else {
		OutputTokensUpdate{}
	}
	t.token_usage = usage
	cx.emit(AcpThreadEvent{ kind: .token_usage_updated, output_tokens: output })
}

pub fn (mut t AcpThread) update_usage(update &AcpUsageUpdate, mut cx App) {
	MetadataUpdate{ version: .v2, patch: update.meta }.apply(mut t.usage_meta)
	mut usage := t.token_usage or { TokenUsage{} }
	usage.max_tokens = update.size
	usage.used_tokens = update.used
	t.token_usage = usage
	match update.cost.state {
		.undefined {}
		.null { t.cost = none }
		.value {
			t.cost = SessionCost{ amount: update.cost.value.amount, currency: update.cost.value.currency.clone(), meta: metadata_clone(update.cost.value.meta) }
		}
	}
	cx.emit(AcpThreadEvent{ kind: .token_usage_updated, output_tokens: OutputTokensUpdate{} })
}

pub fn (mut t AcpThread) update_retry_status(status RetryStatus, mut cx App) {
	cx.emit(AcpThreadEvent{ kind: .retry, retry_status: status })
}

fn apply_string_patch(slot ?string, patch &Patch[string]) ?string {
	match patch.state {
		.undefined { return optional_string_clone(slot) }
		.null { return none }
		.value { return patch.value.clone() }
	}
}

fn apply_paths_patch(mut slot ?[]string, patch &Patch[[]string]) {
	match patch.state {
		.undefined {}
		.null { slot = none }
		.value { slot = patch.value.clone() }
	}
}
