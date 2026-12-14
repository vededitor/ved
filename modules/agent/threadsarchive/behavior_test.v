// vtest vflags: -ownership -enable-globals
module threadsarchive

import sync.arc

struct Fixture {
mut:
	entries      []ThreadMetadata
	workspaces   []RecentWorkspace
	query        string
	calls        []string
	branches     []BranchNamesJob
	deletes      []DeleteThreadJob
	activations  []ActivationJob
	releases     map[u64]int
	now          Timestamp
	next_id      u64
	focused      u64
	reveals      []int
	editor       arc.Arc[threadsarchive.Resource]
	connection   arc.Arc[threadsarchive.Resource]
	session_list arc.Arc[threadsarchive.Resource]
	events       []ArchiveEvent
}

__global (
	fixture Fixture
)

fn mock_released(id u64) { fixture.releases[id] = (fixture.releases[id] or { 0 }) + 1 }

fn mock_resource() Resource {
	fixture.next_id++
	return Resource{ id: fixture.next_id, release: mock_released }
}

fn mock_entity() arc.Arc[threadsarchive.Resource] { return arc.new(mock_resource()) }

fn mock_reset() {
	fixture.branches = []BranchNamesJob{}
	fixture.deletes = []DeleteThreadJob{}
	fixture.activations = []ActivationJob{}
	fixture.entries = []ThreadMetadata{}
	fixture.workspaces = []RecentWorkspace{}
	fixture.events = []ArchiveEvent{}
	fixture.query = ''
	fixture.calls = []string{}
	fixture.reveals = []int{}
	fixture.releases = map[u64]int{}
	fixture.next_id = 10
	fixture.now = Timestamp{ seconds: 21 * 86400 + 3600 }
	fixture.focused = 0
	fixture.editor = mock_entity()
	fixture.connection = mock_entity()
	fixture.session_list = mock_entity()
}

fn mock_editor_new(_ &Window, text &string) arc.Arc[threadsarchive.Resource] {
	assert *text == 'Search all threads…'
	return fixture.editor.clone()
}

fn mock_editor_focus(_ &Resource) arc.Arc[threadsarchive.Resource] { return fixture.editor.clone() }

fn mock_text_get(_ &Resource) string { return fixture.query.clone() }

fn mock_text_set(_ &Resource, text &string, _ &Window) { fixture.query = text.clone() }

fn mock_focus_set(value &Resource, _ &Window) { fixture.focused = value.id }

fn mock_focus_get(value &Resource, _ &Window) bool { return fixture.focused == value.id }

fn mock_subscription(_ &Resource) Resource { return mock_resource() }

fn mock_observer(_ &Resource, _ &Window, _ FocusObserver) Resource { return mock_resource() }

fn mock_detached(value Resource) { drop_owned(value) }

fn mock_new_list(count int, pad f32) arc.Arc[threadsarchive.Resource] {
	assert count == 0 && pad == 1000
	return mock_entity()
}

fn mock_scroll_get(_ &Resource) ScrollTop { return ScrollTop{ item_index: 3, offset_px: 4 } }

fn mock_list_reset(_ &Resource, count int) { fixture.calls << 'reset:${count}' }

fn mock_scroll_set(_ &Resource, top ScrollTop) {
	assert top.item_index == 3 && top.offset_px == 4
	fixture.calls << 'scroll'
}

fn mock_reveal(_ &Resource, index int) { fixture.reveals << index }

fn mock_entries() []ThreadMetadata { return fixture.entries.clone() }

fn mock_now() Timestamp { return fixture.now }

fn mock_local_date(stamp Timestamp) LocalDate {
	return LocalDate{ epoch_day: stamp.seconds / 86400 }
}

fn mock_lower(text &string) string { return text.to_lower() }

fn mock_trim(text &string) string { return text.trim_left(' \t\r\n') }

fn mock_uppercase(c rune) bool { return c >= `A` && c <= `Z` }

fn mock_basename(path &string) OptionalText {
	if path.len == 0 { return OptionalText{} }
	return some_text(path.all_after_last('/'))
}

fn mock_compact(path &string) string { return path.clone() }

fn mock_archive(id &string) { fixture.calls << 'archive:${*id}' }

fn mock_delete(id &string) { fixture.calls << 'delete:${*id}' }

