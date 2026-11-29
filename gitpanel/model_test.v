// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

fn status_for_model_test(path string, index StatusCode, worktree StatusCode) StatusEntry {
	return StatusEntry{ repo_path: path, status: FileStatus{ kind: .tracked, index_status: index, worktree_status: worktree } }
}

fn panel_for_model_test(repo Repository, tree bool) GitPanel {
	return GitPanel{ active_repository: repo.clone(), project: Project{ active_repository_id: repo.id, repositories: [repo.clone()] }, view_mode: GitPanelViewMode{ is_tree: tree } }
}

fn test_tree_compaction_preserves_hidden_descendants_and_order() {
	mut state := TreeViewState{}
	mut seen := map[string]bool{}
	entries := [
		GitStatusEntry{ repo_path: 'z.txt' },
		GitStatusEntry{ repo_path: 'src/deep/b.v' },
		GitStatusEntry{ repo_path: 'src/deep/a.v' },
	]
	rows := state.build_tree_entries(.tracked, entries.clone(), mut seen)
	assert rows.len == 4
	assert rows[0].entry.kind == .directory
	assert rows[0].entry.directory.name == 'src/deep'
	assert rows[0].entry.directory.key.path == 'src/deep'
	assert rows[1].entry.entry.repo_path == 'src/deep/a.v'
	assert rows[1].entry.tree_depth == 1
	assert rows[2].entry.entry.repo_path == 'src/deep/b.v'
	assert rows[3].entry.entry.repo_path == 'z.txt'
	key := TreeKey{ section: .tracked, path: 'src/deep' }
	state.expanded_dirs[key.id()] = false
	collapsed := state.build_tree_entries(.tracked, entries.clone(), mut seen)
	assert collapsed[0].visible
	assert !collapsed[1].visible
	assert !collapsed[2].visible
	assert collapsed[3].visible
	assert state.directory_descendants[key.id()].len == 2
}

fn test_partially_staged_rows_have_independent_marks_and_one_file_target() {
	repo := Repository{
		id:        1
		statuses:  [
			status_for_model_test('partial.v', .modified, .modified),
			StatusEntry{ repo_path: 'conflict.v', status: FileStatus{ kind: .unmerged } },
			status_for_model_test('added.v', .added, .unmodified),
		]
		conflicts: {
			'conflict.v': true
		}
	}
	mut p := panel_for_model_test(repo.clone(), false)
	mut cx := PanelContext{ settings: GitPanelSettings{ group_by: .staging } }
	p.update_visible_entries(mut cx)
	assert p.change_entries.len == 3
	assert p.entry_count == 3
	assert p.projected_entries_by_path['partial.v'].len == 2
	assert p.conflicted_count == 1
	staged := p.entry_by_path_in_section('partial.v', .staged) or { panic('missing staged row') }
	unstaged := p.entry_by_path_in_section('partial.v', .unstaged) or { panic('missing unstaged row') }
	assert p.stage_intent_for_entry_index(staged) == .unstage
	assert p.stage_intent_for_entry_index(unstaged) == .stage
	p.mark_row(staged)
	p.mark_row(unstaged)
	p.selected_entry = unstaged
	assert p.marked_entries.len == 2
	assert p.effective_status_entries().len == 1
	assert p.effective_repo_paths() == ['partial.v']
	conflict := GitStatusEntry{ repo_path: 'conflict.v', status: FileStatus{ kind: .unmerged } }
	assert !GitHeaderEntry{ header: .staged }.contains(&conflict, &repo)
	assert !GitHeaderEntry{ header: .unstaged }.contains(&conflict, &repo)
}

fn test_shift_selection_shrinks_to_base_plus_current_range() {
	repo := Repository{
		id:       1
		statuses: [
			status_for_model_test('a.v', .unmodified, .modified),
			status_for_model_test('b.v', .unmodified, .modified),
			status_for_model_test('c.v', .unmodified, .modified),
			status_for_model_test('d.v', .unmodified, .modified),
		]
	}
	mut p := panel_for_model_test(repo, false)
	mut cx := PanelContext{ settings: GitPanelSettings{ group_by: .none } }
	p.update_visible_entries(mut cx)
	p.mark_row(3)
	p.apply_range_gesture(0, 2)
	assert p.marked_entries.len == 4
	p.apply_range_gesture(0, 1)
	assert p.marked_entries.len == 3
	assert p.row_is_marked(0)
	assert p.row_is_marked(1)
	assert !p.row_is_marked(2)
	assert p.row_is_marked(3)
}

