module worktreeservice

import sync.arc
import encoding.utf8

// Path comparisons follow native Path component semantics: separators and
// interior dots are normalized, parent components are retained without I/O.
fn path_components(path &string) []string {
	mut text := path.clone()
	$if windows {
		text = text.replace('\\', '/')
	}
	mut result := []string{}
	mut remainder := text
	$if windows {
		if remainder.len >= 2 && remainder[1] == `:` {
			result << remainder[..2].clone()
			remainder = remainder[2..].clone()
		} else if remainder.starts_with('//') {
			unc := remainder[2..].split('/').filter(it != '')
			if unc.len >= 2 {
				prefix := '//${unc[0]}/${unc[1]}'
				result << prefix
				remainder = '/' + unc[2..].join('/')
			}
		}
	}
	if remainder.starts_with('/') { result << '/' }
	for index, component in remainder.split('/') {
		if component == '' { continue }
		if component == '.' {
			if index == 0 && result.len == 0 { result << '.' }
			continue
		}
		result << component.clone()
	}
	return result
}

fn strip_path_prefix(path &string, root &string) ?[]string {
	components := path_components(path)
	prefix := path_components(root)
	if components.len < prefix.len { return none }
	for i, part in prefix { if components[i] != part { return none } }
	return components[prefix.len..].clone()
}

fn path_has_prefix(path &string, root &string) bool {
	_ := strip_path_prefix(path, root) or { return false }
	return true
}

fn join_relative(root &string, relative &[]string) string {
	if relative.len == 0 { return root.clone() }
	separator := $if windows { '\\' } $else { '/' }
	if root.len == 0 { return relative.join(separator) }
	$if windows {
		if root.len == 2 && (*root)[1] == `:` { return root.clone() + relative.join(separator) }
	}
	if root.ends_with(separator) { return root.clone() + relative.join(separator) }
	$if windows {
		if root.ends_with('/') { return root.clone() + relative.join(separator) }
	}
	return root.clone() + separator + relative.join(separator)
}

fn parent_file_name(path &string) ?string {
	parts := path_components(path)
	if parts.len < 2 { return none }
	name := parts[parts.len - 2]
	if name in ['/', '.', '..'] || !utf8.validate_str(name) { return none }
	$if windows {
		if parts.len == 2 && name.len == 2 && name[1] == `:` { return none }
	}
	return name.clone()
}

// Each visible worktree selects its deepest containing repository; repository
// ID breaks depth ties. Deduplication preserves visible-worktree order.
pub fn classify_worktrees(project &ProjectSnapshot) ([]arc.Arc[Repository], []string) {
	mut git_repos := []arc.Arc[Repository]{}
	mut non_git_paths := []string{}
	mut seen := map[u64]bool{}
	for path in project.visible_worktree_paths {
		mut selected := -1
		mut selected_depth := -1
		mut selected_id := u64(0)
		for i in 0 .. project.repositories.len {
			repo := project.repositories[i].get()
			if !path_has_prefix(&path, &repo.work_directory_abs_path) { continue }
			depth := path_components(&repo.work_directory_abs_path).len
			if depth > selected_depth || (depth == selected_depth && repo.id > selected_id) {
				selected = i
				selected_depth = depth
				selected_id = repo.id
			}
		}
		if selected < 0 {
			non_git_paths << path.clone()
		} else if selected_id !in seen {
			seen[selected_id] = true
			git_repos << project.repositories[selected].clone()
		}
	}
	return git_repos, non_git_paths
}

pub fn resolve_worktree_branch_target(target &NewWorktreeBranchTarget) ?string {
	return match target.kind {
		.current_branch { none }
		.existing_branch { target.name.clone() }
		.remote_branch { 'refs/remotes/${target.remote_name}/${target.branch_name}' }
	}
}

pub struct RemoteBranchBorrow['a] {
pub:
	remote_name &'a string
	branch_name &'a string
}

pub fn remote_branch_to_fetch['a](target &'a NewWorktreeBranchTarget) ?RemoteBranchBorrow['a] {
	if target.kind != .remote_branch { return none }
	return RemoteBranchBorrow{ remote_name: &target.remote_name, branch_name: &target.branch_name }
}

