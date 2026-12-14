// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

fn (mut s Sidebar) begin_open(input Continuation, mode OpenMode) u64 {
	if !s.world.multi_workspace_alive { return 0 }
	active := s.active_workspace() or { return 0 }
	mut task := input.clone()
	task.modal_workspace = active
	task.stage = .opening
	task.held_entities << active
	id := s.begin_task(task.clone())
	s.request(id, NativeCall{ operation: .find_or_create_workspace, workspace: active, paths: task.paths.clone(), remote: task.key.remote_snapshot(), key: task.key.clone(), open_mode: mode, source: 'connect_remote' })
	return id
}

pub fn (mut s Sidebar) open_workspace_for_group(key ProjectGroupKey) {
	s.begin_open(Continuation{ kind: .open_group, paths: key.paths.clone(), key: key }, .activate)
}

pub fn (mut s Sidebar) open_workspace_and_create_entry(key ProjectGroupKey, target NewEntryTarget) {
	s.begin_open(Continuation{ kind: .open_create, paths: key.paths.clone(), key: key, target: target }, .activate)
}

pub fn (mut s Sidebar) open_workspace_and_activate_thread(metadata ThreadMetadata, paths []string, key ProjectGroupKey) {
	if !s.world.multi_workspace_alive { return }
	s.state.pending_thread_activation = metadata.thread_id
	s.begin_open(Continuation{ kind: .open_thread, thread_id: metadata.thread_id, metadata: metadata, paths: paths, key: key }, .activate)
}

pub fn (mut s Sidebar) open_workspace_and_activate_terminal(metadata TerminalThreadMetadata, paths []string, key ProjectGroupKey) {
	s.begin_open(Continuation{ kind: .open_terminal, terminal: metadata, paths: paths, key: key }, .activate)
}

pub fn (mut s Sidebar) load_agent_thread_in_workspace(workspace u64, metadata ThreadMetadata, focus bool) {
	s.load_agent_thread_in_workspace_at_window(workspace, metadata, focus, s.world.window.id)
}

pub fn (mut s Sidebar) load_agent_thread_in_workspace_at_window(workspace u64, metadata ThreadMetadata, focus bool, window u64) {
	ws := s.workspace_snapshot(workspace + 0) or { return }
	if panel := ws.panel_snapshot() {
		s.emit_call(NativeCall{ operation: .load_agent_thread, workspace: workspace + 0, window: window, panel: panel.id, metadata: metadata, focus: focus, source: 'Sidebar' })
		s.emit_call(NativeCall{ operation: if focus { .focus_panel } else { .reveal_panel }, workspace: workspace + 0, window: window })
		return
	}
	// This task holds a weak workspace ID, matching AgentPanel::load's capture.
	id := s.begin_task(Continuation{ kind: .load_thread_panel, workspace: workspace + 0, metadata: metadata, focus: focus, window: window })
	s.request(id, NativeCall{ operation: .load_panel, workspace: workspace + 0, window: window })
}

pub fn (mut s Sidebar) load_agent_terminal_in_workspace(workspace u64, metadata TerminalThreadMetadata, focus bool) {
	ws := s.workspace_snapshot(workspace + 0) or { return }
	if panel := ws.panel_snapshot() {
		s.emit_call(NativeCall{ operation: .restore_terminal, workspace: workspace + 0, panel: panel.id, terminal: metadata, focus: focus, source: 'Sidebar' })
		s.emit_call(NativeCall{ operation: if focus { .focus_panel } else { .reveal_panel }, workspace: workspace })
		return
	}
	id := s.begin_task(Continuation{ kind: .load_terminal_panel, workspace: workspace + 0, terminal: metadata, focus: focus })
	s.request(id, NativeCall{ operation: .load_panel, workspace: workspace })
}

pub fn (mut s Sidebar) open_closed_native_thread_as_markdown(session_id string, title ?string, workspace u64) {
	id := s.begin_task(Continuation{ kind: .markdown, stage: .database_first, session_id: session_id.clone(), title: title or { default_thread_title }, workspace: workspace + 0, held_entities: [workspace] })
	s.request(id, NativeCall{ operation: .load_database_thread, text: session_id })
}

