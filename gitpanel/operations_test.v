// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// These integration regressions exercise state transitions across the port's
// host boundary. They do not call a real Git repository or port upstream tests.
fn operation_fixture() GitPanel {
	repo := Repository{
		id:                      7
		worktree_id:             3
		work_directory_abs_path: '/project'
		statuses:                [
			StatusEntry{ repo_path: 'src/main.v', status: FileStatus.worktree(.modified) },
			StatusEntry{ repo_path: 'new.v', status: FileStatus{ kind: .untracked } },
		]
	}
	return GitPanel{
		active_repository: repo.clone()
		project:           Project{ repositories: [repo.clone()], active_repository_id: 7 }
		workspace:         Workspace{ id: 2, database_id: 2 }
		commit_editor:     Editor{ text: 'Fix calculation', focus_handle: 22 }
		add_coauthors:     false
		change_entries:    [
			GitStatusEntry{ repo_path: 'src/main.v', status: FileStatus.worktree(.modified), staging: .unstaged },
			GitStatusEntry{ repo_path: 'new.v', status: FileStatus{ kind: .untracked }, staging: .unstaged },
		]
	}
}

fn last_effect(cx &PanelContext, kind string) HostEffect {
	for i := cx.effects.len - 1; i >= 0; i-- {
		if cx.effects[i].kind == kind { return cx.effects[i].clone() }
	}
	assert false, 'missing expected host request ${kind}'
	return HostEffect{}
}

fn test_discarding_only_worktree_preserves_a_new_files_staged_version() {
	entry := GitStatusEntry{ repo_path: 'added.v', status: FileStatus{ kind: .tracked, index_status: .added, worktree_status: .modified }, staging: .partially_staged }
	partial := DiscardTarget.new(entry.clone(), .unstaged)
	assert partial.keeps_staged_changes()
	assert !partial.is_trashed()
	whole := DiscardTarget.new(entry.clone(), .all)
	assert whole.is_trashed()
	untracked := DiscardTarget.new(GitStatusEntry{ repo_path: 'new.v', status: FileStatus{ kind: .untracked } }, .unstaged)
	assert untracked.is_trashed()
}

fn test_commit_waits_for_staging_and_clears_message_only_on_success() {
	mut p := operation_fixture()
	mut cx := PanelContext{}
	p.skip_hooks_enabled = true
	p.commit_changes(p.commit_options(), mut cx)
	rewrap := last_effect(&cx, 'editor.rewrap_commit_message')
	assert cx.effects.filter(it.kind == 'repository.commit').len == 0
	p.complete_commit_rewrap(rewrap.id, 'Fix calculation', mut cx)
	stage := last_effect(&cx, 'repository.stage_entries')
	assert stage.paths == ['src/main.v'] // Untracked files are not auto-staged.
	assert p.commit_editor.text == 'Fix calculation'
	assert cx.effects.filter(it.kind == 'repository.commit').len == 0
	p.complete_commit(stage.id, none, mut cx)
	commit := last_effect(&cx, 'repository.commit')
	assert commit.metadata['no_verify'] == 'true'
	p.complete_commit(commit.id, 'commit failed', mut cx)
	assert p.commit_editor.text == 'Fix calculation'
	assert p.skip_hooks_enabled
	assert p.pending_commit == none

	p.commit_changes(p.commit_options(), mut cx)
	second_rewrap := last_effect(&cx, 'editor.rewrap_commit_message')
	p.complete_commit_rewrap(second_rewrap.id, 'Fix calculation', mut cx)
	second_stage := last_effect(&cx, 'repository.stage_entries')
	p.complete_commit(second_stage.id, none, mut cx)
	second_commit := last_effect(&cx, 'repository.commit')
	p.complete_commit(second_commit.id, none, mut cx)
	assert p.commit_editor.text == ''
	assert !p.skip_hooks_enabled
	assert p.pending_commit == none
}

fn test_whitespace_message_does_not_fall_back_to_suggestion() {
	mut p := operation_fixture()
	p.single_tracked_entry = p.change_entries[0].clone()
	p.commit_editor.text = ''
	assert p.has_commit_message()
	p.commit_editor.text = ' \n\t '
	assert !p.has_commit_message()
	assert p.custom_or_suggested_commit_message() == none
}

