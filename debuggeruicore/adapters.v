// SPDX-License-Identifier: GPL-3.0-or-later
module debuggeruicore

import sync.arc

// GPUI owns detached subscriptions/tasks. This adapter transfers that ownership
// explicitly; an undetached lease cancels on drop, and its backend owner always
// releases. The host implements the actual native subscription/task operations.
pub interface LeaseApi {
	detach(arg0 u64, arg1 bool)
	cancel(arg0 u64)
}

pub struct NativeLease implements Owned, Drop {
pub:
	id u64
mut:
	api      arc.Arc[LeaseApi]
	detached bool
	released bool
}

pub fn native_lease(id u64, api LeaseApi) NativeLease {
	return NativeLease{ id: id, api: arc.new(api) }
}

pub fn (lease NativeLease) detach(log_errors bool) {
	mut owned := lease
	defer { owned.drop() }
	owned.api.get().detach(owned.id, log_errors)
	owned.detached = true
}

fn (mut lease NativeLease) drop() {
	if !lease.released {
		if !lease.detached { lease.api.get().cancel(lease.id) }
		lease.released = true
	}
	lease.api.drop()
}

fn missing_detach(_ u64, _ bool) { panic('missing GPUI task/subscription detach adapter') }

fn missing_cancel(_ u64) { panic('missing GPUI task/subscription cancellation adapter') }

