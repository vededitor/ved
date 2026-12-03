// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module recentprojects

struct WeakRecord implements IClone {
	kind       EntityKind
	id         u64
	generation int
}

struct Fixture {
mut:
	refs                   map[string]int
	generations            map[string]int
	weak                   map[u64]WeakRecord
	next                   u64 = 100
	releases               int
	host_releases          int
	cancelled              int
	task_releases          int
	detached               int
	fail_detach            bool
	last_task              OperationKind
	last_paths             int
	last_window            ?u64
	last_visible_all       bool
	last_new_window        bool
	dismissed              int
	active_repo            u64
	preserve_scroll        int
	history_ids            []i64
	fuzzy_calls            int
	seen_query             string
	last_limit             int
	workspace              WorkspaceSnapshot
	window                 WindowSnapshot
	live_style             ?PathStyle
	last_active            OptionalId
	activated              u64
	lookup_error           bool
	default_reads          int
	default_before_acquire bool
	active_acquisitions    int
	last_capture           u64
}

__global (
	fixture           Fixture
	retained_detached = map[u64]DetachedTask{}
	queued_jobs       = []PendingJob{}
	deferred_jobs     = []Deferred{}
)

fn reset_fixture() {
	retained_detached.clear()
	queued_jobs.clear()
	deferred_jobs.clear()
	fixture = Fixture{}
}

fn mock_retain(_ u64, kind EntityKind, id u64) ! {
	key := '${kind}:${id}'
	if fixture.refs[key] == 0 { fixture.generations[key]++ }
	fixture.refs[key]++
}

fn mock_release(_ u64, kind EntityKind, id u64) {
	key := '${kind}:${id}'
	assert fixture.refs[key] > 0
	fixture.refs[key]--
	fixture.releases++
}

fn mock_downgrade(_ u64, kind EntityKind, id u64) !u64 {
	fixture.next++
	key := '${kind}:${id}'
	assert fixture.refs[key] > 0
	fixture.weak[fixture.next] = WeakRecord{ kind: kind, id: id, generation: fixture.generations[key] }
	return fixture.next
}

fn mock_upgrade(_ u64, kind EntityKind, token u64) ?u64 {
	record := fixture.weak[token] or { return none }
	key := '${kind}:${record.id}'
	if kind != record.kind || fixture.refs[key] == 0 || fixture.generations[key] != record.generation {
		return none
	}
	mock_retain(0, kind, record.id) or { panic(err) }
	return record.id
}

fn mock_weak_release(_ u64, token u64) { fixture.weak.delete(token) }

fn mock_host_release(_ u64) { fixture.host_releases++ }

fn mock_snapshot(_ u64, _ u64) !WorkspaceSnapshot { return fixture.workspace.clone() }

fn mock_window(_ u64) !WindowSnapshot { return fixture.window.clone() }

fn mock_default(_ u64) !DefaultOpenBehavior {
	fixture.default_reads++
	return .existing_window
}

fn mock_local_style(_ u64) PathStyle { return .unix }

fn mock_live_style(_ u64, _ &ProjectGroupKey) ?PathStyle { return fixture.live_style }

fn mock_prefix(_ u64, p &Path, base &Path) bool { return p.raw.starts_with(base.raw + '/') }

fn mock_suffix(_ u64, p &Path, detail int) !string {
	if detail > 0 { return p.text.clone() }
	return p.text.all_after_last('/').clone()
}

fn mock_disambiguation(_ u64, paths &[]Path) ![]int { return []int{len: paths.len} }

fn mock_lower(_ u64, s &string) !string { return s.to_lower() }

fn mock_fuzzy(_ u64, candidates &[]Candidate, query &string, limit int) ![]StringMatch {
	fixture.fuzzy_calls++
	fixture.seen_query = query.clone()
	fixture.last_limit = limit
	mut matches := []StringMatch{}
	for candidate in candidates {
		if query.len == 0 || candidate.text.contains(*query) {
			if matches.len >= limit { break }
			matches << StringMatch{
				candidate_id: candidate.id
				positions:    if query.len > 0 {
					[0]
				} else {
					[]int{}
				}
				text:         candidate.text.clone()
			}
		}
	}
	matches.reverse_in_place()
	return matches
}

