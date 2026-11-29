// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (s &Sidebar) archive_workspaces() []u64 {
	// Supplied by the sibling thread_worktree_archive::workspaces_for_archive.
	return s.world.archive_workspace_ids.clone()
}

pub fn thread_blocks_worktree_archive(thread_row &ThreadMetadata, archive_workspaces []u64, world &World) bool {
	if !thread_row.is_draft { return true }
	for draft in world.drafts {
		if draft.thread_id != thread_row.thread_id { continue }
		if draft.workspace == none {
			if draft.has_user_content { return true }
		} else if id := draft.workspace_id() {
			if id in archive_workspaces && draft.has_user_content { return true }
		}
	}
	return false
}

pub fn path_is_referenced_by_unarchived_threads_for_archive(except ?u64, path string, remote ?RemoteConnection, workspaces []u64, world &World) bool {
	for thread_row in world.threads {
		if thread_row.archived || ?u64(thread_row.thread_id) == except || thread_row.remote_snapshot() != remote || path !in thread_row.folder_paths() {
			continue
		}
		if thread_blocks_worktree_archive(&thread_row, workspaces, world) { return true }
	}
	return false
}

fn terminal_references_path(except ?u64, path string, remote ?RemoteConnection, world &World) bool {
	if !world.terminal_store_available { return false }
	for terminal in world.terminals {
		if ?u64(terminal.terminal_id) != except && terminal.remote_snapshot() == remote && path in terminal.folder_paths() {
			return true
		}
	}
	return false
}

pub fn (s &Sidebar) should_load_closed_workspace_for_archive(paths []string, key &ProjectGroupKey, remote ?RemoteConnection, except_thread ?u64, except_terminal ?u64) bool {
	if paths.len == 0 || paths == key.paths { return false }
	workspaces := s.archive_workspaces()
	for path in paths {
		if path_is_referenced_by_unarchived_threads_for_archive(except_thread, path.clone(), clone_remote(&remote), workspaces, &s.world) {
			return false
		}
	}
	for path in paths {
		if terminal_references_path(except_terminal, path.clone(), clone_remote(&remote), &s.world) {
			return false
		}
	}
	return true
}

pub fn (s &Sidebar) count_threads_blocking_worktree_archive(paths []string, remote ?RemoteConnection, except ?u64) int {
	workspaces := s.archive_workspaces()
	mut count := 0
	for thread_row in s.world.threads {
		if !thread_row.archived && ?u64(thread_row.thread_id) != except && thread_row.remote_snapshot() == remote && thread_row.folder_paths() == paths && thread_blocks_worktree_archive(&thread_row, workspaces, &s.world) {
			count++
		}
	}
	return count
}

pub fn (s &Sidebar) roots_to_archive_for_paths(paths []string, remote ?RemoteConnection, except_thread ?u64, except_terminal ?u64) ![]RootPlan {
	if !s.world.archive_plan_available {
		return error('thread_worktree_archive::build_root_plan snapshots unavailable')
	}
	workspaces := s.archive_workspaces()
	mut roots := []RootPlan{}
	for path in paths {
		for plan in s.world.root_plans {
			if plan.root_path != path || plan.remote_snapshot() != remote { continue }
			if !path_is_referenced_by_unarchived_threads_for_archive(except_thread, path.clone(), clone_remote(&remote), workspaces, &s.world) && !terminal_references_path(except_terminal, path.clone(), clone_remote(&remote), &s.world) {
				roots << plan.clone()
			}
			break
		}
	}
	return roots
}

pub fn (s &Sidebar) linked_worktree_workspace_to_remove(paths []string, remote ?RemoteConnection, except_thread ?u64, except_terminal ?u64, roots []RootPlan) ?u64 {
	if paths.len == 0 || s.count_threads_blocking_worktree_archive(paths.clone(), clone_remote(&remote), except_thread) > 0 {
		return none
	}
	id := s.workspace_for_paths(paths, remote) or { return none }
	ws := s.workspace_snapshot(id + 0) or { return none }
	if workspace_has_terminal_metadata_except(&ws, except_terminal, &s.world) { return none }
	if roots.len > 0 {
		archive_paths := roots.map(it.root_path)
		visible := ws.worktrees.filter(it.visible)
		if visible.len > 0 && visible.all(it.path in archive_paths) { return id }
		return none
	}
	if ws.group_key.paths != paths { return id }
	return none
}

pub struct ArchiveTarget implements IClone {
pub:
	path   string
	remote ?RemoteConnection
}