pub fn create_worktree_askpass_delegate(workspace arc.Weak[WorkspaceIdentity], operation string, window WindowHandle) AskPassDelegate {
	return AskPassDelegate{ workspace: workspace, operation: operation, window: window }
}

pub fn (delegate &AskPassDelegate) prompt(prompt CredentialPrompt, mut host Host) {
	mut workspace := delegate.workspace.upgrade() or { return }
	defer { workspace.drop() }
	host.show_askpass_modal(workspace.get(), delegate.window, delegate.operation.clone(), prompt) or {}
}

pub fn fetch_remote_for_worktree_base(repositories &[]arc.Arc[Repository], remote_name string, delegates []AskPassDelegate, mut host Host) ! {
	if delegates.len != repositories.len {
		return error('Unable to fetch ${remote_name}: missing credential prompt delegate')
	}
	mut receivers := []OperationReceiver{}
	for i in 0 .. repositories.len {
		receivers << host.begin_fetch(repositories[i].get(), remote_name.clone(), delegates[i])!
	}
	// join_all completes every fetch before propagating the first error.
	mut results := []OperationCompletion{}
	for receiver in receivers {
		results << host.await_operation(receiver) or { OperationCompletion{ status: .failure, error_message: err.msg() } }
	}
	for result in results {
		if result.status != .success {
			return error(if result.error_message != '' {
				result.error_message
			} else {
				'git fetch was canceled'
			})
		}
	}
}

pub fn start_worktree_creations(repositories &[]arc.Arc[Repository], requested_name ?string, existing_names &[]string, existing_paths &map[string]bool, base_ref ?string, directory &string, mut host Host) !CreationStart {
	mut infos := []CreationInfo{}
	mut remapping := []PathRemapping{}
	mut scheduled := map[string]bool{}
	mut existing_keys := map[string]bool{}
	for path in existing_paths.keys() { existing_keys[path_identity(&path)] = true }
	name := requested_name or {
		generated := host.generate_worktree_name(existing_names)!
		generated.name or { 'worktree' }
	}
	for i in 0 .. repositories.len {
		repo := repositories[i].get()
		path := host.path_for_new_linked_worktree(repo, name.clone(), directory.clone())!
		key := path_identity(&path)
		if key in existing_keys { return error('A worktree already exists at ${path}') }
		remapping << PathRemapping{ old_root: repo.work_directory_abs_path.clone(), new_root: path.clone() }
		// Only the first repository resolving to a target path creates it;
		// linked checkouts of the same repository only add path remappings.
		if key in scheduled { continue }
		receiver := host.begin_create_worktree(repo, if base := base_ref {
			base.clone()
		} else {
			none
		}, path.clone())!
		scheduled[key] = true
		infos << CreationInfo{ repository: repositories[i].clone(), path: path, receiver: receiver }
	}
	return CreationStart{ creation_infos: infos, path_remapping: remapping }
}

struct RollbackPending {
	path     string
	receiver ?OperationReceiver
}

pub fn await_and_rollback_on_failure(infos []CreationInfo, fs arc.Arc[FileSystemIdentity], mut host Host) ![]string {
	mut paths := []string{}
	mut first_error := ?string(none)
	for info in infos {
		result := host.await_operation(info.receiver) or { OperationCompletion{ status: .canceled, error_message: err.msg() } }
		match result.status {
			.success { paths << info.path.clone() }
			.failure {
				if first_error == none { first_error = result.error_message.clone() }
			}
			.canceled {
				if first_error == none { first_error = 'Worktree creation was canceled' }
			}
		}
	}
	failure := first_error or { return paths }
	// Roll back all attempted worktrees, including a failed partial creation.
	mut rollbacks := []RollbackPending{}
	for info in infos {
		receiver := host.begin_remove_worktree(info.repository.get(), info.path.clone(), true) or {
			rollbacks << RollbackPending{ path: info.path.clone() }
			continue
		}
		rollbacks << RollbackPending{ path: info.path.clone(), receiver: receiver }
	}
	mut cleanup_failures := []string{}
	for rollback in rollbacks {
		mut failed := false
		if receiver := rollback.receiver {
			result := host.await_operation(receiver) or { OperationCompletion{ status: .failure, error_message: err.msg() } }
			if result.status != .success {
				eprintln('git worktree remove failed for ${rollback.path}: ${result.error_message}')
				failed = true
			}
		} else {
			eprintln('failed to dispatch git worktree remove for ${rollback.path}')
			failed = true
		}
		if failed {
			host.remove_directory(fs.get(), rollback.path.clone(), true, true) or {
				message := '${rollback.path}: failed to remove directory: ${err}'
				eprintln(message)
				cleanup_failures << message
			}
		}
	}
	mut message := 'Failed to create worktree: ${failure}'
	if cleanup_failures.len > 0 {
		message += '\n\nFailed to clean up: ' + cleanup_failures.join(', ')
	}
	return error(message)
}

