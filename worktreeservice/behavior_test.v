module worktreeservice

import sync.arc

struct TestHost {
mut:
	project                ProjectSnapshot
	previous               PreviousWorkspaceState
	active                 ?string
	paths                  map[u64]string
	completions            map[u64]OperationCompletion
	next_id                u64 = 100
	creation_jobs          []CreationJob
	fetch_toasts           []WorktreeFetchFailedToast
	events                 []string
	created                []string
	removed                []string
	fs_removed             []string
	create_errors          map[u64]string
	remove_errors          map[string]string
	remove_dispatch_errors map[string]bool
	fs_errors              map[string]string
	requested_names        []string
	fetch_error            string
	cancel_after_record    ?arc.Atomic[bool]
	opened_roots           []string
	opened_files           []string
	initialized_dock       bool
	transferred_source     bool
	restricted             bool
	trust_all              bool
	trusted_ids            []u64
	worktree_ids           map[string]u64
	activated              bool
	added                  bool
	hooks                  int
	focused_center         bool
	focused_panel          ?DockPosition
	new_workspace          arc.Arc[WorkspaceIdentity]
	modal_workspace        arc.Arc[WorkspaceIdentity]
}

fn new_test_host() TestHost {
	return TestHost{ new_workspace: arc.new(WorkspaceIdentity{ id: 20 }), modal_workspace: arc.new(WorkspaceIdentity{ id: 10 }) }
}

fn (mut host TestHost) receiver(result OperationCompletion) OperationReceiver {
	host.next_id++
	host.completions[host.next_id] = result
	return new_operation_receiver(host.next_id)
}

fn (mut host TestHost) workspace_snapshot(_ &WorkspaceIdentity) !WorkspaceSnapshot {
	return WorkspaceSnapshot{
		project:         host.project.clone()
		active_creation: if active := host.active {
			active.clone()
		} else {
			none
		}
		window:          WindowHandle{ id: 1 }
	}
}

fn (mut host TestHost) capture_state(_ &WorkspaceIdentity, _ ?DockPosition) !PreviousWorkspaceState {
	return host.previous.clone()
}

fn (mut host TestHost) set_active_creation(_ &WorkspaceIdentity, label ?string, switching bool) ! {
	host.active = label
	host.events << if switching { 'active:switch' } else { 'active:create_or_clear' }
}

fn (mut host TestHost) enqueue_creation(job CreationJob) ! { host.creation_jobs << job }

fn (mut host TestHost) enqueue_switch(job SwitchJob) ! { job.execute(mut host) }

fn (mut host TestHost) enqueue_open_paths(job OpenPathsJob) ! { job.execute(mut host) }

fn (mut host TestHost) begin_fetch(repository &Repository, remote_name string, _ AskPassDelegate) !OperationReceiver {
	host.events << 'fetch:${repository.id}:${remote_name}'
	return host.receiver(OperationCompletion{
		status:        if host.fetch_error == '' {
			.success
		} else {
			.failure
		}
		error_message: host.fetch_error.clone()
	})
}

fn (mut host TestHost) await_operation(receiver OperationReceiver) !OperationCompletion {
	host.events << 'await:${receiver.id}'
	return (host.completions[receiver.id] or { OperationCompletion{} }).clone()
}

fn (mut host TestHost) begin_list_worktrees(repository &Repository) !OperationReceiver {
	host.events << 'list:${repository.id}'
	return host.receiver(OperationCompletion{})
}

fn (mut host TestHost) await_worktrees(_ OperationReceiver) !WorktreesCompletion {
	return WorktreesCompletion{}
}

fn (mut host TestHost) worktree_directory_setting() !string { return '../worktrees' }

fn (mut host TestHost) path_for_new_linked_worktree(repository &Repository, name string, _ string) !string {
	host.requested_names << name
	return host.paths[repository.id] or { error('missing test path') }
}

fn (mut host TestHost) begin_create_worktree(repository &Repository, _ ?string, path string) !OperationReceiver {
	host.created << path.clone()
	message := host.create_errors[repository.id] or { '' }
	return host.receiver(OperationCompletion{
		status:        if message == '' {
			.success
		} else {
			.failure
		}
		error_message: message
	})
}

