// SPDX-License-Identifier: GPL-3.0-or-later
module tasksui

import sync.arc
import modules.tasks.tasktemplate as task
import modules.tasks.taskmodal as modal

pub struct WorkspaceObserver {}
pub fn (observer WorkspaceObserver) on_workspace(workspace_id u64, mut host Host) {
	host.register_workspace_actions(workspace_id, SpawnHandler{}, RerunHandler{})
}
pub fn init(mut host Host) { host.observe_workspaces(WorkspaceObserver{}) }
pub struct SpawnHandler {}
pub fn (_ SpawnHandler) invoke(workspace &modal.NativeHandle, action &modal.Spawn, mut host Host) { spawn_task_or_modal(workspace, action, mut host) }
pub struct RerunHandler {}
pub fn (_ RerunHandler) invoke(workspace &modal.NativeHandle, action &modal.Rerun, mut host Host) {
	if mut previous := host.last_scheduled(workspace.id, action.task_id) {
		if action.reevaluate_context {
			original := previous.task.value.original_task.clone()
			contexts := task_contexts(workspace, mut host)
			host.spawn_workspace_job(RerunTask{workspace: host.workspace_handle(workspace.id), source: previous.source, original: original, action: action.clone(), contexts: [contexts]}, false)
		} else {
			apply_rerun_overrides(action, mut previous.task)
			host.schedule_resolved(workspace, previous, false)
		}
	} else { spawn_task_or_modal(workspace, &modal.Spawn{kind: .via_modal}, mut host) }
}
pub fn apply_rerun_overrides(action &modal.Rerun, mut resolved modal.ResolvedTask) {
	allow := action.allow_concurrent_runs or { resolved.value.resolved.allow_concurrent_runs }
	terminal := action.use_new_terminal or { resolved.value.resolved.use_new_terminal }
	// These are scalar writes under the exclusive wrapper borrow. Rebuilding the
	// immutable sibling aggregate can double-drop its reused owned fields in V.
	unsafe { resolved.value.resolved.allow_concurrent_runs = allow; resolved.value.resolved.use_new_terminal = terminal }
}
pub fn spawn_task_or_modal(workspace &modal.NativeHandle, action &modal.Spawn, mut host Host) {
	if host.has_debugger_provider(workspace.id) { host.debugger_spawn(workspace, action); return }
	mut overrides := ?modal.TaskOverrides(none)
	if target := action.reveal_target { overrides = modal.TaskOverrides{reveal_target: target} }
	match action.kind {
		.by_name { host.spawn_workspace_job(spawn_tasks_filtered(NamedFilter{kind: .name, value: action.value.clone()}, overrides, host.workspace_handle(workspace.id)), true) }
		.by_tag { host.spawn_workspace_job(spawn_tasks_filtered(NamedFilter{kind: .tag, value: action.value.clone()}, overrides, host.workspace_handle(workspace.id)), true) }
		.via_modal { host.spawn_workspace_job(toggle_modal(workspace, action.reveal_target, mut host), false) }
	}
}

pub struct RerunTask implements Drop, WorkspaceWork {
pub mut:
	workspace arc.Weak[modal.NativeHandle]
	source modal.SourceKind
	original task.TaskTemplate
	action modal.Rerun
mut:
	contexts []ContextsTask
	done bool
	dropped bool
}
pub fn (mut work RerunTask) poll(mut host Host) !bool {
	if work.done { return true }
	if !work.contexts[0].poll(mut host) { return false }
	contexts := work.contexts[0].take_result() or { panic('completed context task has no result') }
	if mut workspace := work.workspace.upgrade() {
		if host.can_schedule_tasks(workspace.get().id) {
			fallback := modal.TaskContext{}
			choice := host.context_for_task(contexts.get(), &work.source, &work.original)
			context := contexts.get().context(choice, &fallback)
			if mut resolved := host.resolve_task(&work.source, &work.original, context) {
				apply_rerun_overrides(&work.action, mut resolved)
				host.schedule_resolved(workspace.get(), modal.Candidate{source: work.source.clone(), task: resolved}, false)
			}
		}
		workspace.drop()
	}
	work.done = true; work.drop(); return true
}
@[markused]
pub fn (mut work RerunTask) drop() {
	if work.dropped { return }; work.dropped = true
	for work.contexts.len > 0 { value := work.contexts.pop(); drop_owned(value) }
	work.workspace.drop(); drop_owned(work.source); drop_owned(work.original); drop_owned(work.action)
	unsafe { work.contexts.free() }
}