pub fn (mut s Sidebar) show_thread_title_toast(workspace u64, message string) {
	s.effects << Effect{ kind: .native_call, workspace: workspace + 0, text: 'StatusToast Warning Small dismissible: ' + message }
}

pub fn (mut s Sidebar) show_no_thread_summary_model_toast(workspace u64) {
	s.show_thread_title_toast(workspace, 'No model is configured for summarizing thread titles.')
}

pub fn (mut s Sidebar) regenerate_thread_title(session_id string, thread_id u64, paths []string, thread_workspace ?u64) {
	if workspace := thread_workspace {
		if ws := s.workspace_snapshot(workspace + 0) {
			if panel := ws.panel_snapshot() {
				if reply := s.invoke(NativeCall{ operation: .regenerate_panel_title, workspace: workspace + 0, panel: panel.id, thread_id: thread_id, source: 'AgentPanel::regenerate_thread_title' }) {
					match reply.regeneration {
						.started, .already_generating { return }
						.no_model {
							if active := s.active_workspace() {
								s.show_no_thread_summary_model_toast(active)
							}
							return
						}
						.not_open {}
					}
				} else {
					return
				}
			}
		}
	}
	settings := s.settings_snapshot()
	model := settings.thread_summary_model or {
		if workspace := s.active_workspace() { s.show_no_thread_summary_model_toast(workspace) }
		return
	}
	if thread_id in s.state.regenerating_titles { return }
	s.state.regenerating_titles[thread_id] = true
	id := s.begin_task(Continuation{ kind: .regenerate, stage: .database_first, session_id: session_id.clone(), thread_id: thread_id, paths: paths, workspace: model, temperature: s.world.settings.temperature })
	s.request(id, NativeCall{ operation: .load_database_thread, text: session_id })
	s.notify()
}

pub fn (mut s Sidebar) prefetch_worktree_default_branches() {
	if !s.world.multi_workspace_alive { return }
	mut retained := map[string]bool{}
	for id in s.world.workspace_order.clone() {
		ws := s.workspace_snapshot(id) or { continue }
		key := git_project_group_key(&ws)
		s.prefetch_worktree_default_branch(key.clone(), id)
		retained[key.token()] = true
	}
	for key in s.state.worktree_default_branches.keys() {
		if key !in retained { s.state.worktree_default_branches.delete(key) }
	}
}

pub fn (s &Sidebar) worktree_default_branch(workspace u64) ?string {
	ws := s.workspace_snapshot(workspace + 0) or { return none }
	key := git_project_group_key(&ws)
	if cached := s.state.worktree_default_branches[key.token()] {
		if !cached.pending { return cached.branch }
	}
	return none
}

pub fn (mut s Sidebar) prefetch_worktree_default_branch(key ProjectGroupKey, workspace u64) {
	if key.token() in s.state.worktree_default_branches { return }
	ws := s.workspace_snapshot(workspace + 0) or { return }
	repo := ws.active_repository_id() or { return }
	s.state.worktree_default_branches[key.token()] = DefaultBranchCache{ pending: true }
	id := s.begin_task(Continuation{ kind: .default_branch, key: key })
	s.request(id, NativeCall{ operation: .default_branch, repository: repo, value_for_default_branch: true })
}

