// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Native widget constructors belong to other modules. The owning placeholder
// identity is allocated here and retained by its pane/status bar after attach.
fn create_workspace_widget(kind string, workspace_id u64, window_id u64, project_id u64, fs_id u64, languages_id u64, dependencies []u64, data map[string]string, mut cx AppContext) u64 {
	id := cx.alloc_id()
	cx.emit(HostRequest{ operation: 'ui.create_widget', subject_id: id, workspace_id: workspace_id, window_id: window_id, project_id: project_id, fs_id: fs_id, languages_id: languages_id, text: kind.clone(), ids: dependencies.clone(), data: data.clone() })
	return id
}

// zed.rs:1467. All 24 toolbar registrations preserve their source order and
// the shared BufferSearchBar identity captured by QuickActionBar.
pub fn initialize_pane(workspace_id u64, pane_id u64, window_id u64, mut cx AppContext) {
	workspace := cx.workspace(workspace_id) or {
		cx.errors << err.msg()
		return
	}
	project := cx.project(workspace.project_id) or {
		cx.errors << err.msg()
		return
	}
	mut pane := (cx.panes[pane_id] or {
		cx.errors << 'Pane was released'
		return
	}).clone()
	if !pane.alive { return }
	mut search_bar_id := u64(0)
	for kind in [
		'onboarding::MultibufferHint',
		'git_ui::SoloDiffStyleToolbar',
		'git_ui_core::FileDiffStyleToolbar',
		'breadcrumbs::Breadcrumbs',
		'search::BufferSearchBar',
		'zed::QuickActionBar',
		'diagnostics::ToolbarControls',
		'search::ProjectSearchBar',
		'language_tools::LspLogToolbarItemView',
		'debugger_tools::DapLogToolbarItemView',
		'acp_tools::AcpToolsToolbarItemView',
		'zed::TelemetryLogToolbarItemView',
		'language_tools::SyntaxTreeToolbarItemView',
		'zed::MigrationBanner',
		'language_tools::HighlightsTreeToolbarItemView',
		'git_ui::ProjectDiffToolbar',
		'git_ui::StagedDiffToolbar',
		'git_ui::UnstagedDiffToolbar',
		'git_ui::BranchDiffToolbar',
		'git_ui::SoloDiffGitToolbar',
		'git_ui::CommitViewToolbar',
		'agent_ui::AgentDiffToolbar',
		'language_onboarding::BasedPyrightBanner',
		'image_viewer::ImageViewToolbarControls',
	] {
		mut dependencies := []u64{}
		mut data := map[string]string{}
		if kind == 'zed::QuickActionBar' { dependencies << search_bar_id }
		if kind == 'zed::MigrationBanner' {
			dependencies << workspace_id
			data['workspace_handle'] = 'weak'
		}
		languages_id := if kind == 'search::BufferSearchBar' {
			project.languages_id
		} else {
			u64(0)
		}
		id := create_workspace_widget(kind.clone(), workspace_id, window_id, project.id, 0, languages_id, dependencies, data, mut cx)
		if kind == 'search::BufferSearchBar' { search_bar_id = id }
		pane.toolbar_items << kind.clone()
		cx.emit(HostRequest{ operation: 'pane.toolbar.add_item', subject_id: id, workspace_id: workspace_id, window_id: window_id, ids: [pane_id], text: kind.clone() })
	}
	cx.panes[pane_id] = pane.clone()
}