fn mock_start(_ u64, operation &Operation) !u64 {
	fixture.next++
	fixture.last_task = operation.kind
	fixture.last_paths = operation.paths.len
	fixture.last_window = operation.window
	fixture.last_visible_all = operation.visible_all
	fixture.last_new_window = operation.create_new_window
	if operation.captures.len > 0 { fixture.last_capture = operation.captures[0].id() }
	return fixture.next
}

fn mock_await(_ u64, _ u64) !OperationReply {
	if fixture.last_task == .delete_recent {
		return OperationReply{ deleted_ids: [i64(3), 4] }
	}
	return OperationReply{ workspaces: [sample_recent(8, '/later', Connection{})] }
}

fn mock_cancel(_ u64, _ u64) { fixture.cancelled++ }

fn mock_task_release(_ u64, _ u64) { fixture.task_releases++ }

fn mock_detach(_ u64, ticket u64, captures DetachedTask) ! {
	if fixture.fail_detach { return error('detach failure') }
	fixture.detached++
	retained_detached[ticket] = captures
}

fn mock_notice(_ u64, notice &Notice) ! {
	if notice.kind == .dismiss { fixture.dismissed++ }
	if notice.kind == .preserve_scroll { fixture.preserve_scroll++ }
	if notice.kind == .delete_history { fixture.history_ids << notice.ids }
}

fn mock_enqueue(_ u64, job PendingJob) ! { queued_jobs << job }

fn mock_defer(_ u64, job Deferred) ! { deferred_jobs << job }

fn mock_active_repo(_ u64, _ u64, id u64) ! { fixture.active_repo = id }

fn mock_last_active(_ u64, _ u64, _ &ProjectGroupKey) !OptionalId {
	if fixture.lookup_error { return error('lookup failed') }
	return fixture.last_active
}

fn mock_activate(_ u64, _ u64, id u64) ! { fixture.activated = id }

fn mock_fill_ssh(_ u64, connection &Connection) !Connection {
	return Connection{ ...connection, encoded_options: 'settings-filled' }
}

fn mock_create_picker(_ u64, width f32, measure_all bool, scrollbar bool) !PickerIdentity {
	assert width in [f32(20), 42]
	assert measure_all && scrollbar
	mock_retain(0, .picker, 30)!
	mock_retain(0, .focus, 31)!
	return PickerIdentity{ picker: 30, focus: 31 }
}

fn mock_subscribe(_ u64, _ u64, _ SubscriptionKind) !u64 {
	fixture.next++
	return fixture.next
}

fn mock_release_subscription(_ u64, _ u64) {}

fn make_host() Host {
	return new_host(1, NativeApi{
		retain_entity:           mock_retain
		release_entity:          mock_release
		downgrade_entity:        mock_downgrade
		upgrade_entity:          mock_upgrade
		release_weak:            mock_weak_release
		release_host:            mock_host_release
		workspace_snapshot:      mock_snapshot
		window_snapshot:         mock_window
		window_for_handle:       mock_window_handle
		active_or_new_workspace: mock_active_or_new
		update_wsl_settings:     mock_update_wsl
		default_open_behavior:   mock_default
		local_path_style:        mock_local_style
		path_starts_with:        mock_prefix
		path_suffix:             mock_suffix
		disambiguation_details:  mock_disambiguation
		lowercase:               mock_lower
		fuzzy_match:             mock_fuzzy
		live_path_style:         mock_live_style
		start_operation:         mock_start
		await_operation:         mock_await
		cancel_task:             mock_cancel
		release_task:            mock_task_release
		detach_task:             mock_detach
		notice:                  mock_notice
		enqueue_pending:         mock_enqueue
		defer_job:               mock_defer
		set_active_repo:         mock_active_repo
		last_active_workspace:   mock_last_active
		activate_workspace:      mock_activate
		fill_ssh_options:        mock_fill_ssh
		create_picker:           mock_create_picker
		subscribe:               mock_subscribe
		release_subscription:    mock_release_subscription
	})
}