pub fn (mut s Sidebar) complete_request(request_id u64, reply NativeReply) ! {
	mut request := ?AdapterRequest(none)
	for item in s.requests {
		if item.id == request_id {
			request = item.clone()
			break
		}
	}
	r := request or { return error('unknown, cancelled, or already completed sidebar request') }
	mut task := s.pending_snapshot(r.task_id) or { return error('sidebar continuation has been released') }
	if task.owner != s.owner || task.waiting_request != ?u64(request_id) {
		return error('stale sidebar completion')
	}
	s.request_leases[request_id].active = false
	s.request_leases.delete(request_id)
	s.requests = s.requests.filter(it.id != request_id)
	task.waiting_request = none
	s.pending[task.id] = task.clone()
	if task.kind == .archive_roots {
		s.complete_archive_root_step(task, reply)
		return
	}
	if task.kind == .remove_then {
		s.complete_remove_then(task, reply)
		return
	}
	if task.kind == .close_items {
		task.deferred_reply = reply.clone()
		s.pending[task.id] = task.clone()
		if parent := task.parent_task { s.continue_remove_then(parent) }
		return
	}
	if task.kind == .default_branch {
		if !s.alive {
			s.finish_task(task.id)
			return
		}
		mut branch := ?string(none)
		if reply.ok {
			if text := reply.text_snapshot() {
				result := s.adapters.parse_remote_branch(text) or {
					s.log(err.msg())
					OptionalString{}
				}
				branch = result.value
			}
		}
		s.state.worktree_default_branches[task.key.token()] = DefaultBranchCache{ branch: branch }
		s.finish_task(task.id)
		s.notify()
		return
	}
	if task.kind == .open_archive && task.stage == .barriers {
		if !reply.ok {
			s.log(if reply.error_message.len > 0 {
				reply.error_message
			} else {
				'git repository barrier canceled while archiving worktree'
			})
		}
		task.index++
		s.pending[task.id] = task.clone()
		s.next_archive_barrier(task.id)
		return
	}
	if !reply.ok {
		if task.kind in [.open_group, .open_thread, .open_terminal, .open_archive] {
			s.emit_call(NativeCall{ operation: .dismiss_connection_modal, workspace: task.modal_workspace })
		}
		if task.kind == .open_thread && s.pending_activation() == task.thread_id {
			s.state.pending_thread_activation = none
		}
		if task.kind == .regenerate && s.alive {
			if id := task.optional_thread_id() { s.state.regenerating_titles.delete(id + 0) }
			if workspace := s.active_workspace() {
				s.show_thread_title_toast(workspace, 'Failed to regenerate thread title.')
			}
			s.notify()
		}
		if task.kind == .restore {
			if task.stage == .restoring {
				s.fail_restore(task, reply.error_message)
			} else if task.stage == .cleanup_restore {
				s.complete_restore(task, NativeReply{ ok: true })
			} else {
				s.log(reply.error_message)
				s.finish_task(task.id)
			}
			return
		}
		s.log(reply.error_message)
		s.finish_task(task.id)
		return
	}
	match task.kind {
		.channels {
			if !s.alive {
				s.finish_task(task.id)
				return
			}
			s.state.cross_channel_import_channels = reply.strings.clone()
			s.finish_task(task.id)
			s.notify()
		}
		.open_group, .open_create, .open_thread, .open_terminal, .open_archive {
			if task.kind == .open_archive && task.stage == .scans {
				ws := s.workspace_snapshot(task.workspace) or {
					s.finish_task(task.id)
					return
				}
				task.barriers = ws.repositories.map(it.id)
				task.index = 0
				task.stage = .barriers
				s.pending[task.id] = task.clone()
				s.next_archive_barrier(task.id)
				return
			}
			if task.kind != .open_create {
				s.emit_call(NativeCall{ operation: .dismiss_connection_modal, workspace: task.modal_workspace })
			}
			workspace := reply.workspace_snapshot() or {
				s.finish_task(task.id)
				return error('open workspace completion requires a workspace snapshot')
			}
			s.install_opened_workspace(workspace.clone(), task.key.clone(), task.kind != .open_archive)
			if task.kind == .open_archive {
				task.workspace = workspace.id
				task.stage = .scans
				s.pending[task.id] = task.clone()
				s.wait_for_archive_workspace_metadata(workspace.id, task.id)
				return
			}
			s.finish_task(task.id)
			if !s.alive { return }
			match task.kind {
				.open_create {
					if task.target == .terminal {
						s.create_new_terminal(workspace.id)
					} else {
						s.create_new_entry(workspace.id)
					}
				}
				.open_thread { s.activate_thread(task.metadata, workspace.id, false) }
				.open_terminal {
					s.activate_terminal_in_workspace(workspace.id, task.terminal, false)
				}
				else {}
			}
		}
		.load_thread_panel, .load_terminal_panel {
			mut ws := s.workspace_snapshot(task.workspace) or {
				s.finish_task(task.id)
				return
			}
			mut panel := ws.panel_snapshot()
			if panel == none {
				new_panel := reply.panel_snapshot() or {
					s.finish_task(task.id)
					return error('panel completion requires a native panel snapshot')
				}
				panel = new_panel.clone()
				previous_ws := ws.clone()
				ws = WorkspaceSnapshot{ ...previous_ws, panel: new_panel.clone() }
				s.world.workspaces[ws.id] = ws.clone()
				s.emit_call(NativeCall{ operation: .add_panel, workspace: ws.id, panel: new_panel.id, window: task.window })
			}
			p := panel or {
				s.finish_task(task.id)
				return
			}
			if task.kind == .load_thread_panel {
				s.emit_call(NativeCall{ operation: .load_agent_thread, workspace: ws.id, panel: p.id, metadata: task.metadata, focus: task.focus, source: 'Sidebar', window: task.window })
			} else {
				s.emit_call(NativeCall{ operation: .restore_terminal, workspace: ws.id, panel: p.id, terminal: task.terminal, focus: task.focus, source: 'Sidebar', with_workspace: true })
			}
			s.emit_call(NativeCall{ operation: if task.focus { .focus_panel } else { .reveal_panel }, workspace: ws.id, window: task.window })
			s.finish_task(task.id)
		}
		.markdown {
			if task.stage == .database_first {
				db := reply.database_snapshot() or {
					s.log('Thread not found in database')
					s.finish_task(task.id)
					return
				}
				task.stage = .markdown_open
				s.pending[task.id] = task.clone()
				s.request(task.id, NativeCall{ operation: .open_markdown, workspace: task.workspace, title: task.title, text: db.markdown })
			} else {
				s.finish_task(task.id)
			}
		}
		.regenerate { s.complete_regeneration(task, reply) }
		.restore { s.complete_restore(task, reply) }
		.dump_workspace {
			if task.stage == .start {
				s.emit_call(NativeCall{ operation: .set_buffer_text, entity: reply.id, text: task.text.clone() })
				task.stage = .buffer_open
				s.pending[task.id] = task.clone()
				s.request(task.id, NativeCall{ operation: .open_readonly_editor, workspace: task.workspace, project: task.modal_workspace, entity: reply.id, title: 'Workspace Info', source: 'read_only,should_serialize=false,breadcrumb=Workspace Info' })
			} else {
				s.finish_task(task.id)
			}
		}
		else { s.finish_task(task.id) }
	}
}

