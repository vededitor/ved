// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

import sync.arc

// Native fixtures are explicit test inputs, never production fallbacks.
fn fixture_call(call NativeCall) !NativeReply {
	return match call.operation {
		.create_thread_switcher {
			NativeReply{
				ok:             true
				id:             700
				selected_index: if call.select_last {
					call.switcher_entries.len - 1
				} else {
					1
				}
			}
		}
		.create_archive_view { NativeReply{ ok: true, id: 800 } }
		.activate_new_thread { NativeReply{ ok: true, thread_id: 99 } }
		.regenerate_panel_title { NativeReply{ ok: true, regeneration: .not_open } }
		else { NativeReply{ ok: true, bool_value: true } }
	}
}

fn fixture_placeholder(_ ?u64, agent string) !string { return 'New ${agent} Thread' }

fn fixture_prefix(text string) !OptionalString {
	if text.starts_with('[!] ') { return OptionalString{ value: '[!] ' } }
	if text.starts_with('👩‍💻 ') { return OptionalString{ value: '👩‍💻 ' } }
	return OptionalString{}
}

fn fixture_grapheme(text string) !OptionalString {
	if text.starts_with('👩‍💻') { return OptionalString{ value: '👩‍💻' } }
	if text.len == 0 { return OptionalString{} }
	return OptionalString{ value: text.runes()[0].str() }
}

fn fixture_fuzzy(query string, text string) !OptionalPositions {
	if query.len == 0 { return OptionalPositions{ value: []int{} } }
	if index := text.to_lower().index(query.to_lower()) {
		return OptionalPositions{ value: [index] }
	}
	return OptionalPositions{}
}

fn fixture_label(key ProjectGroupKey, _ []string) !string { return key.paths.join(' • ') }

fn fixture_worktrees(paths WorktreePaths, branches map[string]string) ![]WorktreeInfo {
	mut result := []WorktreeInfo{}
	for pair in paths.pairs {
		if pair.folder_path != pair.main_path {
			result << WorktreeInfo{ worktree_name: pair.folder_path.all_after_last('/'), branch_name: branches[pair.folder_path], path: pair.folder_path.clone() }
		}
	}
	return result
}

fn fixture_timestamp(t i64) !string { return '${t}' }

fn fixture_compact(s string) !string { return s }

fn fixture_branch(s string) !OptionalString { return OptionalString{ value: s } }

fn fixture_targets(_ bool, default_branch ?string, current ?string) ![]WorktreeTarget {
	mut targets := []WorktreeTarget{}
	if current_branch := current { targets << WorktreeTarget{current_branch, 'current'} }
	if branch := default_branch { targets << WorktreeTarget{branch, 'default'} }
	return targets
}

fn fixture_adapters() NativeAdapters {
	return NativeAdapters{ call: fixture_call, empty_draft_placeholder: fixture_placeholder, terminal_title_prefix: fixture_prefix, first_grapheme: fixture_grapheme, fuzzy_match_positions: fixture_fuzzy, group_display_name: fixture_label, worktree_info: fixture_worktrees, timestamp: fixture_timestamp, compact_path: fixture_compact, parse_remote_branch: fixture_branch, worktree_create_targets: fixture_targets }
}

fn fixture_paths(main_path string, folder string) WorktreePaths {
	return WorktreePaths{ pairs: [PathPair{ main_path: main_path, folder_path: folder }] }
}

fn fixture_metadata(id u64, title string, time i64) ThreadMetadata {
	return ThreadMetadata{ thread_id: id, session_id: 'session-${id}', title: title, updated_at: time, worktree_paths: fixture_paths('/repo', '/repo') }
}