fn sample_group(name string, connection Connection) ProjectGroupKey {
	p := path(name)
	return ProjectGroupKey{ host: connection, paths: [p.clone()], ordered_paths: [p.clone()] }
}

fn sample_recent(id i64, name string, connection Connection) RecentWorkspace {
	p := path(name)
	return RecentWorkspace{ workspace_id: id, connection: connection, paths: [p.clone()], identity_paths: [p.clone()], ordered_identity_paths: [p.clone()] }
}

fn delegate_for(host &Host) RecentProjectsDelegate {
	workspace := retain_entity(host, .workspace, 1) or { panic(err) }
	focus := retain_entity(host, .focus, 2) or { panic(err) }
	return new_delegate(workspace.downgrade() or { panic(err) }, false, focus,
		[OpenFolderEntry{ worktree_id: 1, name: 'folder-b', path: path('/folder-b') },
			OpenFolderEntry{ worktree_id: 2, name: 'folder-a', path: path('/folder-a') }],
		[sample_group('/window-b', Connection{}), sample_group('/window-a', Connection{})], .modal)
}

fn test_filter_sections_order_exclusions_leading_trim_and_caps() {
	reset_fixture()
	host := make_host()
	mut delegate := delegate_for(&host)
	delegate.set_workspaces([sample_recent(10, '/recent-z', Connection{}),
		sample_recent(11, '/recent-a', Connection{}), sample_recent(12, '/window-b', Connection{}),
		sample_recent(13, '/folder-a', Connection{}), sample_recent(99, '/current', Connection{})])
	current := WorkspaceSnapshot{ database_id: 99 }
	delegate.update_matches(&host, '\u2003  ', &current) or { panic(err) }
	assert fixture.seen_query == '' && fixture.last_limit == 100 && fixture.fuzzy_calls == 3
	assert delegate.filtered_entries.map(it.kind) == [EntryKind.header, .open_folder, .open_folder,
		.header, .project_group, .project_group, .header, .recent_project, .recent_project]
	assert delegate.filtered_entries[4].hit.candidate_id == 0
	assert delegate.filtered_entries[7].hit.candidate_id == 0
	assert delegate.selected_index() == 1 && !delegate.can_select(0)
	delegate.update_matches(&host, '  recent', &current) or { panic(err) }
	assert delegate.filtered_entries.len == 3
	assert delegate.filtered_entries[1].hit.candidate_id == 1
	assert delegate.filtered_entries[2].hit.candidate_id == 0
	delegate.update_matches(&host, 'recent ', &current) or { panic(err) }
	assert fixture.seen_query == 'recent ' && delegate.match_count() == 0
}

fn test_deletion_selection_prefers_section_then_direction_then_any_selectable() {
	reset_fixture()
	host := make_host()
	mut delegate := delegate_for(&host)
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .header },
		ProjectPickerEntry{ kind: .open_folder }, ProjectPickerEntry{ kind: .header },
		ProjectPickerEntry{ kind: .recent_project }, ProjectPickerEntry{ kind: .recent_project },
		ProjectPickerEntry{ kind: .header }, ProjectPickerEntry{ kind: .project_group }]
	assert delegate.replacement_index_after_deletion(4, true, .recent_project) == ?int(3)
	assert delegate.replacement_index_after_deletion(4, false, .recent_project) == ?int(4)
	assert delegate.replacement_index_after_deletion(1, false, .recent_project) == ?int(3)
	assert delegate.replacement_index_after_deletion(99, false, .recent_project) == ?int(4)
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .header },
		ProjectPickerEntry{ kind: .project_group }]
	assert delegate.replacement_index_after_deletion(0, false, .recent_project) == ?int(1)
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .header }]
	assert delegate.replacement_index_after_deletion(0, false, .recent_project) == none
}

fn test_open_folder_identity_includes_remote_host() {
	reset_fixture()
	host := make_host()
	mut delegate := delegate_for(&host)
	delegate.open_folders = [OpenFolderEntry{ path: path('/repo'), connection: Connection{ kind: .ssh, identity: 'alice@a' } }]
	assert delegate.is_open_folder(&sample_recent(1, '/repo', Connection{ kind: .ssh, identity: 'alice@a' }))
	assert !delegate.is_open_folder(&sample_recent(2, '/repo', Connection{ kind: .ssh, identity: 'alice@b' }))
	assert !delegate.is_open_folder(&sample_recent(3, '/repo', Connection{}))
}