fn (mut host TestHost) begin_remove_worktree(_ &Repository, path string, force bool) !OperationReceiver {
	assert force
	host.removed << path.clone()
	if path in host.remove_dispatch_errors { return error('context closed') }
	message := host.remove_errors[path] or { '' }
	return host.receiver(OperationCompletion{
		status:        if message == '' {
			.success
		} else {
			.failure
		}
		error_message: message
	})
}

fn (mut host TestHost) global_fs() !arc.Arc[FileSystemIdentity] {
	return arc.new(FileSystemIdentity{ id: 1 })
}

fn (mut host TestHost) remove_directory(_ &FileSystemIdentity, path string, recursive bool, ignore_if_missing bool) ! {
	assert recursive && ignore_if_missing
	host.fs_removed << path.clone()
	if message := host.fs_errors[path] { return error(message) }
}

fn (mut host TestHost) record_created_worktree(_ &Repository, path string, _ ?RemoteConnectionOptions) ! {
	host.events << 'record:${path}'
	if signal := host.cancel_after_record { signal.store(true) }
}

fn (mut host TestHost) begin_open_workspace(request OpenWorkspaceRequest) !OpenWorkspaceOperation {
	assert request.open_mode == 'add'
	host.opened_roots = request.paths
	host.initialized_dock = request.initial_dock_structure != none
	host.transferred_source = request.source_for_transfer != none
	host.events << 'begin_open'
	return OpenWorkspaceOperation{ receiver: host.receiver(OperationCompletion{}), modal_workspace: host.modal_workspace.clone() }
}

fn (mut host TestHost) await_workspace(_ OperationReceiver) !arc.Arc[WorkspaceIdentity] {
	return host.new_workspace.clone()
}

fn (mut host TestHost) dismiss_connection_modal(_ &WorkspaceIdentity) ! {
	host.events << 'dismiss_connection_modal'
}

fn (mut host TestHost) wait_panels(_ &WorkspaceIdentity) ! { host.events << 'panels' }

fn (mut host TestHost) wait_initial_scan(_ &WorkspaceIdentity) ! { host.events << 'scan' }

fn (mut host TestHost) repositories(_ &WorkspaceIdentity) ![]arc.Arc[Repository] {
	return []arc.Arc[Repository]{}
}

fn (mut host TestHost) trust_all_worktrees() !bool { return host.trust_all }

fn (mut host TestHost) has_restricted_worktrees(_ &WorkspaceIdentity) !bool {
	return host.restricted
}

fn (mut host TestHost) inherit_restricted_worktrees(_ &WorkspaceIdentity, _ &WorkspaceIdentity) ! {
	host.events << 'inherit_restriction'
}

fn (mut host TestHost) find_worktree(_ &WorkspaceIdentity, path string) !OptionalWorktreeId {
	return OptionalWorktreeId{ id: if id := host.worktree_ids[path] { id } else { none } }
}

fn (mut host TestHost) trusted_store_available() !bool { return true }

fn (mut host TestHost) trust_worktrees(_ &WorkspaceIdentity, ids []u64) ! { host.trusted_ids = ids }

fn (mut host TestHost) show_trust_security_modal(_ &WorkspaceIdentity, prompt bool) ! {
	assert !prompt
	host.events << 'trust_modal'
}

fn (mut host TestHost) show_info_toast(_ &WorkspaceIdentity, message string) ! {
	host.events << message
}

fn (mut host TestHost) begin_open_paths(_ &WorkspaceIdentity, paths []string, focus bool) !OperationReceiver {
	assert !focus
	host.opened_files = paths
	return host.receiver(OperationCompletion{})
}

fn (mut host TestHost) await_open_paths(_ OperationReceiver) ![]OperationCompletion {
	return []OperationCompletion{}
}

fn (mut host TestHost) focus_center_pane(_ &WorkspaceIdentity) ! { host.focused_center = true }

fn (mut host TestHost) activate_workspace(_ WindowHandle, _ arc.Arc[WorkspaceIdentity], _ ?arc.Weak[WorkspaceIdentity]) ! {
	host.activated = true
}

fn (mut host TestHost) add_workspace(_ WindowHandle, _ arc.Arc[WorkspaceIdentity]) ! {
	host.added = true
}

fn (mut host TestHost) run_create_worktree_tasks(_ &WorkspaceIdentity) ! { host.hooks++ }

fn (mut host TestHost) focus_active_panel(_ &WorkspaceIdentity, dock DockPosition) ! {
	host.focused_panel = dock
}