fn fixture_world() World {
	key := ProjectGroupKey{ paths: ['/repo'] }
	workspace := WorkspaceSnapshot{ id: 20, project_id: 21, group_key: key.clone(), git_worktree_paths: fixture_paths('/repo', '/repo'), worktree_paths: fixture_paths('/repo', '/repo'), root_paths: ['/repo'], worktrees: [WorktreeSnapshot{ id: 1, path: '/repo' }], panel: PanelSnapshot{ id: 30 }, menu_worktree_labels: ['repo'] }
	return World{
		multi_workspace:        10
		active_workspace:       20
		workspace_order:        [u64(20)]
		workspaces:             {
			u64(20): workspace
		}
		groups:                 [GroupSnapshot{ key: key, workspaces: [u64(20)] }]
		threads:                [
			fixture_metadata(1, 'First', 10),
			fixture_metadata(2, 'Second', 20),
		]
		now:                    100
		archive_plan_available: true
		archive_workspace_ids:  [u64(20)]
		settings:               NativeSettings{ default_width: 320, min_width: 200, max_width: 800 }
		window:                 NativeWindow{ id: 40 }
	}
}

fn fixture_sidebar() Sidebar { return new_sidebar(fixture_world(), fixture_adapters()) }

fn request_for(s &Sidebar, operation NativeOperation) AdapterRequest {
	for request in s.requests { if request.call.operation == operation { return request.clone() } }
	panic('missing pending request for ${operation}')
}

fn action_for(s &Sidebar, kind ActionKind) u64 {
	for id, binding in s.bindings { if binding.kind == kind { return id } }
	panic('missing action ${kind}')
}

fn find_node(input &Node, id string) ?Node {
	if input.id == id { return input.clone() }
	for child in input.children { if found := find_node(&child, id) { return found } }
	return none
}

fn test_owned_snapshots_preserve_canonical_option_payloads_and_reset_width() {
	mut s := fixture_sidebar()
	s.update_entries()
	s.set_active_entry(ActiveEntry{ thread_id: 1, session_id: 'session-1', workspace_id: 20 })
	s.state.pending_thread_activation = 2
	mut snapshot := s.snapshot()
	snapshot.contents.entries[1] = ListEntry{ kind: .project_header }
	assert s.snapshot().contents.entries[1].kind == .thread_row
	for _ in 0 .. 3 {
		assert s.active_entry_snapshot() or { panic('active lost') }.thread_id == 1
		assert s.pending_activation() == ?u64(2)
		s.sync_active_entry_from_panel(30)
	}
	assert s.active_entry_snapshot() or { panic('active lost') }.thread_id == 1
	s.set_width(900)
	assert s.width() == 800
	s.set_width(none)
	assert s.width() == 320
	assert !s.snapshot().width_set_by_user
	s.restore_serialized_state('{"width":300,"active_view":"ThreadList"}')
	assert s.width() == 320
	s.restore_serialized_state('{"width":300,"width_set_by_user":true}')
	assert s.width() == 300
	assert s.snapshot().width_set_by_user
	s.shutdown()
	assert s.entity_references.len == 0
	assert s.pending.len == 0
}

fn test_collapsed_completion_notifications_and_active_clear_are_preserved() {
	mut s := fixture_sidebar()
	ws := s.workspace_snapshot(20) or { panic('workspace') }
	s.world.workspaces[20] = WorkspaceSnapshot{ ...ws, panel: PanelSnapshot{ id: 30, conversations: [ConversationSnapshot{ thread_id: 1, session_id: 'session-1', status: .running }] } }
	s.update_entries()
	assert !s.has_notifications()
	key := ProjectGroupKey{ paths: ['/repo'] }
	s.set_group_expanded(&key, false)
	s.update_entries()
	ws2 := s.workspace_snapshot(20) or { panic('workspace') }
	s.world.workspaces[20] = WorkspaceSnapshot{ ...ws2, panel: PanelSnapshot{ id: 30, conversations: [ConversationSnapshot{ thread_id: 1, session_id: 'session-1', status: .completed }] } }
	s.update_entries()
	assert s.snapshot().contents.entries.len == 1
	assert s.snapshot().contents.is_thread_notified(1)
	assert s.snapshot().contents.entries[0].header.has_notifications
	assert s.snapshot().thread_last_accessed.len == 0
	s.set_active_entry(ActiveEntry{ thread_id: 1, session_id: 'session-1', workspace_id: 20 })
	s.update_entries()
	assert !s.has_notifications()
	s.shutdown()
}

