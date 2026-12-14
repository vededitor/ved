// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

pub const stopwatch_threshold_ms = i64(30000)
pub const token_threshold = u64(250)
pub const draft_prompt_persist_debounce_ms = i64(250)
pub const default_thread_title = 'New Agent Thread'

pub struct ViewEvent implements IClone {
pub mut:
	kind       string
	session_id string
	request_id string
	task_id    u64
	payload    map[string]string
}

// Calls into unported host modules remain visible to an integrating host.
pub struct HostEffect implements IClone {
pub mut:
	kind            string
	session_id      string
	request_id      string
	task_id         u64
	payload         map[string]string
	content         []acpthread.AcpContentBlock
	paths           []string
	added_worktrees []string
	selection       ?AgentContextSelection
}

pub struct ViewContext {
pub mut:
	acp                    acpthread.App
	thread_core            ThreadCoreContext
	thread_controls        ThreadControlsContext
	thread_entries         ThreadEntryContext
	thread_runtime         ThreadRuntimeContext
	ui                     UiEnvironment
	events                 []ViewEvent
	effects                []HostEffect
	now_ms                 i64
	notifications          int
	logs                   []string
	next_task_id           u64
	title_overrides        map[string]string
	local_execution_errors map[string]ExternalError
	session_close_tasks    map[string]&SessionCloseTask
}

pub fn (mut cx ViewContext) notify() {
	cx.notifications++
	cx.acp.notify()
}

pub fn (mut cx ViewContext) emit(event ViewEvent) {
	cx.events << event
}

pub fn (mut cx ViewContext) effect(effect HostEffect) {
	cx.effects << effect
}

pub fn (mut cx ViewContext) allocate_task_id() u64 {
	cx.next_task_id++
	return cx.next_task_id
}

pub fn (mut cx ViewContext) log_error(message string) {
	cx.logs << message
}

// The source selection payload is provided by the external editor/completion module.
pub struct AgentContextSelection implements IClone {
pub mut:
	kind      string
	path      string
	text      string
	start_row int
	end_row   int
}
