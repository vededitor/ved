// SPDX-License-Identifier: GPL-3.0-or-later
// Shared value and native-service contracts for the tasks_ui translations.
module taskmodal

import sync.arc
import modules.tasks.tasktemplate as task

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}
pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	release_context []NativeRelease
	dropped bool
}
pub fn native_handle(id u64, release NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{id: id, release_context: [release]})
}
@[markused]
fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }; handle.dropped = true
	for handle.release_context.len > 0 { mut context := handle.release_context.pop(); context.release(handle.id); drop_owned(context) }
	unsafe { handle.release_context.free() }
}
pub fn release_handles(mut values []arc.Arc[NativeHandle]) { for values.len > 0 { value := values.pop(); drop_owned(value) } }
pub fn clone_handles(values &[]arc.Arc[NativeHandle]) []arc.Arc[NativeHandle] {
	mut result := []arc.Arc[NativeHandle]{cap: values.len}
	for index in 0 .. values.len { result << (*values)[index].clone() }
	return result
}

// The lease retains the original native PathBuf bytes, including non-UTF-8 paths.
pub struct Path implements IClone {
pub:
	lease arc.Arc[NativeHandle]
}
pub fn (path &Path) clone() Path { return Path{lease: path.lease.clone()} }

pub struct TaskContext implements IClone {
pub mut:
	cwd []Path
	task_variables map[string]string
	project_env map[string]string
}
pub fn (context &TaskContext) clone() TaskContext {
	mut cwd := []Path{}
	for index in 0 .. context.cwd.len { cwd << context.cwd[index].clone() }
	return TaskContext{cwd: cwd, task_variables: clone_strings(&context.task_variables), project_env: clone_strings(&context.project_env)}
}
fn clone_strings(values &map[string]string) map[string]string {
	mut result := map[string]string{}
	for key, value in values { result[key.clone()] = value.clone() }
	return result
}
pub struct Location implements IClone {
pub:
	buffer arc.Arc[NativeHandle]
	start arc.Arc[NativeHandle]
	end arc.Arc[NativeHandle]
}
pub fn (location &Location) clone() Location { return Location{buffer: location.buffer.clone(), start: location.start.clone(), end: location.end.clone()} }
pub struct ItemContext {
pub:
	worktree_id ?u64
	location []Location
pub mut:
	context TaskContext
}
pub struct WorktreeContext {
pub:
	id u64
pub mut:
	context TaskContext
}
pub struct TaskContexts implements Drop {
pub mut:
	active_item []ItemContext
	active_worktree []WorktreeContext
	other_worktrees []WorktreeContext
	lsp_sources []arc.Arc[NativeHandle]
	latest_selection []arc.Arc[NativeHandle]
mut:
	dropped bool
}
@[markused]
fn (mut contexts TaskContexts) drop() {
	if contexts.dropped { return }; contexts.dropped = true
	for contexts.active_item.len > 0 { value := contexts.active_item.pop(); drop_owned(value) }
	for contexts.active_worktree.len > 0 { value := contexts.active_worktree.pop(); drop_owned(value) }
	for contexts.other_worktrees.len > 0 { value := contexts.other_worktrees.pop(); drop_owned(value) }
	release_handles(mut contexts.lsp_sources); release_handles(mut contexts.latest_selection)
	unsafe { contexts.active_item.free(); contexts.active_worktree.free(); contexts.other_worktrees.free(); contexts.lsp_sources.free(); contexts.latest_selection.free() }
}
pub enum ContextKind { absent active_item active_worktree other_worktree }
pub struct ContextChoice implements Copy {
pub:
	kind ContextKind
	index int
}
pub fn (contexts &'a TaskContexts) context['a](choice ContextChoice, fallback &'a TaskContext) &'a TaskContext {
	return match choice.kind {
		.absent { fallback }
		.active_item { assert contexts.active_item.len > 0; &contexts.active_item[0].context }
		.active_worktree { assert contexts.active_worktree.len > 0; &contexts.active_worktree[0].context }
		.other_worktree { assert choice.index >= 0 && choice.index < contexts.other_worktrees.len; &contexts.other_worktrees[choice.index].context }
	}
}

pub enum SourceType { user_input abs_path worktree lsp language }
pub struct SourceKind implements IClone {
pub:
	kind SourceType
	name string
	native []arc.Arc[NativeHandle]
}
pub fn (source &SourceKind) clone() SourceKind { return SourceKind{kind: source.kind, name: source.name.clone(), native: clone_handles(&source.native)} }
// All task-template and terminal fields are retained by the existing translation.
// Additional native payload retains exact OS paths/other native-only metadata.
pub struct ResolvedTask implements IClone {
pub mut:
	value task.ResolvedTask
	native []arc.Arc[NativeHandle]
}
pub fn (resolved &ResolvedTask) clone() ResolvedTask { return ResolvedTask{value: resolved.value.clone(), native: clone_handles(&resolved.native)} }
pub fn (resolved &ResolvedTask) display_label() &string { return &resolved.value.resolved.label }
pub fn (mut resolved ResolvedTask) set_reveal_target(target task.RevealTarget) {
	// The sibling value adapter exposes immutable fields. This exclusive owned
	// wrapper permits a scalar-only update without rebuilding/freeing its strings.
	unsafe { resolved.value.resolved.reveal_target = target }
}
pub struct Candidate implements IClone {
pub:
	source SourceKind
pub mut:
	task ResolvedTask
}
pub fn (candidate &Candidate) clone() Candidate { return Candidate{source: candidate.source.clone(), task: candidate.task.clone()} }
pub struct TemplateCandidate {
pub:
	source SourceKind
pub mut:
	template task.TaskTemplate
}
/// Task template amendments to do before resolving the context.
pub struct TaskOverrides implements Copy {
pub:
	/// See RevealTarget.
	reveal_target ?task.RevealTarget
}
pub struct Rerun implements IClone {
pub:
	task_id ?string
	allow_concurrent_runs ?bool
	use_new_terminal ?bool
	reevaluate_context bool
}
pub fn (action &Rerun) clone() Rerun {
	mut id := ?string(none)
	if value := action.task_id { id = value.clone() }
	return Rerun{task_id: id, allow_concurrent_runs: action.allow_concurrent_runs, use_new_terminal: action.use_new_terminal, reevaluate_context: action.reevaluate_context}
}
pub enum SpawnKind { by_name by_tag via_modal }
pub struct Spawn implements IClone {
pub:
	kind SpawnKind = .via_modal
	value string
	reveal_target ?task.RevealTarget
}
pub fn (action &Spawn) clone() Spawn { return Spawn{kind: action.kind, value: action.value.clone(), reveal_target: action.reveal_target} }

pub struct StringCandidate {
pub:
	id int
	text string
}
pub struct StringMatch {
pub:
	candidate_id int
	text string
	positions []int
	score f64
}
pub struct LocatedTask {
pub:
	has_location bool
pub mut:
	tasks []ResolvedTask
	stable_index int
}
pub fn located_task(has_location bool, resolved ResolvedTask) LocatedTask { return LocatedTask{has_location: has_location, tasks: [resolved]} }
pub struct LspGroup {
pub:
	source SourceKind
pub mut:
	tasks []LocatedTask
}
pub struct InventoryPoll {
pub:
	ready bool
pub mut:
	used []Candidate
	current []Candidate
}
pub struct LspPoll {
pub:
	ready bool
pub mut:
	groups []LspGroup
}
pub struct FuzzyPoll {
pub:
	ready bool
pub mut:
	matches []StringMatch
}
pub struct LspRequest {
pub:
	prefer_lsp bool
	wait arc.Arc[NativeHandle]
}
pub struct FuzzyOptions implements Copy {
pub:
	smart_case bool = true
	penalize_length bool = true
	limit int = 1000
}
pub struct InventoryStatus implements Copy {
pub:
	available bool
	has_last bool
}
pub struct Modifiers implements Copy {
pub:
	alt bool
	secondary bool
}

// Services are native/sibling leaves. Candidate merging, sorting, confirmation,
// filtering, ownership, and render branching remain in this module.
pub interface Host {
mut:
	active_context(contexts &TaskContexts) ContextChoice
	resolve_task(source &SourceKind, template &task.TaskTemplate, context &TaskContext) ?ResolvedTask
	delete_history(store_id u64, task_id &string)
	has_inventory(store_id u64) bool
	new_picker(delegate TasksModalDelegate, embedded bool) arc.Arc[NativeHandle]
	modal_owner() arc.Weak[NativeHandle]
	subscribe_modal(picker arc.Arc[NativeHandle], handler ModalHandler) arc.Arc[NativeHandle]
	forward_modal_event(command ModalForward)
	picker_focus(picker_id u64) arc.Arc[NativeHandle]
	apply_candidates(command CandidatesCommand) bool
	apply_matches(command MatchesCommand) bool
	refresh_picker(picker_id u64)
	begin_used_current(store arc.Arc[NativeHandle], contexts arc.Arc[TaskContexts]) arc.Arc[NativeHandle]
	poll_used_current(wait_id u64) InventoryPoll
	begin_lsp(workspace &NativeHandle, sources []arc.Arc[NativeHandle], selection []arc.Arc[NativeHandle]) ?LspRequest
	poll_lsp(wait_id u64) LspPoll
	begin_fuzzy(candidates []StringCandidate, query arc.Arc[string], options FuzzyOptions) arc.Arc[NativeHandle]
	poll_fuzzy(wait_id u64) FuzzyPoll
	report_missing_picker()
	schedule_resolved(workspace &NativeHandle, candidate Candidate, omit_history bool)
	emit_dismiss()
	icon_for_language(name &string) ?string
	unicode_lowercase(value &string) string
	truncate_and_trailoff(value &string, maximum_characters int) string
	current_modifiers() Modifiers
	inventory_status(store_id u64) InventoryStatus
	key_binding(action FooterAction) ?arc.Arc[NativeHandle]
	dispatch_footer(action FooterAction)
	dispatch_delete(command DeleteCommand)
	stop_propagation()
	prevent_default()
}

// Rust str::trim uses Unicode White_Space, which differs from V trim_space().
pub fn rust_whitespace_only(value &string) bool {
	for codepoint in value.runes() {
		if codepoint !in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] { return false }
	}
	return true
}
