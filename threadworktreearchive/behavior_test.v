// SPDX-License-Identifier: GPL-3.0-or-later
module threadworktreearchive

enum NativeKind {
	entity
	host
	future
	temp_project
	temp_repo
	worktree
	remote_client
}

struct Pending implements Owned {
	token   u64
	subject u64
mut:
	requests []Request
}

struct TempProject implements Owned {
	id         u64
	repository Entity
	remote     bool
mut:
	path    string
	clients []Entity
}

struct Record implements Owned {
	subject u64
	request Request
}

struct Rule {
	kind     Operation
	nth      int = 1
	canceled bool
}

struct Fixture {
mut:
	next_id          u64 = 1
	entities         []Entity
	pending          []Pending
	temps            []TempProject
	records          []Record
	trace            []string
	logs             []string
	rules            []Rule
	counts           [64]int
	rows             []ArchiveRow
	referenced       []i64
	removed          []u64
	include_main     bool       = true
	include_worktree bool       = true
	visible          bool       = true
	linked           bool       = true
	has_main_path    bool       = true
	registered       bool       = true
	created_at       ?Timestamp = Timestamp{10, 7}
	path             string     = '/managed/topic'
	head             string     = 'original'
	head_none        bool
	branch           string = 'topic'
	branch_present   bool   = true
	active_remote    bool   = true
	connection_none  bool
	no_windows       bool
	bad_temp         bool
	exists           bool
	is_worktree      bool
	begin_fail       bool
	begin_kind       Operation
	saw_temp_alive   bool
	forgets          int
	registrations    int
	last_remote      string
}

__global (
	fx              Fixture
	native_created  [32768]int
	native_released [32768]int
	native_kinds    [32768]NativeKind
)

fn release_native(id u64) {
	native_released[int(id)]++
	for i in 0 .. fx.pending.len {
		if fx.pending[i].token == id {
			fx.pending.delete(i)
			break
		}
	}
	for i in 0 .. fx.temps.len {
		if fx.temps[i].id == id {
			fx.temps.delete(i)
			break
		}
	}
}

fn native(kind NativeKind) Resource {
	id := fx.next_id
	fx.next_id++
	native_created[int(id)]++
	native_kinds[int(id)] = kind
	return Resource{ id: id, release: release_native }
}

fn owner(index int) Entity { return fx.entities[index].clone() }

fn owner_id(index int) u64 { return fx.entities[index].id() }

fn reset() {
	fx.entities = []Entity{}
	fx.pending = []Pending{}
	fx.temps = []TempProject{}
	fx.records = []Record{}
	fx.trace = []string{}
	fx.logs = []string{}
	fx.rules = []Rule{}
	fx.counts = [64]int{}
	fx.rows = []ArchiveRow{}
	fx.referenced = []i64{}
	fx.removed = []u64{}
	fx.next_id = 1
	fx.include_main = true
	fx.include_worktree = true
	fx.visible = true
	fx.linked = true
	fx.has_main_path = true
	fx.registered = true
	fx.created_at = Timestamp{10, 7}
	fx.path = '/managed/topic'
	fx.head = 'original'
	fx.head_none = false
	fx.branch = 'topic'
	fx.branch_present = true
	fx.active_remote = true
	fx.connection_none = false
	fx.no_windows = false
	fx.bad_temp = false
	fx.exists = false
	fx.is_worktree = false
	fx.begin_fail = false
	fx.begin_kind = .worktree_created_at
	fx.saw_temp_alive = false
	fx.forgets = 0
	fx.registrations = 0
	fx.last_remote = ''
	native_created = [32768]int{}
	native_released = [32768]int{}
	native_kinds = [32768]NativeKind{}
	for _ in 0 .. 11 { fx.entities << new_entity(native(.entity)) }
}

