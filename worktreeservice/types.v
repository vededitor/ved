module worktreeservice

import sync.arc

// A remote-tracking branch reference parsed into its remote and branch parts,
// e.g. origin/main -> remote origin, branch main.
pub struct RemoteBranchName implements IClone {
pub:
	remote_name string
	branch_name string
}

pub fn parse_remote_branch_name(name &string) ?RemoteBranchName {
	name_without_prefix := if name.starts_with('refs/remotes/') {
		name[13..].clone()
	} else {
		name.clone()
	}
	slash := name_without_prefix.index('/') or { return none }
	if slash == 0 || slash + 1 == name_without_prefix.len { return none }
	return RemoteBranchName{ remote_name: name_without_prefix[..slash].clone(), branch_name: name_without_prefix[slash + 1..].clone() }
}

pub fn (branch &RemoteBranchName) display_name() string {
	return '${branch.remote_name}/${branch.branch_name}'
}

pub enum BranchTargetKind {
	current_branch
	existing_branch
	remote_branch
}

pub struct NewWorktreeBranchTarget implements IClone {
pub:
	kind        BranchTargetKind
	name        string
	remote_name string
	branch_name string
}

pub struct WorktreeCreateTarget implements IClone {
pub:
	default_branch ?RemoteBranchName
}

pub fn (target &WorktreeCreateTarget) branch_target() NewWorktreeBranchTarget {
	if branch := target.default_branch {
		return NewWorktreeBranchTarget{ kind: .remote_branch, remote_name: branch.remote_name.clone(), branch_name: branch.branch_name.clone() }
	}
	return NewWorktreeBranchTarget{}
}

pub fn (target &WorktreeCreateTarget) branch_label(multiple bool, current ?&string) string {
	if branch := target.default_branch { return branch.display_name() }
	if multiple { return 'current branches' }
	if name := current { return name.clone() }
	return 'HEAD'
}

pub fn worktree_create_targets(multiple bool, default_branch ?RemoteBranchName, current ?&string) []WorktreeCreateTarget {
	if multiple { return [WorktreeCreateTarget{}] }
	branch := default_branch or { return [WorktreeCreateTarget{}] }
	is_different := if name := current { *name != branch.branch_name } else { true }
	mut targets := [WorktreeCreateTarget{ default_branch: branch }]
	if is_different { targets << WorktreeCreateTarget{} }
	return targets
}

pub enum WorktreeOperation {
	create
	switch
}

pub enum RemoteBranchFetchMode {
	fetch
	use_local
}

pub fn (mode RemoteBranchFetchMode) should_fetch() bool { return mode == .fetch }

pub struct FailureSource implements IClone {
pub:
	display string
	pretty  string
}

pub struct WorktreeFetchError implements IClone {
pub:
	remote_name string
	branch_name string
	cause       FailureSource
}

pub fn (failure &WorktreeFetchError) remote_branch_name() string {
	return '${failure.remote_name}/${failure.branch_name}'
}

pub fn (failure &WorktreeFetchError) output() string {
	return 'git fetch ${failure.remote_name} failed:\n${failure.cause.pretty}'
}

pub fn (failure &WorktreeFetchError) msg() string {
	return 'git fetch ${failure.remote_name} failed while creating worktree from ${failure.remote_branch_name()}: ${failure.cause.display}'
}

pub fn (_ &WorktreeFetchError) code() int { return 0 }

pub fn (failure &WorktreeFetchError) source() &FailureSource { return &failure.cause }

pub struct Repository {
pub:
	id                      u64
	work_directory_abs_path string
}

pub struct WorkspaceIdentity {
pub:
	id u64
}

pub struct FileSystemIdentity {
pub:
	id u64
}

pub struct FocusHandle {
pub:
	id u64
}

pub struct WindowHandle {
pub:
	id u64
}

pub struct RemoteConnectionOptions implements IClone {
pub:
	serialized string
}

pub struct DockStructure implements IClone {
pub:
	serialized string
}

pub enum DockPosition {
	left
	right
	bottom
}

pub struct ProjectSnapshot implements IClone {
pub:
	repositories               []arc.Arc[Repository]
	visible_worktree_paths     []string
	is_via_collab              bool
	remote_connection_options  ?RemoteConnectionOptions
	remote_client_disconnected bool
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	project         ProjectSnapshot
	active_creation ?string
	window          ?WindowHandle
}

pub struct PreviousWorkspaceState implements IClone {
pub:
	focused_dock     ?DockPosition
	dock_structure   DockStructure
	active_file_path ?string
	open_file_paths  []string
}

pub struct CreateWorktreeAction implements IClone {
pub:
	worktree_name ?string
	branch_target NewWorktreeBranchTarget
}

pub struct SwitchWorktreeAction implements IClone {
pub:
	path         string
	display_name string
}

pub struct PathRemapping implements IClone {
pub:
	old_root string
	new_root string
}

