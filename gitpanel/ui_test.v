// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

fn test_commit_title_limit_counts_unicode_scalars() {
	assert !commit_title_exceeds_limit('Aé🙂', 3)
	assert commit_title_exceeds_limit('Aé🙂', 2)
	assert !commit_title_exceeds_limit('any title', 0)
	assert commit_title_exceeds_limit('e\u0301', 1)
}

fn test_commit_button_preserves_disable_precedence() {
	mut p := GitPanel{ tracked_count: 1, commit_editor: Editor{ text: 'Explain the change' } }
	ok, title := p.configure_commit_button()
	assert ok
	assert title == 'Commit Tracked'
	p.generate_commit_message_task = u64(7)
	generating, reason := p.configure_commit_button()
	assert !generating
	assert reason == 'Generating commit message...'
	p.generate_commit_message_task = none
	p.amend_pending = true
	assert p.commit_button_title() == 'Amend Tracked'
	p.tracked_staged_count = 1
	assert p.commit_button_title() == 'Amend'
	p.project.read_only = true
	writable, access_reason := p.configure_commit_button()
	assert !writable
	assert access_reason == 'You do not have write access to this project'
}

fn test_collapsing_filled_editor_restores_auto_height() {
	mut p := GitPanel{ commit_editor_expanded: true }
	mut cx := PanelContext{}
	p.toggle_commit_editor(mut cx)
	assert p.commit_editor_collapsed
	assert p.commit_editor_toggled
	assert !p.commit_editor_expanded
	assert p.commit_editor.min_lines == max_panel_editor_lines
	assert p.commit_editor.max_lines == max_panel_editor_lines
	assert cx.effects.any(it.kind == 'editor.set_mode' && it.message == 'auto_height')
}

fn test_menus_match_grouping_and_deduplicated_file_count() {
	menu := git_panel_context_menu(true, false, false, true, true, true, false, .status, false, 1)
	assert menu.children.any(it.text == 'Stash Tracked')
	assert !menu.children.any(it.text == 'Stash Staged')
	assert menu.children.any(it.text == 'Unstage All' && it.disabled)
	p := GitPanel{}
	single := p.build_context_menu(false, true, true, false, 1, .multiple)
	assert single.children[0].text == 'Stage 1 File'
	assert single.children[1].text == 'Trash 1 File'
	assert single.children.any(it.text == 'Add to .gitignore' && !it.disabled)
	assert !single.children.any(it.text == 'View File History')
	tracked := p.build_context_menu(true, false, false, true, 2, .multiple)
	assert tracked.children[0].text == 'Unstage 2 Files'
	assert tracked.children[1].text == 'Restore 2 Files'
	assert tracked.children.any(it.text == 'View File Histories')
}

fn test_history_focus_clamps_and_empty_history_clears() {
	mut p := GitPanel{}
	mut cx := PanelContext{}
	p.set_commit_history(CommitHistory{
		kind:    .loaded
		entries: [
			CommitHistoryEntry{ sha: 'a' },
			CommitHistoryEntry{ sha: 'b' },
		]
	}, mut cx)
	p.select_previous_history_entry(mut cx)
	assert p.focused_history_entry == ?int(0)
	p.select_next_history_entry(mut cx)
	p.select_next_history_entry(mut cx)
	assert p.focused_history_entry == ?int(1)
	assert p.history_keyboard_nav
	assert p.commit_history_scroll_handle.index == 1
	p.set_commit_history(CommitHistory{ kind: .loaded, entries: [CommitHistoryEntry{ sha: 'a' }] }, mut cx)
	assert p.focused_history_entry == ?int(0)
	p.set_commit_history(CommitHistory{ kind: .loaded }, mut cx)
	assert p.focused_history_entry == none
}

fn test_history_uses_detached_head_and_active_workspace_repository() {
	sha := '0123456789abcdef0123456789abcdef01234567'
	repo := Repository{ id: 9, head_commit: CommitData{ sha: sha.clone() } }
	source := commit_history_log_source(&repo) or { panic('expected detached HEAD') }
	assert source.kind == 'sha'
	assert source.value == sha
	mut p := GitPanel{
		active_repository: repo.clone()
		workspace:         Workspace{ alive: true, active_item_kind: 'commit', active_repo_id: 9, active_commit_sha: sha.clone() }
		commit_history:    CommitHistory{ kind: .loaded, entries: [CommitHistoryEntry{ sha: sha.clone() }] }
	}
	mut cx := PanelContext{}
	p.update_active_history_sha(mut cx)
	assert p.active_history_sha == ?string(sha.clone())
	assert p.focused_history_entry == ?int(0)
	p.workspace.active_repo_id = u64(10)
	p.update_active_history_sha(mut cx)
	assert p.active_history_sha == none
}