pub fn maybe_propagate_worktree_trust(source &arc.Weak[WorkspaceIdentity], destination &arc.Arc[WorkspaceIdentity], paths &[]string, mut host Host) {
	propagate_trust(source, destination, paths, mut host) or {}
	// Refresh the modal after propagation so it dismisses when no restricted
	// worktrees remain, including when the source workspace has disappeared.
	host.show_trust_security_modal(destination.get(), false) or {}
}

fn propagate_trust(source &arc.Weak[WorkspaceIdentity], destination &arc.Arc[WorkspaceIdentity], paths &[]string, mut host Host) ! {
	if host.trust_all_worktrees()! { return }
	mut original := source.upgrade() or { return }
	defer { original.drop() }
	if host.has_restricted_worktrees(original.get())! {
		host.inherit_restricted_worktrees(original.get(), destination.get())!
		return
	}
	mut worktree_ids := []u64{}
	mut seen := map[u64]bool{}
	for path in paths {
		found := host.find_worktree(destination.get(), path.clone())!
		if id := found.id {
			if id !in seen {
				seen[id] = true
				worktree_ids << id
			}
		}
	}
	if worktree_ids.len > 0 && host.trusted_store_available()! {
		host.trust_worktrees(destination.get(), worktree_ids)!
	}
}

pub struct CreationJob {
pub:
	repositories              []arc.Arc[Repository]
	non_git_paths             []string
	worktree_name             ?string
	branch_target             NewWorktreeBranchTarget
	fetch_delegates           []AskPassDelegate
	fetch_mode                RemoteBranchFetchMode
	previous_state            PreviousWorkspaceState
	workspace                 arc.Weak[WorkspaceIdentity]
	window                    ?WindowHandle
	remote_connection_options ?RemoteConnectionOptions
	fallback_focused_dock     ?DockPosition
	activate                  bool
	result                    arc.Arc[CreationCell]
	cancelled                 arc.Atomic[bool]
}

pub fn handle_create_worktree(workspace &arc.Arc[WorkspaceIdentity], action &CreateWorktreeAction, fallback ?DockPosition, mut host Host) {
	mut task := create_worktree_workspace_inner(workspace, action, fallback, .fetch, true, mut host)
	task.detach()
	snapshot := task.snapshot()
	if snapshot.status == .failure { eprintln(snapshot.error_message) }
}

pub fn create_worktree_workspace(workspace &arc.Arc[WorkspaceIdentity], action &CreateWorktreeAction, fallback ?DockPosition, mut host Host) CreationTask {
	// Agent-created worktree workspaces open in the background.
	return create_worktree_workspace_inner(workspace, action, fallback, .fetch, false, mut host)
}