fn (mut host TestHost) show_error_toast(_ &WorkspaceIdentity, operation string, message string) ! {
	host.events << 'error:${operation}:${message}'
}

fn (mut host TestHost) toggle_fetch_failed_toast(_ &WorkspaceIdentity, toast WorktreeFetchFailedToast) ! {
	host.fetch_toasts << toast
}

fn (mut host TestHost) new_focus_handle() !arc.Arc[FocusHandle] {
	return arc.new(FocusHandle{ id: 1 })
}

fn (mut host TestHost) dismiss_toast(_ &FocusHandle) ! { host.events << 'dismiss_toast' }

fn (mut host TestHost) open_output(_ &WorkspaceIdentity, operation string, output string) ! {
	host.events << '${operation}:${output}'
}

fn (mut host TestHost) show_askpass_modal(_ &WorkspaceIdentity, _ WindowHandle, operation string, prompt CredentialPrompt) ! {
	host.events << 'askpass:${operation}:${prompt.prompt}'
}

fn repository(id u64, path string) arc.Arc[Repository] {
	return arc.new(Repository{ id: id, work_directory_abs_path: path })
}

fn test_branch_options_and_component_classification() {
	name := 'refs/remotes/origin/feature/topic'
	parsed := parse_remote_branch_name(&name) or { panic('parse') }
	assert parsed.remote_name == 'origin' && parsed.branch_name == 'feature/topic'
	assert parsed.display_name() == 'origin/feature/topic'
	bad := 'origin/'
	assert parse_remote_branch_name(&bad) == none
	current := 'feature/topic'
	assert worktree_create_targets(false, parsed.clone(), &current).len == 1
	assert worktree_create_targets(false, parsed.clone(), none).len == 2
	assert worktree_create_targets(true, parsed.clone(), none)[0].branch_label(true, none) == 'current branches'
	remote := NewWorktreeBranchTarget{ kind: .remote_branch, remote_name: 'origin', branch_name: 'main' }
	assert resolve_worktree_branch_target(&remote) or { '' } == 'refs/remotes/origin/main'
	project := ProjectSnapshot{
		repositories:           [repository(1, '/repo'), repository(2, '/repo/nested'),
			repository(3, '/repo/nested')]
		visible_worktree_paths: ['/repo/nested/a', '/repo/file', '/repo/nested/b', '/repository',
			'/plain', '/plain']
	}
	repos, other := classify_worktrees(&project)
	assert repos.len == 2
	assert repos[0].get().id == 3 && repos[1].get().id == 1
	assert other == ['/repository', '/plain', '/plain']
}

fn test_deduplicated_creation_and_collision_guard() {
	mut host := new_test_host()
	host.paths = {
		u64(1): '/new/repo'
		u64(2): '/new//repo'
		u64(3): '/new/other'
	}
	repos := [repository(1, '/main'), repository(2, '/linked'), repository(3, '/other')]
	names := []string{}
	existing := map[string]bool{}
	directory := '../worktrees'
	start := start_worktree_creations(&repos, none, &names, &existing, none, &directory, mut host) or { panic(err) }
	assert start.creation_infos.len == 2 && start.path_remapping.len == 3
	assert host.requested_names.len == 3
	assert host.requested_names[0].contains('-')
	assert host.requested_names[0] == host.requested_names[1]
	assert host.requested_names[0] == host.requested_names[2]
	assert host.created == ['/new/repo', '/new/other']
	paths := await_and_rollback_on_failure(start.creation_infos, arc.new(FileSystemIdentity{}), mut host) or { panic(err) }
	assert paths == ['/new/repo', '/new/other']
	collision := {
		'/new/./repo': true
	}
	_ := start_worktree_creations(&repos, 'chosen', &names, &collision, none, &directory, mut host) or {
		assert host.requested_names.last() == 'chosen'
		assert err.msg() == 'A worktree already exists at /new/repo'
		return
	}
	assert false
}