fn test_saved_model_tooltip_distinguishes_authentication_and_availability() {
	mut cx := PanelContext{}
	cx.ui.saved_models = [SavedModelSelection{ provider: 'provider', model: 'missing' }]
	cx.ui.providers = {
		'provider': ModelProviderSnapshot{ authenticated: true, models: ['another'] }
	}
	assert GenerateCommitMessageConfigurationTooltip.new(&cx) == .saved_model_unavailable
	cx.ui.providers = {
		'provider': ModelProviderSnapshot{ authenticated: false }
	}
	assert GenerateCommitMessageConfigurationTooltip.new(&cx) == .configure_provider
	cx.ui.commit_model_available = true
	assert GenerateCommitMessageConfigurationTooltip.new(&cx) == .configure_provider
}

fn test_read_only_and_branch_dispatch_cannot_stage_rows() {
	mut p := GitPanel{ project: Project{ read_only: true } }
	mut cx := PanelContext{}
	assert p.dispatch_ui_action(&UiActionEvent{ action: 'stage_all' }, mut cx)
	assert cx.effects.len == 0
	p.project.read_only = false
	p.changes_mode = .branch
	assert p.dispatch_ui_action(&UiActionEvent{ action: 'toggle_staged_for_selected' }, mut cx)
	assert cx.effects.len == 0
}

fn test_stash_modal_empty_text_omits_message_and_dismisses() {
	mut p := GitPanel{ active_repository: Repository{ id: 42 } }
	mut cx := PanelContext{}
	mut modal := StashMessageModal{ kind: .tracked, message: ' \n\t ' }
	modal.confirm(mut p, mut cx)
	assert modal.dismissed
	assert cx.effects.any(it.kind == 'repository.stash_tracked' && it.message == '' && !it.flag)
	assert cx.effects.any(it.kind == 'dismiss_modal')
}

fn test_history_click_retains_rendered_commit_and_repository() {
	mut p := GitPanel{ workspace: Workspace{ id: 4 }, active_repository: Repository{ id: 99 } }
	mut cx := PanelContext{}
	event := UiActionEvent{
		action: 'open_history_commit'
		data:   {
			'sha':     'captured-sha'
			'repo_id': '17'
		}
	}
	assert p.dispatch_ui_action(&event, mut cx)
	assert cx.effects.len == 1
	assert cx.effects[0].repo_id == 17
	assert cx.effects[0].message == 'captured-sha'
}

fn test_previous_commit_and_footer_detached_head_rendering() {
	p := GitPanel{
		active_repository: Repository{
			id:          1
			head_commit: CommitData{ sha: 'different-head' }
			branch:      Branch{ name: 'main', most_recent_commit: CommitSummary{ sha: 'recent', summary: 'Recent branch commit', has_parent: false } }
		}
	}
	previous := p.render_previous_commit() or { panic('expected previous commit') }
	assert previous.children[0].text == 'Recent branch commit'
	assert previous.children[0].data['sha'] == 'recent'
	assert !previous.children[1].children.any(it.id == 'undo')
	footer := PanelRepoFooter.new('repo', none, CommitData{ sha: '0123456789abcdef' }, none)
	view := footer.render()
	assert view.children[0].children[1].text == '01234567'
}

fn test_commit_button_click_works_without_editor_focus() {
	mut p := GitPanel{
		active_repository: Repository{ id: 5 }
		tracked_count:     1
		commit_editor:     Editor{ text: 'Commit from button', focus_handle: 20 }
		focus_handle:      10
	}
	mut cx := PanelContext{ focused_handle: 10 }
	button := p.render_commit_button()
	assert button.children[0].children[0].action == 'commit_button_click'
	event := ui_action_event(&button.children[0].children[0])
	assert p.dispatch_ui_action(&event, mut cx)
	assert cx.effects.any(it.kind == 'telemetry' && it.message == 'Git Committed' && it.detail == 'Git Panel')
	assert cx.effects.any(it.kind == 'editor.rewrap_commit_message')
	assert p.pending_commit != none
}