pub fn create_worktree_workspace_inner(workspace &arc.Arc[WorkspaceIdentity], action &CreateWorktreeAction, fallback ?DockPosition, fetch_mode RemoteBranchFetchMode, activate bool, mut host Host) CreationTask {
	snapshot := host.workspace_snapshot(workspace.get()) or { return ready_creation_error(err.msg()) }
	if snapshot.project.repositories.len == 0 {
		return ready_creation_error('create_worktree: no git repository in the project')
	}
	if snapshot.project.is_via_collab {
		return ready_creation_error('create_worktree: not supported in collab projects')
	}
	// A concurrent creation is a hard error for callers receiving the task;
	// the action wrapper detaches and logs it just as the Rust implementation.
	if snapshot.active_creation != none {
		return ready_creation_error('A worktree creation is already in progress')
	}
	previous := host.capture_state(workspace.get(), fallback) or { return ready_creation_error(err.msg()) }
	repositories, non_git := classify_worktrees(&snapshot.project)
	if repositories.len == 0 {
		message := 'No git repositories found in the project'
		host.show_error_toast(workspace.get(), 'worktree create', message.clone()) or {}
		return ready_creation_error(message)
	}
	if snapshot.project.remote_connection_options != none && snapshot.project.remote_client_disconnected {
		message := 'Cannot create worktree: remote connection is not active'
		host.show_error_toast(workspace.get(), 'worktree create', message.clone()) or {}
		return ready_creation_error(message)
	}
	mut delegates := []AskPassDelegate{}
	if fetch_mode.should_fetch() {
		if remote := remote_branch_to_fetch(&action.branch_target) {
			window := snapshot.window or { return ready_creation_error('No window handle available for credential prompt') }
			for _ in repositories {
				delegates << create_worktree_askpass_delegate(workspace.downgrade(), 'git fetch ${*remote.remote_name}', window)
			}
		}
	}
	label := action.worktree_name or { 'worktree' }
	host.set_active_creation(workspace.get(), label, false) or { return ready_creation_error(err.msg()) }
	task := new_creation_task()
	job := CreationJob{
		repositories:              repositories
		non_git_paths:             non_git
		worktree_name:             if name := action.worktree_name {
			name.clone()
		} else {
			none
		}
		branch_target:             action.branch_target.clone()
		fetch_delegates:           delegates
		fetch_mode:                fetch_mode
		previous_state:            previous
		workspace:                 workspace.downgrade()
		window:                    snapshot.window
		remote_connection_options: if remote := snapshot.project.remote_connection_options {
			remote.clone()
		} else {
			none
		}
		fallback_focused_dock:     fallback
		activate:                  activate
		result:                    task.result.clone()
		cancelled:                 task.cancelled.clone()
	}
	host.enqueue_creation(job) or {
		task.result.get().complete(none, false, err.msg(), none)
		host.set_active_creation(workspace.get(), none, false) or {}
	}
	return task
}

pub fn (job CreationJob) execute(mut host Host) {
	if job.cancelled.load() {
		job.result.get().cancel()
		return
	}
	created := do_create_worktree(&job, mut host) or {
		if job.cancelled.load() {
			job.result.get().cancel()
			return
		}
		eprintln('Failed to create worktree: ${err}')
		mut fetch_failure := ?WorktreeFetchError(none)
		if err is WorktreeFetchError {
			fetch_failure = WorktreeFetchError{ remote_name: err.remote_name.clone(), branch_name: err.branch_name.clone(), cause: err.cause.clone() }
		}
		if mut workspace := job.workspace.upgrade() {
			defer { workspace.drop() }
			host.set_active_creation(workspace.get(), none, false) or {}
			if failure := clone_fetch_failure(&fetch_failure) {
				toast := new_fetch_failed_toast(job.workspace.clone(), if name := job.worktree_name {
					name.clone()
				} else {
					none
				}, job.branch_target.clone(), job.fallback_focused_dock, &failure, mut host) or {
					job.result.get().complete(none, false, failure.msg(), fetch_failure)
					return
				}
				host.toggle_fetch_failed_toast(workspace.get(), toast) or {}
			} else {
				host.show_error_toast(workspace.get(), 'worktree create', err.msg()) or {}
			}
		}
		job.result.get().complete(none, false, err.msg(), fetch_failure)
		return
	}
	job.result.get().complete(created.workspace, created.consolidated_worktrees, '', none)
}

pub struct SwitchJob {
pub:
	worktree_path             string
	git_work_dirs             []string
	non_git_paths             []string
	previous_state            PreviousWorkspaceState
	workspace                 arc.Weak[WorkspaceIdentity]
	window                    ?WindowHandle
	remote_connection_options ?RemoteConnectionOptions
}