fn (mut s Sidebar) install_opened_workspace(workspace WorkspaceSnapshot, key ProjectGroupKey, activate bool) {
	id := workspace.id
	s.world.workspaces[id] = workspace
	if id !in s.world.workspace_order { s.world.workspace_order << id }
	mut found := false
	for mut group in s.world.groups {
		if group.key == key {
			if id !in group.workspaces { group.workspaces << id }
			found = true
		}
	}
	if !found { s.world.groups << GroupSnapshot{ key: key, workspaces: [id] } }
	if activate { s.world.active_workspace = id }
}

fn (mut s Sidebar) complete_regeneration(input Continuation, reply NativeReply) {
	mut task := input.clone()
	match task.stage {
		.database_first {
			db := reply.database_snapshot() or {
				s.fail_regeneration(task, 'Thread not found in database')
				return
			}
			task.stage = .title_stream
			s.pending[task.id] = task.clone()
			s.request(task.id, NativeCall{ operation: .stream_thread_title, model: task.workspace, text: task.session_id, database_thread: db, temperature: task.temperature, source: 'build_thread_title_request' })
		}
		.title_stream {
			title := reply.text_snapshot() or {
				s.fail_regeneration(task, 'title generation returned no title')
				return
			}
			task.title = title.clone()
			task.stage = .database_reload
			s.pending[task.id] = task.clone()
			s.request(task.id, NativeCall{ operation: .load_database_thread, text: task.session_id })
		}
		.database_reload {
			mut db := reply.database_snapshot() or {
				s.fail_regeneration(task, 'Thread not found in database')
				return
			}
			db.title = task.title.clone()
			task.stage = .database_save
			s.pending[task.id] = task.clone()
			s.request(task.id, NativeCall{ operation: .save_database_thread, text: task.session_id, database_thread: db, paths: task.paths })
		}
		.database_save {
			if !s.alive {
				s.finish_task(task.id)
				return
			}
			if id := task.optional_thread_id() {
				s.state.regenerating_titles.delete(id + 0)
				for mut metadata in s.world.threads {
					if metadata.thread_id == id { metadata.title = task.title.clone() }
				}
				s.emit_call(NativeCall{ operation: .set_generated_title, thread_id: id, text: task.title })
			}
			s.notify()
			s.finish_task(task.id)
		}
		else { s.fail_regeneration(task, 'invalid regeneration continuation') }
	}
}