fn test_cancel_generation_releases_all_child_requests() {
	mut p := GitPanel{
		generate_commit_message_task: 7
		ops:                          PanelOperations{
			requests: {
				u64(7): OperationContinuation{ kind: 'generation' }
				u64(8): OperationContinuation{ kind: 'generation_stream', parent_id: 7 }
				u64(9): OperationContinuation{ kind: 'generation_diff', parent_id: 7 }
			}
		}
	}
	mut cx := PanelContext{ effects: [HostEffect{ id: 7 }, HostEffect{ id: 8 }, HostEffect{ id: 9 }] }
	assert p.dispatch_ui_action(&UiActionEvent{ action: 'cancel_generate_commit_message' }, mut cx)
	assert p.generate_commit_message_task == none
	assert p.ops.requests.len == 0
	assert cx.effects.all(it.cancelled)
}

fn test_staging_callback_retains_rendered_path_after_list_changes() {
	original := GitStatusEntry{ repo_path: 'original.txt', status: FileStatus.worktree(.modified), staging: .unstaged }
	mut p := GitPanel{
		active_repository: Repository{ id: 15 }
		entries:           [GitListEntry{ kind: .status, entry: original.clone() }]
		change_entries:    [original.clone()]
		tracked_count:     1
	}
	mut cx := PanelContext{}
	repo := Repository{ id: 15 }
	row := p.render_status_entry(0, &original, 0, true, true, &repo, &cx)
	checkbox := row.children[row.children.len - 1].children[0].clone()
	event := ui_action_event(&checkbox)
	p.entries = [GitListEntry{ kind: .status, entry: GitStatusEntry{ repo_path: 'replacement.txt', status: FileStatus.worktree(.modified) } }]
	assert p.dispatch_ui_action(&event, mut cx)
	assert cx.effects.any(it.kind == 'repository.stage_entries' && it.paths == ['original.txt'])
	assert !cx.effects.any(it.kind == 'repository.stage_entries' && it.paths == ['replacement.txt'])
}

fn test_toggle_completion_closes_only_toggle_when_not_focused() {
	mut p := GitPanel{ workspace: Workspace{ id: 11 } }
	mut cx := PanelContext{}
	assert p.dispatch_ui_action(&UiActionEvent{ action: 'toggle' }, mut cx)
	request := cx.effects.last().id
	p.complete_panel_focus_toggle(request, false, mut cx)
	assert cx.effects.last().kind == 'workspace.close_panel'
	assert cx.ui.pending_focus_toggles.len == 0
	before := cx.effects.len
	assert p.dispatch_ui_action(&UiActionEvent{ action: 'toggle_focus' }, mut cx)
	focus_request := cx.effects.last().id
	p.complete_panel_focus_toggle(focus_request, false, mut cx)
	assert cx.effects.len == before + 1
}

fn test_repeated_ui_and_history_reads_preserve_owned_panel_state() {
	sha := '0123456789abcdef0123456789abcdef01234567'
	mut p := GitPanel{
		active_repository: Repository{
			id:          77
			head_commit: CommitData{ sha: sha.clone() }
			branch:      Branch{ name: 'main', most_recent_commit: CommitSummary{ sha: sha.clone(), summary: 'Retained commit' } }
			history:     [CommitHistoryEntry{ sha: sha.clone() }]
		}
		workspace:         Workspace{ id: 2, alive: true, active_item_kind: 'commit', active_repo_id: 77, active_commit_sha: sha.clone() }
		context_menu:      GitPanelContextMenu{ menu: UiElement{ kind: 'context_menu', text: 'Retained menu' } }
		focus_handle:      10
	}
	mut cx := PanelContext{ call_enabled: true, room: Room{ participants: [Participant{ can_write: true }] } }
	for _ in 0 .. 2 {
		view := p.render(mut cx)
		assert view.id == 'git_panel'
		assert p.active_repository != none
		assert p.context_menu != none
		assert cx.room != none
		p.update_active_history_sha(mut cx)
		assert p.workspace.active_commit_sha != none
		assert p.active_history_sha == ?string(sha.clone())
		p.preload_commit_history(mut cx)
		p.load_commit_history(mut cx)
		p.on_history_repository_event(77, 'graph', mut cx)
		p.deploy_history_context_menu(UiPoint{}, 0, mut cx)
		assert p.active_repository != none
		assert p.context_menu != none
		assert p.dispatch_ui_action(&UiActionEvent{ action: 'open_previous_commit' }, mut cx)
		assert p.active_repository != none
	}
	assert cx.effects.filter(it.kind == 'open_commit').len == 2
	assert operation_repository_snapshot(&p) or { panic('repository moved') }.id == 77
}