fn test_empty_draft_filter_and_refilled_interaction_time() {
	mut s := fixture_sidebar()
	draft := ThreadMetadata{ thread_id: 3, is_draft: true, updated_at: 1, worktree_paths: fixture_paths('/repo', '/repo') }
	s.world.threads << draft
	s.world.drafts = [DraftSnapshot{ thread_id: 3, workspace: 20, placeholder: 'New Thread' }]
	ws := s.workspace_snapshot(20) or { panic('workspace') }
	s.world.workspaces[20] = WorkspaceSnapshot{ ...ws, panel: PanelSnapshot{ id: 30, active_thread_id: 3 } }
	s.update_entries()
	assert s.snapshot().contents.entries[1].thread_row.get().metadata.thread_id == 3
	assert s.snapshot().contents.entries[1].thread_row.get().draft == ?DraftKind(.empty)
	s.state.pending_thread_activation = 2
	s.update_entries()
	assert !s.snapshot().contents.entries.any(it.kind == .thread_row && it.thread_row.get().metadata.thread_id == 3)
	s.state.pending_thread_activation = none
	s.update_entries()
	s.world.drafts = [DraftSnapshot{ thread_id: 3, workspace: 20, label: 'Typed prompt', has_user_content: true }]
	s.update_entries()
	assert s.metadata_snapshot(3) or { panic('draft') }.interacted_at == ?i64(100)
	assert s.snapshot().thread_last_accessed.len == 0
	s.shutdown()
}

fn test_list_diff_preserves_unchanged_prefix_and_suffix_measurements() {
	mut s := fixture_sidebar()
	s.update_entries()
	previous := s.entry_shapes()
	s.state.list_state.splices.clear()
	s.state.contents.entries.insert(2, list_entry_from_terminal(TerminalEntry{ metadata: TerminalThreadMetadata{ terminal_id: 9 } }))
	s.apply_list_state_diff(previous.clone())
	splices := s.snapshot().list_state.splices
	assert splices.len == 1
	assert splices[0] == ListSplice{2, 2, 1}
	s.shutdown()
}

fn test_neighbor_prefers_section_below_then_above_before_other_project() {
	mut s := fixture_sidebar()
	s.state.contents.entries = [ListEntry{ kind: .project_header },
		list_entry_from_thread(ThreadEntry{ metadata: fixture_metadata(1, 'A', 1) }),
		list_entry_from_thread(ThreadEntry{ metadata: fixture_metadata(2, 'B', 1) }),
		ListEntry{ kind: .project_header },
		list_entry_from_thread(ThreadEntry{ metadata: fixture_metadata(3, 'C', 1) })]
	assert s.neighboring_activatable_entry(1) or { panic('neighbor') }.metadata.thread_id == 2
	assert s.neighboring_activatable_entry(2) or { panic('neighbor') }.metadata.thread_id == 1
	assert s.neighboring_activatable_entry(4) or { panic('neighbor') }.metadata.thread_id == 2
	s.shutdown()
}

fn test_failed_pending_open_dismisses_modal_without_clearing_newer_activation() {
	mut s := fixture_sidebar()
	key := ProjectGroupKey{ paths: ['/repo'] }
	s.open_workspace_and_activate_thread(fixture_metadata(1, 'A', 1), ['/repo'], key.clone())
	request := request_for(&s, .find_or_create_workspace)
	s.state.pending_thread_activation = 2
	s.complete_request(request.id, NativeReply{ error_message: 'cancelled' }) or { panic(err) }
	assert s.pending_activation() == ?u64(2)
	assert s.effects.any(it.kind == .native_call && it.call.operation == .dismiss_connection_modal && it.call.workspace == 20)
	assert request.task_id !in s.pending
	s.open_workspace_and_activate_thread(fixture_metadata(2, 'B', 2), ['/repo'], key)
	request2 := request_for(&s, .find_or_create_workspace)
	s.complete_request(request2.id, NativeReply{ error_message: 'failed' }) or { panic(err) }
	assert s.pending_activation() == none
	s.shutdown()
}