fn finish() {
	assert fx.pending.len == 0, 'unreleased native futures: ${fx.pending.len}'
	assert fx.temps.len == 0, 'temporary projects retained: ${fx.temps.len}'
	fx.entities = []Entity{}
	for i in 0 .. native_created.len {
		assert native_created[i] == native_released[i], 'native ${i} (${native_kinds[i]}): ${native_created[i]} created,${native_released[i]} released'
	}
}

fn windows_mock(_ &Resource) []WindowRef {
	if fx.no_windows { return []WindowRef{} }
	return [WindowRef{true, owner(8)}, WindowRef{false, owner(0)}, WindowRef{true, owner(9)}]
}

fn multi_mock(_ &Resource, multi &Entity) ![]Entity {
	return if multi.id() == owner_id(8) { [owner(5), owner(6)] } else { [owner(6), owner(7)] }
}

fn project_mock(_ &Resource, workspace &Entity) Entity {
	return if workspace.id() == owner_id(7) { owner(2) } else { owner(1) }
}

fn app_mock(_ &Resource, _ &Entity) Entity { return owner(0) }

fn remote_mock(_ &Resource, project &Entity) RemoteConnection {
	if project.id() == owner_id(2) { return RemoteConnection{ present: true, identity: 'ssh' } }
	for i in 0 .. fx.temps.len {
		if fx.temps[i].id == project.id() && fx.temps[i].remote {
			return RemoteConnection{ present: true, identity: 'ssh' }
		}
	}
	return RemoteConnection{}
}

fn visible_mock(_ &Resource, project &Entity) []WorktreeSnapshot {
	if !fx.visible { return []WorktreeSnapshot{} }
	return [WorktreeSnapshot{ id: if project.id() == owner_id(2) { 22 } else { 11 }, path: fx.path.clone() }]
}

fn repositories_mock(_ &Resource, project &Entity) []Entity {
	for i in 0 .. fx.temps.len {
		if fx.temps[i].id == project.id() { return [fx.temps[i].repository.clone()] }
	}
	mut result := []Entity{}
	if fx.include_worktree { result << owner(3) }
	if fx.include_main { result << owner(4) }
	return result
}

fn snapshot_mock(_ &Resource, repository &Entity) RepositorySnapshot {
	for i in 0 .. fx.temps.len {
		if fx.temps[i].repository.id() == repository.id() {
			return RepositorySnapshot{
				root_path: if fx.bad_temp {
					'/wrong'
				} else {
					fx.temps[i].path.clone()
				}
			}
		}
	}
	if repository.id() == owner_id(4) { return RepositorySnapshot{ root_path: '/repo' } }
	return RepositorySnapshot{ linked: fx.linked, root_path: fx.path.clone(), main_repo_path: OptionalString{fx.has_main_path, '/repo'}, branch_name: OptionalString{fx.branch_present, fx.branch.clone()} }
}

fn settings_mock(_ &Resource) GitSettings {
	return GitSettings{ worktree_directory: some_string('/global-setting') }
}

fn directory_mock(_ &Resource, path &string, setting &OptionalString, style PathStyle) !string {
	assert *path == '/repo'
	assert setting.value == '/global-setting'
	assert style == .posix
	return '/managed'
}

fn prefix_mock(_ &Resource, path &string, base &string) bool {
	return *path == *base || path.starts_with(*base + '/')
}

fn recorded_mock(_ &Resource, _ &string, remote &RemoteConnection) ?Timestamp {
	fx.last_remote = remote.identity.clone()
	if !fx.registered { return none }
	return Timestamp{10, 7}
}

fn active_mock(_ &Resource, _ &RemoteConnection) bool { return fx.active_remote }

fn local_mock(_ &Resource, _ &Entity) Entity {
	project := new_entity(native(.temp_project))
	fx.temps << TempProject{ id: project.id(), repository: new_entity(native(.temp_repo)) }
	return project
}

fn remote_project_mock(_ &Resource, _ &Entity, client Entity, flag bool) Entity {
	assert !flag
	project := new_entity(native(.temp_project))
	mut clients := []Entity{}
	clients << client
	fx.temps << TempProject{ id: project.id(), repository: new_entity(native(.temp_repo)), remote: true, clients: clients }
	return project
}

