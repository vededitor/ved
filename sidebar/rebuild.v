// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

fn resolve_workspace(paths []string, key &ProjectGroupKey, ids []u64, world &World) ThreadEntryWorkspace {
	// HashMap insertion in the Rust source means the final workspace wins for duplicate paths.
	mut selected := ?u64(none)
	for id in ids {
		if ws := world.workspace_snapshot(id) {
			if workspace_path_list(&ws) == paths { selected = id }
		}
	}
	if id := selected { return ThreadEntryWorkspace{ open: id } }
	return ThreadEntryWorkspace{ folder_paths: paths.clone(), project_group_key: key.clone() }
}

fn thread_candidates(group &GroupSnapshot, world &World) []ThreadEntry {
	mut result := []ThreadEntry{}
	mut seen := map[u64]bool{}
	for by_main in [true, false] {
		for row in world.threads {
			if row.archived || row.remote_snapshot() != group.key.remote_snapshot() { continue }
			paths := if by_main { row.worktree_paths.main_paths() } else { row.folder_paths() }
			if paths != group.key.paths || row.thread_id in seen { continue }
			seen[row.thread_id] = true
			result << ThreadEntry{ metadata: row.clone(), workspace: resolve_workspace(row.folder_paths(), &group.key, group.workspaces, world) }
		}
	}
	for id in group.workspaces {
		workspace := world.workspace_snapshot(id) or { continue }
		paths := workspace_path_list(&workspace)
		if paths.len == 0 { continue }
		for row in world.threads {
			if row.archived || row.remote_snapshot() != group.key.remote_snapshot() || row.folder_paths() != paths || row.thread_id in seen {
				continue
			}
			seen[row.thread_id] = true
			result << ThreadEntry{ metadata: row.clone(), workspace: ThreadEntryWorkspace{ open: id } }
		}
	}
	for paths in linked_worktree_path_lists_for_workspaces(group.workspaces, world) {
		for row in world.threads {
			if row.archived || row.remote_snapshot() != group.key.remote_snapshot() || row.folder_paths() != paths || row.thread_id in seen {
				continue
			}
			seen[row.thread_id] = true
			result << ThreadEntry{ metadata: row.clone(), workspace: ThreadEntryWorkspace{ folder_paths: paths.clone(), project_group_key: group.key.clone() } }
		}
	}
	return result.clone()
}

fn terminal_candidates(group &GroupSnapshot, world &World) []TerminalEntry {
	mut result := []TerminalEntry{}
	mut seen := map[u64]bool{}
	for by_main in [true, false] {
		for row in world.terminals {
			if row.remote_snapshot() != group.key.remote_snapshot() { continue }
			paths := if by_main { row.worktree_paths.main_paths() } else { row.folder_paths() }
			if paths != group.key.paths || row.terminal_id in seen { continue }
			seen[row.terminal_id] = true
			result << TerminalEntry{ metadata: row.clone(), workspace: resolve_workspace(row.folder_paths(), &group.key, group.workspaces, world) }
		}
	}
	for id in group.workspaces {
		workspace := world.workspace_snapshot(id) or { continue }
		paths := workspace_path_list(&workspace)
		if paths.len == 0 { continue }
		for row in world.terminals {
			if row.remote_snapshot() != group.key.remote_snapshot() || row.folder_paths() != paths || row.terminal_id in seen {
				continue
			}
			seen[row.terminal_id] = true
			result << TerminalEntry{ metadata: row.clone(), workspace: ThreadEntryWorkspace{ open: id } }
		}
	}
	for paths in linked_worktree_path_lists_for_workspaces(group.workspaces, world) {
		for row in world.terminals {
			if row.remote_snapshot() != group.key.remote_snapshot() || row.folder_paths() != paths || row.terminal_id in seen {
				continue
			}
			seen[row.terminal_id] = true
			result << TerminalEntry{ metadata: row.clone(), workspace: ThreadEntryWorkspace{ folder_paths: paths.clone(), project_group_key: group.key.clone() } }
		}
	}
	return result.clone()
}