pub fn handle_switch_worktree(workspace &arc.Arc[WorkspaceIdentity], action &SwitchWorktreeAction, fallback ?DockPosition, mut host Host) {
	snapshot := host.workspace_snapshot(workspace.get()) or {
		eprintln(err.msg())
		return
	}
	if snapshot.project.repositories.len == 0 {
		eprintln('switch_to_worktree: no git repository in the project')
		return
	}
	if snapshot.project.is_via_collab {
		eprintln('switch_to_worktree: not supported in collab projects')
		return
	}
	// Guard against concurrent creation.
	if snapshot.active_creation != none { return }
	previous := host.capture_state(workspace.get(), fallback) or {
		eprintln(err.msg())
		return
	}
	repositories, non_git := classify_worktrees(&snapshot.project)
	mut work_dirs := []string{}
	for i in 0 .. repositories.len {
		work_dirs << repositories[i].get().work_directory_abs_path.clone()
	}
	host.set_active_creation(workspace.get(), action.display_name.clone(), true) or {
		eprintln(err.msg())
		return
	}
	host.enqueue_switch(SwitchJob{
		worktree_path:             action.path.clone()
		git_work_dirs:             work_dirs
		non_git_paths:             non_git
		previous_state:            previous
		workspace:                 workspace.downgrade()
		window:                    snapshot.window
		remote_connection_options: if remote := snapshot.project.remote_connection_options {
			remote.clone()
		} else {
			none
		}
	}) or {
		host.set_active_creation(workspace.get(), none, false) or {}
		eprintln(err.msg())
	}
}

pub fn (job SwitchJob) execute(mut host Host) {
	_ := do_switch_worktree(&job, mut host) or {
		eprintln('Failed to switch worktree: ${err}')
		if mut workspace := job.workspace.upgrade() {
			defer { workspace.drop() }
			host.set_active_creation(workspace.get(), none, false) or {}
			host.show_error_toast(workspace.get(), 'worktree switch', err.msg()) or {}
		}
		return
	}
}

pub fn do_create_worktree(job &CreationJob, mut host Host) !CreatedWorktreeWorkspace {
	ensure_creation_live(job)!
	// List existing worktrees from every repository to detect name collisions.
	mut listings := []OperationReceiver{}
	for i in 0 .. job.repositories.len {
		listings << host.begin_list_worktrees(job.repositories[i].get())!
	}
	directory := host.worktree_directory_setting()!
	mut existing_names := []string{}
	mut existing_paths := map[string]bool{}
	for listing in listings {
		result := host.await_worktrees(listing) or { continue }
		ensure_creation_live(job)!
		if result.status == .failure {
			eprintln(result.error_message)
			continue
		}
		if result.status == .canceled { continue }
		for worktree in result.worktrees {
			if name := parent_file_name(&worktree.path) { existing_names << name }
			existing_paths[worktree.path] = true
		}
	}
	if job.fetch_mode.should_fetch() {
		if remote := remote_branch_to_fetch(&job.branch_target) {
			fetch_remote_for_worktree_base(&job.repositories, remote.remote_name.clone(), job.fetch_delegates.clone(), mut host) or {
				return WorktreeFetchError{ remote_name: remote.remote_name.clone(), branch_name: remote.branch_name.clone(), cause: FailureSource{ display: err.msg(), pretty: err.msg() } }
			}
		}
	}
	ensure_creation_live(job)!
	base := resolve_worktree_branch_target(&job.branch_target)
	start := start_worktree_creations(&job.repositories, if name := job.worktree_name {
		name.clone()
	} else {
		none
	}, &existing_names, &existing_paths, base, &directory, mut host)!
	fs := host.global_fs()!
	mut creation_repos := []arc.Arc[Repository]{}
	mut creation_paths := []string{}
	for info in start.creation_infos {
		creation_repos << info.repository.clone()
		creation_paths << info.path.clone()
	}
	created_paths := await_and_rollback_on_failure(start.creation_infos, fs, mut host)!
	ensure_creation_live(job)!
	// Archival eligibility recording is non-fatal; unrecorded worktrees simply
	// cannot be automatically archived by thread cleanup.
	for i in 0 .. creation_repos.len {
		host.record_created_worktree(creation_repos[i].get(), creation_paths[i].clone(), if remote := job.remote_connection_options {
			remote.clone()
		} else {
			none
		}) or { eprintln(err.msg()) }
		ensure_creation_live(job)!
	}
	consolidated := start.path_remapping.len > created_paths.len
	mut all_paths := created_paths.clone()
	all_paths << job.non_git_paths.clone()
	workspace := open_worktree_workspace(OpenWorktreeInput{
		all_paths:                 all_paths
		path_remapping:            start.path_remapping
		non_git_paths:             job.non_git_paths.clone()
		has_non_git:               job.non_git_paths.len > 0
		previous_state:            job.previous_state.clone()
		workspace:                 job.workspace.clone()
		window:                    job.window
		remote_connection_options: if remote := job.remote_connection_options {
			remote.clone()
		} else {
			none
		}
		operation:                 .create
		activate:                  job.activate
		cancelled:                 job.cancelled.clone()
	}, mut host)!
	return CreatedWorktreeWorkspace{ workspace: workspace, consolidated_worktrees: consolidated }
}

