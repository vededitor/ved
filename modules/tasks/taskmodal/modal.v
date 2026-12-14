// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/tasks_ui/src/modal.rs.
module taskmodal

import sync.arc
import modules.tasks.tasktemplate as task

/// A modal used to spawn new tasks.
pub struct TasksModalDelegate implements Drop {
pub mut:
	task_store arc.Arc[NativeHandle]
	candidates []Candidate
	candidates_loaded bool
	task_overrides ?TaskOverrides
	last_used_candidate_index ?int
	divider_index ?int
	matches []StringMatch
	selected int
	workspace arc.Weak[NativeHandle]
	prompt arc.Arc[string]
	task_contexts arc.Arc[TaskContexts]
	placeholder arc.Arc[string]
mut:
	dropped bool
}
pub fn new_delegate(store arc.Arc[NativeHandle], contexts arc.Arc[TaskContexts], overrides ?TaskOverrides, workspace arc.Weak[NativeHandle]) TasksModalDelegate {
	mut central := false
	if value := overrides { central = value.reveal_target == ?task.RevealTarget(.center) }
	return TasksModalDelegate{task_store: store, task_contexts: contexts, task_overrides: overrides, workspace: workspace, prompt: arc.new(''.to_owned()), placeholder: arc.new(if central { 'Find a task, or run a command in the central pane'.to_owned() } else { 'Find a task, or run a command'.to_owned() })}
}
pub fn (delegate &TasksModalDelegate) spawn_oneshot(mut host Host) ?Candidate {
	if rust_whitespace_only(delegate.prompt.get()) { return none }
	fallback := TaskContext{}
	choice := host.active_context(delegate.task_contexts.get())
	context := delegate.task_contexts.get().context(choice, &fallback)
	source := SourceKind{kind: .user_input}
	mut reveal := task.RevealTarget.dock
	if overrides := delegate.task_overrides { if target := overrides.reveal_target { reveal = target } }
	template := task.TaskTemplate{label: delegate.prompt.get().clone(), command: delegate.prompt.get().clone(), reveal_target: reveal}
	resolved := host.resolve_task(&source, &template, context)?
	return Candidate{source: source, task: resolved}
}
pub fn (mut delegate TasksModalDelegate) delete_previously_used(index int, mut host Host) {
	if !delegate.candidates_loaded || index < 0 || index >= delegate.candidates.len { return }
	resolved := delegate.candidates[index].task.clone()
	// Remove the known candidate directly: requerying inventory is costly and
	// would usually return the same list minus this one entry.
	delegate.candidates.delete(index)
	if host.has_inventory(delegate.task_store.get().id) { host.delete_history(delegate.task_store.get().id, &resolved.value.id) }
}
pub fn name() string { return 'tasks modal' }
pub fn (delegate &TasksModalDelegate) match_count() int { return delegate.matches.len }
pub fn (delegate &TasksModalDelegate) selected_index() int { return delegate.selected }
pub fn (mut delegate TasksModalDelegate) set_selected_index(index int) { delegate.selected = index }
pub fn (delegate &TasksModalDelegate) placeholder_text() arc.Arc[string] { return delegate.placeholder.clone() }
pub fn (mut delegate TasksModalDelegate) confirm(omit_history bool, mut host Host) {
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len { return }
	index := delegate.matches[delegate.selected].candidate_id
	if !delegate.candidates_loaded { return }
	assert index >= 0 && index < delegate.candidates.len
	mut candidate := delegate.candidates[index].clone()
	if overrides := delegate.task_overrides { if target := overrides.reveal_target { candidate.task.set_reveal_target(target) } }
	if mut workspace := delegate.workspace.upgrade() { host.schedule_resolved(workspace.get(), candidate, omit_history); workspace.drop() }
	host.emit_dismiss()
}
pub fn (mut delegate TasksModalDelegate) dismissed(mut host Host) { host.emit_dismiss() }
pub fn (delegate &TasksModalDelegate) confirm_completion(_ string) ?string {
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len { return none }
	index := delegate.matches[delegate.selected].candidate_id
	if !delegate.candidates_loaded || index < 0 || index >= delegate.candidates.len { return none }
	return delegate.candidates[index].task.value.resolved.command_label.clone()
}
pub fn (mut delegate TasksModalDelegate) confirm_input(omit_history bool, mut host Host) {
	mut candidate := delegate.spawn_oneshot(mut host) or { return }
	if overrides := delegate.task_overrides { if target := overrides.reveal_target { candidate.task.set_reveal_target(target) } }
	if mut workspace := delegate.workspace.upgrade() { host.schedule_resolved(workspace.get(), candidate, omit_history); workspace.drop() }
	host.emit_dismiss()
}
pub fn (delegate &TasksModalDelegate) separators_after_indices() []int {
	if index := delegate.divider_index { return [index] }
	return []int{}
}
pub fn string_match_candidates(candidates &[]Candidate) []StringCandidate {
	mut result := []StringCandidate{cap: candidates.len}
	for index in 0 .. candidates.len { result << StringCandidate{id: index, text: (*candidates)[index].task.display_label().clone()} }
	return result
}
pub fn release_candidates(mut candidates []Candidate) { for candidates.len > 0 { value := candidates.pop(); drop_owned(value) } }
fn release_matches(mut matches []StringMatch) { for matches.len > 0 { value := matches.pop(); drop_owned(value) } }
@[markused]
fn (mut delegate TasksModalDelegate) drop() {
	if delegate.dropped { return }; delegate.dropped = true
	release_candidates(mut delegate.candidates); release_matches(mut delegate.matches)
	delegate.task_store.drop(); delegate.workspace.drop(); delegate.prompt.drop(); delegate.task_contexts.drop(); delegate.placeholder.drop()
	unsafe { delegate.candidates.free(); delegate.matches.free() }
}

