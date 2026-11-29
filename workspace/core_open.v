module workspace

// Opens or copies the selected file's permalink on its Git hosting provider.
pub fn open_file_permalink(project &Project, path ProjectPath, mut self Workspace, mut window Window, mut cx WorkspaceContext) u64 {
	return handle_file_permalink(project, path, mut self, false, mut window, mut cx)
}

pub fn copy_file_permalink(project &Project, path ProjectPath, mut self Workspace, mut window Window, mut cx WorkspaceContext) u64 {
	return handle_file_permalink(project, path, mut self, true, mut window, mut cx)
}

pub fn handle_file_permalink(project &Project, path ProjectPath, mut self Workspace, copy bool, mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	self.core.permalink_requests[id] = copy
	cx.emit('project.get_file_permalink', project.id, {
		'request': id.str()
		'path':    path.key()
		'window':  window.id.str()
	})
	return id
}

pub fn (mut self Workspace) complete_file_permalink(request_id u64, permalink string, failure string, mut cx WorkspaceContext) {
	copy_link := self.core.permalink_requests[request_id] or { return }
	self.core.permalink_requests.delete(request_id)
	if failure == '' {
		cx.emit(if copy_link { 'clipboard.write' } else { 'open_url' }, self.id, {
			'value': permalink
		})
		return
	}
	action := if copy_link { 'copy file permalink' } else { 'open file permalink' }
	message := 'Failed to ${action}: ${failure}'
	cx.log_error(failure)
	cx.emit('show_toast', self.toast_layer_id, {
		'id':      'file_permalink_action'
		'message': message
	})
}

pub fn prompt_and_open_paths(app_state AppState, options PathPromptOptions, create_new_window bool, mut cx WorkspaceContext) {
	mut selected_id := ?u64(none)
	mut selected_window := ?u64(none)
	candidates := workspace_windows_for_location(SerializedWorkspaceLocation{}, cx)
	if candidates.len > 0 {
		selected_window = candidates[0]
		index := cx.window_index(candidates[0])
		if index >= 0 {
			selected_id = cx.persistence.active_workspace_ids[candidates[0]] or { cx.windows[index].workspace_id }
		}
	}
	mut mode := if create_new_window {
		OpenPathPromptMode.new_window
	} else {
		OpenPathPromptMode.current_window
	}
	if selected_id == none {
		opened := Workspace.new_local([], app_state.clone(), none, {}, .activate, mut cx) or {
			cx.log_error(err.msg())
			return
		}
		selected_id = opened.workspace_id
		selected_window = opened.window_id
		mode = .select_path
	}
	workspace_id := selected_id or { return }
	window_id := selected_window or { return }
	wi := cx.workspace_index(workspace_id)
	window_index := cx.window_index(window_id)
	if wi < 0 || window_index < 0 { return }
	mut view := cx.workspaces[wi].clone()
	mut window := cx.windows[window_index].clone()
	if mode == .select_path {
		window.active = true
		cx.emit('activate_window', window.id, {})
	}
	prompt_for_open_path_and_open(mut view, app_state, options, mode, mut window, mut cx)
	cx.workspaces[wi] = view
	cx.windows[window_index] = window
}

pub fn prompt_for_open_path_and_open(mut self Workspace, app_state AppState, options PathPromptOptions, mode OpenPathPromptMode, mut window Window, mut cx WorkspaceContext) u64 {
	request := self.prompt_for_open_path(options.clone(), true, mode, mut window, mut cx)
	self.core.pending_open_prompt = PendingOpenPrompt{ request_id: request, options: options, mode: mode, app_state: app_state.clone() }
	return request
}