pub struct ToggleTask implements Drop, WorkspaceWork {
pub mut:
	workspace arc.Weak[modal.NativeHandle]
mut:
	store []arc.Arc[modal.NativeHandle]
	contexts []ContextsTask
	reveal ?task.RevealTarget
	done bool
	dropped bool
}
// Native Workspace.toggle_modal owns this one-shot constructor, including when
// it closes an existing modal without invoking the constructor.
pub struct ModalFactory implements Drop {
pub mut:
	store arc.Arc[modal.NativeHandle]
	contexts arc.Arc[modal.TaskContexts]
	workspace arc.Weak[modal.NativeHandle]
pub:
	overrides ?modal.TaskOverrides
mut:
	dropped bool
}
pub fn (mut factory ModalFactory) build(mut host modal.Host) modal.TasksModal {
	assert !factory.dropped
	defer { factory.drop() }
	return modal.new_modal(factory.store.clone(), factory.contexts.clone(), factory.overrides, true, factory.workspace.clone(), mut host)
}
@[markused]
pub fn (mut factory ModalFactory) drop() {
	if factory.dropped { return }; factory.dropped = true
	factory.store.drop(); factory.contexts.drop(); factory.workspace.drop()
}
pub fn toggle_modal(workspace &modal.NativeHandle, reveal ?task.RevealTarget, mut host Host) ToggleTask {
	store := host.task_store(workspace.id)
	mut weak := host.workspace_handle(workspace.id)
	if host.is_via_collab(workspace.id) { weak.drop(); return ToggleTask{workspace: weak, done: true} }
	contexts := task_contexts(workspace, mut host)
	return ToggleTask{workspace: weak, store: [store], contexts: [contexts], reveal: reveal}
}
pub fn (mut work ToggleTask) poll(mut host Host) !bool {
	if work.done { return true }
	if !work.contexts[0].poll(mut host) { return false }
	contexts := work.contexts[0].take_result() or { panic('completed context task has no result') }
	if mut workspace := work.workspace.upgrade() {
		mut overrides := ?modal.TaskOverrides(none)
		if target := work.reveal { overrides = modal.TaskOverrides{reveal_target: target} }
		host.toggle_tasks_modal(workspace.get(), ModalFactory{store: work.store[0].clone(), contexts: contexts, overrides: overrides, workspace: work.workspace.clone()})
		workspace.drop()
	}
	work.done = true; work.drop(); return true
}
@[markused]
pub fn (mut work ToggleTask) drop() {
	if work.dropped { return }; work.dropped = true
	modal.release_handles(mut work.store)
	for work.contexts.len > 0 { value := work.contexts.pop(); drop_owned(value) }
	work.workspace.drop()
	unsafe { work.store.free(); work.contexts.free() }
}

pub enum FilterPhase { start contexts list schedule complete }
pub struct FilterTask implements Drop, WorkspaceWork {
pub mut:
	workspace arc.Weak[modal.NativeHandle]
	phase FilterPhase
mut:
	predicates []TaskPredicate
	overrides ?modal.TaskOverrides
	context_tasks []ContextsTask
	contexts []arc.Arc[modal.TaskContexts]
	waits []arc.Arc[modal.NativeHandle]
	tasks []modal.TemplateCandidate
	kept []modal.TemplateCandidate
	dropped bool
}
pub fn spawn_tasks_filtered(predicate TaskPredicate, overrides ?modal.TaskOverrides, workspace arc.Weak[modal.NativeHandle]) FilterTask {
	return FilterTask{workspace: workspace, predicates: [predicate], overrides: overrides}
}
pub fn (mut work FilterTask) poll(mut host Host) !bool {
	if work.phase == .complete { return true }
	if work.phase == .start {
		mut workspace := work.workspace.upgrade() or { work.drop(); return error('workspace was released') }
		work.context_tasks << task_contexts(workspace.get(), mut host)
		workspace.drop(); work.phase = .contexts; return false
	}
	if work.phase == .contexts {
		if !work.context_tasks[0].poll(mut host) { return false }
		contexts := work.context_tasks[0].take_result() or { panic('completed context task has no result') }
		work.contexts << contexts
		mut workspace := work.workspace.upgrade() or { work.drop(); return error('workspace was released') }
		if host.has_task_inventory(workspace.get().id) {
			mut buffers := []arc.Arc[modal.NativeHandle]{}
			mut languages := []arc.Arc[modal.NativeHandle]{}
			if location := host.context_location(work.contexts[0].get()) {
				if language := host.language_at(location.buffer.get().id, location.start.get()) { languages << language }
				buffers << location.buffer.clone()
			}
			worktree := host.context_worktree(work.contexts[0].get())
			work.waits << host.begin_list_tasks(workspace.get(), buffers, languages, worktree)
			work.phase = .list
		} else { work.phase = .schedule }
		workspace.drop(); return false
	}
	if work.phase == .list {
		result := host.poll_list_tasks(work.waits[0].get().id)
		if !result.ready { return false }
		modal.release_handles(mut work.waits)
		work.tasks = result.tasks
		work.phase = .schedule
	}
	if work.phase == .schedule {
		mut workspace := work.workspace.upgrade() or { work.drop(); return error('workspace was released') }
		fallback := modal.TaskContext{}
		work.tasks.reverse_in_place()
		for work.tasks.len > 0 {
			mut candidate := work.tasks.pop()
			if work.predicates[0].test(&candidate.source, &candidate.template) {
				if overrides := work.overrides { if target := overrides.reveal_target { unsafe { candidate.template.reveal_target = target } } }
				choice := host.context_for_task(work.contexts[0].get(), &candidate.source, &candidate.template)
				context := work.contexts[0].get().context(choice, &fallback)
				host.schedule_template(workspace.get(), candidate.source.clone(), &candidate.template, context, false)
				work.kept << candidate
			}
		}
		if work.kept.len == 0 {
			mut reveal := ?task.RevealTarget(none)
			if overrides := work.overrides { reveal = overrides.reveal_target }
			spawn_task_or_modal(workspace.get(), &modal.Spawn{kind: .via_modal, reveal_target: reveal}, mut host)
		}
		workspace.drop()
		work.phase = .complete; work.drop(); return true
	}
	return false
}
@[markused]
pub fn (mut work FilterTask) drop() {
	if work.dropped { return }; work.dropped = true
	for work.predicates.len > 0 { value := work.predicates.pop(); drop_owned(value) }
	for work.context_tasks.len > 0 { value := work.context_tasks.pop(); drop_owned(value) }
	for work.contexts.len > 0 { value := work.contexts.pop(); drop_owned(value) }
	for work.tasks.len > 0 { value := work.tasks.pop(); drop_owned(value) }
	for work.kept.len > 0 { value := work.kept.pop(); drop_owned(value) }
	modal.release_handles(mut work.waits); work.workspace.drop()
	unsafe { work.predicates.free(); work.context_tasks.free(); work.contexts.free(); work.tasks.free(); work.kept.free(); work.waits.free() }
}