pub fn (mut s Sidebar) delete_empty_drafts_for_archive_roots(roots []RootPlan) {
	mut targets := []ArchiveTarget{}
	for root in roots { targets << ArchiveTarget{root.root_path.clone(), root.remote_snapshot()} }
	s.delete_empty_drafts_for_archive_targets(targets)
}

pub fn (mut s Sidebar) delete_empty_drafts_for_archive_paths(paths []string, remote ?RemoteConnection) {
	mut targets := []ArchiveTarget{}
	for path in paths { targets << ArchiveTarget{path.clone(), remote} }
	s.delete_empty_drafts_for_archive_targets(targets)
}

pub fn (mut s Sidebar) delete_empty_drafts_for_archive_targets(targets []ArchiveTarget) {
	if targets.len == 0 { return }
	workspaces := s.archive_workspaces()
	mut ids := []u64{}
	for thread_row in s.world.threads {
		if thread_row.archived || !thread_row.is_draft || thread_blocks_worktree_archive(&thread_row, workspaces, &s.world) {
			continue
		}
		for target in targets {
			if thread_row.remote_snapshot() == target.remote && target.path in thread_row.folder_paths() {
				ids << thread_row.thread_id
				break
			}
		}
	}
	if ids.len == 0 { return }
	s.world.threads = s.world.threads.filter(it.thread_id !in ids)
	s.emit_call(NativeCall{ operation: .delete_threads, ids: ids })
}

pub fn (mut s Sidebar) close_items_for_archived_worktrees(roots []RootPlan, mut remove []u64) []u64 {
	if roots.len == 0 { return []u64{} }
	paths := roots.map(it.root_path)
	mut tasks := []u64{}
	if !s.world.multi_workspace_alive { return tasks }
	for id in s.world.workspace_order.clone() {
		if id in remove { continue }
		ws := s.workspace_snapshot(id + 0) or { continue }
		visible := ws.worktrees.filter(it.visible)
		archived := visible.filter(it.path in paths).map(it.id)
		if archived.len == 0 { continue }
		if archived.len == visible.len {
			remove << id
			continue
		}
		for pane in ws.panes {
			mut items := []u64{}
			for item in pane.items {
				if wt := item.worktree_id {
					if wt in archived { items << item.id }
				}
			}
			if items.len == 0 { continue }
			task := s.begin_task(Continuation{ kind: .close_items, workspace: id, held_entities: [pane.id] })
			s.request(task, NativeCall{ operation: .close_items, workspace: id, entity: pane.id, ids: items, removal_intent: 'SaveIntent::Close' })
			tasks << task
		}
	}
	return tasks
}

pub fn (mut s Sidebar) remove_workspaces_then(workspaces []u64, close_tasks []u64, finish Continuation) {
	if workspaces.len == 0 && close_tasks.len == 0 {
		s.run_removal_finish(finish)
		return
	}
	if workspaces.len > 0 && !s.world.multi_workspace_alive {
		for id in close_tasks { s.cancel_task(id) }
		return
	}
	mut task := finish.clone()
	task.then_kind = finish.kind
	task.kind = .remove_then
	task.remove_workspaces = workspaces.clone()
	task.close_tasks = close_tasks.clone()
	task.stage = if workspaces.len > 0 { .removing_workspaces } else { .closing_items }
	task.index = 0
	task.held_entities << workspaces
	id := s.begin_task(task)
	for child in close_tasks {
		if mut pending := s.pending_snapshot(child) {
			pending.parent_task = id
			s.pending[child] = pending
		}
	}
	if workspaces.len > 0 {
		s.request(id, NativeCall{ operation: .remove_workspaces, ids: workspaces, removal_intent: 'KeepProject' })
	} else {
		s.continue_remove_then(id)
	}
}

fn (mut s Sidebar) complete_remove_then(input Continuation, reply NativeReply) {
	mut task := input.clone()
	if !reply.ok || !reply.bool_value {
		if !reply.ok { s.log(reply.error_message) }
		for id in task.close_tasks { s.cancel_task(id) }
		s.finish_task(task.id)
		return
	}
	// The external remove operation has succeeded; synchronize its entity membership.
	s.world.workspace_order = s.world.workspace_order.filter(it !in task.remove_workspaces)
	for mut group in s.world.groups {
		group.workspaces = group.workspaces.filter(it !in task.remove_workspaces)
	}
	if active := s.active_workspace() {
		if active in task.remove_workspaces {
			s.world.active_workspace = if reply.id != 0 { ?u64(reply.id) } else { none }
		}
	}
	task.stage = .closing_items
	s.pending[task.id] = task.clone()
	s.continue_remove_then(task.id)
}

