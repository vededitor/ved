// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

// Rust: settings_ui.rs:450
pub fn init(mut cx Host) {
	init_renderers(mut cx)
	cx.update_queue = new_project_settings_update_queue(mut cx)
	for name in ['zed_actions::OpenSettings', 'zed_actions::assistant::OpenSkillCreator',
		'zed_actions::assistant::CreateSkillFromUrl'] {
		cx.request(NativeRequest{ operation: .register_action, text: name, callback: 'dispatch_application_action' })
	}
	cx.request(NativeRequest{ operation: .observe, text: 'Workspace', callback: 'register_workspace_actions' })
}

pub fn register_workspace_actions(workspace u64, mut cx Host) {
	for name in ['OpenSettingsAt', 'OpenSettingsPage', 'OpenSettings', 'OpenProjectSettings',
		'assistant::OpenSkillCreator', 'assistant::CreateSkillFromUrl'] {
		cx.request(NativeRequest{ operation: .register_action, object_id: workspace, text: name, callback: 'dispatch_workspace_action' })
	}
}

pub fn dispatch_application_action(name string, clipboard_skill_url ?string, mut cx Host) {
	match name {
		'OpenSettings' { open_settings_editor(none, none, none, mut cx) }
		'OpenSkillCreator' { open_skill_creator(SkillOpenMode{}, none, mut cx) }
		'CreateSkillFromUrl' {
			open_skill_creator(SkillOpenMode{ kind: .url, initial_url: clipboard_skill_url }, none, mut cx)
		}
		else {}
	}
}

pub fn dispatch_workspace_action(workspace_id u64, name string, path string, target ?SettingsFileTarget, clipboard_skill_url ?string, mut cx Host) {
	workspace := cx.workspaces[workspace_id] or { return }
	original := ?u64(workspace.window)
	match name {
		'OpenSettingsAt' { open_settings_editor_at_target(path, target, original, mut cx) }
		'OpenSettingsPage' { open_settings_editor_to_page(path, target, original, mut cx) }
		'OpenSettings' { open_settings_editor(none, none, original, mut cx) }
		'OpenProjectSettings' {
			mut tree_id := ?u64(none)
			if project := cx.projects[workspace.project] {
				for tree in project.worktrees {
					if tree.visible && tree.root_is_directory {
						tree_id = tree.id
						break
					}
				}
			}
			open_settings_editor(none, tree_id, original, mut cx)
		}
		'OpenSkillCreator' { open_skill_creator(SkillOpenMode{}, original, mut cx) }
		'CreateSkillFromUrl' {
			open_skill_creator(SkillOpenMode{ kind: .url, initial_url: clipboard_skill_url }, original, mut cx)
		}
		else {}
	}
}

// Rust: settings_ui.rs:704
pub fn open_settings_editor(path ?string, tree_id ?u64, original ?u64, mut cx Host) {
	mut target := ?SettingsFileTarget(none)
	if id := tree_id { target = SettingsFileTarget{ kind: .project, tree_id: id } }
	open_settings_editor_at_target(path, target, original, mut cx)
}

// Rust: settings_ui.rs:718
pub fn select_settings_file_target(target SettingsFileTarget, mut window SettingsWindow, mut cx Host) {
	for i, entry in window.files {
		matches := if target.kind == .user {
			entry.file.kind == .user
		} else {
			entry.file.worktree_id() == ?u64(target.tree_id)
		}
		if matches {
			window.change_file(i, mut cx)
			return
		}
	}
}

// Rust: settings_ui.rs:736
pub fn open_settings_editor_to_page(page string, target ?SettingsFileTarget, original ?u64, mut cx Host) {
	open_settings_editor_with(PendingOpen{ original_window: original, target: target, page: page }, mut cx)
}

// Rust: settings_ui.rs:777
pub fn open_settings_editor_at_target(path ?string, target ?SettingsFileTarget, original ?u64, mut cx Host) {
	open_settings_editor_with(PendingOpen{ original_window: original, target: target, path: path }, mut cx)
}

// Rust: settings_ui.rs:783
pub fn (mut window SettingsWindow) open_path(path string, mut cx Host) {
	if path.starts_with('languages.$(language)') {
		cx.log_error('language-specific settings links are not currently supported')
		return
	}
	query := '#' + path
	indices := window.filter_by_json_path(query)
	window.opening_link = true
	window.search_text = query
	cx.request(NativeRequest{ operation: .set_editor_text, object_id: window.search_bar, text: query })
	window.apply_match_indices(indices, query, mut cx)
	if indices.len == 1 {
		if search := window.search_index {
			key := search.key_lut[indices[0]]
			item := window.pages[key.page_index].items[key.item_index].clone()
			header := window.pages[key.page_index].items[key.header_index].clone()
			if window.filter_table[key.page_index][key.item_index] && item.kind == .subpage && header.kind == .section_header {
				window.push_sub_page(item.subpage, header.header, mut cx)
			}
		}
	}
	cx.notify(window.id)
}