fn test_path_highlights_are_byte_based_and_root_fallback() {
	text := '/a/café.rs'.to_owned()
	parts := highlights_for_path(&text, .unix, &[0, 3, 4, 7, 8, 10, 100], 3)
	assert parts.path.highlight_positions == [0, 1, 4, 5, 7]
	assert parts.name.text == 'café.rs' && parts.name.highlight_positions == [1, 2, 4]
	root := '/'.to_owned()
	root_parts := highlights_for_path(&root, .unix, &[0], 0)
	assert root_parts.name.text == '/' && root_parts.name.highlight_positions == [0]
	windows := 'C:\\a\\café'.to_owned()
	win_parts := highlights_for_path(&windows, .windows, &[5, 8], 0)
	assert win_parts.name.text == 'café' && win_parts.name.highlight_positions == [0, 3]
	unc := '\\\\server\\share\\'.to_owned()
	assert highlights_for_path(&unc, .windows, &[]int{}, 0).name.text == unc
}

fn test_open_folders_disambiguation_active_and_longest_repository() {
	reset_fixture()
	host := make_host()
	snapshot := WorkspaceSnapshot{
		worktrees:         [
			WorktreeSnapshot{ id: 5, path: path('/repo/z') },
			WorktreeSnapshot{ id: 6, path: path('/repo/a') },
		]
		repositories:      [
			RepositorySnapshot{ path: path('/repo'), branch: Text{ present: true, value: 'root' } },
			RepositorySnapshot{ path: path('/repo/z'), branch: Text{ present: true, value: 'nested' } },
		]
		active_repository: 1
	}
	folders := get_open_folders(&host, &snapshot) or { panic(err) }
	assert folders.len == 2 && folders[0].name == 'a' && folders[1].name == 'z'
	assert !folders[0].is_active && folders[1].is_active
	assert folders[1].branch.value == 'nested' && folders[0].branch.value == 'root'
	assert get_open_folders(&host, &WorkspaceSnapshot{ worktrees: [WorktreeSnapshot{ id: 1, path: path('/one') }] }) or { panic(err) } == []OpenFolderEntry{}
}

fn test_path_style_prefers_live_then_persisted_then_local() {
	reset_fixture()
	host := make_host()
	mut delegate := delegate_for(&host)
	connection := Connection{ kind: .ssh, identity: 'remote' }
	key := sample_group('/repo', connection.clone())
	delegate.workspaces = [RecentWorkspace{ ...sample_recent(1, '/repo', connection.clone()), path_style: .windows }]
	fixture.live_style = .unix
	assert delegate.path_style_for_project_group(&host, &key) == .unix
	fixture.live_style = none
	assert delegate.path_style_for_project_group(&host, &key) == .windows
	delegate.workspaces = []RecentWorkspace{}
	assert delegate.path_style_for_project_group(&host, &key) == .unix
}

fn test_shared_entity_and_generation_safe_weak_lifecycle() {
	reset_fixture()
	host := make_host()
	mut weak_values := []WeakEntity{}
	{
		owner := retain_entity(&host, .workspace, 9) or { panic(err) }
		copy := owner.clone()
		assert owner.strong_count() == 2 && copy.id() == 9
		weak_values << owner.downgrade() or { panic(err) }
		assert fixture.refs['workspace:9'] == 1
		if upgraded := weak_values[0].upgrade() {
			assert upgraded.id() == 9
		} else {
			assert false
		}
	}
	assert fixture.refs['workspace:9'] == 0
	assert weak_values[0].upgrade() == none
	{
		reused := retain_entity(&host, .workspace, 9) or { panic(err) }
		assert reused.id() == 9 && weak_values[0].upgrade() == none
	}
	weak_values = []WeakEntity{}
	assert fixture.weak.len == 0
}