pub fn (mut s Sidebar) rebuild_contents() ! {
	if !s.world.multi_workspace_alive { return }
	world := s.world_snapshot()
	old := s.snapshot()
	query := old.filter_text
	mut entries := []ListEntry{}
	mut notified := old.contents.notified_threads.clone()
	mut terminal_notified := map[u64]bool{}
	mut live_statuses := map[string]LiveStatus{}
	mut current_sessions := map[string]bool{}
	mut current_threads := map[u64]bool{}
	mut current_terminals := map[u64]bool{}
	mut headers := []int{}
	mut seen_threads := map[u64]bool{}
	mut seen_terminals := map[u64]bool{}
	mut live_terminal_notifications := map[u64]bool{}
	mut all_paths := []string{}
	mut branches := map[string]string{}
	mut has_open := false
	for group in world.groups { all_paths << group.key.paths }
	all_paths = canonical_paths(all_paths)
	for id in world.workspace_order {
		ws := world.workspace_snapshot(id) or { continue }
		if ws.root_paths.len > 0 { has_open = true }
		if panel := ws.panel_snapshot() {
			for terminal in panel.terminals {
				if terminal.has_notification { live_terminal_notifications[terminal.id] = true }
			}
		}
		for repo in ws.repositories {
			if branch := repo.branch_snapshot() {
				branches[repo.work_directory_abs_path] = branch.clone()
			}
			for linked in repo.linked_worktrees {
				if branch := linked.branch_snapshot() { branches[linked.path] = branch.clone() }
			}
		}
	}
	for group in world.groups {
		mut terminals := []TerminalEntry{}
		for candidate in terminal_candidates(&group, &world) {
			if candidate.metadata.terminal_id in seen_terminals { continue }
			seen_terminals[candidate.metadata.terminal_id] = true
			mut terminal := candidate.clone()
			terminal.worktrees = s.adapters.worktree_info(terminal.metadata.worktree_paths.clone(), branches.clone())!
			terminal.has_notification = terminal.metadata.terminal_id in live_terminal_notifications
			current_terminals[terminal.metadata.terminal_id] = true
			if terminal.has_notification { terminal_notified[terminal.metadata.terminal_id] = true }
			terminals << terminal
		}
		if group.key.paths.len == 0 { continue }
		label := s.adapters.group_display_name(group.key.clone(), all_paths.clone())!
		collapsed := !group.expanded
		should_load := !collapsed || query.len > 0
		active := if id := world.active_id() { id in group.workspaces } else { false }
		mut infos := []ActiveThreadInfo{}
		for id in group.workspaces {
			if ws := world.workspace_snapshot(id) { infos << all_thread_infos_for_workspace(&ws) }
		}
		mut threads := []ThreadEntry{}
		mut running := false
		mut waiting := 0
		if should_load {
			mut panel_thread := ?u64(none)
			if id := world.active_id() {
				if ws := world.workspace_snapshot(id) {
					if panel := ws.panel_snapshot() { panel_thread = panel.active_thread_id }
				}
			}
			for candidate in thread_candidates(&group, &world) {
				if candidate.metadata.thread_id in seen_threads { continue }
				seen_threads[candidate.metadata.thread_id] = true
				mut thread_row := candidate.clone()
				thread_row.icon = if world.custom_agents[thread_row.metadata.agent_id] or { false } {
					'Terminal'
				} else {
					'ZedAgent'
				}
				if svg := world.agent_icons[thread_row.metadata.agent_id] {
					thread_row.icon_from_external_svg = svg.clone()
				}
				thread_row.worktrees = s.adapters.worktree_info(thread_row.metadata.worktree_paths.clone(), branches.clone())!
				if thread_row.metadata.is_draft {
					thread_row.draft = .with_content
					draft := draft_display_label_for_thread_metadata(&thread_row.metadata, &thread_row.workspace, &world, &s.adapters)!
					{
						thread_row.metadata.title = draft.label.clone()
						thread_row.draft = draft.kind
					}
					if thread_row.metadata.title == none { continue }
					if thread_row.draft == ?DraftKind(.empty) && (old.pending_thread_activation != none || ?u64(thread_row.metadata.thread_id) != panel_thread) {
						continue
					}
				}
				threads << thread_row
			}
			mut by_session := map[string]ActiveThreadInfo{}
			for info in infos {
				if info.status == .running { running = true }
				if info.status == .waiting_for_confirmation { waiting++ }
				by_session[info.session_id] = info.clone()
			}
			for mut thread_row in threads {
				if sid := thread_row.metadata.session_snapshot() {
					if info := by_session[sid] {
						thread_row.apply_active_info(&info)
						live_statuses[sid] = LiveStatus{info.status, thread_row.metadata.thread_id}
					}
				}
				mut is_active := false
				if a := old.active_snapshot() {
					is_active = a.is_active_thread(thread_row.metadata.thread_id) && world.active_workspace == ?u64(a.workspace_id)
				}
				if thread_row.status == .completed && !is_active {
					if sid := thread_row.metadata.session_snapshot() {
						if previous := old.status_snapshot(sid) {
							if previous.status == .running {
								notified[thread_row.metadata.thread_id] = true
							}
						}
					}
				}
				if is_active && !thread_row.is_background {
					notified.delete(thread_row.metadata.thread_id)
				}
			}
			threads.sort_with_compare(fn (a &ThreadEntry, b &ThreadEntry) int {
				return compare_time(thread_display_time(&b.metadata), thread_display_time(&a.metadata))
			})
		} else {
			for info in infos {
				if info.status == .running { running = true }
				if info.status == .waiting_for_confirmation { waiting++ }
				mut thread_id := ?u64(none)
				if previous := old.status_snapshot(info.session_id) {
					thread_id = previous.thread_id
				} else {
					for metadata in world.threads {
						if metadata.session_id == ?string(info.session_id) {
							thread_id = metadata.thread_id
							break
						}
					}
				}
				if id := thread_id {
					live_statuses[info.session_id] = LiveStatus{info.status, id}
					if info.status == .completed {
						if previous := old.status_snapshot(info.session_id) {
							if previous.status == .running { notified[id] = true }
						}
					}
				}
			}
			if active {
				if a := old.active_snapshot() {
					if a.kind == .thread_row { notified.delete(a.thread_id) }
				}
			}
		}
		mut has_stored := false
		if !should_load && threads.len == 0 && terminals.len == 0 {
			for metadata in world.threads {
				if metadata.archived || metadata.remote_snapshot() != group.key.remote_snapshot() {
					continue
				}
				if metadata.worktree_paths.main_paths() == group.key.paths || metadata.folder_paths() == group.key.paths {
					workspace := resolve_workspace(metadata.folder_paths(), &group.key, group.workspaces, &world)
					if thread_metadata_would_render_sidebar_row(&metadata, &workspace, &world, &s.adapters)! {
						has_stored = true
						break
					}
				}
			}
		}
		has_threads := threads.len > 0 || terminals.len > 0 || has_stored
		mut header_positions := []int{}
		if query.len > 0 {
			positions := s.adapters.fuzzy_match_positions(query, label)!
			header_positions = positions.value or { []int{} }
			workspace_matched := header_positions.len > 0
			mut matched_threads := []ThreadEntry{}
			for candidate in threads {
				mut thread_row := candidate.clone()
				positions2 := s.adapters.fuzzy_match_positions(query, thread_row.metadata.display_title())!
				if p := positions2.value { thread_row.highlight_positions = p.clone() }
				mut matched_worktree := false
				for mut worktree in thread_row.worktrees {
					name := worktree.worktree_name_snapshot() or { continue }
					positions3 := s.adapters.fuzzy_match_positions(query, name)!
					if p := positions3.value {
						worktree.highlight_positions = p.clone()
						matched_worktree = true
					}
				}
				if workspace_matched || thread_row.highlight_positions.len > 0 || matched_worktree {
					matched_threads << thread_row
				}
			}
			threads = matched_threads.clone()
			mut matched_terminals := []TerminalEntry{}
			for candidate in terminals {
				mut terminal := candidate.clone()
				positions4 := s.adapters.fuzzy_match_positions(query, terminal.metadata.display_title())!
				mut matched := false
				if p := positions4.value {
					terminal.highlight_positions = p.clone()
					matched = true
				}
				for mut worktree in terminal.worktrees {
					name := worktree.worktree_name_snapshot() or { continue }
					positions5 := s.adapters.fuzzy_match_positions(query, name)!
					if p := positions5.value {
						worktree.highlight_positions = p.clone()
						matched = true
					}
				}
				if workspace_matched || matched { matched_terminals << terminal }
			}
			terminals = matched_terminals.clone()
			if threads.len == 0 && terminals.len == 0 && !workspace_matched { continue }
		}
		mut has_thread_notifications := false
		if query.len == 0 && threads.len == 0 && notified.len > 0 {
			for metadata in world.threads {
				if metadata.archived || metadata.remote_snapshot() != group.key.remote_snapshot() {
					continue
				}
				if metadata.worktree_paths.main_paths() == group.key.paths || metadata.folder_paths() == group.key.paths {
					current_threads[metadata.thread_id] = true
					if metadata.thread_id in notified { has_thread_notifications = true }
				}
			}
		} else {
			for thread_row in threads {
				if thread_row.metadata.thread_id in notified { has_thread_notifications = true }
			}
		}
		mut has_terminal_notifications := false
		for terminal in terminals {
			if terminal.metadata.terminal_id in terminal_notified {
				has_terminal_notifications = true
			}
		}
		headers << entries.len
		entries << ListEntry{ kind: .project_header, header: ProjectHeader{ key: group.key.clone(), label: label, highlight_positions: header_positions, has_running_threads: running, waiting_thread_count: waiting, has_notifications: has_thread_notifications || has_terminal_notifications, is_active: active, has_threads: has_threads } }
		if query.len == 0 && collapsed { continue }
		push_entries_by_display_time(mut entries, terminals, threads, mut current_sessions, mut current_threads)
	}
	for id in notified.keys() { if id !in current_threads { notified.delete(id) } }
	for id in s.state.thread_last_accessed.keys() {
		if id !in current_threads { s.state.thread_last_accessed.delete(id) }
	}
	for id in s.state.terminal_last_accessed.keys() {
		if id !in current_terminals { s.state.terminal_last_accessed.delete(id) }
	}
	s.state.live_thread_statuses = live_statuses
	s.replace_contents(SidebarContents{ entries: entries, notified_threads: notified, notified_terminals: terminal_notified, project_header_indices: headers, has_open_projects: has_open })
}