pub fn (mut self Workspace) complete_open_path_and_open(request_id u64, result ?OpenPathPromptResult, path_is_directory map[string]bool, failure string, mut window Window, mut cx WorkspaceContext) {
	pending := self.core.pending_open_prompt or { return }
	if pending.request_id != request_id { return }
	self.core.pending_open_prompt = none
	if failure != '' {
		cx.log_error(failure)
		return
	}
	selected := result or { return }
	if !selected.open_in_new_window {
		mut any_directory := false
		for path in selected.paths {
			if path_is_directory[path] {
				any_directory = true
				break
			}
		}
		if self.project.local && !any_directory {
			visible := if self.project.worktrees.any(it.visible) {
				OpenVisible.none
			} else {
				OpenVisible.all
			}
			results := self.open_paths(selected.paths.clone(), OpenOptions{ visible: visible }, none, mut window, mut cx)
			for opened in results {
				if opened.error != '' {
					cx.emit('show_workspace_error', self.id, {
						'error': opened.error
					})
				}
			}
			return
		}
		if window.multi_workspace {
			// MultiWorkspace is external. It opens these paths as a project in the
			// same OS window and activates the newly created workspace.
			cx.emit('multi_workspace.open_project', window.id, {
				'paths':     selected.paths.join('\n')
				'open_mode': 'activate'
			})
			return
		}
	}
	open_paths(selected.paths.clone(), pending.app_state.clone(), OpenOptions{ open_mode: .new_window, workspace_matching: .none }, mut cx) or { cx.log_error(err.msg()) }
}

pub fn init(app_state AppState, mut cx WorkspaceContext) {
	for component in ['component', 'theme_preview', 'toast_layer', 'history_manager'] {
		cx.emit('initialize_module', 0, {
			'module': component
			'fs':     app_state.fs_id.str()
		})
	}
	cx.emit('register_app_quit_handler', 0, {
		'callback': 'flush_windows_serialization_on_quit'
	})
	for action in ['close_window', 'reload', 'open', 'open_files'] {
		cx.emit('register_global_action', 0, {
			'action': action
		})
	}
}

pub fn handle_global_action(action string, open Open, mut cx WorkspaceContext) {
	match action {
		'close_window' { close_global(mut cx) }
		'reload' { reload(mut cx) }
		'open', 'open_files' {
			app_state := AppState.global(cx) or {
				cx.log_error(err.msg())
				return
			}
			directories := if action == 'open_files' {
				cx.can_select_mixed_files_and_dirs
			} else {
				true
			}
			new_window := if action == 'open' {
				open.create_new_window or { cx.default_open_new_window }
			} else {
				cx.default_open_new_window
			}
			prompt_and_open_paths(app_state, PathPromptOptions{ files: true, directories: directories, multiple: true }, new_window, mut cx)
		}
		else {}
	}
}