fn test_tasks_release_cancel_transfer_and_failed_detach() {
	reset_fixture()
	host := make_host()
	{
		resource := retain_entity(&host, .filesystem, 60) or { panic(err) }
		task := start_task(&host, Operation{ kind: .load_recent, captures: [resource] }) or { panic(err) }
		assert task.ticket > 0 && fixture.refs['filesystem:60'] == 1
	}
	assert fixture.cancelled == 1 && fixture.task_releases == 1 && fixture.refs['filesystem:60'] == 0
	{
		resource := retain_entity(&host, .filesystem, 61) or { panic(err) }
		mut task := start_task(&host, Operation{ kind: .load_recent, captures: [resource] }) or { panic(err) }
		task.detach('', false) or { panic(err) }
	}
	assert fixture.cancelled == 1 && fixture.task_releases == 1
	assert fixture.refs['filesystem:61'] == 1
	retained_detached.clear()
	assert fixture.refs['filesystem:61'] == 0
	fixture.fail_detach = true
	{
		resource := retain_entity(&host, .filesystem, 62) or { panic(err) }
		mut task := start_task(&host, Operation{ kind: .load_recent, captures: [resource] }) or { panic(err) }
		task.detach('', false) or { assert err.msg() == 'detach failure' }
	}
	assert fixture.cancelled == 2 && fixture.task_releases == 2 && fixture.refs['filesystem:62'] == 0
}

fn test_confirmation_activates_loaded_group_and_window_truth_table() {
	reset_fixture()
	host := make_host()
	workspace := retain_entity(&host, .workspace, 1) or { panic(err) }
	focus := retain_entity(&host, .focus, 2) or { panic(err) }
	mut delegate := new_delegate(workspace.downgrade() or { panic(err) }, false, focus, []OpenFolderEntry{}, [
		sample_group('/repo', Connection{}),
		sample_group('/second', Connection{}),
	], .modal)
	fixture.window = WindowSnapshot{ multi_workspace: 10, active_workspace: 1 }
	fixture.workspace = WorkspaceSnapshot{ app_state_id: 40 }
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .project_group, hit: StringMatch{ candidate_id: 0 } }]
	delegate.confirm(&host, false, 30) or { panic(err) }
	assert deferred_jobs.len == 1
	fixture.last_active = OptionalId{ present: true, value: 77 }
	deferred_jobs[0].run() or { panic(err) }
	assert fixture.activated == 77
	deferred_jobs.clear()
	delegate.workspaces = [sample_recent(3, '/old', Connection{ kind: .ssh, identity: 'x' })]
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .recent_project, hit: StringMatch{ candidate_id: 0 } }]
	for new_window in [false, true] {
		for secondary in [false, true] {
			delegate.create_new_window = new_window
			delegate.confirm(&host, secondary, 30) or { panic(err) }
			assert fixture.last_task == .open_remote
			assert fixture.last_window == if new_window == secondary { ?u64(10) } else { none }
			retained_detached.clear()
		}
	}
}

fn test_render_decisions_keep_owned_captures() {
	reset_fixture()
	host := make_host()
	mut delegate := delegate_for(&host)
	delegate.workspaces = [sample_recent(3, '/a', Connection{}),
		sample_recent(4, '/remote', Connection{ kind: .ssh, identity: 'x', display_name: 'server' })]
	delegate.filtered_entries = [
		ProjectPickerEntry{ kind: .header, title: 'Recent Projects' },
		ProjectPickerEntry{ kind: .recent_project, hit: StringMatch{ candidate_id: 0 } },
		ProjectPickerEntry{ kind: .recent_project, hit: StringMatch{ candidate_id: 1 } },
	]
	current := WorkspaceSnapshot{}
	row := delegate.render_match(&host, 1, true, &current) or { panic('row') }
	assert row.show_icon && row.icon == .screen && row.buttons.len == 3
	assert row.buttons[0].binding.paths[0].raw == '/a'
	delegate.workspaces = []RecentWorkspace{}
	assert row.buttons[0].binding.paths[0].raw == '/a'
	delegate.style = .popover
	footer := delegate.render_footer(&current)
	assert footer.popover && footer.buttons.len == 2
	assert footer.buttons[0].binding.workspace.len == 1
}