fn remove_project_mock(_ &Resource, project &Entity, id u64) {
	assert project.id() != 0
	fx.removed << id
	fx.trace << 'remove:${id}'
}

fn store_mock(_ &Resource) Entity { return owner(10) }

fn entries_mock(_ &Resource, _ &Entity) []ThreadEntry {
	return [ThreadEntry{ id: 1, folder_paths: [fx.path.clone()] },
		ThreadEntry{ id: 2, folder_paths: ['/elsewhere', fx.path.clone()], remote_connection: RemoteConnection{ present: true, identity: 'ssh' } },
		ThreadEntry{ id: 3, folder_paths: ['/elsewhere'] }]
}

fn begin_mock(_ &Resource, subject u64, request Request) !Resource {
	if fx.begin_fail && request.kind == fx.begin_kind {
		drop_owned(request)
		return error('native begin failed')
	}
	resource := native(.future)
	fx.trace << 'begin:${request.kind}'
	fx.records << Record{subject, request.clone()}
	mut requests := []Request{}
	requests << request
	fx.pending << Pending{ token: resource.id, subject: subject, requests: requests }
	return resource
}

fn await_mock(_ &Resource, resource &Resource) Reply {
	for i in 0 .. fx.pending.len {
		if fx.pending[i].token == resource.id {
			return reply_for(fx.pending[i].subject, &fx.pending[i].requests[0])
		}
	}
	panic('missing pending request')
}

fn reply_for(subject u64, request &Request) Reply {
	fx.trace << 'await:${request.kind}'
	fx.counts[int(request.kind)]++
	for rule in fx.rules {
		if rule.kind == request.kind && rule.nth == fx.counts[int(request.kind)] {
			return Reply{ canceled: rule.canceled, failed: !rule.canceled, error_message: 'injected ${request.kind} failure' }
		}
	}
	match request.kind {
		.worktree_created_at { return Reply{ created_at: fx.created_at } }
		.forget_created { fx.forgets++ }
		.connect_reusing_pool {
			if !fx.connection_none {
				return Reply{ entities: [new_entity(native(.remote_client))] }
			}
		}
		.create_worktree {
			assert request.flag
			for i in 0 .. fx.temps.len {
				if fx.temps[i].id == subject { fx.temps[i].path = request.path.clone() }
			}
			return Reply{ entities: [new_entity(native(.worktree))] }
		}
		.remove_worktree {
			assert request.flag
			for i in 0 .. fx.temps.len {
				if fx.temps[i].repository.id() == subject {
					assert native_released[int(fx.temps[i].id)] == 0
					fx.saw_temp_alive = true
				}
			}
		}
		.head_sha { return Reply{ text: OptionalString{!fx.head_none, fx.head.clone()} } }
		.archive_checkpoint { return Reply{ checkpoint: Checkpoint{'staged', 'unstaged'} } }
		.create_archive_record {
			assert request.record.original_commit_hash == 'original'
			return Reply{ id: 42 }
		}
		.metadata { return Reply{ flag: fx.exists } }
		.resolve_worktree { return Reply{ flag: fx.is_worktree } }
		.record_created { fx.registrations++ }
		.fetch_archives {
			mut rows := []ArchiveRow{}
			for i in 0 .. fx.rows.len { rows << fx.rows[i].clone() }
			return Reply{ rows: rows }
		}
		.is_referenced { return Reply{ flag: request.id in fx.referenced } }
		else {}
	}
	return Reply{}
}

fn log_mock(_ &Resource, level LogLevel, message &string) { fx.logs << '${level}: ${*message}' }

