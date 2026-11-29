// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

const action_docs_url = 'https://zed.dev/docs/'
const action_status_url = 'https://status.zed.dev'
const action_merch_url = 'https://merch.zed.dev/'

pub fn register_actions(app_state_id u64, workspace_id u64, window_id u64, mut cx AppContext) {
	mut actions := ['zed::OpenDocs', 'zed::OpenStatusPage', 'zed::GetMerch',
		'dev::DumpInputLatencyHistogram', 'dev::DumpAccessibilityTree', 'dev::CopyAccessibilityTree',
		'zed::Minimize', 'zed::Zoom', 'zed::ToggleFullScreen', 'dev::ToggleFpsOverlay',
		'dev::ResetFrameOverlayStats', 'zed::OpenZedUrl', 'dev::OpenUrlPrompt', 'zed::OpenBrowser',
		'workspace::Open', 'workspace::OpenFiles', 'projects::OpenRemote', 'zed::IncreaseUiFontSize',
		'zed::DecreaseUiFontSize', 'zed::ResetUiFontSize', 'zed::IncreaseBufferFontSize',
		'zed::DecreaseBufferFontSize', 'zed::ResetBufferFontSize', 'zed::ResetAllZoom',
		'cli::RegisterZedScheme', 'zed::OpenProjectSettingsFile', 'zed::OpenProjectTasks',
		'zed::OpenWorktreeSetupTasks', 'debugger::OpenProjectDebugTasks', 'project_panel::ToggleFocus',
		'outline_panel::ToggleFocus', 'collab_panel::ToggleFocus', 'terminal_panel::ToggleFocus',
		'workspace::NewWindow', 'workspace::CloseProject', 'workspace::NewFile']
	if cx.platform != 'windows' { actions << 'cli::InstallCliBinary' }
	if workspace := cx.workspaces[workspace_id] {
		if project := cx.projects[workspace.project_id] {
			if project.is_via_remote_server { actions << 'zed::OpenServerSettings' }
		}
	}
	actions << 'dev::DumpWorkspaceInfo'
	if cx.debug_build { actions << 'dev::ShowWorkspaceError' }
	cx.actions_runtime.registered_app_states[workspace_id] = app_state_id
	cx.actions_runtime.registered_actions[workspace_id] = actions.clone()
	for action in actions {
		if existing := cx.workspaces[workspace_id] {
			mut workspace := existing.clone()
			workspace.actions[action] = ActionBinding{ name: action.clone(), handler: 'dispatch_workspace_action' }
			cx.workspaces[workspace_id] = workspace.clone()
		}
		cx.emit(HostRequest{
			operation:    'workspace.register_action'
			workspace_id: workspace_id
			window_id:    window_id
			subject_id:   app_state_id
			text:         action
			data:         {
				'handler': 'dispatch_workspace_action'
			}
		})
	}
}