pub enum ModalEventKind { dismiss attach }
pub struct ModalHandler implements Drop {
pub:
	kind ModalEventKind
pub mut:
	target arc.Weak[NativeHandle]
}
pub fn (handler &ModalHandler) invoke(debug_config []arc.Arc[NativeHandle], mut host Host) bool {
	owner := handler.target.upgrade() or { return false }
	host.forward_modal_event(ModalForward{owner: owner, kind: handler.kind, debug_config: debug_config})
	return true
}
@[markused]
fn (mut handler ModalHandler) drop() { handler.target.drop() }
pub struct ModalForward {
pub:
	owner arc.Arc[NativeHandle]
	kind ModalEventKind
	debug_config []arc.Arc[NativeHandle]
}
pub struct TasksModal implements Drop {
pub mut:
	picker arc.Arc[NativeHandle]
mut:
	subscriptions []arc.Arc[NativeHandle]
	dropped bool
}
pub fn new_modal(store arc.Arc[NativeHandle], contexts arc.Arc[TaskContexts], overrides ?TaskOverrides, is_modal bool, workspace arc.Weak[NativeHandle], mut host Host) TasksModal {
	picker := host.new_picker(new_delegate(store.clone(), contexts, overrides, workspace.clone()), !is_modal)
	target := host.modal_owner()
	subscriptions := [host.subscribe_modal(picker.clone(), ModalHandler{target: target.clone(), kind: .dismiss}), host.subscribe_modal(picker.clone(), ModalHandler{target: target.clone(), kind: .attach})]
	return TasksModal{picker: picker, subscriptions: subscriptions}
}
pub struct CandidatesCommand implements Drop {
pub:
	owner arc.Arc[NativeHandle]
	last_used_index ?int
	refresh bool
pub mut:
	contexts []arc.Arc[TaskContexts]
	candidates []Candidate
mut:
	dropped bool
}
pub fn (mut command CandidatesCommand) apply(mut delegate TasksModalDelegate, mut host Host) {
	assert !command.dropped
	defer { command.drop() }
	if command.contexts.len > 0 { delegate.task_contexts = command.contexts.pop() }
	delegate.last_used_candidate_index = command.last_used_index
	release_candidates(mut delegate.candidates)
	command.candidates.reverse_in_place()
	for command.candidates.len > 0 { delegate.candidates << command.candidates.pop() }
	delegate.candidates_loaded = true
	if command.refresh { host.refresh_picker(command.owner.get().id) }
}
@[markused]
fn (mut command CandidatesCommand) drop() {
	if command.dropped { return }; command.dropped = true
	for command.contexts.len > 0 { value := command.contexts.pop(); drop_owned(value) }
	release_candidates(mut command.candidates)
	unsafe { command.owner.drop(); command.contexts.free(); command.candidates.free() }
}
pub fn (mut modal TasksModal) tasks_loaded(contexts arc.Arc[TaskContexts], lsp []Candidate, used []Candidate, current []Candidate, add_current_language_tasks bool, mut host Host) {
	last := if used.len == 0 { ?int(none) } else { ?int(used.len - 1) }
	mut candidates := used
	mut lsp_values := lsp; lsp_values.reverse_in_place()
	for lsp_values.len > 0 { candidates << lsp_values.pop() }
	// LSP candidates are always added, even when prefer_lsp is false. The source
	// TODO requests moving this filter and adding a debugger regression.
	mut current_values := current; current_values.reverse_in_place()
	for current_values.len > 0 { value := current_values.pop(); if add_current_language_tasks || value.source.kind != .language { candidates << value } }
	host.apply_candidates(CandidatesCommand{owner: modal.picker.clone(), contexts: [contexts], last_used_index: last, candidates: candidates, refresh: true})
}
pub struct ModalRender {
pub:
	vertical bool = true
	key_context string = 'TasksModal'
	picker arc.Arc[NativeHandle]
}
pub fn (modal &TasksModal) render() ModalRender { return ModalRender{picker: modal.picker.clone()} }
pub fn (modal &TasksModal) focus_handle(mut host Host) arc.Arc[NativeHandle] { return host.picker_focus(modal.picker.get().id) }
@[markused]
fn (mut modal TasksModal) drop() {
	if modal.dropped { return }; modal.dropped = true
	release_handles(mut modal.subscriptions); modal.picker.drop()
	unsafe { modal.subscriptions.free() }
}