fn test_archive_cancellation_rolls_back_completed_persists_in_reverse() {
	mut s := fixture_sidebar()
	roots := [RootPlan{ root_path: '/one', project: 21, repository: 1001 },
		RootPlan{ root_path: '/two', project: 21, repository: 1002 }]
	task := s.start_archive_worktree_task(1, roots) or { panic('archive') }
	persist1 := request_for(&s, .persist_worktree_state)
	s.complete_request(persist1.id, NativeReply{ ok: true, persist_id: 11 }) or { panic(err) }
	remove1 := request_for(&s, .remove_root)
	s.complete_request(remove1.id, NativeReply{ ok: true }) or { panic(err) }
	persist2 := request_for(&s, .persist_worktree_state)
	s.cancel_task(task)
	s.complete_request(persist2.id, NativeReply{ ok: true, persist_id: 22 }) or { panic(err) }
	rollback2 := request_for(&s, .rollback_persist)
	assert rollback2.call.persist_id == 22
	assert !s.requests.any(it.call.operation == .remove_root)
	s.complete_request(rollback2.id, NativeReply{ ok: true }) or { panic(err) }
	rollback1 := request_for(&s, .rollback_persist)
	assert rollback1.call.persist_id == 11
	s.complete_request(rollback1.id, NativeReply{ ok: true }) or { panic(err) }
	assert task !in s.pending
	assert !s.effects.any(it.kind == .native_call && it.call.operation == .cleanup_completed_archive)
	assert u64(1001) !in s.entity_references && u64(1002) !in s.entity_references
	s.shutdown()
}

fn test_archive_remove_failure_unarchives_only_after_rollback() {
	mut s := fixture_sidebar()
	s.world.threads[0].archived = true
	task := s.start_archive_worktree_task(1, [RootPlan{ root_path: '/one', project: 21, repository: 1001 }]) or { panic('archive') }
	persist := request_for(&s, .persist_worktree_state)
	s.complete_request(persist.id, NativeReply{ ok: true, persist_id: 11 }) or { panic(err) }
	remove := request_for(&s, .remove_root)
	s.complete_request(remove.id, NativeReply{ error_message: 'permission denied' }) or { panic(err) }
	assert s.metadata_snapshot(1) or { panic('thread') }.archived
	rollback := request_for(&s, .rollback_persist)
	s.complete_request(rollback.id, NativeReply{ ok: true }) or { panic(err) }
	assert !(s.metadata_snapshot(1) or { panic('thread') }).archived
	assert task !in s.pending
	s.shutdown()
}

fn test_removal_cancellation_does_not_delete_terminal_or_start_disk_archive() {
	mut s := fixture_sidebar()
	terminal := TerminalThreadMetadata{ terminal_id: 9, worktree_paths: fixture_paths('/repo', '/repo') }
	s.world.terminals << terminal.clone()
	s.remove_workspaces_then([u64(20)], []u64{}, Continuation{ kind: .close_terminal, terminal: terminal, entry_workspace: ThreadEntryWorkspace{ open: 20 }, activate_panel_draft: false, roots: [RootPlan{ root_path: '/repo' }] })
	remove := request_for(&s, .remove_workspaces)
	s.complete_request(remove.id, NativeReply{ ok: true, bool_value: false }) or { panic(err) }
	assert s.world_snapshot().terminals.len == 1
	assert !s.requests.any(it.call.operation == .persist_worktree_state)
	assert !s.effects.any(it.kind == .native_call && it.call.operation == .delete_terminal)
	s.shutdown()
}