pub enum ThreadStatus {
	running
	stopped
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum NewProcessMode {
	debug
	task
}

pub enum SessionCommand {
	pause_thread
	step_in
	step_over
	step_out
	step_back
	continue_program
	continue_thread
	detach_client
	restart_session
	rerun_session
	stop_thread
	toggle_ignore_breakpoints
}

// Opaque sibling task::RevealTarget value. The task host supplies its identity.
pub struct RevealTarget implements IClone {
pub:
	value string
}

pub struct TaskOverrides implements IClone {
pub:
	reveal_target ?RevealTarget
}

pub enum SpawnKind {
	by_name
	by_tag
	via_modal
}

pub struct SpawnRequest implements IClone {
pub:
	kind          SpawnKind
	task_name     string
	task_tag      string
	reveal_target ?RevealTarget
}

pub struct TaskSpec implements IClone {
pub:
	label string
	tags  []string
}

pub enum TaskFilterKind {
	name
	tag
}

pub struct TaskFilter implements IClone {
pub:
	kind TaskFilterKind
	text string
}

pub fn (filter &TaskFilter) matches(task &TaskSpec) bool {
	return match filter.kind {
		.name { task.label == filter.text }
		.tag { filter.text in task.tags }
	}
}

pub struct SessionSnapshot implements IClone, Copy {
pub:
	terminated                                bool
	attached                                  bool
	thread_status                             ?ThreadStatus
	supports_step_back                        ?bool
	supports_single_thread_execution_requests ?bool
	any_stopped_thread                        bool
	selected_thread_id                        ?i64
	selected_stack_frame_id                   ?i64
}

pub enum BreakpointState {
	enabled
}

pub struct SourceBreakpoint implements IClone {
pub:
	row           u32
	path          string
	message       ?string
	condition     ?string
	hit_condition ?string
	state         BreakpointState = .enabled
}

pub enum EvaluateContext {
	repl
}

pub struct ValueFormat {
pub:
	hex ?bool
}

pub struct EvaluateRequest implements IClone {
pub:
	text           string
	context        EvaluateContext = .repl
	stack_frame_id ?i64
	format         ?ValueFormat
}

// project::debugger and debugger_ui::session are absent sibling services.
// Each method operates on the running-state identity supplied by the host.
pub interface SessionApi {
	snapshot(arg0 u64) SessionSnapshot
	command(arg0 u64, arg1 SessionCommand)
	toggle_frame_filter(arg0 u64, arg1 ?ThreadStatus)
	run_to_position(arg0 u64, arg1 SourceBreakpoint, arg2 i64)
	evaluate(arg0 u64, arg1 EvaluateRequest) NativeLease
}

pub struct RunningState {
pub:
	id  u64
	api SessionApi
}

pub struct DebugSession {
pub:
	running_state arc.Arc[RunningState]
}

pub fn debug_session(id u64, api SessionApi) arc.Arc[DebugSession] {
	return arc.new(DebugSession{ running_state: arc.new(RunningState{id, api}) })
}

fn missing_session_snapshot(_ u64) SessionSnapshot {
	panic('missing debugger running-state snapshot adapter')
}

fn missing_session_command(_ u64, _ SessionCommand) {
	panic('missing debugger session action adapter')
}

fn missing_frame_filter(_ u64, _ ?ThreadStatus) {
	panic('missing debugger stack-frame filter adapter')
}

fn missing_run_to_position(_ u64, _ SourceBreakpoint, _ i64) {
	panic('missing debugger run-to-position adapter')
}

fn missing_evaluate(_ u64, _ EvaluateRequest) NativeLease {
	panic('missing debugger evaluate adapter')
}

pub interface WorkspaceApi {
	register_spawn(arg0 u64, arg1 fn (&Workspace, &SpawnRequest))
	register_action(arg0 u64, arg1 Action, arg2 fn (&Workspace, Action) bool)
	register_action_renderer(arg0 u64, arg1 fn (&Workspace) SessionBindings)
	toggle_panel_focus(arg0 u64) bool
	close_panel(arg0 u64)
	show_modal(arg0 u64, arg1 NewProcessMode, arg2 ?RevealTarget)
	debug_panel_present(arg0 u64) bool
	rerun_last_session(arg0 u64)
	shutdown_sessions(arg0 u64) NativeLease
	active_session(arg0 u64) ?arc.Arc[DebugSession]
	spawn_tasks_filtered(arg0 u64, arg1 TaskFilter, arg2 ?TaskOverrides) NativeLease
}

pub struct Workspace implements IClone, Drop {
pub:
	id u64
mut:
	api arc.Arc[WorkspaceApi]
}

pub fn new_workspace(id u64, api WorkspaceApi) Workspace {
	return Workspace{ id: id, api: arc.new(api) }
}

pub fn (workspace &Workspace) clone() Workspace {
	return Workspace{ id: workspace.id, api: workspace.api.clone() }
}

fn missing_toggle_panel(_ u64) bool { panic('missing Workspace.toggle_panel_focus adapter') }

fn missing_register_spawn(_ u64, _ fn (&Workspace, &SpawnRequest)) {
	panic('missing Workspace.register_action<Spawn> adapter')
}

fn missing_register_action(_ u64, _ Action, _ fn (&Workspace, Action) bool) {
	panic('missing Workspace.register_action adapter')
}

fn missing_workspace_renderer(_ u64, _ fn (&Workspace) SessionBindings) {
	panic('missing Workspace.register_action_renderer adapter')
}

fn missing_close_panel(_ u64) { panic('missing Workspace.close_panel adapter') }

fn missing_show_modal(_ u64, _ NewProcessMode, _ ?RevealTarget) {
	panic('missing NewProcessModal.show adapter')
}

fn missing_panel_present(_ u64) bool { panic('missing Workspace.panel adapter') }

fn missing_rerun_last(_ u64) { panic('missing DebugPanel.rerun_last_session adapter') }

fn missing_shutdown(_ u64) NativeLease { panic('missing DapStore.shutdown_sessions adapter') }

fn missing_active_session(_ u64) ?arc.Arc[DebugSession] {
	panic('missing DebugPanel.active_session adapter')
}

fn missing_spawn_tasks(_ u64, _ TaskFilter, _ ?TaskOverrides) NativeLease {
	panic('missing tasks_ui.spawn_tasks_filtered adapter')
}

pub struct BufferPosition implements IClone, Copy {
pub:
	buffer_id u64
	row       u32
	column    u32
}

pub struct Utf16Range implements IClone, Copy {
pub:
	start u64
	end   u64
}

pub interface EditorApi {
	workspace(arg0 u64) ?Workspace
	install_action_renderer(arg0 u64, arg1 fn (&Editor) EditorBindings) NativeLease
	cursor_buffer_position(arg0 u64) ?BufferPosition
	abs_path_from_buffer(arg0 u64) ?string
	newest_selection_utf16(arg0 u64) Utf16Range
	text_for_range(arg0 u64, arg1 Utf16Range) ?string
}

pub struct EditorEntity {
pub:
	id  u64
	api EditorApi
}

pub struct Editor implements IClone {
	entity arc.Arc[EditorEntity]
}

pub fn new_editor(id u64, api EditorApi) Editor { return Editor{arc.new(EditorEntity{id, api})} }

pub fn (editor &Editor) clone() Editor { return Editor{editor.entity.clone()} }

fn missing_editor_workspace(_ u64) ?Workspace { panic('missing Editor.workspace adapter') }

fn missing_install_renderer(_ u64, _ fn (&Editor) EditorBindings) NativeLease {
	panic('missing Editor.register_action_renderer adapter')
}

fn missing_cursor_position(_ u64) ?BufferPosition {
	panic('missing editor cursor/buffer position adapter')
}

fn missing_buffer_path(_ u64) ?string {
	panic('missing BreakpointStore.abs_path_from_buffer adapter')
}

fn missing_selection_range(_ u64) Utf16Range {
	panic('missing editor newest UTF-16 selection adapter')
}

fn missing_selection_text(_ u64, _ Utf16Range) ?string {
	panic('missing EntityInputHandler.text_for_range adapter')
}

pub interface AppApi {
	register_followable_view(arg0 string)
	observe_new_workspaces(arg0 fn (&Workspace)) NativeLease
	observe_new_editors(arg0 fn (&Editor)) NativeLease
}

fn missing_register_followable(_ string) {
	panic('missing FollowableViewRegistry.register adapter')
}

fn missing_observe_workspaces(_ fn (&Workspace)) NativeLease {
	panic('missing App.observe_new<Workspace> adapter')
}

fn missing_observe_editors(_ fn (&Editor)) NativeLease {
	panic('missing App.observe_new<Editor> adapter')
}

// Explicit missing native/sibling services; no successful placeholder responses.
pub struct MissingServices {}

pub fn (backend &MissingServices) detach(arg0 u64, arg1 bool) { missing_detach(arg0, arg1) }

pub fn (backend &MissingServices) cancel(arg0 u64) { missing_cancel(arg0) }

pub fn (backend &MissingServices) snapshot(arg0 u64) SessionSnapshot {
	return missing_session_snapshot(arg0)
}

pub fn (backend &MissingServices) command(arg0 u64, arg1 SessionCommand) {
	missing_session_command(arg0, arg1)
}

pub fn (backend &MissingServices) toggle_frame_filter(arg0 u64, arg1 ?ThreadStatus) {
	missing_frame_filter(arg0, arg1)
}

pub fn (backend &MissingServices) run_to_position(arg0 u64, arg1 SourceBreakpoint, arg2 i64) {
	missing_run_to_position(arg0, arg1, arg2)
}

pub fn (backend &MissingServices) evaluate(arg0 u64, arg1 EvaluateRequest) NativeLease {
	return missing_evaluate(arg0, arg1)
}

pub fn (backend &MissingServices) register_spawn(arg0 u64, arg1 fn (&Workspace, &SpawnRequest)) {
	missing_register_spawn(arg0, arg1)
}

pub fn (backend &MissingServices) register_action(arg0 u64, arg1 Action, arg2 fn (&Workspace, Action) bool) {
	missing_register_action(arg0, arg1, arg2)
}

pub fn (backend &MissingServices) register_action_renderer(arg0 u64, arg1 fn (&Workspace) SessionBindings) {
	missing_workspace_renderer(arg0, arg1)
}

pub fn (backend &MissingServices) toggle_panel_focus(arg0 u64) bool {
	return missing_toggle_panel(arg0)
}

pub fn (backend &MissingServices) close_panel(arg0 u64) { missing_close_panel(arg0) }

pub fn (backend &MissingServices) show_modal(arg0 u64, arg1 NewProcessMode, arg2 ?RevealTarget) {
	missing_show_modal(arg0, arg1, arg2)
}

pub fn (backend &MissingServices) debug_panel_present(arg0 u64) bool {
	return missing_panel_present(arg0)
}

pub fn (backend &MissingServices) rerun_last_session(arg0 u64) { missing_rerun_last(arg0) }

pub fn (backend &MissingServices) shutdown_sessions(arg0 u64) NativeLease {
	return missing_shutdown(arg0)
}

pub fn (backend &MissingServices) active_session(arg0 u64) ?arc.Arc[DebugSession] {
	return missing_active_session(arg0)
}

pub fn (backend &MissingServices) spawn_tasks_filtered(arg0 u64, arg1 TaskFilter, arg2 ?TaskOverrides) NativeLease {
	return missing_spawn_tasks(arg0, arg1, arg2)
}

pub fn (backend &MissingServices) workspace(arg0 u64) ?Workspace {
	return missing_editor_workspace(arg0)
}

pub fn (backend &MissingServices) install_action_renderer(arg0 u64, arg1 fn (&Editor) EditorBindings) NativeLease {
	return missing_install_renderer(arg0, arg1)
}

pub fn (backend &MissingServices) cursor_buffer_position(arg0 u64) ?BufferPosition {
	return missing_cursor_position(arg0)
}

pub fn (backend &MissingServices) abs_path_from_buffer(arg0 u64) ?string {
	return missing_buffer_path(arg0)
}

pub fn (backend &MissingServices) newest_selection_utf16(arg0 u64) Utf16Range {
	return missing_selection_range(arg0)
}

pub fn (backend &MissingServices) text_for_range(arg0 u64, arg1 Utf16Range) ?string {
	return missing_selection_text(arg0, arg1)
}

pub fn (backend &MissingServices) register_followable_view(arg0 string) {
	missing_register_followable(arg0)
}

pub fn (backend &MissingServices) observe_new_workspaces(arg0 fn (&Workspace)) NativeLease {
	return missing_observe_workspaces(arg0)
}

pub fn (backend &MissingServices) observe_new_editors(arg0 fn (&Editor)) NativeLease {
	return missing_observe_editors(arg0)
}

pub fn (mut workspace Workspace) drop() { workspace.api.drop() }
