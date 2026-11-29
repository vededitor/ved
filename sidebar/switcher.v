// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (s &Sidebar) switcher_entry_cmp(left &SwitcherEntry, right &SwitcherEntry) int {
	return compare_time(s.switcher_sort_time(right), s.switcher_sort_time(left))
}

fn (s &Sidebar) switcher_sort_time(entry &SwitcherEntry) i64 {
	if entry.kind == .thread_row {
		return s.state.thread_last_accessed[entry.metadata.thread_id] or { thread_display_time(&entry.metadata) }
	}
	return s.state.terminal_last_accessed[entry.terminal_metadata.terminal_id] or { entry.terminal_metadata.created_at }
}

pub fn (s &Sidebar) mru_entries_for_switcher() ![]SwitcherEntry {
	mut label := ?string(none)
	mut key := ?ProjectGroupKey(none)
	mut entries := []SwitcherEntry{}
	for entry_index in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[entry_index]
		if entry.kind == .project_header {
			label = entry.header.label.clone()
			key = entry.header.key.clone()
			continue
		}
		if entry.kind == .thread_row {
			thread_row := entry.thread_row.get()
			if thread_row.draft == ?DraftKind(.empty) { continue }
			if thread_row.workspace.open == none {
				header := clone_group(&key) or { continue }
				if s.group_workspaces(&header).len == 0 { continue }
			}
			mut worktrees := thread_row.worktrees.clone()
			for mut wt in worktrees { wt.highlight_positions.clear() }
			entries << SwitcherEntry{ kind: .thread_row, title: thread_row.metadata.display_title(), icon: thread_row.icon.clone(), icon_from_external_svg: thread_row.svg_snapshot(), status: thread_row.status, metadata: thread_row.metadata.clone(), workspace: thread_row.workspace.clone(), project_name: clone_string(&label), worktrees: worktrees, diff_stats: thread_row.diff_stats, is_draft: thread_row.draft != none, is_title_generating: thread_row.is_title_generating, notified: s.state.contents.is_thread_notified(thread_row.metadata.thread_id), timestamp: s.adapters.timestamp(thread_display_time(&thread_row.metadata))! }
		} else {
			terminal := entry.terminal
			mut worktrees := terminal.worktrees.clone()
			for mut wt in worktrees { wt.highlight_positions.clear() }
			entries << SwitcherEntry{ kind: .terminal, terminal_metadata: terminal.metadata.clone(), workspace: terminal.workspace.clone(), project_name: clone_string(&label), worktrees: worktrees, notified: s.state.contents.is_terminal_notified(terminal.metadata.terminal_id), timestamp: s.adapters.timestamp(terminal.metadata.created_at)! }
		}
	}
	// Stable MRU ordering, without capturing the Owned sidebar in a comparator.
	for i in 1 .. entries.len {
		mut j := i
		for j > 0 && s.switcher_entry_cmp(entries[j], entries[j - 1]) < 0 {
			old := entries[j - 1].clone()
			entries[j - 1] = entries[j].clone()
			entries[j] = old
			j--
		}
	}
	return entries
}

pub fn (mut s Sidebar) dismiss_thread_switcher() {
	if old := s.switcher_snapshot() {
		for entry in old.entries { if id := entry.workspace.open_id() { s.release_entity(id) } }
		if active := old.original_active_snapshot() { s.release_entity(active.workspace_id) }
		if id := old.original_workspace_id() { s.release_entity(id) }
		s.release_entity(old.id)
	}
	s.state.thread_switcher = none
	for id in s.state.thread_switcher_subscriptions.clone() { s.unsubscribe(id) }
	s.state.thread_switcher_subscriptions.clear()
	if s.world.multi_workspace_alive { s.emit_call(NativeCall{ operation: .set_overlay }) }
}

pub fn (mut s Sidebar) on_toggle_thread_switcher(select_last bool) {
	s.toggle_thread_switcher_impl(select_last)
}

pub fn (mut s Sidebar) preview_switcher_selection(selection SwitcherEntry) {
	workspace := selection.workspace.open_id() or { return }
	s.activate_workspace(workspace + 0)
	if selection.kind == .thread_row {
		s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: selection.metadata.thread_id, session_id: selection.metadata.session_snapshot(), workspace_id: workspace + 0 })
		s.update_entries()
		s.load_agent_thread_in_workspace(workspace, selection.metadata, false)
	} else {
		s.set_active_entry(ActiveEntry{ kind: .terminal, terminal_id: selection.terminal_metadata.terminal_id, workspace_id: workspace + 0 })
		s.update_entries()
		s.load_agent_terminal_in_workspace(workspace, selection.terminal_metadata, false)
	}
}

