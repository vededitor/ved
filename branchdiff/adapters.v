// SPDX-License-Identifier: GPL-3.0-or-later
module branchdiff

pub enum DiffBaseKind {
	merge
	head
	index
	staged
}

pub struct DiffBase implements Owned, IClone {
pub:
	kind     DiffBaseKind
	base_ref string
}

pub enum GitDiffBaseSetting {
	default_branch
	other
}

pub enum Action {
	deploy_branch_diff
	compare_with_branch
	review_diff
	send_review_to_agent
}

pub enum AnyType {
	branch_diff
	diff_multibuffer
	editor
	splittable_editor
	branch_list
	other
}

pub enum FileStatus {
	unmodified
	added
	modified
	deleted
	renamed
	copied
	unmerged
}

pub struct GitStatusEntry implements Owned, IClone {
pub:
	path string
}

pub struct ProjectPath implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct SaveOptions implements Copy {
pub:
	format   bool
	autosave bool
}

pub struct EditorEvent implements Owned, IClone {
pub:
	native Handle
}

pub fn (event &EditorEvent) clone() EditorEvent {
	return EditorEvent{ native: event.native.clone() }
}

pub struct ItemEvent implements Copy {
pub:
	kind u64
}

pub struct ProjectItem implements Owned {
pub:
	entity_id u64
	native    Handle
}

pub struct DiffOptions implements Copy {
pub:
	read_write                bool
	hidden_diff_hunk_renderer bool
	rhs_read_only             bool
}

pub enum PollState {
	pending
	completed
	failed
}

pub struct TextPoll implements Owned {
pub:
	state PollState
	value ?string
	error string
}

pub struct DiffTextPoll implements Owned {
pub:
	state PollState
	value string
	error string
}

pub struct UnitPoll implements Owned {
pub:
	state PollState
	error string
}

pub struct DefaultBranchFuture implements Owned {
pub:
	native Handle
}

pub struct DiffTextFuture implements Owned {
pub:
	native Handle
}

pub struct UnitFuture implements Owned {
pub:
	native Handle
}

pub struct TaskResult implements Owned {
pub:
	state PollState
	error string
}

pub struct NewItemResult implements Owned {
pub:
	state PollState
	item  []BranchHandle
	error string
}

pub enum ToolbarLocation {
	primary_right
	hidden
}

pub struct TabIcon implements Copy {
pub:
	git_branch bool
	muted      bool
}

// These are required native interfaces for imported GPUI, DiffMultibuffer,
// repository futures and persistence. The scheduling methods own their task and
// must poll it on readiness; no event-loop repaint is required to make progress.
pub interface Runtime {
mut:
	register_action(workspace &Handle, callback RegisteredAction)
	register_serializable_item(kind string)
	telemetry(event string)
	workspace_project(workspace &Handle) Handle
	active_repository(project &Handle) ?Handle
	active_branch_diff(workspace &Handle) ?BranchHandle
	item_act_as_branch(item &Handle) ?BranchHandle
	render_send_review_button(count u64, focus &Handle) Node
	workspace_branch_diffs(workspace &Handle) []BranchHandle
	default_branch(repository &Handle, refresh bool) DefaultBranchFuture
	poll_default_branch(future &DefaultBranchFuture) TextPoll
	poll_diff_text(future &DiffTextFuture) DiffTextPoll
	poll_unit(future &UnitFuture) UnitPoll
	schedule_deploy(task DeployTask)
	schedule_review(task ReviewTask)
	schedule_deferred(task DeferredAction)
	workspace_update(workspace &Handle) !
	app_update() !
	notify_task_error(workspace &WeakHandle, message string)
	git_store(project &Handle) Handle
	git_diff_base(store &Handle) GitDiffBaseSetting
	ensure_display_diff(store &Handle, repository Handle, base_ref string) Handle
	deploy_project_diff(workspace &Handle, entry ?GitStatusEntry)
	repository_id(repository &Handle) u64
	activate_item(workspace &Handle, item &BranchHandle, focus bool, local bool)
	add_item_to_active_pane(workspace &Handle, item BranchHandle, index ?u64, focus bool)
	new_branch_list(base DiffBase, git_store Handle, repository []Handle) Handle
	new_diff_multibuffer(branch_list Handle, project Handle, workspace Handle, placeholder string, options DiffOptions, configure ConfigureEditor) Handle
	new_branch_identity() Handle
	subscribe_editor_events(diff &Handle, callback ForwardEditorEvents) Handle
	emit_editor_event(target &Handle, event EditorEvent)
	diff_base(diff &Handle) DiffBase
	diff_repository(diff &Handle) ?Handle
	diff_branch_list(diff &Handle) Handle
	diff_move_to_entry(diff &Handle, entry GitStatusEntry)
	diff_autoscroll(diff &Handle)
	set_list_diff_base(list &Handle, base DiffBase)
	repository_diff(repository &Handle, base_ref string) DiffTextFuture
	dispatch_review_branch_diff(workspace &Handle, text string, base_ref string)
	diff_focus(diff &Handle) Handle
	focus(handle &Handle)
	editor_to_item_events(event &EditorEvent, callback fn (ItemEvent))
	diff_deactivated(diff &Handle)
	diff_navigate(diff &Handle, data Handle) bool
	diff_editor(diff &Handle) Handle
	diff_rhs_editor(diff &Handle) Handle
	diff_project_items(diff &Handle) []ProjectItem
	diff_active_project_path(diff &Handle) ?ProjectPath
	diff_set_nav_history(diff &Handle, history Handle)
	diff_is_dirty(diff &Handle) bool
	diff_has_conflict(diff &Handle) bool
	diff_save(diff &Handle, options SaveOptions, project Handle) UnitFuture
	diff_reload(diff &Handle, project Handle) UnitFuture
	diff_added_to_workspace(diff &Handle, workspace &Handle)
	diff_review_count(diff &Handle) u64
	diff_changed_lines(diff &Handle) (u64, u64)
	diff_is_empty(diff &Handle) bool
	agent_enabled() bool
	display_diff_for_repo(store &Handle, repository_id u64) ?Handle
	select_modal(workspace WeakHandle, repository []Handle, selected ?string, callback BranchSelection)
	select_popover(workspace WeakHandle, repository []Handle, selected ?string, callback BranchSelection) Handle
	set_editor_hidden_diff_hunk_renderer(editor &Handle)
	editor_rhs(editor &Handle) Handle
	set_editor_read_only(editor &Handle, read_only bool)
	register_addon(editor &Handle, addon BranchDiffAddon)
	status_for_buffer(list &Handle, buffer_id u64) ?FileStatus
	notify_branch(branch &BranchHandle)
	dispatch_action(action Action)
	persistence_database() Handle
	get_project_diff_base(database &Handle, item_id u64, workspace_id u64) !DiffBase
	save_project_diff_base(database &Handle, item_id u64, workspace_id u64, base DiffBase) UnitFuture
}