pub struct OptionalName {
pub:
	name ?string
}

pub struct OptionalWorktreeId {
pub:
	id ?u64
}

pub struct Worktree {
pub:
	path string
}

// The native asynchronous receiver retains a clone of this signal. Dropping
// this owned receive endpoint cancels its subscription, not the git operation.
struct ReceiveInterest implements Drop {
	cancelled arc.Atomic[bool]
}

fn (mut interest ReceiveInterest) drop() {
	interest.cancelled.store(true)
	interest.cancelled.drop()
}

pub struct OperationReceiver implements IClone {
pub:
	id       u64
	interest arc.Arc[ReceiveInterest]
}

pub fn new_operation_receiver(id u64) OperationReceiver {
	return OperationReceiver{ id: id, interest: arc.new(ReceiveInterest{ cancelled: arc.new_atomic(false) }) }
}

pub fn (receiver &OperationReceiver) clone() OperationReceiver {
	return OperationReceiver{ id: receiver.id, interest: receiver.interest.clone() }
}

pub fn (receiver &OperationReceiver) cancellation_signal() arc.Atomic[bool] {
	return receiver.interest.get().cancelled.clone()
}

pub enum CompletionStatus {
	success
	failure
	canceled
}

pub struct OperationCompletion implements IClone {
pub:
	status        CompletionStatus
	error_message string
}

pub struct WorktreesCompletion {
pub:
	status        CompletionStatus
	worktrees     []Worktree
	error_message string
}

pub struct CreationInfo {
pub:
	repository arc.Arc[Repository]
	path       string
	receiver   OperationReceiver
}

pub struct CreationStart {
pub:
	creation_infos []CreationInfo
	path_remapping []PathRemapping
}

pub struct CreatedWorktreeWorkspace {
pub:
	workspace              arc.Arc[WorkspaceIdentity]
	consolidated_worktrees bool
}

pub struct AskPassDelegate {
pub:
	workspace arc.Weak[WorkspaceIdentity]
	operation string
	window    WindowHandle
}

pub struct CredentialPrompt {
pub:
	prompt       string
	response_id  u64
	cancellation arc.Atomic[bool]
}

pub struct OpenWorkspaceRequest {
pub:
	window                    WindowHandle
	paths                     []string
	remote_connection_options ?RemoteConnectionOptions
	initial_dock_structure    ?DockStructure
	source_for_transfer       ?arc.Weak[WorkspaceIdentity]
	// The native adapter uses OpenMode::Add and connects with a modal attached
	// to the current active workspace before calling the supplied initializer.
	open_mode string = 'add'
}

pub struct OpenWorkspaceOperation {
pub:
	receiver        OperationReceiver
	modal_workspace arc.Arc[WorkspaceIdentity]
}

pub enum CreationStatus {
	pending
	success
	failure
	canceled
}

struct CreationData {
mut:
	status                 CreationStatus
	workspace              ?arc.Arc[WorkspaceIdentity]
	consolidated_worktrees bool
	error_message          string
	fetch_error            ?WorktreeFetchError
}

pub struct CreationCell {
mut:
	data  CreationData
	mutex NativeMutex
}

pub struct CreationSnapshot {
pub:
	status                 CreationStatus
	workspace              ?arc.Arc[WorkspaceIdentity]
	consolidated_worktrees bool
	error_message          string
	fetch_error            ?WorktreeFetchError
}

pub fn (cell &CreationCell) snapshot() CreationSnapshot {
	mut snapshot := CreationSnapshot{}
	{
		guard := cell.borrow_mut()
		snapshot = CreationSnapshot{
			status:                 guard.data.status
			workspace:              if guard.data.workspace != none {
				guard.data.workspace.clone()
			} else {
				none
			}
			consolidated_worktrees: guard.data.consolidated_worktrees
			error_message:          guard.data.error_message.clone()
			fetch_error:            if failure := guard.data.fetch_error {
				failure.clone()
			} else {
				none
			}
		}
		drop_owned(guard)
	}
	return snapshot
}

fn (cell &CreationCell) complete(workspace ?arc.Arc[WorkspaceIdentity], consolidated bool, error_message string, fetch_error ?WorktreeFetchError) {
	{
		mut guard := cell.borrow_mut()
		if guard.data.status == .pending {
			guard.data.status = if workspace != none { .success } else { .failure }
			guard.data.workspace = workspace
			guard.data.consolidated_worktrees = consolidated
			guard.data.error_message = error_message
			guard.data.fetch_error = fetch_error
		}
		drop_owned(guard)
	}
}

fn (cell &CreationCell) cancel() {
	{
		mut guard := cell.borrow_mut()
		if guard.data.status == .pending { guard.data.status = .canceled }
		drop_owned(guard)
	}
}