pub fn dispatch_workspace_action(workspace_id u64, window_id u64, action WorkspaceAction, mut cx AppContext) bool {
	registered := cx.actions_runtime.registered_actions[workspace_id] or { []string{} }
	if action.name !in registered {
		return dispatch_workspace_initializer_action(workspace_id, window_id, action.name.clone(), mut cx)
	}
	workspace := (cx.workspaces[workspace_id] or { return true }).clone()
	if !workspace.alive { return true }
	window := (cx.windows[window_id] or { return true }).clone()
	if !window.alive { return true }
	app_state_id := cx.actions_runtime.registered_app_states[workspace_id] or { workspace.app_state_id }
	project := (cx.projects[workspace.project_id] or { return true }).clone()
	match action.name {
		'zed::OpenDocs' { action_open_url(action_docs_url, mut cx) }
		'zed::OpenStatusPage' { action_open_url(action_status_url, mut cx) }
		'zed::GetMerch' { action_open_url(action_merch_url, mut cx) }
		'dev::DumpInputLatencyHistogram' {
			// The source captures a strong Project before spawning the report task.
			cx.emit(HostRequest{ operation: 'entity.retain', subject_id: project.id, text: 'project' })
			mut data := map[string]string{}
			mut flags := map[string]bool{}
			// Shared reports belong to this machine, not the collab host.
			if project.is_shared || project.is_via_collab {
				if username := project.current_username {
					data['reported_by'] = username.clone()
					flags['reported_by_present'] = true
				}
			}
			request := cx.request(HostRequest{
				operation:    'input_latency.snapshot_report'
				workspace_id: workspace_id
				window_id:    window_id
				project_id:   project.id
				data:         data
				flags:        flags
			})
			task := cx.new_task()
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:             task
				kind:             .input_latency
				phase:            .snapshot
				request_id:       request
				workspace_id:     workspace_id
				window_id:        window_id
				project_id:       project.id
				project_captured: true
				app_state_id:     app_state_id
			}
		}
		'dev::DumpAccessibilityTree' {
			text := accessibility_tree_dump(&window)
			app := cx.app_states[workspace.app_state_id] or { AppState{} }
			// Keep the source's Project clone alive while language lookup awaits.
			cx.emit(HostRequest{ operation: 'entity.retain', subject_id: project.id, text: 'project' })
			request := cx.request(HostRequest{
				operation:    'languages.language_for_name'
				languages_id: app.languages_id
				language:     'JSON'
			})
			task := cx.new_task()
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:             task
				kind:             .accessibility
				phase:            .language
				request_id:       request
				workspace_id:     workspace_id
				window_id:        window_id
				project_id:       project.id
				project_captured: true
				text:             text
			}
		}
		'dev::CopyAccessibilityTree' {
			cx.emit(HostRequest{ operation: 'clipboard.write', text: accessibility_tree_dump(&window) })
		}
		'zed::Minimize' {
			cx.emit(HostRequest{ operation: 'window.minimize', window_id: window_id })
		}
		'zed::Zoom' { cx.emit(HostRequest{ operation: 'window.zoom', window_id: window_id }) }
		'zed::ToggleFullScreen' {
			use_simple := cx.platform == 'macos' && (window.simple_fullscreen
				|| (!window.fullscreen && cx.settings.fullscreen_mode == 'simple'))
			cx.emit(HostRequest{
				operation: if use_simple {
					'window.toggle_simple_fullscreen'
				} else {
					'window.toggle_fullscreen'
				}
				window_id: window_id
			})
		}
		'dev::ToggleFpsOverlay' {
			cx.emit(HostRequest{ operation: 'window.cycle_debug_frame_overlay_mode', window_id: window_id })
		}
		'dev::ResetFrameOverlayStats' {
			cx.emit(HostRequest{ operation: 'window.reset_debug_frame_overlay_stats', window_id: window_id })
		}
		'zed::OpenZedUrl' {
			cx.emit(HostRequest{ operation: 'open_listener.open', arguments: [action.url.clone()] })
		}
		'dev::OpenUrlPrompt' {
			cx.emit(HostRequest{ operation: 'workspace.toggle_open_url_modal', workspace_id: workspace_id, window_id: window_id })
		}
		'zed::OpenBrowser' {
			task := cx.new_task()
			request := cx.request(HostRequest{ operation: 'url.parse', text: action.url.clone() })
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:         task
				kind:         .browser
				phase:        .parse_url
				request_id:   request
				workspace_id: workspace_id
				window_id:    window_id
				text:         action.url.clone()
			}
		}
		'workspace::Open', 'workspace::OpenFiles' {
			is_open := action.name == 'workspace::Open'
			if is_open {
				cx.emit(HostRequest{ operation: 'telemetry.event', text: 'Project Opened' })
			}
			new_window := if is_open {
				action.create_new_window or { cx.settings.default_open_behavior == 'new_window' }
			} else {
				cx.settings.default_open_behavior == 'new_window'
			}
			cx.emit(HostRequest{
				operation:    'workspace.prompt_for_open_path_and_open'
				workspace_id: workspace_id
				window_id:    window_id
				subject_id:   workspace.app_state_id
				flags:        {
					'files':       true
					'directories': if is_open { true } else { cx.can_select_mixed_files_and_dirs }
					'multiple':    true
					'new_window':  new_window
				}
			})
		}
		'projects::OpenRemote' {
			if !action.from_existing_connection {
				cx.emit(HostRequest{ operation: 'action.propagate', workspace_id: workspace_id, window_id: window_id })
				return true
			}
			if project.is_local { return true }
			new_window := action.create_new_window or { cx.settings.default_open_behavior == 'new_window' }
			cx.emit(HostRequest{ operation: 'telemetry.event', text: 'Project Opened' })
			request := cx.request(HostRequest{
				operation:    'workspace.prompt_for_open_path'
				workspace_id: workspace_id
				window_id:    window_id
				project_id:   project.id
				data:         {
					'directory_lister': 'project'
				}
				flags:        {
					'files':       true
					'directories': true
					'multiple':    true
					'new_window':  new_window
				}
			})
			task := cx.new_task()
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:              task
				kind:              .remote
				phase:             .remote_prompt
				request_id:        request
				workspace_id:      workspace_id
				window_id:         window_id
				project_id:        project.id
				create_new_window: new_window
			}
		}
		'zed::IncreaseUiFontSize', 'zed::DecreaseUiFontSize', 'zed::ResetUiFontSize',
		'zed::IncreaseBufferFontSize', 'zed::DecreaseBufferFontSize', 'zed::ResetBufferFontSize',
		'zed::ResetAllZoom' {
			if action.persist {
				app := cx.app_states[app_state_id] or { AppState{} }
				request := cx.request(HostRequest{ operation: 'settings.update_file.begin', fs_id: app.fs_id })
				task := cx.new_task()
				cx.actions_runtime.jobs[task.id] = ActionJob{
					task:         task
					kind:         .font_update
					phase:        .font_begin
					request_id:   request
					workspace_id: workspace_id
					window_id:    window_id
					fs_id:        app.fs_id
					font_action:  action.name.clone()
				}
			} else {
				emit_transient_font_action(action.name.clone(), mut cx)
			}
		}
		'cli::RegisterZedScheme' {
			task := cx.new_task()
			request := cx.request(HostRequest{ operation: 'install_cli.register_zed_scheme', workspace_id: workspace_id, window_id: window_id })
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:         task
				kind:         .scheme
				phase:        .scheme_registration
				request_id:   request
				workspace_id: workspace_id
				window_id:    window_id
			}
		}
		'zed::OpenProjectSettingsFile' {
			open_project_settings_file(workspace_id, window_id, mut cx)
		}
		'zed::OpenProjectTasks' { open_project_tasks_file(workspace_id, window_id, mut cx) }
		'zed::OpenWorktreeSetupTasks' {
			open_worktree_setup_tasks_file(workspace_id, window_id, mut cx)
		}
		'debugger::OpenProjectDebugTasks' {
			open_project_debug_tasks_file(workspace_id, window_id, mut cx)
		}
		'project_panel::ToggleFocus', 'outline_panel::ToggleFocus', 'collab_panel::ToggleFocus',
		'terminal_panel::ToggleFocus' {
			panel := match action.name {
				'project_panel::ToggleFocus' { 'project' }
				'outline_panel::ToggleFocus' { 'outline' }
				'collab_panel::ToggleFocus' { 'collab' }
				else { 'terminal' }
			}
			cx.emit(HostRequest{ operation: 'workspace.toggle_panel_focus', workspace_id: workspace_id, window_id: window_id, text: panel })
		}
		'workspace::NewWindow', 'workspace::NewFile' {
			task := cx.new_task()
			request := cx.request(HostRequest{ operation: 'workspace.open_new', subject_id: app_state_id })
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:         task
				kind:         if action.name == 'workspace::NewWindow' {
					.new_window
				} else {
					.new_file
				}
				phase:        .open_window
				request_id:   request
				app_state_id: app_state_id
			}
		}
		'workspace::CloseProject' {
			if window.kind != 'multi_workspace' { return true }
			task := cx.new_task()
			request := cx.request(HostRequest{
				operation:  'multi_workspace.remove_project_group'
				window_id:  window_id
				subject_id: window.multi_workspace_id
				text:       workspace.project_group_key.clone()
			})
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:         task
				kind:         .close_project
				phase:        .remove_group
				request_id:   request
				window_id:    window_id
				workspace_id: workspace_id
			}
		}
		'cli::InstallCliBinary' { install_cli(workspace_id, window_id, mut cx) }
		'zed::OpenServerSettings' {
			task := cx.new_task()
			request := cx.request(HostRequest{ operation: 'project.open_server_settings', project_id: project.id })
			cx.actions_runtime.jobs[task.id] = ActionJob{
				task:         task
				kind:         .server_settings
				phase:        .server_buffer
				request_id:   request
				project_id:   project.id
				workspace_id: workspace_id
				window_id:    window_id
			}
		}
		'dev::DumpWorkspaceInfo' {
			cx.emit(HostRequest{ operation: 'sidebar.dump_workspace_info', workspace_id: workspace_id, window_id: window_id })
		}
		'dev::ShowWorkspaceError' {
			first := DebugError{}
			second := SecondDebugError{}
			for descriptor in [
				HostRequest{
					text: first.primary_message()
					data: {
						'severity': first.severity()
						'action':   first.primary_action()
					}
				},
				HostRequest{
					text: second.primary_message()
					data: {
						'severity': second.severity()
						'action':   second.primary_action()
					}
				},
			] {
				mut effect := descriptor.clone()
				effect.operation = 'workspace.show_error'
				effect.workspace_id = workspace_id
				cx.emit(effect)
			}
		}
		else { return false }
	}
	return true
}