fn test_detached_archive_survives_sidebar_entity_release_and_drops_captures() {
	mut s := fixture_sidebar()
	task := s.start_archive_worktree_task(1, [RootPlan{ root_path: '/one', project: 21, repository: 1001 }]) or { panic('archive') }
	request := request_for(&s, .persist_worktree_state)
	s.release()
	assert !s.alive
	assert task in s.pending
	s.complete_request(request.id, NativeReply{ ok: true, persist_id: 55 }) or { panic(err) }
	remove := request_for(&s, .remove_root)
	s.complete_request(remove.id, NativeReply{ ok: true }) or { panic(err) }
	assert task !in s.pending
	assert s.effects.any(it.kind == .native_call && it.call.operation == .cleanup_completed_archive && it.call.thread_id == 1)
	assert u64(1001) !in s.entity_references
	s.shutdown()
}

fn test_title_regeneration_reloads_database_before_saving_and_clears_loading() {
	mut s := fixture_sidebar()
	s.world.settings = NativeSettings{ ...s.world.settings, thread_summary_model: 555 }
	s.regenerate_thread_title('session-1', 1, ['/repo'], none)
	first := request_for(&s, .load_database_thread)
	s.complete_request(first.id, NativeReply{ ok: true, database_thread: DatabaseThread{ messages: ['old'] } }) or { panic(err) }
	stream := request_for(&s, .stream_thread_title)
	s.complete_request(stream.id, NativeReply{ ok: true, text: 'Generated' }) or { panic(err) }
	reload := request_for(&s, .load_database_thread)
	s.complete_request(reload.id, NativeReply{
		ok:              true
		database_thread: DatabaseThread{
			messages: [
				'old',
				'new while generating',
			]
		}
	}) or { panic(err) }
	save := request_for(&s, .save_database_thread)
	db := save.call.database_thread or { panic('database snapshot') }
	assert db.title == 'Generated'
	assert db.messages.len == 2
	s.complete_request(save.id, NativeReply{ ok: true }) or { panic(err) }
	assert s.snapshot().regenerating_titles.len == 0
	assert s.metadata_snapshot(1) or { panic('thread') }.title == ?string('Generated')
	assert s.settings_snapshot().thread_summary_model == ?u64(555)
	s.shutdown()
}

fn test_mru_preview_dismissal_restores_original_without_access_time_mutation() {
	mut s := fixture_sidebar()
	s.update_entries()
	s.set_active_entry(ActiveEntry{ thread_id: 1, session_id: 'session-1', workspace_id: 20 })
	s.record_thread_access(1)
	s.toggle_thread_switcher_impl(false)
	assert s.switcher_snapshot() != none
	assert s.active_entry_snapshot() or { panic('preview') }.thread_id == 2
	assert u64(2) !in s.snapshot().thread_last_accessed
	s.restore_switcher_original()
	assert s.switcher_snapshot() == none
	assert s.active_entry_snapshot() or { panic('original') }.thread_id == 1
	assert u64(2) !in s.snapshot().thread_last_accessed
	s.shutdown()
}

fn test_native_menu_callbacks_use_captured_metadata_and_release_with_frames() {
	mut s := fixture_sidebar()
	s.update_entries()
	row := s.entry_snapshot(1) or { panic('row') }
	element := s.render_thread(1, row.thread(), false, false) or { panic(err) }
	frame := s.frame(element)
	rename := action_for(&s, .rename)
	s.world.threads[1].title = 'Changed externally'
	s.dispatch_binding(rename, InputEvent{})
	assert s.snapshot().rename_text == 'Second'
	s.finish_entry_rename()
	s.dispatch_binding(rename, InputEvent{})
	assert s.snapshot().rename_text == 'Second'
	assert s.binding_snapshot(rename) != none
	s.release_frame(frame.id)
	before := s.effects.len
	s.dispatch_binding(rename, InputEvent{})
	assert s.effects.len == before
	s.shutdown()
}