fn setup() Context {
	reset()
	return new_context(Host{ native: native(.host), windows: windows_mock, multi_workspaces: multi_mock, workspace_project: project_mock, workspace_app_state: app_mock, project_remote: remote_mock, visible_worktrees: visible_mock, repositories: repositories_mock, repository_snapshot: snapshot_mock, global_git_settings: settings_mock, worktrees_directory: directory_mock, path_starts_with: prefix_mock, recorded_created_at: recorded_mock, has_active_connection: active_mock, create_local_project: local_mock, create_remote_project: remote_project_mock, remove_project_worktree: remove_project_mock, metadata_store: store_mock, thread_entries: entries_mock, begin: begin_mock, await_reply: await_mock, log: log_mock })
}

fn root_plan(ctx &Context) RootPlan {
	workspaces := workspaces_for_archive(none, ctx)
	defer { drop_owned(workspaces) }
	remote := RemoteConnection{}
	return build_root_plan(&fx.path, &remote, &workspaces, ctx) or { panic('root plan missing') }
}

fn archive_row(id i64) ArchiveRow {
	return ArchiveRow{ id: id, worktree_path: fx.path.clone(), main_repo_path: '/repo', branch_name: some_string('topic'), staged_commit_hash: 'staged', unstaged_commit_hash: 'unstaged', original_commit_hash: 'original' }
}

fn verify_error(root &RootPlan, ctx &Context) string {
	verify_created_by_zed(root, ctx) or { return err.msg().clone() }
	return ''
}

fn remove_error(root RootPlan, ctx &Context) string {
	remove_root(root, ctx) or { return err.msg().clone() }
	return ''
}

fn persist_error(root &RootPlan, ctx &Context) string {
	_ := persist_worktree_state(root, ctx) or { return err.msg().clone() }
	return ''
}

fn find_error(path &string, remote &RemoteConnection, ctx &Context) string {
	pair := find_or_create_repository(path, remote, ctx) or { return err.msg().clone() }
	drop_owned(pair)
	return ''
}

fn attempt_restore(row &ArchiveRow, ctx &Context) string {
	path := restore_worktree_via_git(row, &RemoteConnection{}, ctx) or { return err.msg().clone() }
	drop_owned(path)
	return ''
}

fn test_plan_collection_remote_identity_and_managed_registry_guards() {
	ctx := setup()
	all := all_open_workspaces(&ctx)
	assert all.len == 4
	drop_owned(all)
	multi := owner(9)
	workspaces := workspaces_for_archive(&multi, &ctx)
	assert workspaces.len == 3
	assert workspaces[0].id() == owner_id(6)
	assert workspaces[1].id() == owner_id(7)
	assert workspaces[2].id() == owner_id(5)
	root := build_root_plan(&fx.path, &RemoteConnection{}, &workspaces, &ctx) or { panic('plan') }
	assert root.affected_projects.len == 2
	assert root.main_repo_path == '/repo'
	assert root.branch_name.value == 'topic'
	assert root.recorded_created_at == Timestamp{10, 7}
	remote := RemoteConnection{ present: true, identity: 'ssh' }
	remote_root := build_root_plan(&fx.path, &remote, &workspaces, &ctx) or { panic('remote plan') }
	assert remote_root.affected_projects.len == 1
	assert remote_root.affected_projects[0].worktree_id == 22
	drop_owned(remote_root)
	drop_owned(root)
	drop_owned(workspaces)
	drop_owned(multi)
	drop_owned(ctx)
	finish()
}

fn test_planning_rejects_main_unmanaged_unregistered_and_unloaded_paths() {
	ctx := setup()
	workspaces := workspaces_for_archive(none, &ctx)
	remote := RemoteConnection{}
	fx.linked = false
	assert build_root_plan(&fx.path, &remote, &workspaces, &ctx) == none
	fx.linked = true
	fx.has_main_path = false
	assert build_root_plan(&fx.path, &remote, &workspaces, &ctx) == none
	fx.has_main_path = true
	fx.path = '/managed-outside/topic'
	assert build_root_plan(&fx.path, &remote, &workspaces, &ctx) == none
	fx.path = '/managed/topic'
	fx.registered = false
	assert build_root_plan(&fx.path, &remote, &workspaces, &ctx) == none
	fx.registered = true
	fx.visible = false
	assert build_root_plan(&fx.path, &remote, &workspaces, &ctx) == none
	drop_owned(workspaces)
	drop_owned(ctx)
	finish()
}