pub fn switch_worktree_paths(worktree_path &string, non_git_paths &[]string) []string {
	mut paths := [worktree_path.clone()]
	paths << non_git_paths.clone()
	return paths
}

pub fn do_switch_worktree(job &SwitchJob, mut host Host) !arc.Arc[WorkspaceIdentity] {
	mut remapping := []PathRemapping{}
	for root in job.git_work_dirs {
		remapping << PathRemapping{ old_root: root.clone(), new_root: job.worktree_path.clone() }
	}
	return open_worktree_workspace(OpenWorktreeInput{
		all_paths:                 switch_worktree_paths(&job.worktree_path, &job.non_git_paths)
		path_remapping:            remapping
		non_git_paths:             job.non_git_paths.clone()
		has_non_git:               job.non_git_paths.len > 0
		previous_state:            job.previous_state.clone()
		workspace:                 job.workspace.clone()
		window:                    job.window
		remote_connection_options: if remote := job.remote_connection_options {
			remote.clone()
		} else {
			none
		}
		operation:                 .switch
		activate:                  true
	}, mut host)
}

pub struct OpenWorktreeInput {
pub:
	all_paths                 []string
	path_remapping            []PathRemapping
	non_git_paths             []string
	has_non_git               bool
	previous_state            PreviousWorkspaceState
	workspace                 arc.Weak[WorkspaceIdentity]
	window                    ?WindowHandle
	remote_connection_options ?RemoteConnectionOptions
	operation                 WorktreeOperation
	activate                  bool
	cancelled                 arc.Atomic[bool] = arc.new_atomic(false)
}

pub fn remap_path(original &string, mappings &[]PathRemapping, non_git_paths &[]string) ?string {
	mut best := ?string(none)
	mut best_depth := -1
	for mapping in mappings {
		if relative := strip_path_prefix(original, &mapping.old_root) {
			depth := path_components(&mapping.old_root).len
			// Iterator::max_by_key selects the last entry for equal depths.
			if depth >= best_depth {
				best_depth = depth
				best = join_relative(&mapping.new_root, &relative)
			}
		}
	}
	if result := best { return result }
	for path in non_git_paths { if path_has_prefix(original, path) { return original.clone() } }
	return none
}

pub fn remapped_open_paths(previous &PreviousWorkspaceState, mappings &[]PathRemapping, non_git_paths &[]string) []string {
	active := if path := previous.active_file_path {
		remap_path(&path, mappings, non_git_paths)
	} else {
		none
	}
	mut paths := []string{}
	mut seen := map[string]bool{}
	for path in previous.open_file_paths {
		if remapped := remap_path(&path, mappings, non_git_paths) {
			is_active := optional_path_equals(&active, &remapped)
			key := path_identity(&remapped)
			if !is_active && key !in seen {
				seen[key] = true
				paths << remapped
			}
		}
	}
	if current := active {
		if path_identity(&current) !in seen { paths << current }
	}
	return paths
}

pub struct OpenPathsJob {
pub:
	workspace    arc.Weak[WorkspaceIdentity]
	receiver     OperationReceiver
	focus_center bool
}