fn test_worktree_menu_switch_defer_preserves_two_distinct_event_turns() {
	mut s := fixture_sidebar()
	key := ProjectGroupKey{ paths: ['/repo'] }
	ws := s.workspace_snapshot(20) or { panic('workspace') }
	s.world.workspaces[20] = WorkspaceSnapshot{ ...ws, active_repository: 100, repositories: [RepositorySnapshot{ id: 100, work_directory_abs_path: '/repo' }] }
	binding := s.bind(ActionBinding{ kind: .switch_worktree, key: key, menu: 90 })
	s.dispatch_binding(binding, InputEvent{})
	assert !s.effects.any(it.kind == .native_call && it.call.operation == .dismiss_menu)
	s.run_deferred()
	assert s.effects.any(it.kind == .native_call && it.call.operation == .dismiss_menu)
	assert !s.effects.any(it.kind == .native_call && it.call.operation == .open_worktree_picker)
	s.run_deferred()
	assert s.effects.any(it.kind == .native_call && it.call.operation == .open_worktree_picker)
	s.shutdown()
}

fn test_decorative_prefix_uses_grapheme_and_byte_highlight_adjustment() {
	adapters := fixture_adapters()
	result := split_leading_icon_char('👩‍💻 task', [0, 12, 14], &adapters) or { panic(err) }
	value := result.value or { panic('icon') }
	assert value.icon == '👩‍💻'
	assert value.title == 'task'
	assert value.highlight_positions == [0, 2]
	ellipsis := pick_icon_glyph('...', &adapters) or { panic(err) }
	assert ellipsis.value == ?string('…')
	bracket := pick_icon_glyph('[!]', &adapters) or { panic(err) }
	assert bracket.value == ?string('!')
}

fn test_missing_native_adapters_report_failure_and_keep_database_state() {
	mut s := new_sidebar(fixture_world(), NativeAdapters{})
	s.rebuild_contents() or { assert err.msg().contains('adapter unavailable') }
	assert s.snapshot().contents.entries.len == 0
	s.create_new_thread(20)
	assert s.active_entry_snapshot() == none
	assert s.effects.any(it.kind == .log && it.text.contains('native adapter unavailable'))
	s.shutdown()
}

fn test_hovered_remote_rows_keep_session_and_group_callbacks_intact() {
	mut s := fixture_sidebar()
	s.update_entries()
	s.state.hovered_thread_index = 1
	row := s.entry_snapshot(1) or { panic('row') }
	frame := s.frame(s.render_thread(1, row.thread(), false, false) or { panic(err) })
	assert frame.root.kind == 'RightClickMenu'
	mut archives := 0
	for _, binding in s.bindings {
		if binding.kind == .archive_thread {
			assert binding.session_snapshot() == ?string('session-2')
			archives++
		}
	}
	assert archives == 2
	s.release_frame(frame.id)
	remote := RemoteConnection{ kind: .ssh, identity: 'developer@example' }
	key := ProjectGroupKey{ host: remote.clone(), paths: ['/remote'] }
	root := s.render_project_header(0, false, ProjectHeader{ key: key, label: 'remote', has_threads: true }, false) or { panic(err) }
	header := s.frame(root)
	for _, binding in s.bindings {
		if binding.kind in [.header_click, .open_header_menu, .new_entry_in_group] {
			assert binding.key.remote_snapshot() == ?RemoteConnection(remote)
		}
	}
	s.release_frame(header.id)
	s.shutdown()
}

fn test_window_retained_markdown_menu_outlives_weak_sidebar_callbacks() {
	mut s := fixture_sidebar()
	s.update_entries()
	row := s.entry_snapshot(1) or { panic('row') }
	frame := s.frame(s.render_thread(1, row.thread(), false, false) or { panic(err) })
	popup := s.retain_native_menu(frame.root.children[1].clone())
	markdown := action_for(&s, .open_markdown)
	rename := action_for(&s, .rename)
	s.release()
	assert s.binding_snapshot(markdown) != none
	assert u64(20) in s.entity_references
	count := s.effects.len
	s.dispatch_binding(rename, InputEvent{})
	assert s.effects.len == count
	s.dispatch_binding(markdown, InputEvent{})
	assert s.effects.any(it.kind == .native_call && it.call.operation == .open_thread_as_markdown)
	s.release_frame(popup.id)
	assert s.binding_snapshot(markdown) == none
	assert u64(20) !in s.entity_references
	s.shutdown()
}