fn test_creation_time_verification_missing_recreated_failed_and_canceled() {
	ctx := setup()
	root := root_plan(&ctx)
	assert verify_error(&root, &ctx) == ''
	fx.created_at = none
	assert verify_error(&root, &ctx) == ''
	fx.created_at = Timestamp{20, 7}
	assert verify_error(&root, &ctx).contains('not the worktree Zed created')
	assert fx.forgets == 1
	fx.rules = [Rule{ kind: .worktree_created_at, nth: 4 }]
	assert verify_error(&root, &ctx).contains('failed to verify')
	assert fx.forgets == 1
	fx.rules = [Rule{ kind: .worktree_created_at, nth: 5, canceled: true }]
	assert verify_error(&root, &ctx) == 'worktree creation time check was canceled'
	drop_owned(root)
	drop_owned(ctx)
	finish()
}

fn test_removal_waits_all_projects_keeps_temp_owner_and_forgets_registry() {
	ctx := setup()
	root := root_plan(&ctx)
	fx.include_main = false
	fx.rules = [Rule{ kind: .wait_for_release, nth: 1 }]
	assert remove_error(root, &ctx) == ''
	assert fx.removed == [u64(11), 11]
	assert fx.forgets == 1
	assert fx.saw_temp_alive
	assert fx.temps.len == 0
	first_wait := fx.trace.index('await:wait_for_release')
	last_remove := fx.trace.last_index('remove:11')
	assert first_wait > last_remove
	assert fx.logs.len == 1 && fx.logs[0].contains('Failed waiting for worktree release')
	drop_owned(ctx)
	finish()
}

fn test_failed_git_removal_rolls_back_every_project_and_retains_registry() {
	ctx := setup()
	root := root_plan(&ctx)
	fx.rules = [Rule{ kind: .remove_worktree }, Rule{ kind: .create_worktree, nth: 1 }]
	assert remove_error(root, &ctx).contains('git worktree metadata cleanup failed')
	assert fx.counts[int(Operation.create_worktree)] == 2
	assert fx.forgets == 0
	assert fx.logs.len == 1
	drop_owned(ctx)
	finish()
}

fn test_repository_live_and_temporary_local_remote_failures() {
	ctx := setup()
	path := '/repo'
	local := RemoteConnection{}
	pair := find_or_create_repository(&path, &local, &ctx) or { panic(err) }
	assert pair.repository.id() == owner_id(4)
	drop_owned(pair)
	fx.include_main = false
	temp := find_or_create_repository(&path, &local, &ctx) or { panic(err) }
	assert fx.temps.len == 1
	drop_owned(temp)
	assert fx.temps.len == 0
	remote := RemoteConnection{ present: true, identity: 'ssh' }
	remote_pair := find_or_create_repository(&path, &remote, &ctx) or { panic(err) }
	assert fx.temps.len == 1 && fx.temps[0].remote
	drop_owned(remote_pair)
	assert fx.temps.len == 0
	fx.active_remote = false
	assert find_error(&path, &remote, &ctx).contains('disconnected remote')
	fx.active_remote = true
	fx.connection_none = true
	assert find_error(&path, &remote, &ctx) == 'remote connection was canceled'
	fx.connection_none = false
	fx.bad_temp = true
	assert find_error(&path, &local, &ctx).contains('failed to resolve temporary')
	fx.bad_temp = false
	fx.rules = [Rule{ kind: .barrier, nth: 3, canceled: true }]
	assert find_error(&path, &local, &ctx) == 'temporary repository barrier canceled'
	fx.no_windows = true
	assert find_error(&path, &local, &ctx).contains('no app state')
	drop_owned(ctx)
	finish()
}