// Rust: settings_ui.rs:840
pub fn open_skill_creator(mode SkillOpenMode, original ?u64, mut cx Host) {
	open_settings_editor_with(PendingOpen{ original_window: original, skill_mode: mode }, mut cx)
}

// Rust: settings_ui.rs:850
pub fn open_settings_editor_with(callback PendingOpen, mut cx Host) {
	cx.telemetry('Settings Viewed', {})
	for id, value in cx.windows {
		if !cx.alive(value.weak()) { continue }
		mut window := value.clone()
		window.original_window = callback.original_window
		cx.request(NativeRequest{ operation: .activate_window, window_id: id })
		window.apply_open_callback(callback, mut cx)
		cx.windows[id] = window
		return
	}
	mut pending := callback.clone()
	pending.stage = 'deferred'
	pending.request_id = cx.request(NativeRequest{ operation: .defer, callback: 'process_deferred_open' })
	cx.pending_opens << pending
}

pub fn process_deferred_open(request_id u64, mut cx Host) {
	for i, pending in cx.pending_opens {
		if pending.request_id != request_id || pending.stage != 'deferred' { continue }
		mut next := pending.clone()
		scale := cx.font_size / f32(16)
		mut decorations := cx.window_decorations.clone()
		if env := cx.decorations_environment {
			if env in ['server', 'client'] { decorations = env }
		}
		cx.finish(request_id, false)
		next.stage = 'open_window'
		next.request_id = cx.request(NativeRequest{
			operation: .open_window
			text:      'Zed — Settings'
			fields:    {
				'titlebar_transparent': 'true'
				'traffic_light_x':      '12'
				'traffic_light_y':      '12'
				'focus':                'true'
				'show':                 'true'
				'movable':              'true'
				'kind':                 'Normal'
				'app_id':               cx.app_id
				'decorations':          decorations
				'minimum_width':        (sidebar_width + content_min_width).str()
				'minimum_height':       '240'
				'width':                (cx.default_width * scale).str()
				'height':               (cx.default_height * scale).str()
				'display':              (cx.display or { u64(0) }).str()
				'bounds':               'centered'
			}
			callback:  'complete_open_window'
		})
		cx.pending_opens[i] = next
		return
	}
}

pub fn complete_open_window(request_id u64, mut cx Host) {
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	for i, pending in cx.pending_opens {
		if pending.request_id != request_id || pending.stage != 'open_window' { continue }
		saved := pending.clone()
		cx.pending_opens.delete(i)
		cx.finish(request_id, false)
		if err := reply.error {
			cx.log_error(err)
			return
		}
		mut window := new_settings_window(saved.original_window, mut cx)
		cx.bind_native_window(window.id, reply.object_id)
		window.apply_open_callback(saved, mut cx)
		cx.windows[window.id] = window
		return
	}
}

pub fn (mut window SettingsWindow) apply_open_callback(callback PendingOpen, mut cx Host) {
	if target := callback.target { select_settings_file_target(target, mut window, mut cx) }
	if page := callback.page {
		window.opening_link = false
		window.search_text = ''
		cx.request(NativeRequest{ operation: .set_editor_text, object_id: window.search_bar, text: '' })
		for mut flags in window.filter_table {
			for mut flag in flags { flag = true }
		}
		window.has_query = false
		window.filter_matches_to_file()
		mut found := -1
		for i, entry in window.navbar_entries {
			if entry.is_root && entry.title.to_lower_ascii() == page.to_lower_ascii() {
				found = i
				break
			}
		}
		if found < 0 {
			cx.log_error('settings page not found: ${page}')
			return
		}
		window.open_and_scroll_to_navbar_entry(found, none, false, mut cx)
	} else if path := callback.path {
		window.open_path(path, mut cx)
	} else if mode := callback.skill_mode {
		window.navigate_to_skill_creator(mode, mut cx)
	} else if callback.target != none {
		cx.notify(window.id)
	}
}

