// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Rust L1411: the editor module and MultiBuffer are external. The retained
// editor descriptor contains all configuration performed by this function.
pub fn commit_message_editor(text string, placeholder ?string, project &Project, in_panel bool, mut cx PanelContext) Editor {
	max_lines := if in_panel { max_panel_editor_lines } else { 18 }
	mut editor := Editor{
		id:                 cx.allocate_handle()
		buffer_id:          cx.allocate_handle()
		text:               text
		placeholder:        placeholder or { 'Enter commit message' }
		focus_handle:       cx.allocate_handle()
		min_lines:          max_lines
		max_lines:          max_lines
		use_autoclose:      false
		show_gutter:        false
		use_modal_editing:  true
		show_wrap_guides:   false
		show_indent_guides: false
	}
	cx.emit(HostEffect{
		kind:       'editor.configure'
		request_id: editor.id
		metadata:   {
			'project_id':        project.id.str()
			'collaboration_hub': 'project'
			'mode':              'auto_height'
			'context_menu':      'cut,copy,paste'
		}
	})
	return editor
}

// The context menu's cut/copy availability is evaluated at invocation, not at
// construction, so the external editor can supply its current selection.
pub fn (editor &Editor) render_context_menu() UiElement {
	return UiElement{
		kind:     'context_menu'
		children: [
			UiElement{ kind: 'action', text: 'Cut', action: 'editor.cut', disabled: !editor.has_selection },
			UiElement{ kind: 'action', text: 'Copy', action: 'editor.copy', disabled: !editor.has_selection },
			UiElement{ kind: 'action', text: 'Paste', action: 'editor.paste' },
		]
	}
}

// Rust L1466. Subscriptions are host registrations; their callbacks below keep
// panel decisions in this module instead of leaving source logic in an adapter.
pub fn GitPanel.new_with_serialized_panel(workspace Workspace, project Project, serialized_panel ?SerializedGitPanel, mut cx PanelContext) GitPanel {
	$if !ownership ? {
		$compile_error('Build gitpanel with V -ownership')
	}
	active_repository := project.active_repository()
	mut signoff_enabled := false
	mut was_serialized := false
	mut collapsed := cx.settings.commit_editor == .collapsed
	mut restores := map[string]SerializedCommitMessage{}
	if saved := serialized_panel {
		signoff_enabled = saved.signoff_enabled
		if value := saved.commit_editor_collapsed {
			collapsed = value
			was_serialized = true
		}
		restores = saved.commit_messages.clone()
	}
	mut initial_message := ''
	mut original_message := ?string(none)
	mut amend_pending := false
	seed_drafts := restores.clone()
	if repo := project.active_repository() {
		if draft := seed_drafts[repo.work_directory_abs_path] {
			// Seed only the matching repository's placeholder editor immediately.
			// The one-shot reopen restore is idempotent and never crosses repos.
			initial_message = draft.message or { '' }
			original_message = draft.original_message
			amend_pending = draft.amend_pending
		}
	}
	// This temporary editor is replaced after the active Git buffer loads.
	editor := commit_message_editor(initial_message, none, &project, true, mut cx)
	mut panel := GitPanel{
		active_repository:               active_repository
		commit_editor:                   editor
		commit_editor_collapsed:         collapsed
		commit_editor_toggled:           was_serialized
		amend_pending:                   amend_pending
		original_commit_message:         original_message
		pending_commit_message_restores: restores
		signoff_enabled:                 signoff_enabled
		project:                         project
		workspace:                       workspace
		focus_handle:                    cx.allocate_handle()
		view_mode:                       GitPanelViewMode{ is_tree: cx.settings.tree_view }
		observed_settings:               cx.settings.clone()
		observed_ai_enabled:             cx.ai_enabled
	}
	for event in ['focus', 'workspace.active_item_changed', 'settings', 'file_icons', 'ai_settings',
		'language_models', 'git_store'] {
		id := cx.emit(HostEffect{
			kind:         'subscribe'
			workspace_id: panel.workspace.id
			message:      event.clone()
			metadata:     {
				'lifetime': if event == 'ai_settings' { 'retained_settings' } else { 'detached' }
			}
		})
		if event == 'ai_settings' { panel.settings_subscription = id }
	}
	cx.emit(HostEffect{
		kind:         'language_model_selector.create'
		workspace_id: panel.workspace.id
		metadata:     {
			'intent':                'commit_message'
			'cycle_favorite_models': 'false'
			'focus_handle':          panel.focus_handle.str()
		}
	})
	panel.schedule_update(mut cx)
	return panel
}

pub fn (mut p GitPanel) handle_active_item_changed(mut cx PanelContext) {
	p.update_active_history_sha(mut cx)
	previous_base := p.branch_base.effective()
	p.follow_active_branch_diff(mut cx)
	p.update_entries_if_base_changed(previous_base, mut cx)
}