fn mock_spawn_branch(job BranchNamesJob) Resource {
	fixture.branches << job
	return mock_resource()
}

fn mock_await_branches(_ &Resource) !map[string]map[string]string {
	return {
		'a': {
			'/p': 'feature'
		}
	}
}

fn mock_notify() { fixture.calls << 'notify' }

fn mock_emit(event ArchiveEvent) { fixture.events << event }

fn mock_log_error(message &string) { fixture.calls << 'error:${*message}' }

fn mock_request_connection(_ &Resource, agent &string, fs arc.Arc[threadsarchive.Resource], store arc.Arc[threadsarchive.Resource]) Resource {
	assert *agent == 'zed'
	drop_owned(fs)
	drop_owned(store)
	return mock_resource()
}

fn mock_spawn_delete(job DeleteThreadJob) { fixture.deletes << job }

fn mock_cleanup(id &string) { fixture.calls << 'cleanup:${*id}' }

fn mock_await_connection(_ &Resource) !arc.Arc[threadsarchive.Resource] {
	fixture.calls << 'connection'
	return fixture.connection.clone()
}

fn mock_session_list(_ &Resource) ?arc.Arc[threadsarchive.Resource] {
	return fixture.session_list.clone()
}

fn mock_supports_delete(_ &Resource) bool { return true }

fn mock_session_delete(_ &Resource, id &string) Resource {
	fixture.calls << 'session:${*id}'
	return mock_resource()
}

fn mock_await_unit(_ &Resource) ! { fixture.calls << 'await' }

fn mock_agent_icon(_ &Resource, _ &string) OptionalText { return some_text('test.svg') }

fn mock_worktree_info(paths &[]string, branches &map[string]string) []WorktreeInfo {
	mut result := []WorktreeInfo{}
	for path in paths {
		result << WorktreeInfo{ path: path.clone(), branch: some_text(branches[*path] or { '' }) }
	}
	return result
}

fn mock_zed_id() string { return 'zed' }

fn mock_stop() { fixture.calls << 'stop' }

fn mock_side() Side { return .left }

fn mock_telemetry(agent &string, value Side) {
	assert *agent == 'zed' && value == .left
	fixture.calls << 'telemetry'
}

fn mock_chrome(_ &Window, _ Side) SidebarChrome {
	return SidebarChrome{ traffic_lights: true, title_bar_visible: true, decorations: .client, platform_title_bar_height: 32, tab_content_height: 24, traffic_light_padding: 80 }
}

fn mock_controls(_ bool, _ &Window) ?Element { return none }

fn mock_recent(_ &Resource, _ &Resource) ![]RecentWorkspace { return fixture.workspaces.clone() }

fn mock_dedupe(values []RecentWorkspace) []RecentWorkspace {
	mut result := []RecentWorkspace{}
	mut seen := map[string]bool{}
	for value in values {
		if value.group_key.identity !in seen {
			seen[value.group_key.identity] = true
			result << value.clone()
		}
	}
	return result
}

fn mock_group_matches(a &GroupKey, b &GroupKey) bool { return a.identity == b.identity }

fn mock_match_strings(candidates &[]StringMatchCandidate, query &string, smart bool, paths bool, limit int) []StringMatch {
	assert paths
	mut result := []StringMatch{}
	for candidate in candidates {
		if query.len == 0 {
			result << StringMatch{ candidate_id: candidate.id }
			continue
		}
		if smart && !candidate.string.contains(*query) { continue }
		if positions := fuzzy_match_positions(query, &candidate.string) {
			result << StringMatch{ candidate_id: candidate.id, score: f64(100 - candidate.id), positions: positions }
		}
	}
	if result.len > limit { result.trim(limit) }
	return result
}

fn mock_updated(id &string, paths []string) { fixture.calls << 'paths:${*id}:${paths.join(',')}' }

fn mock_derived(paths &[]string) []string { return paths.clone() }

fn mock_spawn_activation(job ActivationJob) { fixture.activations << job }

fn mock_dismiss() { fixture.calls << 'dismiss' }