pub struct CreationTask implements Drop {
pub:
	result    arc.Arc[CreationCell]
	cancelled arc.Atomic[bool]
mut:
	detached bool
	dropped  bool
}

pub fn new_creation_task() CreationTask {
	owner := arc.new(CreationCell{})
	// Initialize only after Arc gives the mutex its final, stable address.
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return CreationTask{ result: owner, cancelled: arc.new_atomic(false) }
}

pub fn (task &CreationTask) snapshot() CreationSnapshot { return task.result.get().snapshot() }

pub fn (mut task CreationTask) detach() { task.detached = true }

fn (mut task CreationTask) drop() {
	if task.dropped { return }
	task.dropped = true
	if !task.detached { task.cancelled.store(true) }
	task.result.drop()
	task.cancelled.drop()
}

fn ready_creation_error(message string) CreationTask {
	task := new_creation_task()
	task.result.get().complete(none, false, message, none)
	return task
}

// Only other-module/native operations appear here. Algorithms, all callbacks,
// task error handling, rollback, remapping, and state-transfer decisions are V.
// begin_* starts work immediately; await_* waits for that previously started
// operation. The executor must call queued job.execute on its async context.
pub interface Host {
mut:
	workspace_snapshot(workspace &WorkspaceIdentity) !WorkspaceSnapshot
	capture_state(workspace &WorkspaceIdentity, fallback ?DockPosition) !PreviousWorkspaceState
	set_active_creation(workspace &WorkspaceIdentity, label ?string, switching bool) !
	enqueue_creation(job CreationJob) !
	enqueue_switch(job SwitchJob) !
	enqueue_open_paths(job OpenPathsJob) !
	generate_worktree_name(existing &[]string) !OptionalName
	begin_fetch(repository &Repository, remote_name string, askpass AskPassDelegate) !OperationReceiver
	await_operation(receiver OperationReceiver) !OperationCompletion
	begin_list_worktrees(repository &Repository) !OperationReceiver
	await_worktrees(receiver OperationReceiver) !WorktreesCompletion
	worktree_directory_setting() !string
	path_for_new_linked_worktree(repository &Repository, name string, directory string) !string
	begin_create_worktree(repository &Repository, base_ref ?string, path string) !OperationReceiver
	begin_remove_worktree(repository &Repository, path string, force bool) !OperationReceiver
	global_fs() !arc.Arc[FileSystemIdentity]
	remove_directory(fs &FileSystemIdentity, path string, recursive bool, ignore_if_missing bool) !
	record_created_worktree(repository &Repository, path string, remote ?RemoteConnectionOptions) !
	begin_open_workspace(request OpenWorkspaceRequest) !OpenWorkspaceOperation
	await_workspace(receiver OperationReceiver) !arc.Arc[WorkspaceIdentity]
	dismiss_connection_modal(workspace &WorkspaceIdentity) !
	wait_panels(workspace &WorkspaceIdentity) !
	wait_initial_scan(workspace &WorkspaceIdentity) !
	repositories(workspace &WorkspaceIdentity) ![]arc.Arc[Repository]
	begin_barrier(repository &Repository) !OperationReceiver
	trust_all_worktrees() !bool
	has_restricted_worktrees(workspace &WorkspaceIdentity) !bool
	inherit_restricted_worktrees(source &WorkspaceIdentity, destination &WorkspaceIdentity) !
	find_worktree(workspace &WorkspaceIdentity, path string) !OptionalWorktreeId
	trusted_store_available() !bool
	trust_worktrees(workspace &WorkspaceIdentity, worktree_ids []u64) !
	show_trust_security_modal(workspace &WorkspaceIdentity, prompt bool) !
	show_info_toast(workspace &WorkspaceIdentity, message string) !
	begin_open_paths(workspace &WorkspaceIdentity, paths []string, focus bool) !OperationReceiver
	await_open_paths(receiver OperationReceiver) ![]OperationCompletion
	focus_center_pane(workspace &WorkspaceIdentity) !
	activate_workspace(window WindowHandle, workspace arc.Arc[WorkspaceIdentity], source ?arc.Weak[WorkspaceIdentity]) !
	add_workspace(window WindowHandle, workspace arc.Arc[WorkspaceIdentity]) !
	run_create_worktree_tasks(workspace &WorkspaceIdentity) !
	focus_active_panel(workspace &WorkspaceIdentity, dock DockPosition) !
	show_error_toast(workspace &WorkspaceIdentity, operation string, message string) !
	toggle_fetch_failed_toast(workspace &WorkspaceIdentity, toast WorktreeFetchFailedToast) !
	new_focus_handle() !arc.Arc[FocusHandle]
	dismiss_toast(focus &FocusHandle) !
	open_output(workspace &WorkspaceIdentity, operation string, output string) !
	show_askpass_modal(workspace &WorkspaceIdentity, window WindowHandle, operation string, prompt CredentialPrompt) !
}

pub struct MissingHost {}