// Rust: settings_ui.rs:4166
pub fn (mut window SettingsWindow) open_current_settings_file(mut cx Host) {
	match window.current_file.kind {
		.user {
			original := window.original_window or { return }
			if multi := cx.multi_workspaces[original] {
				if multi.readable {
					workspace := cx.workspaces[multi.active_workspace] or {
						cx.request(NativeRequest{ operation: .remove_window, window_id: window.id })
						return
					}
					request := cx.request(NativeRequest{ operation: .local_workspace, object_id: workspace.id, window_id: original, callback: 'open_user_local_workspace' })
					cx.pending_opens << PendingOpen{ request_id: request, stage: 'local_workspace', workspace: WeakEntity{ id: workspace.id, kind: .workspace } }
				}
			}
			cx.request(NativeRequest{ operation: .remove_window, window_id: window.id })
		}
		.project {
			tree_id := window.current_file.tree_id
			path := join_relative(window.current_file.path, cx.local_settings_relative_path)
			mut workspace := ?WorkspaceSnapshot(none)
			mut tree := ?WorktreeSnapshot(none)
			for id in cx.workspace_order {
				candidate := cx.workspaces[id] or { continue }
				if !candidate.alive || candidate.window !in cx.multi_workspaces { continue }
				project := cx.projects[candidate.project] or { continue }
				for candidate_tree in project.worktrees {
					if candidate_tree.id == tree_id {
						workspace = candidate.clone()
						tree = candidate_tree.clone()
						break
					}
				}
				if workspace != none { break }
			}
			ws := workspace or {
				cx.log_error('No corresponding workspace contains worktree id: ${tree_id}')
				return
			}
			wt := tree or { return }
			mut pending := PendingOpen{ workspace: WeakEntity{ id: ws.id, kind: .workspace }, project: WeakEntity{ id: ws.project, kind: .project }, original_window: ws.window, settings_path: path.clone(), worktree_id: tree_id }
			if !wt.entries[path] {
				mut leases := []StrongLease{}
				if lease := cx.retain(wt.entity) { leases << lease }
				pending.stage = 'project_create'
				pending.request_id = cx.request(NativeRequest{ operation: .create_entry, object_id: wt.entity, path: path, text: cx.initial_project_settings, flag: true, leases: leases, callback: 'advance_open_file' })
			} else {
				pending.stage = 'project_open'
				pending.request_id = request_project_open(&pending, mut cx)
			}
			cx.pending_opens << pending
			cx.request(NativeRequest{ operation: .remove_window, window_id: window.id })
		}
		.server {}
		else {}
	}
}

fn request_project_open(pending &PendingOpen, mut cx Host) u64 {
	return cx.request(NativeRequest{ operation: .open_project_path, owner: pending.workspace, window_id: pending.original_window or { u64(0) }, object_id: pending.worktree_id, path: pending.settings_path, flag: true, callback: 'advance_open_file' })
}

// Rust: settings_ui.rs:4771
pub fn open_user_settings_in_workspace(workspace_id u64, mut cx Host) {
	workspace := cx.workspaces[workspace_id] or { return }
	lease := cx.retain(workspace.project) or { return }
	request := cx.request(NativeRequest{
		operation: .translate_paths
		object_id: workspace.project
		strings:   [
			cx.config_dir,
			cx.settings_path,
		]
		leases:    [lease]
		callback:  'advance_open_file'
	})
	cx.pending_opens << PendingOpen{ request_id: request, stage: 'user_translate', workspace: WeakEntity{ id: workspace_id, kind: .workspace }, project: WeakEntity{ id: workspace.project, kind: .project }, original_window: workspace.window }
}

pub fn advance_open_file(request_id u64, mut cx Host) {
	reply := (cx.replies[request_id] or { return }).clone()
	if !reply.complete { return }
	for i, entry in cx.pending_opens {
		if entry.request_id != request_id { continue }
		mut pending := entry.clone()
		if pending.stage == 'local_workspace' {
			cx.pending_opens.delete(i)
			cx.finish(request_id, false)
			if reply.error == none { open_user_settings_in_workspace(reply.object_id, mut cx) }
			return
		}
		if !cx.alive(pending.workspace) {
			cx.pending_opens.delete(i)
			cx.finish(request_id, false)
			return
		}
		if err := reply.error {
			if pending.stage !in ['user_find_worktree', 'user_open'] {
				if pending.stage in ['project_open', 'user_translate'] { cx.log_error(err) }
				cx.pending_opens.delete(i)
				cx.finish(request_id, false)
				return
			}
		}
		match pending.stage {
			'project_create' {
				pending.stage = 'project_open'
				pending.request_id = request_project_open(&pending, mut cx)
			}
			'project_open', 'user_open' {
				cx.request(NativeRequest{ operation: .activate_window, window_id: pending.original_window or { u64(0) } })
				cx.notify(pending.workspace.id)
				cx.pending_opens.delete(i)
				cx.finish(request_id, false)
				return
			}
			'user_translate' {
				if reply.strings.len < 2 {
					cx.log_error('Path translation did not return both requested paths')
					cx.pending_opens.delete(i)
					cx.finish(request_id, false)
					return
				}
				pending.config_dir = reply.strings[0]
				pending.settings_path = reply.strings[1]
				pending.stage = 'user_find_worktree'
				mut leases := []StrongLease{}
				if lease := cx.retain(pending.project.id) { leases << lease }
				pending.request_id = cx.request(NativeRequest{ operation: .find_worktree, object_id: pending.project.id, path: pending.config_dir, flag: false, leases: leases, callback: 'advance_open_file' })
			}
			'user_find_worktree' {
				pending.stage = 'user_open'
				pending.request_id = cx.request(NativeRequest{
					operation: .open_paths
					owner:     pending.workspace
					strings:   [pending.settings_path]
					fields:    {
						'visible': 'None'
					}
					callback:  'advance_open_file'
				})
			}
			else { return }
		}
		cx.pending_opens[i] = pending
		cx.finish(request_id, false)
		return
	}
}

fn join_relative(base string, suffix string) string {
	if base == '' { return suffix }
	return base.trim_right('/') + '/' + suffix
}