fn test_archiving_active_thread_preserves_identity_for_neighbor_activation() {
	mut s := fixture_sidebar()
	s.update_entries()
	s.set_active_entry(ActiveEntry{ thread_id: 1, session_id: 'session-1', workspace_id: 20 })
	s.archive_thread('session-1')
	assert s.metadata_snapshot(1) or { panic('thread') }.archived
	assert s.active_entry_snapshot() or { panic('neighbor') }.thread_id == 2
	assert s.pending_activation() == none
	assert s.effects.any(it.kind == .native_call && it.call.operation == .load_agent_thread && it.call.metadata.session_id == ?string('session-2'))
	s.shutdown()
}

fn test_menu_open_uses_current_reorder_state_and_rolls_back_failed_captures() {
	mut s := fixture_sidebar()
	key := ProjectGroupKey{ paths: ['/repo'] }
	trigger := s.render_project_header_ellipsis_menu(0, '', key.clone(), false, true, 'project')
	frame := s.frame(trigger)
	open := action_for(&s, .open_header_menu)
	s.world.groups << GroupSnapshot{ key: ProjectGroupKey{ paths: ['/later'] } }
	menu := s.open_menu(open) or { panic(err) }
	mut up_disabled := false
	mut down_enabled := false
	for item in menu.root.children {
		if item.text == 'Move Up' { up_disabled = item.properties['disabled'] == 'true' }
		if item.text == 'Move Down' { down_enabled = item.properties['disabled'] == 'false' }
	}
	assert up_disabled && down_enabled
	s.release_frame(menu.id)
	s.release_frame(frame.id)
	s.shutdown()
	mut failed := new_sidebar(fixture_world(), NativeAdapters{})
	trigger2 := failed.render_project_header_ellipsis_menu(0, '', key.clone(), false, true, 'project')
	frame2 := failed.frame(trigger2)
	open2 := action_for(&failed, .open_header_menu)
	bindings := failed.bindings.len
	refs := failed.entity_references.clone()
	mut failed_as_expected := false
	failed.open_menu(open2) or {
		assert err.msg().contains('adapter unavailable')
		failed_as_expected = true
	}
	assert failed_as_expected
	assert failed.bindings.len == bindings
	assert failed.entity_references == refs
	failed.release_frame(frame2.id)
	failed.shutdown()
}

// Ownership regressions observe allocation identity and native destruction,
// including the ordinary scope-exit path without an explicit shutdown call.
fn shared_thread_row_survivor() arc.Arc[ThreadEntry] {
	row := list_entry_from_thread(ThreadEntry{
		metadata: ThreadMetadata{ thread_id: 91, title: 'Retained row' }
	})
	copy := row.clone()
	assert arc.ptr_eq(&row.thread_row, &copy.thread_row)
	assert row.thread_row.strong_count() == 2
	assert copy.thread().metadata.thread_id == 91
	return copy.thread_row.clone()
}

fn expired_thread_row() arc.Weak[ThreadEntry] {
	row := list_entry_from_thread(ThreadEntry{})
	return row.thread_row.downgrade()
}

fn test_thread_rows_translate_arc_sharing_and_borrowing() {
	retained := shared_thread_row_survivor()
	assert retained.strong_count() == 1
	assert retained.get().metadata.display_title() == 'Retained row'
	weak := expired_thread_row()
	assert weak.upgrade() == none
}

struct LifecycleRecord {
	kind EffectKind
	id   u64
}

fn sidebar_resources_leaving_scope(events chan LifecycleRecord, explicit_shutdown bool) (arc.Weak[SidebarLifetime], u64) {
	mut s := new_sidebar(World{}, NativeAdapters{
		lifecycle: fn [events] (effect Effect) {
			events <- LifecycleRecord{ effect.kind, effect.id }
		}
	})
	s.retain_entity(900)
	s.retain_entity(900)
	s.release_entity(900)
	subscription := s.subscribe(900, .workspace_panel, 0)
	s.dispatch_event(subscription, SidebarEvent{ kind: .focus_in })
	binding := s.bind(ActionBinding{ kind: .notify })
	s.dispatch_binding(binding, InputEvent{})
	task := s.begin_task(Continuation{ kind: .native_detached, held_entities: [u64(901)] })
	request := s.request(task, NativeCall{ operation: .create_worktree })
	weak := s.downgrade()
	if explicit_shutdown { s.shutdown() }
	return weak, request
}