pub fn (mut s Sidebar) confirm_switcher_selection(selection SwitcherEntry) {
	if selection.kind == .terminal {
		s.dismiss_thread_switcher()
		s.activate_terminal_entry(selection.terminal_metadata, selection.workspace, true)
		return
	}
	if workspace := selection.workspace.open_id() {
		s.activate_workspace(workspace + 0)
		if s.world.multi_workspace_alive {
			s.emit_call(NativeCall{ operation: .retain_active_workspace, workspace: workspace + 0 })
		}
		s.record_thread_access(selection.metadata.thread_id)
		s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: selection.metadata.thread_id, session_id: selection.metadata.session_snapshot(), workspace_id: workspace + 0 })
		s.update_entries()
		s.dismiss_thread_switcher()
		s.load_agent_thread_in_workspace(workspace, selection.metadata, true)
	} else {
		s.record_thread_access(selection.metadata.thread_id)
		s.dismiss_thread_switcher()
		s.open_workspace_and_activate_thread(selection.metadata, selection.workspace.folder_paths, selection.workspace.project_group_key)
	}
}

pub fn (mut s Sidebar) toggle_thread_switcher_impl(select_last bool) {
	if switcher := s.switcher_snapshot() {
		s.emit_call(NativeCall{
			operation: if select_last {
				.switcher_select_previous
			} else {
				.switcher_select_next
			}
			entity:    switcher.id
		})
		return
	}
	entries := s.mru_entries_for_switcher() or {
		s.log(err.msg())
		return
	}
	if entries.len < 2 { return }
	original_active := s.active_entry_snapshot()
	original_workspace := s.active_workspace()
	mut metadata := ?ThreadMetadata(none)
	if active := clone_active(&original_active) {
		if active.kind == .thread_row {
			for entry in entries {
				if entry.kind == .thread_row && entry.metadata.thread_id == active.thread_id {
					metadata = entry.metadata.clone()
					break
				}
			}
		}
	}
	reply := s.invoke(NativeCall{ operation: .create_thread_switcher, switcher_entries: entries.clone(), select_last: select_last }) or { return }
	id := reply.id
	if id == 0 {
		s.log('native thread switcher returned no retained entity')
		return
	}
	selected := reply.selected_index_snapshot() or { -1 }
	s.retain_entity(id)
	for entry in entries {
		if workspace := entry.workspace.open_id() { s.retain_entity(workspace) }
	}
	if active := clone_active(&original_active) { s.retain_entity(active.workspace_id) }
	if workspace := copy_id(&original_workspace) { s.retain_entity(workspace) }
	first_sub := s.subscribe(id, .switcher, 0)
	second_sub := s.subscribe(id, .switcher_dismiss, 0)
	s.state.thread_switcher = ThreadSwitcherState{ id: id, entries: entries.clone(), selected: selected, original_active_entry: original_active, original_metadata: metadata, original_workspace: original_workspace }
	s.state.thread_switcher_subscriptions = [first_sub, second_sub]
	if s.world.multi_workspace_alive {
		s.emit_call(NativeCall{ operation: .set_overlay, entity: id })
	}
	// Construction may emit before subscriptions exist; replay the reported preview.
	if selected >= 0 && selected < entries.len {
		s.preview_switcher_selection(entries[selected].clone())
	}
	s.focus(.switcher)
}

pub fn (mut s Sidebar) restore_switcher_original() {
	switcher := s.switcher_snapshot() or { return }
	if original := switcher.original_workspace_id() { s.activate_workspace(original) }
	if active := switcher.original_active_snapshot() {
		if active.kind == .thread_row {
			if metadata := switcher.original_metadata_snapshot() {
				if workspace := switcher.original_workspace_id() {
					s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: metadata.thread_id, session_id: metadata.session_snapshot(), workspace_id: workspace + 0 })
					s.update_entries()
					s.load_agent_thread_in_workspace(workspace, metadata, false)
				}
			}
		} else if active.kind == .terminal {
			s.set_active_entry(active.clone())
			s.update_entries()
			if ws := s.workspace_snapshot(active.workspace_id) {
				if panel := ws.panel_snapshot() {
					s.emit_call(NativeCall{ operation: .activate_terminal, workspace: ws.id, panel: panel.id, terminal_id: active.terminal_id, focus: false })
				}
			}
		}
	}
	s.dismiss_thread_switcher()
}