fn test_checkout_waits_for_both_index_and_head_jobs_after_one_fails() {
	mut p := operation_fixture()
	mut cx := PanelContext{}
	p.perform_checkout([
		DiscardTarget.new(GitStatusEntry{ repo_path: 'a.v', status: FileStatus.worktree(.modified) }, .all),
		DiscardTarget.new(GitStatusEntry{ repo_path: 'b.v', status: FileStatus{ kind: .tracked, index_status: .modified, worktree_status: .modified } }, .unstaged),
	], mut cx)
	open := last_effect(&cx, 'project.open_buffers')
	p.complete_checkout_buffers(open.id, [BufferReloadSnapshot{ id: 1, dirty: true }], mut cx)
	jobs := cx.effects.filter(it.kind == 'repository.checkout_files')
	assert jobs.len == 2
	assert jobs[0].message == 'HEAD'
	assert jobs[0].flag
	assert !jobs[1].flag // No revision means restore from the index.
	p.complete_checkout_part(jobs[0].id, 'first checkout failed', mut cx)
	assert open.id in p.ops.requests
	assert p.ops.requests[open.id].waiting.len == 1
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 0
	p.complete_checkout_part(jobs[1].id, none, mut cx)
	assert open.id !in p.ops.requests
	assert cx.effects.filter(it.kind == 'buffer.read_dirty_states').len == 0
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 0
}

fn test_patch_compression_keeps_utf8_boundaries_and_one_hunk_per_file() {
	line := 'a'.repeat(255) + 'é' + 'z'.repeat(40)
	diff := '--- a/file\n+++ b/file\n@@ -1 +1 @@\n+${line}\n@@ -5 +5 @@\n-old\n+new\n'
	compressed := GitPanel.compress_commit_diff(diff, 100)
	assert compressed.contains('@@ -1 +1 @@')
	assert compressed.contains('...[truncated]')
	assert compressed.contains('[...skipped 1 hunks...]')
	assert !compressed.contains('é')
	assert compressed.bytes().filter(it == u8(0xc3)).len == 0
	// The source's budget is best effort: at least one hunk per file survives.
	assert compressed.len > 100
}

fn test_remote_operation_lock_rejects_competing_credential_prompts() {
	mut p := operation_fixture()
	mut cx := PanelContext{}
	assert p.start_remote_operation(.fetch, mut cx)
	assert !p.start_remote_operation(.push, mut cx)
	assert p.pending_remote_operation == ?RemoteOperationKind(.fetch)
	p.clear_remote_operation(mut cx)
	assert p.start_remote_operation(.pull, mut cx)
}

fn test_load_failure_uses_defaults_and_released_workspace_cannot_resume() {
	mut cx := PanelContext{}
	mut load := GitPanel.load(Workspace{ id: 1, database_id: 5 }, Project{}, mut cx)
	assert load.request_id != 0
	panel := load.complete_load(none, 'invalid serialized JSON', mut cx) or { panic(err) }
	assert !panel.signoff_enabled
	assert panel.commit_editor.text == ''
	mut abandoned := GitPanel.load(Workspace{ id: 2, database_id: 6 }, Project{}, mut cx)
	abandoned.workspace.alive = false
	if _ := abandoned.complete_load(none, none, mut cx) {
		assert false, 'a released workspace must not be resurrected'
	}
}

fn test_checkout_reads_live_dirty_state_after_both_jobs_settle() {
	mut p := operation_fixture()
	mut cx := PanelContext{}
	p.perform_checkout([
		DiscardTarget.new(GitStatusEntry{ repo_path: 'a.v', status: FileStatus.worktree(.modified) }, .all),
		DiscardTarget.new(GitStatusEntry{ repo_path: 'b.v', status: FileStatus.worktree(.modified) }, .unstaged),
	], mut cx)
	open := last_effect(&cx, 'project.open_buffers')
	p.complete_checkout_buffers(open.id, [
		BufferReloadSnapshot{ id: 1, dirty: false },
		BufferReloadSnapshot{ id: 2, dirty: true },
	], mut cx)
	jobs := cx.effects.filter(it.kind == 'repository.checkout_files')
	assert jobs.len == 2
	p.complete_checkout_part(jobs[1].id, none, mut cx)
	assert cx.effects.filter(it.kind == 'buffer.read_dirty_states').len == 0
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 0
	p.complete_checkout_part(jobs[0].id, none, mut cx)
	dirty_query := last_effect(&cx, 'buffer.read_dirty_states')
	assert dirty_query.paths == ['1', '2']
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 0
	// Buffer 1 becomes dirty while checkout runs; buffer 2 becomes clean.
	// An incomplete callback cannot silently classify the missing buffer.
	p.complete_checkout_dirty_states(dirty_query.id, [BufferReloadSnapshot{ id: 1, dirty: true }], mut cx)
	assert dirty_query.id in p.ops.requests
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 0
	p.complete_checkout_dirty_states(dirty_query.id, [
		BufferReloadSnapshot{ id: 2, dirty: false },
		BufferReloadSnapshot{ id: 1, dirty: true },
	], mut cx)
	assert dirty_query.id !in p.ops.requests
	reload := last_effect(&cx, 'buffer.reload_all')
	assert reload.paths == ['1']
	// A duplicate response cannot queue another reload.
	p.complete_checkout_dirty_states(dirty_query.id, [
		BufferReloadSnapshot{ id: 1, dirty: true },
		BufferReloadSnapshot{ id: 2, dirty: true },
	], mut cx)
	assert cx.effects.filter(it.kind == 'buffer.reload_all').len == 1
}