fn mock_host() Host {
	return Host{ new_owner: mock_entity, new_focus: mock_entity, new_filter_editor: mock_editor_new, editor_focus: mock_editor_focus, editor_text: mock_text_get, set_editor_text: mock_text_set, focus: mock_focus_set, is_focused: mock_focus_get, subscribe_filter_editor: mock_subscription, observe_metadata: mock_resource, observe_focus: mock_observer, detach_subscription: mock_detached, new_list: mock_new_list, list_scroll_top: mock_scroll_get, list_reset: mock_list_reset, list_scroll_to: mock_scroll_set, list_reveal: mock_reveal, thread_entries: mock_entries, trim_start: mock_trim, unicode_lowercase: mock_lower, unicode_uppercase: mock_uppercase, now: mock_now, local_date: mock_local_date, file_name: mock_basename, compact_path: mock_compact, archive_metadata: mock_archive, delete_metadata: mock_delete, branch_names_task: mock_resource, await_branch_names: mock_await_branches, spawn_branch_names: mock_spawn_branch, notify: mock_notify, emit: mock_emit, log_error: mock_log_error, global_fs: mock_entity, global_thread_store: mock_entity, request_connection: mock_request_connection, spawn_delete: mock_spawn_delete, cleanup_archived_worktrees: mock_cleanup, await_connection: mock_await_connection, session_list: mock_session_list, supports_delete: mock_supports_delete, delete_session: mock_session_delete, await_unit: mock_await_unit, agent_icon: mock_agent_icon, worktree_info: mock_worktree_info, zed_agent_id: mock_zed_id, stop_propagation: mock_stop, sidebar_side: mock_side, telemetry_opened: mock_telemetry, chrome: mock_chrome, window_controls: mock_controls, recent_workspaces: mock_recent, dedupe_workspaces: mock_dedupe, group_matches: mock_group_matches, match_strings: mock_match_strings, update_working_directories: mock_updated, worktree_paths_from_folders: mock_derived, spawn_activation: mock_spawn_activation, emit_dismiss: mock_dismiss }
}

fn mock_metadata(id string, title string, day i64, archived bool) ThreadMetadata {
	return ThreadMetadata{ thread_id: id, display_title: title, agent_id: 'zed', updated_at: Timestamp{ seconds: day * 86400 }, archived: archived, session_id: some_text('session'), folder_paths: ['/repo/Alpha'], worktree_paths: ['/p'] }
}

fn mock_view(host &Host) ThreadsArchiveView {
	return new_archive(fixture.connection.downgrade(), fixture.connection.downgrade(), fixture.connection.downgrade(), &Window{}, host)
}

fn test_time_groups_duration_and_utf8_contiguous_matching() {
	assert time_bucket_from_dates(LocalDate{ epoch_day: 4 }, LocalDate{ epoch_day: 4 }) == .today
	assert time_bucket_from_dates(LocalDate{ epoch_day: 4 }, LocalDate{ epoch_day: 3 }) == .yesterday
	assert time_bucket_from_dates(LocalDate{ epoch_day: 4 }, LocalDate{ epoch_day: 1 }) == .past_week
	assert time_bucket_from_dates(LocalDate{ epoch_day: 7 }, LocalDate{ epoch_day: 4 }) == .this_week
	assert time_bucket_from_dates(LocalDate{ epoch_day: 7 }, LocalDate{ epoch_day: -8 }) == .older
	assert time_bucket_from_dates(LocalDate{ epoch_day: -3 }, LocalDate{ epoch_day: -2 }) == .this_week
	assert format_timestamp(Timestamp{}, Timestamp{ seconds: 59 }) == '1m'
	assert format_timestamp(Timestamp{}, Timestamp{ seconds: 3600 }) == '1h'
	assert format_timestamp(Timestamp{}, Timestamp{ seconds: 28 * 86400 }) == '1mo'
	assert format_timestamp(Timestamp{ seconds: 10 }, Timestamp{}) == '1m'
	assert format_timestamp(Timestamp{ nanoseconds: 1 }, Timestamp{ seconds: 3600 }) == '59m'
	query := 'ab'
	candidate := 'éAB🙂'
	assert fuzzy_match_positions(&query, &candidate) or { panic('no match') } == [2, 3]
	unicode := '🙂'
	assert fuzzy_match_positions(&unicode, &candidate) or { panic('no unicode match') } == [4]
	gap := 'a🙂'
	assert fuzzy_match_positions(&gap, &candidate) == none
	empty := ''
	assert (fuzzy_match_positions(&empty, &candidate) or { panic('empty') }).len == 0
}