fn (mut s Sidebar) replace_contents(contents SidebarContents) {
	for entry in s.state.contents.entries.clone() {
		if entry.kind == .thread_row {
			if id := entry.thread_row.workspace.open_id() { s.release_entity(id) }
		}
		if entry.kind == .terminal {
			if id := entry.terminal.workspace.open_id() { s.release_entity(id) }
		}
	}
	for entry in contents.entries {
		if entry.kind == .thread_row {
			if id := entry.thread_row.workspace.open_id() { s.retain_entity(id) }
		}
		if entry.kind == .terminal {
			if id := entry.terminal.workspace.open_id() { s.retain_entity(id) }
		}
	}
	s.state.contents = contents
}

pub fn thread_display_time(metadata &ThreadMetadata) i64 {
	return metadata.interacted_at or { metadata.updated_at }
}

pub fn display_time(entry &ListEntry) i64 {
	return match entry.kind {
		.thread_row {
			if entry.thread_row.draft == ?DraftKind(.empty) {
				i64(9223372036854775807)
			} else {
				thread_display_time(&entry.thread_row.metadata)
			}
		}
		.terminal { entry.terminal.metadata.created_at }
		.project_header { panic('project header has no display time') }
	}
}

fn compare_time(a i64, b i64) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

pub fn push_entries_by_display_time(mut entries []ListEntry, terminals []TerminalEntry, threads []ThreadEntry, mut sessions map[string]bool, mut ids map[u64]bool) {
	mut rows := []ListEntry{}
	for terminal in terminals { rows << list_entry_from_terminal(terminal.clone()) }
	for thread_row in threads { rows << list_entry_from_thread(thread_row.clone()) }
	// Stable merge order preserves terminals before threads for equal timestamps.
	for i in 1 .. rows.len {
		mut j := i
		for j > 0 && display_time(rows[j]) > display_time(rows[j - 1]) {
			previous := rows[j - 1].clone()
			rows[j - 1] = rows[j].clone()
			rows[j] = previous
			j--
		}
	}
	for row in rows {
		if row.kind == .thread_row {
			if sid := row.thread_row.metadata.session_snapshot() { sessions[sid] = true }
			ids[row.thread_row.metadata.thread_id] = true
		}
		entries << row
	}
}