fn initialize_status_bar(app_state &AppState, workspace_id u64, window_id u64, mut cx AppContext) {
	mut workspace := cx.workspace(workspace_id) or { return }
	project := cx.project(workspace.project_id) or { return }
	edit_menu := cx.alloc_id()
	cx.workspace_runtime.edit_prediction_menu_handles[workspace_id] = edit_menu
	cx.emit(HostRequest{ operation: 'popover_menu_handle.new', subject_id: edit_menu })
	edit_prediction := create_workspace_widget('edit_prediction_ui::EditPredictionButton', workspace_id, window_id, project.id, app_state.fs_id, 0, [
		app_state.user_store_id,
		edit_menu,
	], {
		'user_store_id':  app_state.user_store_id.str()
		'menu_handle_id': edit_menu.str()
	}, mut cx)
	workspace.actions['edit_prediction::ToggleMenu'] = ActionBinding{
		name:    'edit_prediction::ToggleMenu'
		handler: 'dispatch_workspace_initializer_action'
		data:    {
			'menu_handle_id': edit_menu.str()
		}
	}
	cx.emit(HostRequest{
		operation:    'workspace.register_action'
		workspace_id: workspace_id
		window_id:    window_id
		text:         'edit_prediction::ToggleMenu'
		data:         {
			'handler':        'dispatch_workspace_initializer_action'
			'menu_handle_id': edit_menu.str()
		}
	})
	mut widgets := map[string]u64{}
	widgets['edit_prediction_ui::EditPredictionButton'] = edit_prediction
	for kind in ['search::SearchButton', 'diagnostics::DiagnosticIndicator', 'workspace::ActiveFileName',
		'activity_indicator::ActivityIndicator', 'encoding_selector::ActiveBufferEncoding',
		'language_selector::ActiveBufferLanguage', 'toolchain_selector::ActiveToolchain',
		'vim::ModeIndicator', 'which_key::PendingKeystrokesIndicator', 'image_viewer::ImageInfo'] {
		widgets[kind] = create_workspace_widget(kind.clone(), workspace_id, window_id, project.id, 0, 0, []u64{}, map[string]string{}, mut cx)
	}
	lsp_menu := cx.alloc_id()
	cx.workspace_runtime.lsp_menu_handles[workspace_id] = lsp_menu
	cx.emit(HostRequest{ operation: 'popover_menu_handle.new', subject_id: lsp_menu })
	widgets['language_tools::LspButton'] = create_workspace_widget('language_tools::LspButton', workspace_id, window_id, project.id, 0, 0, [lsp_menu], {
		'menu_handle_id': lsp_menu.str()
	}, mut cx)
	workspace.actions['lsp_tool::ToggleMenu'] = ActionBinding{
		name:    'lsp_tool::ToggleMenu'
		handler: 'dispatch_workspace_initializer_action'
		data:    {
			'menu_handle_id': lsp_menu.str()
		}
	}
	cx.emit(HostRequest{
		operation:    'workspace.register_action'
		workspace_id: workspace_id
		window_id:    window_id
		text:         'lsp_tool::ToggleMenu'
		data:         {
			'handler':        'dispatch_workspace_initializer_action'
			'menu_handle_id': lsp_menu.str()
		}
	})
	for kind in ['go_to_line::CursorPosition', 'line_ending_selector::LineEndingIndicator',
		'git_ui::GitBlameStatus', 'git_ui::MergeConflictIndicator'] {
		widgets[kind] = create_workspace_widget(kind.clone(), workspace_id, window_id, project.id, 0, 0, []u64{}, map[string]string{}, mut cx)
	}
	for kind in ['search::SearchButton', 'language_tools::LspButton', 'diagnostics::DiagnosticIndicator',
		'workspace::ActiveFileName', 'git_ui::GitBlameStatus', 'git_ui::MergeConflictIndicator',
		'activity_indicator::ActivityIndicator'] {
		workspace.left_status_items << kind.clone()
		cx.emit(HostRequest{ operation: 'status_bar.add_left_item', subject_id: widgets[kind], workspace_id: workspace_id, window_id: window_id, text: kind.clone() })
	}
	for kind in ['edit_prediction_ui::EditPredictionButton', 'encoding_selector::ActiveBufferEncoding',
		'language_selector::ActiveBufferLanguage', 'toolchain_selector::ActiveToolchain',
		'line_ending_selector::LineEndingIndicator', 'go_to_line::CursorPosition',
		'image_viewer::ImageInfo',
		// Last means leftmost on the right side; changes here do not move the
		// earlier status widgets.
		'vim::ModeIndicator', 'which_key::PendingKeystrokesIndicator'] {
		workspace.right_status_items << kind.clone()
		cx.emit(HostRequest{ operation: 'status_bar.add_right_item', subject_id: widgets[kind], workspace_id: workspace_id, window_id: window_id, text: kind.clone() })
	}
	cx.workspaces[workspace_id] = workspace.clone()
}

pub fn dispatch_workspace_initializer_action(workspace_id u64, window_id u64, action string, mut cx AppContext) bool {
	workspace := cx.workspace(workspace_id) or { return false }
	if action !in workspace.actions { return false }
	if !workspace_window_alive(workspace_id, window_id, &cx) { return true }
	match action {
		'edit_prediction::ToggleMenu' {
			if handle := cx.workspace_runtime.edit_prediction_menu_handles[workspace_id] {
				cx.emit(HostRequest{ operation: 'popover_menu_handle.toggle', subject_id: handle, workspace_id: workspace_id, window_id: window_id })
			}
		}
		'lsp_tool::ToggleMenu' {
			if handle := cx.workspace_runtime.lsp_menu_handles[workspace_id] {
				cx.emit(HostRequest{ operation: 'popover_menu_handle.toggle', subject_id: handle, workspace_id: workspace_id, window_id: window_id })
			}
		}
		'assistant::ToggleFocus', 'assistant::FocusAgent', 'assistant::Toggle',
		'assistant::InlineAssist' {
			operation := match action {
				'assistant::ToggleFocus' { 'agent_panel.toggle_focus' }
				'assistant::FocusAgent' { 'agent_panel.focus' }
				'assistant::Toggle' { 'agent_panel.toggle' }
				else { 'inline_assistant.inline_assist' }
			}
			cx.emit(HostRequest{ operation: operation, workspace_id: workspace_id, window_id: window_id, text: action.clone() })
		}
		else { return false }
	}
	return true
}