fn test_rollback_awaits_all_and_reports_filesystem_cleanup_failure() {
	mut host := new_test_host()
	host.paths = {
		u64(1): '/a'
		u64(2): '/b'
		u64(3): '/c'
	}
	host.create_errors[2] = 'permission denied'
	host.remove_errors['/a'] = 'git locked'
	host.remove_dispatch_errors['/c'] = true
	host.fs_errors['/c'] = 'read-only filesystem'
	repos := [repository(1, '/old/a'), repository(2, '/old/b'), repository(3, '/old/c')]
	names := []string{}
	existing := map[string]bool{}
	directory := '../worktrees'
	start := start_worktree_creations(&repos, 'topic', &names, &existing, none, &directory, mut host) or { panic(err) }
	_ := await_and_rollback_on_failure(start.creation_infos, arc.new(FileSystemIdentity{}), mut host) or {
		assert err.msg() == 'Failed to create worktree: permission denied\n\nFailed to clean up: /c: failed to remove directory: read-only filesystem'
		assert host.removed == ['/a', '/b', '/c']
		assert host.fs_removed == ['/a', '/c']
		assert host.events[..3] == ['await:101', 'await:102', 'await:103']
		return
	}
	assert false
}

fn test_file_remapping_uses_deepest_root_and_active_last() {
	mappings := [PathRemapping{ old_root: '/repo', new_root: '/new' },
		PathRemapping{ old_root: '/repo/sub', new_root: '/nested' },
		PathRemapping{ old_root: '/repo/sub', new_root: '/nested-last' }]
	other := ['/plain']
	previous := PreviousWorkspaceState{
		active_file_path: '/repo/a'
		open_file_paths:  [
			'/repo/a',
			'/repo/sub/b',
			'/repo/sub/b',
			'/plain/a',
			'/plainish/x',
			'/unrelated',
			'/repo/c',
		]
	}
	assert remapped_open_paths(&previous, &mappings, &other) == ['/nested-last/b', '/plain/a',
		'/new/c', '/new/a']
	path := '/next'
	assert switch_worktree_paths(&path, &other) == ['/next', '/plain']
	equivalent := PreviousWorkspaceState{
		active_file_path: '/plain//a'
		open_file_paths:  [
			'/plain/a',
			'/plain/b',
			'/plain//b',
			'/plain/./b',
		]
	}
	assert remapped_open_paths(&equivalent, &mappings, &other) == ['/plain/b', '/plain//a']
	$if !windows {
		root := '/new\\'
		relative := ['file']
		assert join_relative(&root, &relative) == '/new\\/file'
		invalid := '/root/' + [u8(255)].bytestr() + '/repo'
		assert parent_file_name(&invalid) == none
		colon := '/root/name:/repo'
		assert parent_file_name(&colon) or { '' } == 'name:'
	}
}

fn test_foreground_background_and_switch_opening_rules() {
	source := arc.new(WorkspaceIdentity{ id: 1 })
	for operation in [WorktreeOperation.create, WorktreeOperation.switch] {
		for activate in [false, true] {
			mut host := new_test_host()
			host.worktree_ids = {
				'/new':   u64(7)
				'/plain': u64(7)
			}
			input := OpenWorktreeInput{
				all_paths:      ['/new', '/plain']
				path_remapping: [PathRemapping{ old_root: '/old', new_root: '/new' }]
				non_git_paths:  ['/plain']
				has_non_git:    true
				previous_state: PreviousWorkspaceState{
					active_file_path: '/old/a'
					open_file_paths:  [
						'/old/a',
						'/plain/b',
					]
				}
				workspace:      source.downgrade()
				window:         WindowHandle{ id: 1 }
				operation:      operation
				activate:       activate
			}
			opened := open_worktree_workspace(input, mut host) or { panic(err) }
			assert opened.get().id == 20
			transfer := operation == .create && activate
			assert host.initialized_dock == transfer && host.transferred_source == transfer
			assert host.opened_files == if transfer { ['/plain/b', '/new/a'] } else { []string{} }
			assert host.focused_center == transfer
			assert host.activated == activate && host.added == !activate
			assert host.hooks == if operation == .create { 1 } else { 0 }
			assert host.trusted_ids == [u64(7)]
			assert host.events.contains('trust_modal')
		}
	}
	mut restricted := new_test_host()
	restricted.restricted = true
	paths := ['/new']
	weak := source.downgrade()
	destination := restricted.new_workspace.clone()
	maybe_propagate_worktree_trust(&weak, &destination, &paths, mut restricted)
	assert restricted.events == ['inherit_restriction', 'trust_modal']
	assert restricted.trusted_ids.len == 0
}

