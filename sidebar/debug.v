// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (mut s Sidebar) dump_workspace_info(this_workspace u64) {
	this := s.workspace_snapshot(this_workspace) or { return }
	ids := if s.world.multi_workspace_alive {
		s.world.workspace_order.clone()
	} else {
		[this_workspace]
	}
	active := s.active_workspace()
	mut output := 'MultiWorkspace: ${ids.len} workspace(s)\n'
	if s.world.multi_workspace_alive {
		output += 'Project group keys (${s.world.groups.len}):\n'
		for group in s.world.groups { output += '  - ${group.key.token()}\n' }
	}
	output += '\n'
	for index, id in ids {
		ws := s.workspace_snapshot(id) or { continue }
		output += '--- Workspace ${index}${if active == ?u64(id) { ' (active)' } else { '' }} ---\n'
		// Never read the mutably updated current workspace through a second entity borrow.
		if s.world.multi_workspace_alive && id != this_workspace {
			mut effective := ws.group_key.clone()
			for group in s.world.groups {
				if id in group.workspaces {
					effective = group.key.clone()
					break
				}
			}
			if effective != ws.group_key {
				output += 'ProjectGroupKey (multi_workspace): ${effective.token()}\nProjectGroupKey (workspace, DISAGREES): ${ws.group_key.token()}\n'
			} else {
				output += 'ProjectGroupKey: ${effective.token()}\n'
			}
		} else {
			output += 'ProjectGroupKey: ${ws.group_key.token()}\n'
		}
		output += dump_single_workspace(&ws)
	}
	task := s.begin_task(Continuation{ kind: .dump_workspace, workspace: this_workspace, modal_workspace: this.project_id, text: output, held_entities: [this.project_id] })
	s.request(task, NativeCall{ operation: .create_buffer, project: this.project_id, source: 'create_buffer(None,false)' })
}

fn path_starts_with(path string, prefix string) bool {
	return path == prefix || path.starts_with(prefix.trim_right('/') + '/')
}

fn raw_thread_status(status ThreadStatus) string {
	return match status {
		.unconfirmed { 'unconfirmed' }
		.running { 'generating' }
		else { 'idle' }
	}
}

pub fn dump_single_workspace(workspace &WorkspaceSnapshot) string {
	mut output := if id := workspace.database_id {
		'Workspace DB ID: ${id}\n'
	} else {
		'Workspace DB ID: (none)\n'
	}
	output += 'Worktrees:\n'
	for worktree in workspace.worktrees {
		mut repository := ?RepositorySnapshot(none)
		for repo in workspace.repositories {
			if path_starts_with(worktree.path, repo.work_directory_abs_path) {
				repository = repo.clone()
				break
			}
		}
		output += '  - ${worktree.path}'
		if !worktree.visible { output += ' (hidden)' }
		if repo := repository {
			if branch := repo.branch_snapshot() { output += ' [branch: ${branch}]' }
			if repo.is_linked {
				if main_path := repo.main_path_snapshot() {
					output += ' [linked worktree -> ${main_path}]'
				} else {
					output += ' [linked worktree]'
				}
			}
		}
		output += '\n'
	}
	if panel := workspace.panel_snapshot() {
		if panel.workspace_db_id != workspace.database_id {
			output += '  ⚠ workspace ID mismatch! panel has ${panel.workspace_db_id}, workspace has ${workspace.database_id}\n'
		}
		mut active := ?ConversationSnapshot(none)
		if thread_id := panel.active_thread_snapshot() {
			for cv in panel.conversations {
				if cv.thread_id == thread_id && cv.has_root_thread {
					active = cv.clone()
					break
				}
			}
		}
		if conversation := active {
			title := conversation.title or { '(untitled)' }
			output += 'Active thread: ${title} (session: ${conversation.session_id}) [${raw_thread_status(conversation.status)}, ${conversation.entry_count} entries'
			if conversation.waiting_for_input { output += ', awaiting confirmation' }
			output += ']\n'
		} else {
			output += 'Active thread: (none)\n'
		}
		background := panel.conversations.filter(it.is_background)
		if background.len > 0 {
			output += 'Background threads (${background.len}): \n'
			for cv in background {
				if cv.has_root_thread {
					title := cv.title or { '(untitled)' }
					output += '  - ${title} (thread: ${cv.thread_id}) [${raw_thread_status(cv.status)}, ${cv.entry_count} entries'
					if cv.waiting_for_input { output += ', awaiting confirmation' }
					output += ']\n'
				} else {
					output += '  - (not connected) (thread: ${cv.thread_id})\n'
				}
			}
		}
	} else {
		output += 'Agent panel: not loaded\n'
	}
	return output + '\n'
}

// This headless example never invokes a platform adapter. It exercises the
// Owned state, an asynchronous native request, immutable snapshots and release.
pub fn example_summary() string {
	mut demo := new_sidebar(World{
		multi_workspace:  10
		active_workspace: 20
		workspace_order:  [u64(20)]
		workspaces:       {
			u64(20): WorkspaceSnapshot{ id: 20, root_paths: ['/project'] }
		}
		settings:         NativeSettings{ default_width: 320 }
	}, NativeAdapters{})
	demo.set_width(420)
	before := demo.snapshot()
	demo.set_width(none)
	pending := demo.requests.len
	width := demo.width()
	demo.shutdown()
	return 'Sidebar width ${before.width:.0f} → ${width:.0f}; ${pending} native request pending before release; ${demo.pending.len} pending after shutdown'
}