fn action_open_url(url string, mut cx AppContext) {
	cx.emit(HostRequest{ operation: 'app.open_url', text: url })
}

pub fn install_cli(workspace_id u64, window_id u64, mut cx AppContext) {
	if cx.platform == 'windows' { return }
	cx.emit(HostRequest{ operation: 'install_cli.install_cli_binary', workspace_id: workspace_id, window_id: window_id })
}

fn emit_transient_font_action(action string, mut cx AppContext) {
	operations := match action {
		'zed::IncreaseUiFontSize' { ['theme.adjust_ui_font_size'] }
		'zed::DecreaseUiFontSize' { ['theme.adjust_ui_font_size'] }
		'zed::ResetUiFontSize' { ['theme.reset_ui_font_size'] }
		'zed::IncreaseBufferFontSize' { ['theme.increase_buffer_font_size'] }
		'zed::DecreaseBufferFontSize' { ['theme.decrease_buffer_font_size'] }
		'zed::ResetBufferFontSize' { ['theme.reset_buffer_font_size'] }
		else {
			['theme.reset_ui_font_size', 'theme.reset_buffer_font_size',
				'theme.reset_agent_ui_font_size', 'theme.reset_agent_buffer_font_size']
		}
	}
	for operation in operations {
		mut data := map[string]string{}
		mut flags := map[string]bool{}
		if action in ['zed::IncreaseUiFontSize', 'zed::DecreaseUiFontSize'] {
			data['callback'] = 'adjust_ui_font_size_callback'
			flags['increase'] = action == 'zed::IncreaseUiFontSize'
		}
		cx.emit(HostRequest{ operation: operation, data: data, flags: flags })
	}
}

// The native theme helper supplies its current adjusted size and applies its
// clamp/global update after this translated source-local closure returns.
pub fn adjust_ui_font_size_callback(size f32, increase bool) f32 {
	return if increase { size + 1 } else { size - 1 }
}