fn test_marked_collapsed_directory_covers_hidden_files_but_not_next_section() {
	repo := Repository{
		id:       1
		statuses: [
			status_for_model_test('src/a.v', .unmodified, .modified),
			status_for_model_test('src/b.v', .unmodified, .modified),
			StatusEntry{ repo_path: 'new.v', status: FileStatus{ kind: .untracked } },
		]
	}
	mut p := panel_for_model_test(repo, true)
	key := TreeKey{ section: .tracked, path: 'src' }
	p.view_mode.state.expanded_dirs[key.id()] = false
	mut cx := PanelContext{ settings: GitPanelSettings{ group_by: .status, tree_view: true } }
	p.update_visible_entries(mut cx)
	index := p.directory_entry_index(&key) or { panic('missing directory') }
	p.mark_row(index)
	p.selected_entry = index
	marked := p.marked_file_entries()
	assert marked.len == 2
	assert marked[0].repo_path == 'src/a.v'
	assert marked[1].repo_path == 'src/b.v'
	assert p.effective_status_entries().len == 2
	assert p.view_mode.state.logical_indices.len == 4
}

fn test_finished_unstaged_discard_keeps_index_and_hides_only_unstaged_row() {
	repo := Repository{
		id:          1
		statuses:    [
			status_for_model_test('partial.v', .modified, .modified),
			status_for_model_test('gone.v', .unmodified, .modified),
		]
		pending_ops: {
			'partial.v': PendingOps{ repo_path: 'partial.v', ops: [PendingOp{ git_status: .reverted_unstaged, finished: true }] }
			'gone.v':    PendingOps{ repo_path: 'gone.v', ops: [PendingOp{ git_status: .reverted, finished: true }] }
		}
	}
	mut p := panel_for_model_test(repo, false)
	mut cx := PanelContext{ settings: GitPanelSettings{ group_by: .staging } }
	p.update_visible_entries(mut cx)
	assert p.changes_count == 2
	assert p.entry_count == 1
	assert p.entry_by_path_in_section('partial.v', .staged) != none
	assert p.entry_by_path_in_section('partial.v', .unstaged) == none
	assert p.entry_by_path('gone.v') == none
	assert p.section_file_counts[.staged] == 1
	assert p.section_file_counts[.unstaged] == 0
	assert p.entries[p.entries.len - 1].kind == .empty_section
}

fn test_counts_use_pending_staging_but_unstaged_predicates_keep_snapshot_semantics() {
	repo := Repository{
		id:          1
		statuses:    [status_for_model_test('a.v', .unmodified, .modified)]
		pending_ops: {
			'a.v': PendingOps{ repo_path: 'a.v', ops: [PendingOp{ git_status: .staged }] }
		}
	}
	ops := repo.pending_ops_for_path('a.v') or { panic('missing pending op') }
	assert ops.staging()
	assert !ops.staged()
	mut p := panel_for_model_test(repo, false)
	mut cx := PanelContext{}
	p.update_visible_entries(mut cx)
	only := p.single_staged_entry or { panic('pending staging should supply single-entry suggestion') }
	assert only.repo_path == 'a.v'
	assert p.tracked_staged_count == 1
	assert p.has_staged_changes()
	// Upstream deliberately checks the row's raw staging in these predicates.
	assert p.has_unstaged_changes()
	assert !p.has_unstaged_conflicts()
}

fn test_buffer_restore_is_once_and_never_overwrites_existing_text() {
	repo := Repository{ id: 1, work_directory_abs_path: '/repo' }
	mut p := panel_for_model_test(repo, false)
	p.reopen_commit_buffer_task = 7
	p.buffer_load = CommitBufferLoadState{ repo_id: 1, buffer_task: 7 }
	p.pending_commit_message_restores['/repo'] = SerializedCommitMessage{ message: 'saved draft', original_message: 'before amend', amend_pending: true }
	p.commit_template = GitCommitTemplate{ template: 'template text' }
	mut cx := PanelContext{}
	p.complete_commit_buffer(6, 1, Editor{ text: 'stale' }, mut cx)
	assert p.commit_editor.text == ''
	assert '/repo' in p.pending_commit_message_restores
	p.complete_commit_buffer(7, 1, Editor{ id: 30, text: 'live collaborative draft' }, mut cx)
	assert p.commit_editor.text == 'live collaborative draft'
	assert p.amend_pending
	assert p.original_commit_message or { '' } == 'before amend'
	assert '/repo' !in p.pending_commit_message_restores
	p.commit_editor.text = ''
	p.apply_loaded_commit_template()
	assert p.commit_editor.text == 'template text'
}

fn test_serialization_filters_template_and_preserves_other_repository_drafts() {
	first := Repository{ id: 1, work_directory_abs_path: '/a' }
	second := Repository{ id: 2, work_directory_abs_path: '/b', commit_message: 'other draft' }
	mut p := panel_for_model_test(first, false)
	p.project.repositories << second
	p.commit_template = GitCommitTemplate{ template: ' # template ' }
	p.commit_editor.text = '# template'
	messages := p.serialized_commit_messages()
	assert '/a' !in messages
	assert messages['/b'].message or { '' } == 'other draft'
	p.amend_pending = true
	amended := p.serialized_commit_messages()
	assert amended['/a'].amend_pending
	assert amended['/a'].message == none
}