fn (mut s Sidebar) fail_regeneration(task Continuation, message string) {
	if !s.alive {
		s.log(message)
		s.finish_task(task.id)
		return
	}
	if id := task.optional_thread_id() { s.state.regenerating_titles.delete(id + 0) }
	if workspace := s.active_workspace() {
		s.show_thread_title_toast(workspace, 'Failed to regenerate thread title.')
	}
	s.log(message)
	s.notify()
	s.finish_task(task.id)
}

pub fn (mut s Sidebar) open_thread_from_archive(metadata ThreadMetadata) {
	if metadata.folder_paths().len == 0 {
		s.unarchive_metadata(metadata.thread_id)
		if workspace := s.active_workspace() {
			s.activate_thread_locally(metadata.clone(), workspace, false)
		} else {
			s.activate_restored_metadata(metadata.clone())
		}
		s.show_thread_list()
		return
	}
	if old := s.state.restoring_tasks[metadata.thread_id] { s.cancel_task(old) }
	id := s.begin_task(Continuation{ kind: .restore, stage: .archived_rows, thread_id: metadata.thread_id, metadata: metadata.clone(), archive_view: s.archive_id() })
	s.state.restoring_tasks[metadata.thread_id] = id
	if metadata.archived {
		s.request(id, NativeCall{ operation: .get_archived_worktrees, thread_id: metadata.thread_id })
	} else {
		task := s.pending_snapshot(id) or { return }
		s.complete_restore(task, NativeReply{ ok: true })
	}
}

fn (mut s Sidebar) activate_restored_metadata(metadata ThreadMetadata) {
	if s.world.multi_workspace_alive {
		if workspace := find_workspace_for_thread(s.world.workspace_order, &metadata, &s.world) {
			s.activate_thread_locally(metadata, workspace, false)
			return
		}
	}
	if target := s.find_open_workspace_for_thread(&metadata) {
		s.activate_thread_in_other_window(metadata, target.workspace, target.window)
	} else {
		key := key_from_paths(metadata.worktree_paths.clone(), metadata.remote_snapshot())
		s.open_workspace_and_activate_thread(metadata.clone(), metadata.folder_paths(), key)
	}
}