fn (mut s Sidebar) continue_remove_then(id u64) {
	mut task := s.pending_snapshot(id) or { return }
	if task.stage != .closing_items { return }
	for task.index < task.close_tasks.len {
		child := task.close_tasks[task.index]
		child_task := s.pending_snapshot(child) or {
			task.index++
			continue
		}
		reply := child_task.deferred_reply_snapshot() or {
			s.pending[id] = task
			return
		}
		if !reply.ok { s.log(reply.error_message) }
		s.finish_task(child)
		task.index++
	}
	s.finish_task(id)
	if !s.alive { return }
	s.run_removal_finish(Continuation{ ...task, kind: task.then_kind })
}

fn (mut s Sidebar) run_removal_finish(task Continuation) {
	if task.workspace_removed && task.paths.len > 0 {
		s.delete_empty_drafts_for_archive_paths(task.paths.clone(), task.remote_snapshot())
	}
	match task.kind {
		.close_terminal {
			s.close_terminal_entry(task.terminal, task.entry_workspace, task.was_active, task.neighbor, task.activate_panel_draft, task.roots)
		}
		.remove_draft {
			if id := task.optional_thread_id() {
				s.remove_draft_entry(id, task.entry_workspace, task.was_active, task.neighbor, task.activate_panel_draft, task.roots)
			}
		}
		.archive_thread {
			mut archive := ?u64(none)
			if id := task.optional_thread_id() {
				archive = s.start_archive_worktree_task(id, task.roots)
			}
			s.archive_and_activate(task.session_id, task.thread_id, task.neighbor, task.paths, task.remote, archive)
		}
		else {}
	}
}

pub fn (mut s Sidebar) close_terminal(metadata TerminalThreadMetadata, workspace ThreadEntryWorkspace) {
	if workspace.open == none && s.should_load_closed_workspace_for_archive(workspace.folder_paths, &workspace.project_group_key, metadata.remote_snapshot(), none, metadata.terminal_id) {
		s.open_workspace_for_archive(workspace.folder_paths, workspace.project_group_key, Continuation{ kind: .close_terminal, terminal: metadata })
		return
	}
	mut active := false
	if a := s.active_entry_snapshot() { active = a.is_active_terminal(metadata.terminal_id) }
	mut neighbor := ?ActivatableEntry(none)
	for i in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[i]
		if entry.kind == .terminal && entry.terminal.metadata.terminal_id == metadata.terminal_id {
			neighbor = s.neighboring_activatable_entry(i)
			break
		}
	}
	paths := metadata.folder_paths()
	roots := s.roots_to_archive_for_paths(paths, metadata.remote_snapshot(), none, metadata.terminal_id) or {
		s.log(err.msg())
		return
	}
	mut remove := []u64{}
	if id := s.linked_worktree_workspace_to_remove(paths.clone(), metadata.remote_snapshot(), none, metadata.terminal_id, roots.clone()) {
		remove << id
	}
	close_tasks := s.close_items_for_archived_worktrees(roots.clone(), mut remove)
	removed := if id := workspace.open_id() { id in remove } else { false }
	s.remove_workspaces_then(remove, close_tasks, Continuation{ kind: .close_terminal, terminal: metadata.clone(), entry_workspace: workspace, was_active: active, neighbor: neighbor, activate_panel_draft: !removed, workspace_removed: removed, paths: paths, remote: metadata.remote_snapshot(), roots: roots })
}

pub fn (mut s Sidebar) close_terminal_entry(metadata TerminalThreadMetadata, workspace ThreadEntryWorkspace, active bool, neighbor ?ActivatableEntry, activate_panel_draft bool, roots []RootPlan) {
	defer_draft := activate_panel_draft && active && neighbor != none
	if id := workspace.open_id() {
		if ws := s.workspace_snapshot(id + 0) {
			if panel := ws.panel_snapshot() {
				s.emit_call(NativeCall{
					operation:   if defer_draft || !activate_panel_draft {
						.close_terminal_without_draft
					} else {
						.close_terminal
					}
					workspace:   id
					panel:       panel.id
					terminal_id: metadata.terminal_id
				})
			}
		}
	}
	if s.world.terminal_store_available {
		s.world.terminals = s.world.terminals.filter(it.terminal_id != metadata.terminal_id)
		s.emit_call(NativeCall{ operation: .delete_terminal, terminal_id: metadata.terminal_id })
	}
	s.start_detached_archive_worktree_task(roots)
	if active {
		s.set_active_entry(none)
		if next := neighbor {
			if s.activate_entry(next) { return }
		}
		if defer_draft {
			if id := workspace.open_id() {
				if ws := s.workspace_snapshot(id + 0) {
					if panel := ws.panel_snapshot() {
						s.emit_call(NativeCall{ operation: .activate_draft, workspace: id, panel: panel.id, focus: false, source: 'AgentPanel' })
					}
				}
			}
		}
		s.sync_active_entry_from_active_workspace()
	}
	s.update_entries()
}

