// SPDX-License-Identifier: GPL-3.0-or-later
module tasksui

import sync.arc
import modules.tasks.tasktemplate as task
import modules.tasks.taskmodal as modal

pub struct WorktreeInfo {
pub:
	id u64
	visible bool
	root_entry_present bool
	root_is_directory bool
	abs_path modal.Path
}
pub struct WorkspaceSnapshot {
pub:
	active_item_worktree ?u64
	active_editor []arc.Arc[modal.NativeHandle]
	worktrees []WorktreeInfo
	visible_worktree_order []u64
}
pub struct EditorSnapshot {
pub:
	multi_buffer arc.Arc[modal.NativeHandle]
	snapshot arc.Arc[modal.NativeHandle]
	selection_head arc.Arc[modal.NativeHandle]
}
pub struct BufferPosition {
pub:
	snapshot arc.Arc[modal.NativeHandle]
	remote_id u64
	offset u64
}
pub struct EditorContextPoll {
pub:
	ready bool
pub mut:
	contexts []modal.TaskContext
}
pub struct TaskListPoll {
pub:
	ready bool
pub mut:
	tasks []modal.TemplateCandidate
}

pub interface TaskPredicate {
mut:
	test(source &modal.SourceKind, template &task.TaskTemplate) bool
	drop()
}
pub enum FilterKind { name tag }
pub struct NamedFilter implements Drop, TaskPredicate {
pub:
	kind FilterKind
pub mut:
	value string
}
fn (mut predicate NamedFilter) test(_ &modal.SourceKind, template &task.TaskTemplate) bool {
	return if predicate.kind == .name { template.label == predicate.value } else { predicate.value in template.tags }
}
@[markused]
fn (mut predicate NamedFilter) drop() { unsafe { predicate.value.free() } }

pub interface WorkspaceWork {
mut:
	poll(mut host Host) !bool
	drop()
}

// Async native start operations consume captures and return cancel-on-drop
// leases. Native UI operations borrow the workspace only for their call.
pub interface Host {
mut:
	observe_workspaces(observer WorkspaceObserver)
	register_workspace_actions(workspace_id u64, spawn_handler SpawnHandler, rerun_handler RerunHandler)
	last_scheduled(workspace_id u64, task_id ?string) ?modal.Candidate
	workspace_handle(workspace_id u64) arc.Weak[modal.NativeHandle]
	has_debugger_provider(workspace_id u64) bool
	debugger_spawn(workspace &modal.NativeHandle, action &modal.Spawn)
	spawn_workspace_job(job WorkspaceWork, log_errors bool)
	can_schedule_tasks(workspace_id u64) bool
	resolve_task(source &modal.SourceKind, template &task.TaskTemplate, context &modal.TaskContext) ?modal.ResolvedTask
	context_for_task(contexts &modal.TaskContexts, source &modal.SourceKind, template &task.TaskTemplate) modal.ContextChoice
	schedule_resolved(workspace &modal.NativeHandle, candidate modal.Candidate, omit_history bool)
	schedule_template(workspace &modal.NativeHandle, source modal.SourceKind, template &task.TaskTemplate, context &modal.TaskContext, omit_history bool)
	task_store(workspace_id u64) arc.Arc[modal.NativeHandle]
	is_via_collab(workspace_id u64) bool
	toggle_tasks_modal(workspace &modal.NativeHandle, factory ModalFactory)
	has_task_inventory(workspace_id u64) bool
	context_location(contexts &modal.TaskContexts) ?modal.Location
	context_worktree(contexts &modal.TaskContexts) ?u64
	language_at(buffer_id u64, start &modal.NativeHandle) ?arc.Arc[modal.NativeHandle]
	begin_list_tasks(workspace &modal.NativeHandle, buffer []arc.Arc[modal.NativeHandle], language []arc.Arc[modal.NativeHandle], worktree ?u64) arc.Arc[modal.NativeHandle]
	poll_list_tasks(wait_id u64) TaskListPoll
	workspace_snapshot(workspace &modal.NativeHandle) WorkspaceSnapshot
	begin_editor_context(editor arc.Arc[modal.NativeHandle]) arc.Arc[modal.NativeHandle]
	poll_editor_context(wait_id u64) EditorContextPoll
	editor_snapshot(editor_id u64) EditorSnapshot
	point_to_buffer_offset(snapshot_id u64, head &modal.NativeHandle) ?BufferPosition
	anchor_before(snapshot_id u64, offset u64) arc.Arc[modal.NativeHandle]
	buffer_for_remote_id(multi_buffer_id u64, remote_id u64) ?arc.Arc[modal.NativeHandle]
	editor_lsp_sources(editor_id u64, include_current bool, include_previous bool) []arc.Arc[modal.NativeHandle]
	anchor_to_buffer_anchor(snapshot_id u64, head &modal.NativeHandle) ?arc.Arc[modal.NativeHandle]
	path_to_string_lossy(path &modal.Path) string
}

pub enum QueryKind { last_object array }
pub const last_item_query = '(document (array (object) @object))'
pub const empty_array_query = '(document (array) @array)'
pub struct JsonParse {
pub:
	trees []arc.Arc[modal.NativeHandle]
}
pub struct QueryMatch implements Copy {
pub:
	first_capture_end ?int
}
pub struct TextEdit {
pub:
	start int
	end int
	text string
}
pub struct Point implements Copy {
pub:
	row u32
	column u32
}
pub interface EditorMutation {
mut:
	edit(edits []TextEdit)
	offset_to_point(offset int) Point
	go_to_singleton_buffer_point(point Point)
}
pub struct EditCommand {
pub:
	cursor_offset int
pub mut:
	edits []TextEdit
}
pub fn (mut command EditCommand) apply(mut editor EditorMutation) {
	mut edits := []TextEdit{cap: command.edits.len}
	command.edits.reverse_in_place()
	for command.edits.len > 0 { edits << command.edits.pop() }
	editor.edit(edits)
	point := editor.offset_to_point(command.cursor_offset)
	editor.go_to_singleton_buffer_point(point)
}
pub interface JsonEditor {
mut:
	text() string
	parse_json(content &string) !JsonParse
	begin_json_query(tree arc.Arc[modal.NativeHandle], content arc.Arc[string], kind QueryKind) arc.Arc[modal.NativeHandle]
	next_json_match(cursor_id u64) ?QueryMatch
	transact_task_edit(command EditCommand)
}