fn test_sidebar_drop_releases_native_resources_and_invalidates_weak_captures() {
	for explicit_shutdown in [false, true] {
		events := chan LifecycleRecord{ cap: 128 }
		weak, pending_request := sidebar_resources_leaving_scope(events, explicit_shutdown)
		assert weak.upgrade() == none
		mut references := map[u64]int{}
		mut subscriptions := map[u64]int{}
		mut cancelled := map[u64]int{}
		for events.len > 0 {
			event := <-events
			match event.kind {
				.retain_entity { references[event.id]++ }
				.release_entity { references[event.id]-- }
				.subscribe { subscriptions[event.id]++ }
				.unsubscribe { subscriptions[event.id]-- }
				.cancel_request { cancelled[event.id]++ }
				else {}
			}
		}
		assert u64(900) in references && u64(901) in references
		for _, count in references { assert count == 0 }
		assert subscriptions.len == 8
		for _, count in subscriptions { assert count == 0 }
		assert cancelled[pending_request] == 1
		// The initialization channel request also belongs to the runtime.
		assert cancelled.len == 2
		for _, count in cancelled { assert count == 1 }
	}
}

fn test_completed_request_disarms_drop_cancellation() {
	events := chan LifecycleRecord{ cap: 128 }
	mut s := new_sidebar(World{}, NativeAdapters{
		lifecycle: fn [events] (effect Effect) {
			events <- LifecycleRecord{ effect.kind, effect.id }
		}
	})
	request := request_for(&s, .channels_with_threads)
	s.complete_request(request.id, NativeReply{ ok: true }) or { panic(err) }
	s.shutdown()
	for events.len > 0 {
		event := <-events
		assert event.kind != .cancel_request || event.id != request.id
	}
}

fn native_thread_row_outliving_sidebar(events chan LifecycleRecord) arc.Arc[ThreadEntry] {
	adapters := fixture_adapters()
	mut s := new_sidebar(fixture_world(), NativeAdapters{
		...adapters
		lifecycle: fn [events] (effect Effect) {
			events <- LifecycleRecord{ effect.kind, effect.id }
		}
	})
	s.update_entries()
	row := s.entry_snapshot(1) or { panic('thread row') }
	assert row.kind == .thread_row
	return row.thread_row.clone()
}

fn test_shared_thread_row_keeps_native_workspace_alive_after_sidebar_drop() {
	events := chan LifecycleRecord{ cap: 256 }
	mut row := native_thread_row_outliving_sidebar(events)
	assert row.get().workspace.open_id() == ?u64(20)
	mut balance := 0
	for events.len > 0 {
		event := <-events
		if event.id == 20 {
			if event.kind == .retain_entity { balance++ }
			if event.kind == .release_entity { balance-- }
		}
	}
	assert balance == 1
	mut other := row.clone()
	row.drop()
	assert other.get().workspace.open_id() == ?u64(20)
	assert events.len == 0
	other.drop()
	assert events.len == 1
	last := <-events
	assert last.kind == .release_entity && last.id == 20
}

fn archive_capture_leaving_scope() arc.Weak[ThreadEntry] {
	row := list_entry_from_thread(ThreadEntry{ metadata: ThreadMetadata{ thread_id: 99 } })
	capture := ThreadToArchive{ entry: SharedThreadEntry{ value: row.thread_row.clone() } }
	if retained := capture.entry_snapshot() {
		assert retained.get().metadata.thread_id == 99
		assert arc.ptr_eq(&row.thread_row, &retained.value)
	}
	return row.thread_row.downgrade()
}

fn test_optional_archive_capture_releases_shared_row_on_scope_exit() {
	weak := archive_capture_leaving_scope()
	assert weak.upgrade() == none
}