fn test_persistence_captures_head_checkpoint_links_and_fatal_gc_ref() {
	ctx := setup()
	root := root_plan(&ctx)
	assert persist_worktree_state(&root, &ctx) or { panic(err) } == 42
	assert fx.counts[int(Operation.head_sha)] == 1
	assert fx.counts[int(Operation.archive_checkpoint)] == 1
	assert fx.counts[int(Operation.link_thread)] == 2
	assert fx.counts[int(Operation.update_ref)] == 1
	for i in 0 .. fx.records.len {
		record := &fx.records[i].request
		if record.kind == .create_archive_record {
			assert record.record.branch_name.value == 'topic'
			assert record.record.staged_commit_hash == 'staged'
			assert record.record.unstaged_commit_hash == 'unstaged'
		}
		if record.kind == .update_ref {
			assert record.text == 'refs/archived-worktrees/42'
			assert record.second_text == 'unstaged'
		}
	}
	drop_owned(root)
	drop_owned(ctx)
	finish()
}

fn test_persist_link_rollback_and_early_failures() {
	ctx := setup()
	root := root_plan(&ctx)
	fx.head_none = true
	assert persist_error(&root, &ctx) == 'HEAD SHA is None'
	assert fx.counts[int(Operation.create_archive_record)] == 0
	fx.head_none = false
	fx.rules = [Rule{ kind: .archive_checkpoint, canceled: true }]
	assert persist_error(&root, &ctx) == 'create_archive_checkpoint canceled'
	fx.rules = [Rule{ kind: .link_thread, nth: 2 }, Rule{ kind: .delete_archive_record }]
	assert persist_error(&root, &ctx).contains('failed to link thread')
	assert fx.counts[int(Operation.delete_archive_record)] == 1
	assert fx.logs.len == 1
	fx.rules = [Rule{ kind: .update_ref, canceled: true }]
	assert persist_error(&root, &ctx).contains('failed to create ref refs/archived-worktrees/42')
	assert fx.counts[int(Operation.delete_archive_record)] == 1
	drop_owned(root)
	drop_owned(ctx)
	finish()
}

fn test_rollback_persist_deletes_db_even_without_repository() {
	ctx := setup()
	root := root_plan(&ctx)
	fx.rules = [Rule{ kind: .delete_ref, canceled: true }, Rule{ kind: .delete_archive_record }]
	rollback_persist(42, &root, &ctx)
	assert fx.counts[int(Operation.delete_archive_record)] == 1
	assert fx.logs.len == 1
	fx.no_windows = true
	rollback_persist(43, &root, &ctx)
	assert fx.counts[int(Operation.delete_archive_record)] == 2
	drop_owned(root)
	drop_owned(ctx)
	finish()
}

fn test_restore_existing_repairs_moved_branch_and_retains_directory_on_failure() {
	ctx := setup()
	row := archive_row(42)
	fx.exists = true
	fx.head = 'moved'
	assert attempt_restore(&row, &ctx) == ''
	assert fx.counts[int(Operation.repair_worktrees)] == 1
	assert fx.counts[int(Operation.checkout_in_worktree)] == 1
	assert fx.counts[int(Operation.create_detached)] == 0
	assert fx.registrations == 0
	fx.rules = [Rule{ kind: .restore_checkpoint, nth: 2 }]
	assert attempt_restore(&row, &ctx).contains('failed to restore archive checkpoint')
	assert fx.counts[int(Operation.remove_worktree)] == 0
	drop_owned(row)
	drop_owned(ctx)
	finish()
}