pub fn (mut s Sidebar) remove_draft(draft_id u64, workspace ThreadEntryWorkspace) {
	metadata := s.metadata_snapshot(draft_id)
	mut remote := ?RemoteConnection(none)
	mut paths := workspace.folder_paths.clone()
	mut roots := []RootPlan{}
	if m := metadata {
		remote = m.remote_snapshot()
		paths = m.folder_paths()
		roots = s.roots_to_archive_for_paths(paths.clone(), clone_remote(&remote), draft_id, none) or {
			s.log(err.msg())
			return
		}
	} else if id := workspace.open_id() {
		if ws := s.workspace_snapshot(id + 0) { paths = workspace_path_list(&ws) }
	}
	if workspace.open == none && s.should_load_closed_workspace_for_archive(workspace.folder_paths, &workspace.project_group_key, clone_remote(&remote), draft_id, none) {
		s.open_workspace_for_archive(workspace.folder_paths, workspace.project_group_key, Continuation{ kind: .remove_draft, thread_id: draft_id })
		return
	}
	mut active := false
	if a := s.active_entry_snapshot() { active = a.is_active_thread(draft_id) }
	mut neighbor := ?ActivatableEntry(none)
	for i in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[i]
		if entry.kind == .thread_row && entry.thread_row.get().metadata.thread_id == draft_id {
			neighbor = s.neighboring_activatable_entry(i)
			break
		}
	}
	mut remove := []u64{}
	if id := s.linked_worktree_workspace_to_remove(paths.clone(), clone_remote(&remote), draft_id, none, roots.clone()) {
		remove << id
	}
	close_tasks := s.close_items_for_archived_worktrees(roots.clone(), mut remove)
	removed := if id := workspace.open_id() { id in remove } else { false }
	s.remove_workspaces_then(remove, close_tasks, Continuation{ kind: .remove_draft, thread_id: draft_id, entry_workspace: workspace, was_active: active, neighbor: neighbor, activate_panel_draft: !removed, workspace_removed: removed, paths: paths, remote: remote, roots: roots })
}

pub fn (mut s Sidebar) remove_draft_entry(id u64, workspace ThreadEntryWorkspace, active bool, neighbor ?ActivatableEntry, activate_draft bool, roots []RootPlan) {
	activate := activate_draft && !(active && neighbor != none)
	mut removed := false
	if ws_id := workspace.open_id() {
		if ws := s.workspace_snapshot(ws_id + 0) {
			if panel := ws.panel_snapshot() {
				s.emit_call(NativeCall{
					operation: if activate {
						.remove_thread
					} else {
						.remove_thread_without_draft
					}
					workspace: ws_id
					panel:     panel.id
					thread_id: id + 0
				})
				removed = true
			}
		}
	}
	if !removed {
		s.world.threads = s.world.threads.filter(it.thread_id != id)
		s.emit_call(NativeCall{ operation: .delete_thread, thread_id: id + 0 })
	}
	s.start_detached_archive_worktree_task(roots)
	if active {
		s.set_active_entry(none)
		if !activate {
			if next := neighbor {
				if s.activate_entry(next) { return }
			}
			s.sync_active_entry_from_active_workspace()
		}
	}
	s.update_entries()
}

pub struct ThreadToArchive implements IClone {
pub:
	metadata ?ThreadMetadata
	entry    ?SharedThreadEntry
}

pub fn (s &Sidebar) thread_to_archive(session string) ThreadToArchive {
	mut metadata := ?ThreadMetadata(none)
	for m in s.world.threads {
		if m.session_id == ?string(session) {
			metadata = m.clone()
			break
		}
	}
	mut thread_row := ?SharedThreadEntry(none)
	for entry_index in 0 .. s.state.contents.entries.len {
		row := &s.state.contents.entries[entry_index]
		if row.kind != .thread_row { continue }
		matched := if m := clone_thread_metadata(&metadata) {
			row.thread_row.get().metadata.thread_id == m.thread_id
		} else {
			row.thread_row.get().metadata.session_id == ?string(session)
		}
		if matched {
			thread_row = SharedThreadEntry{ value: row.thread_row.clone() }
			break
		}
	}
	return ThreadToArchive{metadata, thread_row}
}

