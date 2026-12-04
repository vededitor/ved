module worktreeservice

import sync.arc

// Explicit missing-dependency adapters; no successful default behavior.
pub fn (mut _ MissingHost) workspace_snapshot(workspace &WorkspaceIdentity) !WorkspaceSnapshot {
	return error('missing worktreeservice dependency: Host.workspace_snapshot')
}

pub fn (mut _ MissingHost) capture_state(workspace &WorkspaceIdentity, fallback ?DockPosition) !PreviousWorkspaceState {
	return error('missing worktreeservice dependency: Host.capture_state')
}

pub fn (mut _ MissingHost) set_active_creation(workspace &WorkspaceIdentity, label ?string, switching bool) ! {
	return error('missing worktreeservice dependency: Host.set_active_creation')
}

pub fn (mut _ MissingHost) enqueue_creation(job CreationJob) ! {
	return error('missing worktreeservice dependency: Host.enqueue_creation')
}

pub fn (mut _ MissingHost) enqueue_switch(job SwitchJob) ! {
	return error('missing worktreeservice dependency: Host.enqueue_switch')
}

pub fn (mut _ MissingHost) enqueue_open_paths(job OpenPathsJob) ! {
	return error('missing worktreeservice dependency: Host.enqueue_open_paths')
}

pub fn (mut _ MissingHost) generate_worktree_name(existing &[]string) !OptionalName {
	return error('missing worktreeservice dependency: Host.generate_worktree_name')
}

pub fn (mut _ MissingHost) begin_fetch(repository &Repository, remote_name string, askpass AskPassDelegate) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_fetch')
}

pub fn (mut _ MissingHost) await_operation(receiver OperationReceiver) !OperationCompletion {
	return error('missing worktreeservice dependency: Host.await_operation')
}

pub fn (mut _ MissingHost) begin_list_worktrees(repository &Repository) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_list_worktrees')
}

pub fn (mut _ MissingHost) await_worktrees(receiver OperationReceiver) !WorktreesCompletion {
	return error('missing worktreeservice dependency: Host.await_worktrees')
}

pub fn (mut _ MissingHost) worktree_directory_setting() !string {
	return error('missing worktreeservice dependency: Host.worktree_directory_setting')
}

pub fn (mut _ MissingHost) path_for_new_linked_worktree(repository &Repository, name string, directory string) !string {
	return error('missing worktreeservice dependency: Host.path_for_new_linked_worktree')
}

pub fn (mut _ MissingHost) begin_create_worktree(repository &Repository, base_ref ?string, path string) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_create_worktree')
}

pub fn (mut _ MissingHost) begin_remove_worktree(repository &Repository, path string, force bool) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_remove_worktree')
}

pub fn (mut _ MissingHost) global_fs() !arc.Arc[FileSystemIdentity] {
	return error('missing worktreeservice dependency: Host.global_fs')
}

pub fn (mut _ MissingHost) remove_directory(fs &FileSystemIdentity, path string, recursive bool, ignore_if_missing bool) ! {
	return error('missing worktreeservice dependency: Host.remove_directory')
}

pub fn (mut _ MissingHost) record_created_worktree(repository &Repository, path string, remote ?RemoteConnectionOptions) ! {
	return error('missing worktreeservice dependency: Host.record_created_worktree')
}

pub fn (mut _ MissingHost) begin_open_workspace(request OpenWorkspaceRequest) !OpenWorkspaceOperation {
	return error('missing worktreeservice dependency: Host.begin_open_workspace')
}

pub fn (mut _ MissingHost) await_workspace(receiver OperationReceiver) !arc.Arc[WorkspaceIdentity] {
	return error('missing worktreeservice dependency: Host.await_workspace')
}

pub fn (mut _ MissingHost) dismiss_connection_modal(workspace &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.dismiss_connection_modal')
}

pub fn (mut _ MissingHost) wait_panels(workspace &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.wait_panels')
}

pub fn (mut _ MissingHost) wait_initial_scan(workspace &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.wait_initial_scan')
}

pub fn (mut _ MissingHost) repositories(workspace &WorkspaceIdentity) ![]arc.Arc[Repository] {
	return error('missing worktreeservice dependency: Host.repositories')
}