fn test_background_creation_task_consolidation_and_fetch_retry() {
	source := arc.new(WorkspaceIdentity{ id: 1 })
	mut host := new_test_host()
	host.project = ProjectSnapshot{
		repositories:           [repository(1, '/repo'), repository(2, '/linked')]
		visible_worktree_paths: [
			'/repo',
			'/linked',
			'/plain',
		]
	}
	host.paths = {
		u64(1): '/new/repo'
		u64(2): '/new/repo'
	}
	action := CreateWorktreeAction{ branch_target: NewWorktreeBranchTarget{ kind: .remote_branch, remote_name: 'origin', branch_name: 'main' } }
	mut task := create_worktree_workspace(&source, &action, none, mut host)
	assert task.snapshot().status == .pending && host.creation_jobs.len == 1
	job := host.creation_jobs.pop()
	job.execute(mut host)
	result := task.snapshot()
	assert result.status == .success && result.consolidated_worktrees
	assert host.created == ['/new/repo']
	assert host.opened_roots == ['/new/repo', '/plain']
	assert host.added && !host.activated && host.opened_files.len == 0
	assert host.hooks == 1
	task.detach()
	mut failed_host := new_test_host()
	failed_host.project = host.project.clone()
	failed_host.paths = host.paths.clone()
	failed_host.fetch_error = 'credentials rejected'
	mut failed_task := create_worktree_workspace(&source, &action, none, mut failed_host)
	failed_job := failed_host.creation_jobs.pop()
	failed_job.execute(mut failed_host)
	assert failed_task.snapshot().status == .failure
	assert failed_host.fetch_toasts.len == 1 && failed_host.created.len == 0
	toast := failed_host.fetch_toasts.pop()
	assert !toast.auto_dismiss() && toast.action() == none
	element := toast.render()
	retry := element.children[2].click_action() or { panic('missing retry') }
	retry.invoke(mut failed_host)
	assert failed_host.creation_jobs.len == 1
	retry_job := failed_host.creation_jobs.pop()
	assert retry_job.fetch_mode == .use_local && retry_job.activate
	retry_job.execute(mut failed_host)
	assert failed_host.activated && failed_host.created == ['/new/repo']
	failed_task.detach()
}

fn test_dropped_task_cancels_queued_job() {
	source := arc.new(WorkspaceIdentity{ id: 1 })
	mut host := new_test_host()
	host.project = ProjectSnapshot{ repositories: [repository(1, '/repo')], visible_worktree_paths: ['/repo'] }
	host.paths = {
		u64(1): '/new/repo'
	}
	action := CreateWorktreeAction{}
	mut task := create_worktree_workspace(&source, &action, none, mut host)
	mut state := task.result.clone()
	task.drop()
	job := host.creation_jobs.pop()
	job.execute(mut host)
	assert state.get().snapshot().status == .canceled
	assert host.created.len == 0
	state.drop()
}

fn (mut _ TestHost) begin_barrier(_ &Repository) !OperationReceiver {
	return error('unexpected test dependency: begin_barrier')
}

fn test_cancellation_during_archival_does_not_open_workspace() {
	source := arc.new(WorkspaceIdentity{ id: 1 })
	mut host := new_test_host()
	host.project = ProjectSnapshot{ repositories: [repository(1, '/repo')], visible_worktree_paths: ['/repo'] }
	host.paths = {
		u64(1): '/new/repo'
	}
	action := CreateWorktreeAction{}
	mut task := create_worktree_workspace(&source, &action, none, mut host)
	host.cancel_after_record = task.cancelled.clone()
	job := host.creation_jobs.pop()
	job.execute(mut host)
	assert task.snapshot().status == .canceled
	assert host.created == ['/new/repo']
	assert host.opened_roots.len == 0
	assert !host.events.contains('begin_open')
	task.detach()
}

fn test_creation_cell_releases_its_nested_workspace_owner() {
	mut workspace := arc.new(WorkspaceIdentity{ id: 51 })
	assert workspace.strong_count() == 1
	mut task := new_creation_task()
	task.result.get().complete(workspace.clone(), false, '', none)
	assert workspace.strong_count() == 2
	snapshot := task.snapshot()
	assert workspace.strong_count() == 3
	drop_owned(snapshot)
	assert workspace.strong_count() == 2
	task.drop()
	assert workspace.strong_count() == 1
	workspace.drop()
}