pub fn (mut s Sidebar) archive_thread(session string) {
	pair := s.thread_to_archive(session.clone())
	if metadata := pair.metadata_snapshot() {
		if shared_entry := pair.entry_snapshot() {
			entry := shared_entry.get()
			if entry.workspace.open == none && s.should_load_closed_workspace_for_archive(entry.workspace.folder_paths, &entry.workspace.project_group_key, metadata.remote_snapshot(), metadata.thread_id, none) {
				s.open_workspace_for_archive(entry.workspace.folder_paths, entry.workspace.project_group_key, Continuation{ kind: .archive_thread, session_id: session })
				return
			}
		}
	}
	s.archive_thread_in_loaded_workspace(session, pair.metadata, pair.entry)
}

pub fn (mut s Sidebar) archive_thread_in_loaded_workspace(session string, metadata ?ThreadMetadata, entry ?SharedThreadEntry) {
	mut thread_id := ?u64(none)
	mut paths := []string{}
	mut remote := ?RemoteConnection(none)
	mut roots := []RootPlan{}
	if m := metadata {
		thread_id = m.thread_id
		paths = m.folder_paths()
		remote = m.remote_snapshot()
		roots = s.roots_to_archive_for_paths(paths.clone(), clone_remote(&remote), thread_id, none) or {
			s.log(err.msg())
			return
		}
	} else if e := entry {
		thread_id = e.get().metadata.thread_id
		paths = e.get().metadata.folder_paths()
	} else if active := s.active_entry_snapshot() {
		if thread_id == ?u64(active.thread_id) {
			if ws := s.workspace_snapshot(active.workspace_id) { paths = workspace_path_list(&ws) }
		}
	}
	mut neighbor := ?ActivatableEntry(none)
	for i in 0 .. s.state.contents.entries.len {
		row := &s.state.contents.entries[i]
		if row.kind != .thread_row { continue }
		matched := if id := copy_id(&thread_id) {
			row.thread_row.get().metadata.thread_id == id
		} else {
			row.thread_row.get().metadata.session_id == ?string(session)
		}
		if matched {
			neighbor = s.neighboring_activatable_entry(i)
			break
		}
	}
	// Root plans must be computed while repository/workspace handles still exist.
	mut remove := []u64{}
	if id := s.linked_worktree_workspace_to_remove(paths.clone(), clone_remote(&remote), thread_id, none, roots.clone()) {
		remove << id
	}
	close_tasks := s.close_items_for_archived_worktrees(roots.clone(), mut remove)
	removed := remove.len > 0
	s.remove_workspaces_then(remove, close_tasks, Continuation{ kind: .archive_thread, session_id: session, thread_id: thread_id, neighbor: neighbor, paths: paths, remote: remote, roots: roots, workspace_removed: removed })
}

pub fn (mut s Sidebar) archive_and_activate(_ string, thread_id ?u64, neighbor ?ActivatableEntry, paths []string, remote ?RemoteConnection, in_flight ?u64) {
	if id := copy_id(&thread_id) {
		for mut metadata in s.world.threads {
			if metadata.thread_id == id { metadata.archived = true }
		}
		s.emit_call(NativeCall{ operation: .archive_thread, thread_id: id, entity: in_flight or { 0 } })
	}
	mut active := false
	if a := s.active_entry_snapshot() {
		if id := copy_id(&thread_id) { active = a.is_active_thread(id) }
	}
	if active { s.set_active_entry(none) }
	if !active {
		if ws_id := s.workspace_for_paths(paths, remote) {
			if ws := s.workspace_snapshot(ws_id + 0) {
				if panel := ws.panel_snapshot() {
					if panel.active_conversation_id == thread_id && thread_id != none {
						s.emit_call(NativeCall{ operation: .clear_base_view, workspace: ws_id, panel: panel.id })
					}
				}
			}
		}
		return
	}
	if next := neighbor {
		if s.activate_entry(next) { return }
	}
	if ws_id := s.workspace_for_paths(paths, remote) {
		if ws := s.workspace_snapshot(ws_id + 0) {
			if panel := ws.panel_snapshot() {
				s.emit_call(NativeCall{ operation: .clear_base_view, workspace: ws_id, panel: panel.id })
			}
		}
	}
}