fn test_archive_filter_selection_navigation_and_branch_jobs() {
	mock_reset()
	h := mock_host()
	w := Window{}
	fixture.entries = [mock_metadata('older', 'Other', 10, false),
		mock_metadata('new', 'New thread', 21, true), mock_metadata('middle', 'Middle', 20, false)]
	mut archive := mock_view(&h)
	assert archive.items.len == 6 && archive.items[1].thread.thread_id == 'new'
	assert fixture.branches.len == 1
	archive.selection = 3
	archive.preserve_selection_on_next_update = true
	archive.update_items(&h)
	assert archive.selection == ?int(3) && fixture.reveals.last() == 3
	archive.select_first(&h)
	archive.select_previous(&w, &h)
	assert archive.selection == none && fixture.focused == fixture.editor.get().id
	archive.select_previous(&w, &h)
	assert archive.selection == ?int(5)
	archive.select_next(&h)
	assert archive.selection == ?int(5)
	archive.select_last(&h)
	archive.editor_move_down(&w, &h)
	assert fixture.focused == archive.focus.get().id
	fixture.query = 'alpha'
	archive.update_items(&h)
	assert archive.items.len == 6 && archive.items[1].highlight_positions.len == 0
	fixture.query = 'new'
	archive.update_items(&h)
	assert archive.items.len == 2 && archive.items[1].highlight_positions == [0, 1, 2]
	fixture.query = ''
	archive.thread_filter = .archived_only
	archive.update_items(&h)
	assert archive.items.len == 2
	fixture.entries = [mock_metadata('only', 'Alive', 21, false)]
	archive.update_items(&h)
	assert archive.thread_filter == .all && archive.items[1].thread.thread_id == 'only'
	names := fixture.branches[0].run(&h) or { panic(err) }
	fixture.branches[0].complete(mut archive, names, &h)
	assert archive.archived_branch_names['a']['/p'] == 'feature'
	owner_weak := archive.owner.downgrade()
	assert archive.owner.strong_count() == 1
	drop_owned(archive)
	assert owner_weak.upgrade() == none
	fixture.branches = []BranchNamesJob{}
}

fn test_sibling_scores_grouping_and_workspace_highlights() {
	mock_reset()
	h := mock_host()
	rows := sibling_rows([StringMatch{ candidate_id: 3, score: 8, positions: [0, 5] },
		StringMatch{ candidate_id: 0, score: 8, positions: [1] },
		StringMatch{ candidate_id: 2, score: 7, positions: [6] },
		StringMatch{ candidate_id: 4, score: 6, positions: [2] }], 2)
	assert rows.rows.len == 2 && rows.rows[0].candidate_id == 0 && rows.rows[1].candidate_id == 1
	assert rows.rows[1].score == 8 && rows.rows[1].positions == [6] && rows.folder_positions[1] == [
		0,
		5,
	]
	fixture.workspaces = [
		RecentWorkspace{ workspace_id: 4, paths: ['/four'], identity_paths: ['/four'], group_key: GroupKey{ identity: 'current' } },
		RecentWorkspace{ workspace_id: 1, paths: ['/alpha', '/beta'], identity_paths: ['/one'], location: .remote, remote_display_name: 'server', group_key: GroupKey{ identity: 'open' } },
		RecentWorkspace{ workspace_id: 2, paths: ['/older'], identity_paths: ['/older'], group_key: GroupKey{ identity: 'open' } },
		RecentWorkspace{ workspace_id: 3, paths: ['/recent'], identity_paths: ['/recent'], group_key: GroupKey{ identity: 'current' } },
	]
	loaded := load_project_picker_workspaces(&Resource{}, &Resource{}, ?i64(3), &{
		i64(1): true
		i64(3): true
	}, &h)
	assert loaded.this_window_workspace_ids == {
		i64(1): true
	}
	assert loaded.recent_workspace_ids == {
		i64(4): true
	}
	mut delegate := ProjectPickerDelegate{
		focus:                     mock_entity()
		archive_view:              fixture.connection.downgrade()
		workspaces:                fixture.workspaces.clone()
		this_window_workspace_ids: {
			i64(1): true
		}
		recent_workspace_ids:      {
			i64(4): true
		}
	}
	delegate.update_matches('', &h)
	assert delegate.match_count() == 4 && delegate.selected_index == 1 && !delegate.can_select(0)
	assert delegate.filtered_entries[2].header == 'Recent Projects'
	delegate.filtered_entries = [ProjectPickerEntry{
		kind: .workspace
		hit:  StringMatch{
			candidate_id: 1
			positions:    [
				1,
				3,
			]
		}
	}]
	delegate.sibling_folder_positions = {
		1: [1, 6]
	}
	rendered := delegate.render_match(0, true, &h) or { panic('missing row') }
	assert rendered.kind == .list_item && rendered.selected
	highlight := &rendered.children[0].children[0]
	assert highlight.prefix.text == 'server' && highlight.highlighted_label.text == 'one'
	assert highlight.highlighted_label.positions == [0, 2]
	assert highlight.highlighted_paths[0].positions == [1] && highlight.highlighted_paths[1].positions == [0]
}