fn test_history_response_prioritizes_received_entries_over_loading_and_error() {
	entry := CommitHistoryEntry{ sha: 'abc', tag_names: ['v1'] }
	history := commit_history_from_response([entry], true, 'transient error')
	assert history.kind == .loaded
	assert history.entries.len == 1
	assert commit_history_from_response([]CommitHistoryEntry{}, true, 'failed').kind == .error
	assert commit_history_from_response([]CommitHistoryEntry{}, true, none).kind == .loading
	assert commit_history_from_response([]CommitHistoryEntry{}, false, none).kind == .loaded
}

fn test_template_response_waits_for_buffer_and_rejects_previous_generation() {
	repo := Repository{ id: 1, work_directory_abs_path: '/repo' }
	mut p := panel_for_model_test(repo, false)
	p.commit_editor = Editor{ id: 10, buffer_id: 10, text: '' }
	p.commit_template = GitCommitTemplate{ template: 'old repository template' }
	p.reopen_commit_buffer_task = 7
	p.buffer_load = CommitBufferLoadState{ repo_id: 1, buffer_task: 7, template_task: 8 }
	mut cx := PanelContext{}
	p.receive_commit_template(6, 1, GitCommitTemplate{ template: 'stale' }, none, mut cx)
	assert !p.buffer_load.template_ready
	p.receive_commit_template(8, 1, GitCommitTemplate{ template: 'current template' }, none, mut cx)
	assert p.commit_editor.text == ''
	p.complete_commit_buffer(7, 1, Editor{ id: 30, buffer_id: 30 }, mut cx)
	assert p.commit_editor.text == 'current template'
	assert p.commit_editor.min_lines == max_panel_editor_lines
	p.commit_editor.text = ''
	p.receive_commit_template(8, 1, GitCommitTemplate{ template: 'duplicate callback' }, none, mut cx)
	assert p.commit_editor.text == ''
}

fn test_serialization_uses_workspace_key_when_delay_finishes() {
	mut p := GitPanel{ workspace: Workspace{ session_id: 'temporary' } }
	mut cx := PanelContext{}
	p.serialize(mut cx)
	task := p.pending_serialization
	p.workspace.database_id = 42
	p.complete_serialization(task, mut cx)
	assert cx.effects.last().kind == 'kvp.write'
	assert cx.effects.last().metadata['key'] == 'GitPanel-"42"'
	p.serialize(mut cx)
	old := p.pending_serialization
	p.serialize(mut cx)
	p.complete_serialization(old, mut cx)
	assert p.pending_serialization != 0
	assert cx.effects.last().kind == 'gitpanel.serialize_after_delay'
}

fn test_tree_state_mut_borrows_the_original_owned_state() {
	mut mode := GitPanelViewMode{ is_tree: true }
	mut state := mode.tree_state_mut() or { panic('missing tree state') }
	state.logical_indices << 7
	assert mode.state.logical_indices == [7]
	read := mode.tree_state() or { panic('missing borrowed state') }
	assert read.logical_indices == [7]
	flat := GitPanelViewMode{}
	assert flat.tree_state() == none
}

fn test_collapsing_file_selects_nearest_expanded_ancestor() {
	repo := Repository{ id: 1, statuses: [status_for_model_test('src/deep/a.v', .unmodified, .modified)] }
	mut p := panel_for_model_test(repo, true)
	mut cx := PanelContext{ settings: GitPanelSettings{ tree_view: true } }
	p.update_visible_entries(mut cx)
	index := p.entry_by_path('src/deep/a.v') or { panic('missing file') }
	p.selected_entry = index
	p.collapse_selected_entry(mut cx)
	entry := p.get_selected_entry() or { panic('missing parent') }
	assert entry.kind == .directory
	assert entry.directory.key.path == 'src/deep'
	assert !entry.directory.expanded
}

fn test_mutating_callbacks_preserve_borrowed_repository_and_template_options() {
	repo := Repository{ id: 1, statuses: [status_for_model_test('a.v', .unmodified, .modified)] }
	mut p := panel_for_model_test(repo, false)
	mut cx := PanelContext{}
	for _ in 0 .. 2 {
		p.update_visible_entries(mut cx)
		assert p.active_repository != none
		p.complete_repository_access(1, GitAccess.yes)
		assert p.active_repository != none
	}
	p.commit_template = GitCommitTemplate{ template: 'retained template' }
	for _ in 0 .. 2 {
		p.commit_editor.text = ''
		p.apply_loaded_commit_template()
		assert p.commit_editor.text == 'retained template'
		assert p.commit_template != none
	}
}

fn test_bulk_staging_anchor_survives_rebuild_when_row_and_stage_stay_valid() {
	repo := Repository{ id: 1, statuses: [status_for_model_test('a.v', .modified, .unmodified)] }
	mut p := panel_for_model_test(repo, false)
	mut cx := PanelContext{ settings: GitPanelSettings{ group_by: .none } }
	p.update_visible_entries(mut cx)
	p.bulk_staging = BulkStaging{ repo_id: 1, anchor: 'a.v' }
	p.update_visible_entries(mut cx)
	assert p.bulk_staging != none
	assert p.active_repository != none
	p.update_visible_entries(mut cx)
	assert p.bulk_staging != none
}