pub fn Workspace.new_local(abs_paths []string, app_state AppState, requesting_window ?u64, env map[string]string, open_mode OpenMode, mut cx WorkspaceContext) !OpenResult {
	mut inputs := cx.local_open_inputs.clone()
	cx.local_open_inputs.init_action = none
	if inputs.default_bounds == none { inputs.default_bounds = cx.persistence.default_bounds }
	if inputs.default_display == none { inputs.default_display = cx.persistence.default_display }
	if inputs.default_docks == none { inputs.default_docks = cx.persistence.default_docks }
	if inputs.window_bounds_override == none {
		inputs.window_bounds_override = window_bounds_env_override(cx)
	}
	mut project := inputs.project.clone()
	if project.id == 0 { project.id = cx.allocate_id() }
	project.local = true
	project.cli_environment = env.clone()
	cx.emit('project.create_local', project.id, {
		'client':       app_state.client_id.str()
		'node_runtime': app_state.node_runtime
		'fs':           app_state.fs_id.str()
		'environment':  env.str()
	})
	mut paths_to_open := []string{}
	for path in abs_paths {
		// Canonicalization failure retains the supplied path.
		paths_to_open << (inputs.canonical_paths[path] or { cx.persistence.canonical_paths[path] or { path.clone() } })
	}
	if inputs.serialized == none {
		mut roots := paths_to_open.clone()
		roots.sort()
		for _, candidate in cx.persistence.workspaces {
			if candidate.location.remote != none { continue }
			mut saved_roots := candidate.paths.clone()
			saved_roots.sort()
			if saved_roots == roots {
				inputs.serialized = candidate.clone()
				break
			}
		}
	}
	has_serialized := inputs.serialized != none
	serialized := inputs.serialized or { SerializedWorkspace{} }
	if has_serialized {
		saved := serialized.clone()
		paths_to_open = saved.paths.clone()
	}
	// Resolve every absolute path. Failed project-path resolution stays None.
	mut project_paths := []ResolvedOpenPath{}
	for path in paths_to_open {
		mut resolved := ?ProjectPath(none)
		mut resolution_pending := false
		if prepared := inputs.resolved_paths[path] {
			resolved = prepared.clone()
		} else {
			resolved = project_path_for_path(mut project, path.clone(), true, mut cx) or {
				resolution_pending = err.msg().contains('pending')
				if !resolution_pending { cx.log_error(err.msg()) }
				?ProjectPath(none)
			}
		}
		cx.emit('project.resolve_path', project.id, {
			'path':    path.clone()
			'visible': 'true'
		})
		project_paths << ResolvedOpenPath{ abs_path: path.clone(), project_path: resolved, pending: resolution_pending }
	}
	mut database_id := WorkspaceId{ value: inputs.next_database_id }
	if has_serialized {
		database_id = serialized.id
	} else if inputs.next_database_id == 0 {
		database_id = WorkspaceId{ value: cx.persistence.next_database_id }
		cx.persistence.next_database_id++
	}
	if inputs.toolchains.len == 0 {
		inputs.toolchains = (cx.persistence.toolchains[database_id.value] or { []SavedToolchain{} }).clone()
	}
	if failure := inputs.toolchain_error { return error(failure) }
	for saved_toolchain in inputs.toolchains {
		mut worktree_id := ?u64(none)
		for tree in project.worktrees {
			if tree.abs_path == saved_toolchain.worktree_path {
				worktree_id = tree.id
				break
			}
		}
		// A worktree may no longer exist. That does not prevent opening the workspace.
		id := worktree_id or { continue }
		mut is_file := inputs.existing_files[saved_toolchain.toolchain.path]
		if metadata := cx.persistence.metadata[saved_toolchain.toolchain.path] {
			is_file = metadata.exists && !metadata.is_dir && metadata.error_message == ''
		}
		if !is_file { continue }
		cx.emit('project.activate_toolchain', project.id, {
			'worktree_id': id.str()
			'path':        saved_toolchain.path
			'toolchain':   saved_toolchain.toolchain.path
		})
	}
	if has_serialized {
		saved := serialized.clone()
		project.user_toolchains = saved.user_toolchains.clone()
		for scope, toolchains in saved.user_toolchains {
			for toolchain in toolchains {
				cx.emit('project.add_toolchain', project.id, {
					'scope':     scope
					'toolchain': toolchain.path
				})
			}
		}
	}
	mut window_to_replace := requesting_window
	if open_mode == .new_window { window_to_replace = none }
	mut window := Window{}
	mut window_index := -1
	if replace_id := window_to_replace {
		window_index = cx.window_index(replace_id)
		if window_index < 0 {
			return error('requesting window ${replace_id} is no longer available')
		}
		window = cx.windows[window_index].clone()
	} else {
		window.id = cx.allocate_id()
		if override := inputs.window_bounds_override {
			window.bounds = override
		} else {
			mut restored_bounds := false
			if has_serialized {
				saved := serialized.clone()
				if display := saved.display {
					if bounds := saved.window_bounds {
						// Reopening a workspace restores its saved display and bounds.
						window.display_uuid = display.clone()
						window.bounds = bounds
						restored_bounds = true
					}
				}
			}
			if !restored_bounds {
				if bounds := inputs.default_bounds {
					// New/empty workspaces use the last known window bounds.
					window.bounds = bounds
					window.display_uuid = inputs.default_display
				} else {
					// A new window without saved bounds uses GPUI's cascade defaults.
					cx.emit('window.default_bounds', window.id, {})
				}
			}
		}
		cx.emit('open_window', window.id, {
			'display': window.display_uuid or { '' }
			'bounds':  window.bounds.str()
		})
	}
	mut view := Workspace.new(database_id, project, app_state.clone(), mut window, mut cx)
	if has_serialized {
		saved := serialized.clone()
		view.centered_layout = saved.centered_layout
	}
	// The initialization callback is dispatched before the window's first render.
	if callback := inputs.init_action {
		match callback {
			'set_open_in_dev_container' { view.open_in_dev_container = true }
			'keep_saved_state_while_restoring' { view.keeps_saved_state_while_restoring = true }
			else {
				cx.emit('workspace.invoke_init', view.id, {
					'callback': callback
					'window':   window.id.str()
				})
			}
		}
	}
	if window_to_replace != none {
		cx.emit(if open_mode == .activate {
			'multi_workspace.activate'
		} else {
			'multi_workspace.add'
		}, window.id, {
			'workspace': view.id.str()
		})
	} else {
		cx.emit('multi_workspace.create', window.id, {
			'workspace': view.id.str()
		})
	}
	if open_mode != .add || window_to_replace == none { window.workspace_id = view.id }
	view.multi_workspace = window.id
	view.active_workspace_id = window.workspace_id
	retain_workspace_state(view, window, mut cx)
	if cx.platform_os == 'windows' {
		for path in abs_paths {
			if path.starts_with(r'\\wsl$\') || path.starts_with(r'\\wsl.localhost\') {
				parts := path.trim_left('\\').split('\\')
				if parts.len > 1 { view.notify_wsl_path(parts[1], path, mut cx) }
				break
			}
		}
	}
	// An empty workspace has no paths. Serialized paths are checked before the
	// saved record is consumed by restoration.
	is_empty_workspace := project_paths.len == 0
	serialized_has_paths := if has_serialized {
		saved := serialized.clone()
		saved.paths.len > 0
	} else {
		false
	}
	all_paths_resolved := project_paths.all(it.project_path != none || it.pending)
	spec := PendingWorkspaceOpen{
		workspace_id:         view.id
		window_id:            window.id
		kind:                 'local'
		all_paths_resolved:   all_paths_resolved
		is_empty_workspace:   is_empty_workspace
		serialized_has_paths: serialized_has_paths
		default_docks:        inputs.default_docks
		open_mode:            open_mode
	}
	opened_items := open_items(mut view, if has_serialized {
		?SerializedWorkspace(serialized.clone())
	} else {
		none
	}, project_paths, mut window, mut cx) or {
		if err.msg().contains('pending') {
			retain_workspace_open(view, window, spec.clone(), mut cx)
			notify_if_database_failed(window.id, mut cx)
			return error('pending: workspace opening')
		}
		[]PathOpenResult{}
	}
	if opened_items.any(it.pending) {
		retain_workspace_open(view, window, spec.clone(), mut cx)
		notify_if_database_failed(window.id, mut cx)
		return error('pending: workspace opening')
	}
	view.finish_new_local_open(spec, opened_items.clone(), mut window, mut cx)
	retain_workspace_state(view, window, mut cx)
	notify_if_database_failed(window.id, mut cx)
	return OpenResult{ window_id: window.id, workspace_id: view.id, opened_items: opened_items }
}

pub fn (mut view Workspace) finish_new_local_open(spec PendingWorkspaceOpen, opened_items []PathOpenResult, mut window Window, mut cx WorkspaceContext) {
	if spec.all_paths_resolved && opened_items.len > 0 && opened_items.all(it.item == none && it.error == '' && !it.pending) {
		view.open_readme(mut window, mut cx)
	}
	// Default docks are restored only when both the requested and saved paths
	// are empty. Existing workspace layouts retain their own dock state.
	if spec.is_empty_workspace && !spec.serialized_has_paths {
		if docks := spec.default_docks {
			view.set_dock_structure(docks, mut window, mut cx)
			cx.notify()
		}
	}
	view.update_history(mut cx)
	if spec.open_mode in [.new_window, .activate] {
		window.active = true
		cx.emit('activate_window', window.id, {})
	}
	// Restricted worktrees automatically show the security modal.
	view.show_worktree_trust_security_modal(false, mut window, mut cx)
}