fn (mut s Sidebar) complete_restore(input Continuation, reply NativeReply) {
	mut task := input.clone()
	match task.stage {
		.archived_rows {
			task.archived_rows = reply.archived_worktrees.clone()
			if task.archived_rows.len == 0 {
				s.state.restoring_tasks.delete(task.metadata.thread_id)
				if task.metadata.archived { s.unarchive_metadata(task.metadata.thread_id) }
				s.finish_task(task.id)
				s.activate_restored_metadata(task.metadata)
				s.show_thread_list()
				return
			}
			task.index = 0
			task.stage = .restoring
			s.pending[task.id] = task.clone()
			s.request(task.id, NativeCall{ operation: .restore_worktree, archived: task.archived_rows[0].clone(), remote: task.metadata.remote_snapshot() })
		}
		.restoring {
			path := reply.text_snapshot() or {
				s.fail_restore(task, 'restored worktree returned no path')
				return
			}
			task.path_replacements << PathReplacement{task.archived_rows[task.index].worktree_path.clone(), path.clone()}
			task.stage = .cleanup_restore
			s.pending[task.id] = task.clone()
			s.request(task.id, NativeCall{ operation: .cleanup_archived_record, archived: task.archived_rows[task.index].clone(), remote: task.metadata.remote_snapshot() })
		}
		.cleanup_restore {
			task.index++
			if task.index < task.archived_rows.len {
				task.stage = .restoring
				s.pending[task.id] = task.clone()
				s.request(task.id, NativeCall{ operation: .restore_worktree, archived: task.archived_rows[task.index].clone(), remote: task.metadata.remote_snapshot() })
				return
			}
			for mut metadata in s.world.threads {
				if metadata.thread_id != task.metadata.thread_id { continue }
				for mut pair in metadata.worktree_paths.pairs {
					for replacement in task.path_replacements {
						if pair.folder_path == replacement.old_path {
							pair.folder_path = replacement.new_path.clone()
						}
					}
				}
			}
			s.emit_call(NativeCall{ operation: .update_restored_paths, thread_id: task.metadata.thread_id, paths: task.path_replacements.map(it.new_path) })
			if metadata := s.metadata_snapshot(task.metadata.thread_id) {
				key := key_from_paths(metadata.worktree_paths.clone(), metadata.remote_snapshot())
				s.unarchive_metadata(metadata.thread_id)
				s.state.restoring_tasks.delete(metadata.thread_id)
				s.finish_task(task.id)
				s.open_workspace_and_activate_thread(metadata.clone(), metadata.folder_paths(), key)
				s.show_thread_list()
			} else {
				s.state.restoring_tasks.delete(task.metadata.thread_id)
				s.finish_task(task.id)
			}
		}
		else { s.fail_restore(task, 'invalid archive restore continuation') }
	}
}

fn (mut s Sidebar) fail_restore(task Continuation, message string) {
	s.log('Failed to restore worktree: ' + message)
	s.state.restoring_tasks.delete(task.metadata.thread_id)
	if view := task.archive_view_id() {
		if s.archive_id() == ?u64(view) {
			s.effects << Effect{ kind: .native_call, id: view, text: 'clear_restoring:${task.metadata.thread_id}' }
		}
	}
	if workspace := s.active_workspace() {
		s.effects << Effect{ kind: .native_call, workspace: workspace + 0, text: 'Toast autohide: Failed to restore worktree: ' + message }
	}
	s.finish_task(task.id)
}

pub fn (mut s Sidebar) wait_for_archive_workspace_metadata(workspace u64, task_id u64) {
	s.request(task_id, NativeCall{ operation: .worktree_scans_complete, workspace: workspace })
}

pub fn (mut s Sidebar) open_workspace_for_archive(paths []string, key ProjectGroupKey, then Continuation) {
	mut input := then.clone()
	input.then_kind = then.kind
	input.kind = .open_archive
	input.paths = paths
	input.key = key
	s.begin_open(input, .add)
}

fn (mut s Sidebar) next_archive_barrier(id u64) {
	task := s.pending_snapshot(id) or { return }
	if task.index < task.barriers.len {
		s.request(id, NativeCall{ operation: .repository_barrier, repository: task.barriers[task.index] })
		return
	}
	s.finish_task(id)
	if !s.alive { return }
	match task.then_kind {
		.close_terminal {
			s.close_terminal(task.terminal, ThreadEntryWorkspace{ open: task.workspace })
		}
		.remove_draft {
			if thread_row := task.optional_thread_id() {
				s.remove_draft(thread_row, ThreadEntryWorkspace{ open: task.workspace })
			}
		}
		.archive_thread {
			s.update_entries()
			pair := s.thread_to_archive(task.session_id)
			s.archive_thread_in_loaded_workspace(task.session_id, pair.metadata, pair.entry)
		}
		else {}
	}
}