fn test_wsl_settings_update_deduplicates_name_and_user() {
	reset_fixture()
	host := make_host()
	fs := retain_entity(&host, .filesystem, 8) or { panic(err) }
	update := WslSettingsUpdate{ filesystem: fs, distro_name: 'Ubuntu', user: Text{ present: true, value: 'alice' } }
	mut settings := [WslConnection{ distro_name: 'Ubuntu', user: Text{ present: true, value: 'bob' } }]
	update.apply(mut settings)
	update.apply(mut settings)
	assert settings.len == 2 && settings[1].user.value == 'alice' && settings[1].projects.len == 0
}

fn mock_window_handle(_ u64, id u64) !WindowSnapshot {
	assert fixture.window.multi_workspace == ?u64(id)
	return fixture.window.clone()
}

fn mock_active_or_new(_ u64) !u64 {
	fixture.active_acquisitions++
	fixture.default_before_acquire = fixture.default_reads > 0
	mock_retain(0, .workspace, 1)!
	return 1
}

fn mock_update_wsl(_ u64, update WslSettingsUpdate) ! {
	mut values := []WslConnection{}
	update.apply(mut values)
	assert values.len == 1
}

fn test_deferred_group_uses_current_workspace_at_execution_and_lookup_error_fallback() {
	reset_fixture()
	host := make_host()
	workspace := retain_entity(&host, .workspace, 1) or { panic(err) }
	focus := retain_entity(&host, .focus, 2) or { panic(err) }
	mut delegate := new_delegate(workspace.downgrade() or { panic(err) }, false, focus, []OpenFolderEntry{}, [sample_group('/repo', Connection{})], .modal)
	fixture.window = WindowSnapshot{ multi_workspace: 10, active_workspace: 1 }
	delegate.filtered_entries = [ProjectPickerEntry{ kind: .project_group, hit: StringMatch{ candidate_id: 0 } }]
	delegate.confirm(&host, false, 30) or { panic(err) }
	assert fixture.refs['workspace:99'] == 0
	fixture.window = WindowSnapshot{ multi_workspace: 10, active_workspace: 99 }
	fixture.lookup_error = true
	deferred_jobs[0].run() or { panic(err) }
	assert fixture.last_task == .find_or_create_group && fixture.last_capture == 99
	assert fixture.refs['workspace:99'] == 1
	retained_detached.clear()
	deferred_jobs.clear()
	assert fixture.refs['workspace:99'] == 0
}

fn test_global_actions_read_defaults_only_when_required() {
	reset_fixture()
	{
		host := new_host(1, NativeApi{
			retain_entity:           mock_retain
			release_entity:          mock_release
			release_host:            mock_host_release
			workspace_snapshot:      mock_snapshot
			active_or_new_workspace: mock_active_or_new
			start_operation:         mock_start
			detach_task:             mock_detach
			cancel_task:             mock_cancel
			release_task:            mock_task_release
		})
		fixture.workspace = WorkspaceSnapshot{ is_local: false }
		dispatch_global(&host, GlobalAction{ action: .open_dev_container }, false) or { panic(err) }
		assert fixture.default_reads == 0 && fixture.last_task == .prompt_critical
		retained_detached.clear()
	}
	reset_fixture()
	host := make_host()
	fixture.workspace = WorkspaceSnapshot{ fs_id: 50, app_state_id: 51 }
	fixture.window = WindowSnapshot{ multi_workspace: 10 }
	dispatch_global(&host, GlobalAction{ action: .open_wsl_path, connection: Connection{ kind: .wsl, distro_name: 'Ubuntu' }, paths: [path('/x')] }, true) or { panic(err) }
	assert fixture.default_reads == 1 && !fixture.default_before_acquire && fixture.last_window == ?u64(10)
	retained_detached.clear()
	fixture.default_reads = 0
	dispatch_global(&host, GlobalAction{ action: .open_remote, from_existing_connection: true }, false) or { panic(err) }
	assert fixture.default_reads == 1 && fixture.default_before_acquire
}