fn test_render_actions_restore_delete_and_native_resource_release() {
	mock_reset()
	h := mock_host()
	w := Window{}
	fixture.entries = [mock_metadata('a', 'Alive', 21, false)]
	mut archive := mock_view(&h)
	focus_count := archive.focus.strong_count()
	row := archive.render_list_entry(1, &h)
	assert archive.focus.strong_count() == focus_count + 1
	assert row.custom_icon.text == 'test.svg' && row.children[0].action.kind == .archive_entry
	archive.handle_action(&row.action, &w, &h)
	assert 'a' in archive.restoring && fixture.events.len == 1 && 'telemetry' in fixture.calls
	running := archive.render_list_entry(1, &h)
	assert running.running && running.action.kind == .none
	archive.handle_action(&running.children[0].action, &w, &h)
	assert 'a' !in archive.restoring && fixture.events[1].kind == .cancel_restore
	drop_owned(row)
	assert archive.focus.strong_count() == focus_count
	fixture.entries = [mock_metadata('a', 'Archived', 21, true)]
	archive.update_items(&h)
	deleted := archive.render_list_entry(1, &h)
	archive.handle_action(&deleted.children[0].action, &w, &h)
	assert fixture.deletes.len == 1 && archive.preserve_selection_on_next_update
	fixture.deletes[0].run(&h) or { panic(err) }
	assert fixture.calls[fixture.calls.len - 4..] == ['cleanup:a', 'connection', 'session:session',
		'await']
	assert fixture.connection.strong_count() == 1 && fixture.session_list.strong_count() == 1
	task_id := fixture.deletes[0].connection_task.id
	fixture.deletes = []DeleteThreadJob{}
	assert fixture.releases[task_id] == 1
	header := archive.render_header(&w, &h)
	assert header.style.height_px == 32 && header.style.padding_left_px == 80 && header.title_insets
	assert header.children[0].vertical_divider
	all := archive.render(&w, &h)
	assert all.key_context == 'ThreadsArchiveView' && all.children.len == 3
}

fn test_picker_activation_retains_metadata_and_releases_weak_captures() {
	mock_reset()
	h := mock_host()
	w := Window{}
	mut archive := mock_view(&h)
	mut delegate := ProjectPickerDelegate{ thread: mock_metadata('a', 'Title', 21, true), archive_view: archive.owner.downgrade(), focus: mock_entity(), workspaces: [RecentWorkspace{ paths: ['/chosen'] }], filtered_entries: [ProjectPickerEntry{ kind: .workspace, hit: StringMatch{ candidate_id: 0 } }] }
	delegate.confirm(&w, &h)
	assert fixture.activations.len == 1 && delegate.thread.folder_paths == ['/chosen']
	assert 'paths:a:/chosen' in fixture.calls && 'dismiss' in fixture.calls
	captured := fixture.activations[0].archive_view.clone()
	fixture.activations[0].apply(mut archive, &h)
	assert fixture.events[0].thread[0].folder_paths == ['/chosen'] && archive.restoring.len == 0
	drop_owned(delegate)
	drop_owned(archive)
	assert captured.upgrade() == none
	fixture.activations = []ActivationJob{}
	assert captured.upgrade() == none
}