pub fn (mut s Sidebar) unarchive_metadata(id u64) {
	for mut metadata in s.world.threads {
		if metadata.thread_id == id { metadata.archived = false }
	}
	for task_id in s.pending.keys() {
		if task := s.pending_snapshot(task_id) {
			if task.kind == .archive_roots && task.thread_id == ?u64(id) { s.cancel_task(task_id) }
		}
	}
	s.emit_call(NativeCall{ operation: .unarchive_thread, thread_id: id + 0 })
}

pub fn (mut s Sidebar) start_archive_worktree_task(thread_id u64, roots []RootPlan) ?u64 {
	if roots.len == 0 { return none }
	s.delete_empty_drafts_for_archive_roots(roots.clone())
	return s.archive_worktree_roots(roots, thread_id, true)
}

pub fn (mut s Sidebar) start_detached_archive_worktree_task(roots []RootPlan) {
	if roots.len == 0 { return }
	s.delete_empty_drafts_for_archive_roots(roots.clone())
	s.archive_worktree_roots(roots, none, false)
}

pub fn (mut s Sidebar) archive_worktree_roots(roots []RootPlan, thread_id ?u64, owned_by_store bool) u64 {
	mut held := []u64{}
	for root in roots {
		held << root.project
		held << root.repository
	}
	id := s.begin_task(Continuation{ kind: .archive_roots, stage: .persist, roots: roots.clone(), thread_id: thread_id, owned_by_store: owned_by_store, held_entities: held })
	if roots.len == 0 {
		s.finish_archive_roots(id)
		return id
	}
	s.request(id, NativeCall{ operation: .persist_worktree_state, root: roots[0].clone() })
	return id
}

fn (mut s Sidebar) complete_archive_root_step(input Continuation, reply NativeReply) {
	mut task := input.clone()
	if task.stage == .rollback {
		if task.completed_persists.len > 0 { task.completed_persists.delete_last() }
		s.pending[task.id] = task.clone()
		s.next_archive_rollback(task.id)
		return
	}
	if task.stage == .persist {
		if reply.ok {
			task.completed_persists << PersistedRoot{reply.persist_id, task.roots[task.index].clone()}
		} else {
			task.error_message = reply.error_message.clone()
		}
		if !reply.ok || task.cancelled {
			task.stage = .rollback
			s.pending[task.id] = task.clone()
			s.next_archive_rollback(task.id)
			return
		}
		task.stage = .remove
		s.pending[task.id] = task.clone()
		s.request(task.id, NativeCall{ operation: .remove_root, root: task.roots[task.index].clone() })
		return
	}
	if task.stage == .remove {
		if !reply.ok {
			task.error_message = reply.error_message.clone()
			task.stage = .rollback
			s.pending[task.id] = task.clone()
			s.next_archive_rollback(task.id)
			return
		}
		task.index++
		if task.index == task.roots.len {
			task.cancelled = false
			s.pending[task.id] = task
			s.finish_archive_roots(input.id)
			return
		}
		if task.cancelled {
			task.stage = .rollback
			s.pending[task.id] = task.clone()
			s.next_archive_rollback(task.id)
			return
		}
		task.stage = .persist
		s.pending[task.id] = task.clone()
		s.request(task.id, NativeCall{ operation: .persist_worktree_state, root: task.roots[task.index].clone() })
	}
}

fn (mut s Sidebar) next_archive_rollback(id u64) {
	task := s.pending_snapshot(id) or { return }
	if task.completed_persists.len == 0 {
		s.finish_archive_roots(id)
		return
	}
	last := task.completed_persists.last()
	s.request(id, NativeCall{ operation: .rollback_persist, persist_id: last.id, root: last.root.clone() })
}

fn (mut s Sidebar) finish_archive_roots(id u64) {
	task := s.pending_snapshot(id) or { return }
	s.finish_task(id)
	if task.error_message.len > 0 {
		s.log(if task.owned_by_store {
			'Failed to archive worktree: ' + task.error_message
		} else {
			'Failed to archive worktree after closing sidebar item: ' + task.error_message
		})
		if thread_row := task.optional_thread_id() {
			if task.owned_by_store { s.unarchive_metadata(thread_row) }
		}
	} else if !task.cancelled {
		if thread_row := task.optional_thread_id() {
			if task.owned_by_store {
				s.emit_call(NativeCall{ operation: .cleanup_completed_archive, thread_id: thread_row })
			}
		}
	}
}