pub fn (job OpenPathsJob) execute(mut host Host) {
	results := host.await_open_paths(job.receiver) or {
		eprintln(err.msg())
		return
	}
	for result in results { if result.status != .success { eprintln(result.error_message) } }
	if job.focus_center {
		if mut workspace := job.workspace.upgrade() {
			defer { workspace.drop() }
			host.focus_center_pane(workspace.get()) or { eprintln(err.msg()) }
		}
	}
}

pub fn open_worktree_workspace(input OpenWorktreeInput, mut host Host) !arc.Arc[WorkspaceIdentity] {
	ensure_open_live(&input.cancelled)!
	window := input.window or { return error('No window handle available for workspace creation') }
	is_create := input.operation == .create
	// Background creation is a clean checkout. Dock and file state transfer
	// applies only to a foreground creation, never to switching or background.
	transfer := is_create && input.activate
	operation := host.begin_open_workspace(OpenWorkspaceRequest{
		window:                    window
		paths:                     input.all_paths.clone()
		remote_connection_options: if remote := input.remote_connection_options {
			remote.clone()
		} else {
			none
		}
		initial_dock_structure:    if transfer {
			input.previous_state.dock_structure.clone()
		} else {
			none
		}
		source_for_transfer:       if transfer { input.workspace.clone() } else { none }
	})!
	new_workspace := host.await_workspace(operation.receiver) or {
		host.dismiss_connection_modal(operation.modal_workspace.get()) or {}
		return err
	}
	host.dismiss_connection_modal(operation.modal_workspace.get()) or {}
	ensure_open_live(&input.cancelled)!
	host.wait_panels(new_workspace.get()) or { eprintln(err.msg()) }
	host.wait_initial_scan(new_workspace.get())!
	ensure_open_live(&input.cancelled)!
	repositories := host.repositories(new_workspace.get())!
	mut barriers := []OperationReceiver{}
	for i in 0 .. repositories.len { barriers << host.begin_barrier(repositories[i].get())! }
	for barrier in barriers { _ := host.await_operation(barrier) or { continue } }
	ensure_open_live(&input.cancelled)!
	maybe_propagate_worktree_trust(&input.workspace, &new_workspace, &input.all_paths, mut host)
	ensure_open_live(&input.cancelled)!
	if transfer {
		if input.has_non_git {
			host.show_info_toast(new_workspace.get(), 'Some project folders are not git repositories. They were included as-is without creating a worktree.')!
		}
		paths := remapped_open_paths(&input.previous_state, &input.path_remapping, &input.non_git_paths)
		if paths.len > 0 {
			receiver := host.begin_open_paths(new_workspace.get(), paths, false)!
			host.enqueue_open_paths(OpenPathsJob{ workspace: new_workspace.downgrade(), receiver: receiver, focus_center: input.previous_state.focused_dock == none })!
		}
	}
	// Clear the source title-bar loading indicator before activating or adding
	// the newly opened workspace to the retained tab collection.
	if mut source := input.workspace.upgrade() {
		defer { source.drop() }
		host.set_active_creation(source.get(), none, false) or {}
	}
	if input.activate {
		host.activate_workspace(window, new_workspace.clone(), if transfer {
			input.workspace.clone()
		} else {
			none
		})!
	} else {
		host.add_workspace(window, new_workspace.clone())!
	}
	if is_create {
		// Setup hooks run for both foreground and background worktree creation.
		host.run_create_worktree_tasks(new_workspace.get())!
		if input.activate {
			if dock := input.previous_state.focused_dock {
				host.focus_active_panel(new_workspace.get(), dock)!
			}
		}
	}
	return new_workspace
}

fn clone_fetch_failure(value ?&WorktreeFetchError) ?WorktreeFetchError {
	if failure := value { return failure.clone() }
	return none
}

fn optional_path_equals(value ?&string, text &string) bool {
	if current := value { return path_identity(current) == path_identity(text) }
	return false
}

fn ensure_creation_live(job &CreationJob) ! {
	if job.cancelled.load() { return error('Worktree creation was canceled') }
}

fn ensure_open_live(cancelled &arc.Atomic[bool]) ! {
	if cancelled.load() { return error('Worktree creation was canceled') }
}

fn path_identity(path &string) string {
	mut encoded := []string{}
	for component in path_components(path) { encoded << '${component.len}:${component}' }
	return encoded.join('|')
}