pub fn (mut p GitPanel) handle_settings_changed(mut cx PanelContext) {
	old := p.observed_settings.clone()
	settings := cx.settings.clone()
	// Changing the setting is an explicit request, so it wins over whatever
	// this workspace last persisted.
	if settings.commit_editor != old.commit_editor {
		collapsed := settings.commit_editor == .collapsed
		if collapsed != p.commit_editor_collapsed { p.toggle_commit_editor(mut cx) }
	}
	if settings.tree_view != old.tree_view {
		if p.view_mode.is_tree && !settings.tree_view {
			p.tree_expanded_dirs = p.view_mode.state.expanded_dirs.clone()
			p.view_mode = GitPanelViewMode{}
		} else if !p.view_mode.is_tree && settings.tree_view {
			p.view_mode = GitPanelViewMode{ is_tree: true, state: TreeViewState{ expanded_dirs: p.tree_expanded_dirs.clone() } }
		}
	}
	update_entries := settings.sort_by != old.sort_by || settings.group_by != old.group_by || settings.tree_view != old.tree_view
	if update_entries { p.bulk_staging = none }
	if settings.diff_stats != old.diff_stats || update_entries { p.update_visible_entries(mut cx) }
	if settings.file_icons != old.file_icons || settings.folder_indicator != old.folder_indicator || settings.date_style != old.date_style || settings.date_format != old.date_format {
		cx.notify()
	}
	p.observed_settings = settings
}

pub fn (mut p GitPanel) handle_ai_settings_changed(mut cx PanelContext) {
	if p.observed_ai_enabled != cx.ai_enabled {
		p.observed_ai_enabled = cx.ai_enabled
		cx.notify()
	}
}

pub fn (mut p GitPanel) handle_file_icons_changed(mut cx PanelContext) {
	cx.notify()
}

pub fn (mut p GitPanel) handle_language_model_event(event string, mut cx PanelContext) {
	if event in ['commit_message_model_changed', 'default_model_changed', 'provider_state_changed',
		'added_provider', 'removed_provider', 'providers_changed'] {
		cx.notify()
	}
}

pub fn (mut p GitPanel) handle_git_store_event(event string, active bool, detail string, mut cx PanelContext) {
	match event {
		'global_configuration_updated' {
			p.git_access = none
			p.schedule_update(mut cx)
		}
		'repository_added', 'repository_removed', 'active_repository_changed' {
			p.schedule_update(mut cx)
		}
		'statuses_changed', 'head_changed' {
			if active { p.schedule_update(mut cx) }
		}
		'index_write_error' {
			if p.workspace.alive {
				cx.emit(HostEffect{ kind: 'workspace.show_error', workspace_id: p.workspace.id, message: detail.clone() })
			}
		}
		'branch_list_changed' {
			if active { p.default_branch_may_have_changed(mut cx) }
		}
		else {}
	}
}

pub fn (mut p GitPanel) select_commit_message_model(provider string, model string, mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'settings.set_commit_message_model', metadata: {
		'provider': provider
		'model':    model
	} })
}

pub fn (mut p GitPanel) set_model_favorite(provider string, model string, favorite bool, mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'settings.toggle_model_favorite', flag: favorite, metadata: {
		'provider': provider
		'model':    model
	} })
}

pub struct PendingPanelLoad implements IClone {
pub mut:
	request_id  u64
	workspace   Workspace
	project     Project
	ready_panel ?GitPanel
	completed   bool
}

// Rust L9859. KeyValueStore reads and serde decoding are external. A request
// retains the weak workspace identity and resumes only while it is alive.
pub fn GitPanel.load(workspace Workspace, project Project, mut cx PanelContext) PendingPanelLoad {
	mut load := PendingPanelLoad{ workspace: workspace, project: project }
	if key := GitPanel.serialization_key(&load.workspace) {
		load.request_id = cx.emit(HostEffect{ kind: 'kvp.read_git_panel', workspace_id: load.workspace.id, message: key })
	} else if load.workspace.alive {
		load.ready_panel = GitPanel.new_with_serialized_panel(load.workspace.clone(), load.project.clone(), none, mut cx)
		load.completed = true
	}
	return load
}

pub fn (mut load PendingPanelLoad) complete_load(saved ?SerializedGitPanel, failure ?string, mut cx PanelContext) !GitPanel {
	if !load.workspace.alive || !cx.workspace_alive {
		return error('workspace was released while loading git panel')
	}
	if load.completed {
		if panel := load.ready_panel_snapshot() { return panel.clone() }
		return error('git panel load already completed')
	}
	load.completed = true
	mut panel_state := saved
	if message := failure {
		// Loading/decoding errors are logged and fall back to the default panel.
		cx.emit(HostEffect{ kind: 'log.error', message: 'loading git panel: ${message}' })
		panel_state = none
	}
	return GitPanel.new_with_serialized_panel(load.workspace.clone(), load.project.clone(), panel_state, mut cx)
}

fn (load &PendingPanelLoad) ready_panel_snapshot() ?GitPanel {
	if panel := load.ready_panel { return panel.clone() }
	return none
}