pub fn (mut _ MissingHost) begin_barrier(repository &Repository) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_barrier')
}

pub fn (mut _ MissingHost) trust_all_worktrees() !bool {
	return error('missing worktreeservice dependency: Host.trust_all_worktrees')
}

pub fn (mut _ MissingHost) has_restricted_worktrees(workspace &WorkspaceIdentity) !bool {
	return error('missing worktreeservice dependency: Host.has_restricted_worktrees')
}

pub fn (mut _ MissingHost) inherit_restricted_worktrees(source &WorkspaceIdentity, destination &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.inherit_restricted_worktrees')
}

pub fn (mut _ MissingHost) find_worktree(workspace &WorkspaceIdentity, path string) !OptionalWorktreeId {
	return error('missing worktreeservice dependency: Host.find_worktree')
}

pub fn (mut _ MissingHost) trusted_store_available() !bool {
	return error('missing worktreeservice dependency: Host.trusted_store_available')
}

pub fn (mut _ MissingHost) trust_worktrees(workspace &WorkspaceIdentity, worktree_ids []u64) ! {
	return error('missing worktreeservice dependency: Host.trust_worktrees')
}

pub fn (mut _ MissingHost) show_trust_security_modal(workspace &WorkspaceIdentity, prompt bool) ! {
	return error('missing worktreeservice dependency: Host.show_trust_security_modal')
}

pub fn (mut _ MissingHost) show_info_toast(workspace &WorkspaceIdentity, message string) ! {
	return error('missing worktreeservice dependency: Host.show_info_toast')
}

pub fn (mut _ MissingHost) begin_open_paths(workspace &WorkspaceIdentity, paths []string, focus bool) !OperationReceiver {
	return error('missing worktreeservice dependency: Host.begin_open_paths')
}

pub fn (mut _ MissingHost) await_open_paths(receiver OperationReceiver) ![]OperationCompletion {
	return error('missing worktreeservice dependency: Host.await_open_paths')
}

pub fn (mut _ MissingHost) focus_center_pane(workspace &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.focus_center_pane')
}

pub fn (mut _ MissingHost) activate_workspace(window WindowHandle, workspace arc.Arc[WorkspaceIdentity], source ?arc.Weak[WorkspaceIdentity]) ! {
	return error('missing worktreeservice dependency: Host.activate_workspace')
}

pub fn (mut _ MissingHost) add_workspace(window WindowHandle, workspace arc.Arc[WorkspaceIdentity]) ! {
	return error('missing worktreeservice dependency: Host.add_workspace')
}

pub fn (mut _ MissingHost) run_create_worktree_tasks(workspace &WorkspaceIdentity) ! {
	return error('missing worktreeservice dependency: Host.run_create_worktree_tasks')
}

pub fn (mut _ MissingHost) focus_active_panel(workspace &WorkspaceIdentity, dock DockPosition) ! {
	return error('missing worktreeservice dependency: Host.focus_active_panel')
}

pub fn (mut _ MissingHost) show_error_toast(workspace &WorkspaceIdentity, operation string, message string) ! {
	return error('missing worktreeservice dependency: Host.show_error_toast')
}

pub fn (mut _ MissingHost) toggle_fetch_failed_toast(workspace &WorkspaceIdentity, toast WorktreeFetchFailedToast) ! {
	return error('missing worktreeservice dependency: Host.toggle_fetch_failed_toast')
}

pub fn (mut _ MissingHost) new_focus_handle() !arc.Arc[FocusHandle] {
	return error('missing worktreeservice dependency: Host.new_focus_handle')
}

pub fn (mut _ MissingHost) dismiss_toast(focus &FocusHandle) ! {
	return error('missing worktreeservice dependency: Host.dismiss_toast')
}

pub fn (mut _ MissingHost) open_output(workspace &WorkspaceIdentity, operation string, output string) ! {
	return error('missing worktreeservice dependency: Host.open_output')
}

pub fn (mut _ MissingHost) show_askpass_modal(workspace &WorkspaceIdentity, window WindowHandle, operation string, prompt CredentialPrompt) ! {
	return error('missing worktreeservice dependency: Host.show_askpass_modal')
}