fn test_restore_new_recreates_missing_branch_and_removes_only_new_failure() {
	ctx := setup()
	row := archive_row(42)
	fx.rules = [Rule{ kind: .change_branch }, Rule{ kind: .create_branch }]
	assert attempt_restore(&row, &ctx) == ''
	assert fx.counts[int(Operation.create_detached)] == 1
	assert fx.counts[int(Operation.create_branch)] == 1
	assert fx.registrations == 1
	assert fx.logs.len == 2
	fx.rules = [Rule{ kind: .restore_checkpoint, nth: 2, canceled: true }]
	assert attempt_restore(&row, &ctx).contains('restore_archive_checkpoint canceled')
	assert fx.counts[int(Operation.remove_worktree)] == 1
	assert fx.registrations == 1
	fx.include_worktree = false
	fx.bad_temp = true
	fx.rules = []Rule{}
	assert attempt_restore(&row, &ctx).contains('failed to resolve temporary')
	assert fx.counts[int(Operation.remove_worktree)] == 2
	drop_owned(row)
	drop_owned(ctx)
	finish()
}

fn test_restore_warning_only_head_failures_and_no_branch() {
	ctx := setup()
	row := archive_row(42)
	fx.exists = true
	fx.is_worktree = true
	fx.head_none = true
	assert attempt_restore(&row, &ctx) == ''
	assert fx.logs[0].contains('unexpectedly returned None')
	fx.head_none = false
	fx.head = 'moved'
	fx.rules = [Rule{ kind: .checkout_in_worktree }]
	assert attempt_restore(&row, &ctx) == ''
	assert fx.logs.last().contains('Failed to detach HEAD')
	fx.rules = [Rule{ kind: .head_sha, nth: 3, canceled: true }]
	assert attempt_restore(&row, &ctx) == ''
	assert fx.logs.last().contains('Failed to read HEAD')
	detached := ArchiveRow{ id: 1, worktree_path: fx.path.clone(), main_repo_path: '/repo', staged_commit_hash: 'staged', unstaged_commit_hash: 'unstaged', original_commit_hash: 'original' }
	assert attempt_restore(&detached, &ctx) == ''
	assert fx.counts[int(Operation.change_branch)] == 3
	drop_owned(detached)
	drop_owned(row)
	drop_owned(ctx)
	finish()
}

fn test_cleanup_thread_reference_filter_and_error_boundaries() {
	ctx := setup()
	fx.rows = [archive_row(1), archive_row(2), archive_row(3)]
	fx.referenced = [i64(1)]
	fx.rules = [Rule{ kind: .is_referenced, nth: 3 }, Rule{ kind: .delete_ref, canceled: true }]
	cleanup_thread_archived_worktrees(2, &ctx)
	assert fx.counts[int(Operation.unlink_all)] == 1
	assert fx.counts[int(Operation.is_referenced)] == 3
	assert fx.counts[int(Operation.delete_archive_record)] == 1
	assert fx.logs.len == 2
	fx.rules = [Rule{ kind: .fetch_archives, nth: 2 }]
	cleanup_thread_archived_worktrees(2, &ctx)
	assert fx.counts[int(Operation.unlink_all)] == 1
	fx.rules = [Rule{ kind: .unlink_all, nth: 2 }]
	cleanup_thread_archived_worktrees(2, &ctx)
	assert fx.counts[int(Operation.is_referenced)] == 3
	fx.rows = []ArchiveRow{}
	fx.rules = []Rule{}
	cleanup_thread_archived_worktrees(2, &ctx)
	assert fx.counts[int(Operation.unlink_all)] == 2
	drop_owned(ctx)
	finish()
}

fn test_native_future_cancellation_retains_owner_and_context_until_drop() {
	ctx := setup()
	subject := owner(3)
	id := subject.id()
	host_id := ctx.host().native.id
	future := ctx.begin(&subject, Request{ kind: .head_sha }) or { panic(err) }
	assert subject.strong_count() == 3
	drop_owned(subject)
	drop_owned(ctx)
	fx.entities = []Entity{}
	assert native_released[int(id)] == 0 && native_released[int(host_id)] == 0
	drop_owned(future)
	assert native_released[int(id)] == 1 && native_released[int(host_id)] == 1
	finish()
}
