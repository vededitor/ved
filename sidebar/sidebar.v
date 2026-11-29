// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

import json2

pub fn new_sidebar(world World, adapters NativeAdapters) Sidebar {
	mut s := Sidebar{ world: world, adapters: adapters }
	focus := s.allocate_id()
	filter := s.allocate_id()
	rename := s.allocate_id()
	recent := s.allocate_id()
	s.state = SidebarState{ multi_workspace: s.world.multi_workspace, width: s.world.settings.default_width, previous_default_width: s.world.settings.default_width, focus_handle: focus, filter_editor: filter, rename_editor: rename, recent_projects_popover_handle: recent }
	for id in [focus, filter, rename, recent] { s.retain_entity(id) }
	s.subscribe(focus, .focus, 0)
	s.subscribe(0, .settings, 0)
	s.subscribe(s.world.multi_workspace, .multi_workspace, 0)
	s.subscribe(filter, .filter_editor, 0)
	s.subscribe(rename, .rename_editor, 0)
	s.subscribe(0, .thread_store, 0)
	s.subscribe(0, .terminal_store, 0)
	s.effects << Effect{ kind: .watch_feature_flag, text: 'AgentThreadWorktreeLabelFlag' }
	task := s.begin_task(Continuation{ kind: .channels })
	s.request(task, NativeCall{ operation: .channels_with_threads })
	s.begin_task(Continuation{ kind: .initial_subscribe })
	return s
}

pub fn (mut s Sidebar) serialize() { s.effects << Effect{ kind: .serialize_needed } }

pub fn (s &Sidebar) is_group_collapsed(key &ProjectGroupKey) bool {
	if !s.world.multi_workspace_alive { return false }
	for group in s.world.groups { if group.key == *key { return !group.expanded } }
	return false
}

pub fn (mut s Sidebar) set_group_expanded(key &ProjectGroupKey, expanded bool) {
	if !s.world.multi_workspace_alive { return }
	for mut group in s.world.groups { if group.key == *key { group.expanded = expanded } }
	s.emit_call(NativeCall{ operation: .serialize_multi_workspace })
}

pub fn (s &Sidebar) is_active_workspace(id u64) bool {
	return s.world.multi_workspace_alive && s.world.active_workspace == ?u64(id)
}

pub fn (mut s Sidebar) subscribe_to_workspace(id u64) {
	workspace := s.workspace_snapshot(id) or { return }
	s.subscribe(workspace.project_id, .project, id)
	s.subscribe(workspace.project_id, .git, id)
	s.subscribe(id, .workspace_panel, id)
	s.observe_docks(id)
	if panel := workspace.panel_snapshot() { s.subscribe_to_agent_panel(id, panel.id) }
}

pub fn (mut s Sidebar) subscribe_to_agent_panel(workspace u64, panel u64) {
	s.subscribe(panel, .agent_panel, workspace)
}

pub fn (mut s Sidebar) observe_docks(id u64) {
	ws := s.workspace_snapshot(id) or { return }
	for dock in ws.docks { s.subscribe(dock, .dock, id) }
}

pub fn (mut s Sidebar) move_entry_paths(id u64, old_paths WorktreePaths) {
	ws := s.workspace_snapshot(id) or { return }
	if ws.is_via_collab { return }
	new_paths := ws.worktree_paths.clone()
	old_folder_paths := old_paths.folder_paths()
	mut added := []PathPair{}
	for pair in new_paths.pairs {
		if !old_paths.pairs.any(it.main_path == pair.main_path && it.folder_path == pair.folder_path && it.delta_clone == pair.delta_clone) {
			added << pair.clone()
		}
	}
	new_folders := new_paths.folder_paths()
	removed := old_folder_paths.filter(it !in new_folders)
	if added.len == 0 && removed.len == 0 { return }
	for mut metadata in s.world.threads {
		if metadata.folder_paths() == old_folder_paths && metadata.remote_snapshot() == ws.remote_snapshot() {
			metadata.worktree_paths = apply_path_changes(metadata.worktree_paths.clone(), added.clone(), removed.clone())
		}
	}
	for mut metadata in s.world.terminals {
		if metadata.folder_paths() == old_folder_paths && metadata.remote_snapshot() == ws.remote_snapshot() {
			metadata.worktree_paths = apply_path_changes(metadata.worktree_paths.clone(), added.clone(), removed.clone())
		}
	}
	s.emit_call(NativeCall{ operation: .change_thread_paths, workspace: id, paths: old_folder_paths.clone(), remote: ws.remote_snapshot() })
	s.emit_call(NativeCall{ operation: .change_terminal_paths, workspace: id, paths: old_folder_paths, remote: ws.remote_snapshot() })
}

fn apply_path_changes(input WorktreePaths, added []PathPair, removed []string) WorktreePaths {
	mut paths := input.clone()
	for pair in added {
		mut found := false
		for mut old in paths.pairs {
			if old.folder_path == pair.folder_path {
				old = pair.clone()
				found = true
			}
		}
		if !found { paths.pairs << pair.clone() }
	}
	paths.pairs = paths.pairs.filter(it.folder_path !in removed)
	return paths
}

pub fn (mut s Sidebar) move_saved_entries_of_open_checkouts() {
	for id in s.world.workspace_order.clone() {
		ws := s.workspace_snapshot(id) or { continue }
		if ws.git_worktree_paths != ws.worktree_paths {
			s.move_entry_paths(id, ws.git_worktree_paths)
		}
	}
}

pub fn (mut s Sidebar) set_active_entry(next ?ActiveEntry) {
	if old := s.active_entry_snapshot() { s.release_entity(old.workspace_id) }
	if active := next {
		s.retain_entity(active.workspace_id)
		s.state.active_entry = active.clone()
	} else {
		s.state.active_entry = none
	}
}

pub fn (mut s Sidebar) sync_active_entry_from_active_workspace() {
	id := s.active_workspace() or { return }
	ws := s.workspace_snapshot(id) or { return }
	panel := ws.panel_snapshot() or { return }
	s.sync_active_entry_from_panel(panel.id)
}

pub fn (mut s Sidebar) replace_archived_panel_thread() {
	id := s.active_workspace() or { return }
	ws := s.workspace_snapshot(id) or { return }
	panel := ws.panel_snapshot() or { return }
	thread_id := panel.active_thread_snapshot() or { return }
	metadata := s.metadata_snapshot(thread_id) or { return }
	if metadata.archived { s.create_new_thread(id) }
}

pub fn (mut s Sidebar) sync_active_entry_from_panel(panel_id u64) bool {
	id := s.active_workspace() or { return false }
	ws := s.workspace_snapshot(id) or { return false }
	panel := ws.panel_snapshot() or { return false }
	if panel.id != panel_id { return false }
	if pending := s.pending_activation() {
		if panel.active_conversation_id == ?u64(pending) {
			s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: pending, session_id: panel.active_session_snapshot(), workspace_id: id })
			s.state.pending_thread_activation = none
			return true
		}
		return false
	}
	if terminal := panel.active_terminal_snapshot() {
		s.set_active_entry(ActiveEntry{ kind: .terminal, terminal_id: terminal, workspace_id: id })
	} else if thread_row := panel.active_thread_snapshot() {
		metadata := s.metadata_snapshot(thread_row + 0)
		mut archived := false
		if m := metadata { archived = m.archived }
		if !archived {
			s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: thread_row, session_id: panel.active_session_snapshot(), workspace_id: id })
		}
	}
	return false
}

pub enum EventKind {
	active_workspace_changed
	workspace_added
	workspace_removed
	groups_changed
	filter_edited
	rename_edited
	rename_blurred
	store_changed
	worktree_added
	worktree_removed
	worktree_paths_changed
	repository_worktrees_changed
	head_changed
	panel_added
	active_view_changed
	active_view_focused
	entry_changed
	terminal_close_requested
	thread_interacted
	dock_changed
	message_edited
	conversation_changed
	focus_in
	settings_changed
	archive_close
	archive_activate
	archive_cancel_restore
	archive_import
	archive_new_thread
	switcher_preview
	switcher_confirmed
	switcher_dismissed
	dismiss
}

pub struct SidebarEvent implements IClone {
pub:
	kind               EventKind
	workspace          u64
	panel              u64
	thread_id          u64
	text               string
	old_paths          WorktreePaths
	metadata           ThreadMetadata
	terminal           TerminalThreadMetadata
	switcher_selection SwitcherEntry
}

pub fn (mut s Sidebar) dispatch_event(subscription_id u64, event SidebarEvent) {
	binding := s.subscription_snapshot(subscription_id) or { return }
	if !binding.view_is_alive() || binding.owner != s.owner || binding.generation != s.generation { return }
	match event.kind {
		.active_workspace_changed {
			s.sync_active_entry_from_active_workspace()
			s.replace_archived_panel_thread()
			s.schedule_update_entries(false)
		}
		.workspace_added {
			s.subscribe_to_workspace(event.workspace)
			s.schedule_update_entries(false)
		}
		.workspace_removed, .groups_changed, .store_changed, .worktree_added, .worktree_removed,
		.repository_worktrees_changed, .head_changed {
			s.schedule_update_entries(false)
		}
		.worktree_paths_changed {
			s.move_entry_paths(binding.workspace, event.old_paths)
			s.schedule_update_entries(false)
		}
		.panel_added {
			s.subscribe_to_agent_panel(binding.workspace, event.panel)
			s.schedule_update_entries(false)
		}
		.filter_edited {
			s.state.filter_text = event.text.clone()
			if event.text.len > 0 { s.state.selection = none }
			s.schedule_update_entries(event.text.len > 0)
		}
		.rename_edited {
			s.state.rename_text = event.text.clone()
			s.handle_rename_editor_event(.buffer_edited)
		}
		.rename_blurred { s.handle_rename_editor_event(.blurred) }
		.active_view_changed, .active_view_focused, .entry_changed {
			s.sync_active_entry_from_panel(event.panel)
			s.schedule_update_entries(false)
		}
		.terminal_close_requested {
			if s.workspace_snapshot(binding.workspace) != none {
				s.close_terminal(event.terminal, ThreadEntryWorkspace{ open: binding.workspace })
			}
		}
		.thread_interacted {
			s.record_thread_interacted(event.thread_id)
			s.schedule_update_entries(false)
		}
		.dock_changed {
			if s.workspace_snapshot(binding.workspace) != none && s.is_active_workspace(binding.workspace) {
				s.notify()
			}
		}
		.message_edited, .conversation_changed { s.schedule_update_entries(false) }
		.focus_in { s.focus_in() }
		.settings_changed {
			if s.state.previous_default_width != s.world.settings.default_width {
				s.state.previous_default_width = s.world.settings.default_width
				s.set_width(none)
				s.serialize()
			}
		}
		.archive_close { s.show_thread_list() }
		.archive_activate { s.open_thread_from_archive(event.metadata) }
		.archive_cancel_restore {
			if id := s.state.restoring_tasks[event.thread_id] {
				s.cancel_task(id)
				s.state.restoring_tasks.delete(event.thread_id)
			}
		}
		.archive_import { s.show_thread_import_modal('thread_history') }
		.archive_new_thread {
			s.show_thread_list()
			if id := s.active_workspace() { s.create_new_entry(id) }
		}
		.switcher_preview {
			s.preview_switcher_selection(event.switcher_selection)
			s.focus(.switcher)
		}
		.switcher_confirmed { s.confirm_switcher_selection(event.switcher_selection) }
		.switcher_dismissed { s.restore_switcher_original() }
		.dismiss {
			if binding.kind == .switcher_dismiss { s.dismiss_thread_switcher() } else { s.notify() }
		}
	}
}

pub fn (mut s Sidebar) schedule_update_entries(select_first bool) {
	if old := s.update_task_id() {
		if !select_first { return }
		s.cancel_task(old)
	}
	s.state.update_task = s.begin_task(Continuation{ kind: .update_entries, select_first: select_first })
}

pub fn (mut s Sidebar) run_deferred() {
	ids := s.pending.keys()
	for id in ids {
		t := s.pending_snapshot(id) or { continue }
		if t.waiting_request != none { continue }
		match t.kind {
			.initial_subscribe {
				s.finish_task(id)
				if s.world.multi_workspace_alive {
					for workspace in s.world.workspace_order.clone() {
						s.subscribe_to_workspace(workspace)
					}
				}
				s.schedule_update_entries(false)
			}
			.update_entries {
				s.finish_task(id)
				if s.update_task_id() == ?u64(id) { s.state.update_task = none }
				s.update_entries()
				if t.select_first {
					s.select_first_entry()
					s.notify()
				}
			}
			.defer_dismiss {
				s.finish_task(id)
				s.emit_call(NativeCall{ operation: .dismiss_menu, entity: t.workspace })
			}
			.defer_picker {
				s.finish_task(id)
				if t.stage == .start {
					s.emit_call(NativeCall{ operation: .dismiss_menu, entity: t.workspace })
					s.begin_task(Continuation{ ...t, stage: .opening })
				} else {
					s.open_worktree_picker(t.key)
				}
			}
			.defer_archive {
				s.finish_task(id)
				s.show_archive()
			}
			else {}
		}
	}
}

pub fn (mut s Sidebar) update_entries() {
	if !s.world.multi_workspace_alive || !s.world.multi_workspace_enabled { return }
	s.move_saved_entries_of_open_checkouts()
	s.regroup_unused_legacy_delta_project_groups()
	had := s.has_notifications()
	previous := s.entry_shapes()
	s.rebuild_contents() or {
		s.log(err.msg())
		return
	}
	s.refresh_refilled_draft_times()
	s.refresh_draft_editor_observations()
	s.apply_list_state_diff(previous)
	s.prefetch_worktree_default_branches()
	if had != s.has_notifications() { s.effects << Effect{ kind: .notify_multi_workspace } }
	s.notify()
}

pub fn (s &Sidebar) entry_shapes() []EntryShape {
	mut result := []EntryShape{}
	for entry_index in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[entry_index]
		match entry.kind {
			.project_header {
				result << EntryShape{ kind: .project_header, key: entry.header.key.clone(), has_threads: entry.header.has_threads, is_collapsed: s.is_group_collapsed(&entry.header.key) }
			}
			.thread_row {
				result << EntryShape{ kind: .thread_row, id: entry.thread_row.get().metadata.thread_id }
			}
			.terminal {
				result << EntryShape{ kind: .terminal, id: entry.terminal.metadata.terminal_id }
			}
		}
	}
	return result
}

pub fn (mut s Sidebar) apply_list_state_diff(previous []EntryShape) {
	next := s.entry_shapes()
	mut prefix := 0
	for prefix < previous.len && prefix < next.len && previous[prefix] == next[prefix] { prefix++ }
	if prefix == previous.len && prefix == next.len { return }
	mut suffix := 0
	for suffix < previous.len - prefix && suffix < next.len - prefix && previous[previous.len - suffix - 1] == next[next.len - suffix - 1] {
		suffix++
	}
	s.state.list_state.splices << ListSplice{prefix, previous.len - suffix, next.len - prefix - suffix}
	s.state.list_state.item_count = next.len
}

pub fn (mut s Sidebar) refresh_refilled_draft_times() {
	mut next := map[u64]DraftKind{}
	mut refilled := []u64{}
	for index in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[index]
		if entry.kind != .thread_row { continue }
		kind := entry.thread_row.get().draft_kind() or { continue }
		id := entry.thread_row.get().metadata.thread_id
		if kind == .with_content {
			if old := s.state.draft_kinds[id] {
				if old == .empty { refilled << id }
			}
		}
		next[id] = kind
	}
	s.state.draft_kinds = next
	for id in refilled { s.record_thread_interacted(id) }
}

pub fn (mut s Sidebar) refresh_draft_editor_observations() {
	for id in s.state.draft_editor_observations.clone() { s.unsubscribe(id) }
	s.state.draft_editor_observations.clear()
	if !s.world.multi_workspace_alive { return }
	for id in s.world.workspace_order.clone() {
		ws := s.workspace_snapshot(id) or { continue }
		panel := ws.panel_snapshot() or { continue }
		for cv in panel.conversations {
			if editor := cv.message_editor {
				s.state.draft_editor_observations << s.subscribe(editor, .message_editor, id)
			}
			s.state.draft_editor_observations << s.subscribe(cv.id, .conversation, id)
		}
	}
}

pub fn (mut s Sidebar) select_first_entry() {
	s.state.selection = none
	for i in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[i]
		if entry.kind != .project_header {
			s.state.selection = i
			return
		}
	}
	if s.state.contents.entries.len > 0 { s.state.selection = 0 }
}

pub fn (s &Sidebar) width() f64 { return s.state.width }

pub fn (mut s Sidebar) set_width(width ?f64) {
	s.state.width_set_by_user = width != none
	value := width or { s.world.settings.default_width }
	s.state.width = clamp(value, s.world.settings.min_width, s.world.settings.max_width)
	s.notify()
}

fn clamp(value f64, low f64, high f64) f64 {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

pub fn (s &Sidebar) has_notifications() bool {
	return s.state.contents.notified_threads.len > 0 || s.state.contents.notified_terminals.len > 0
}

pub fn (s &Sidebar) is_threads_list_view_active() bool { return s.state.view == .thread_list }

pub fn (s &Sidebar) side() SidebarSide { return s.world.settings.side }

pub fn (mut s Sidebar) prepare_for_focus() {
	s.state.selection = none
	s.notify()
}

pub fn (mut s Sidebar) toggle_thread_switcher(select_last bool) {
	s.toggle_thread_switcher_impl(select_last)
}

pub fn (mut s Sidebar) cycle_project(forward bool) { s.cycle_project_impl(forward) }

pub fn (mut s Sidebar) cycle_thread(forward bool) { s.cycle_thread_impl(forward) }

pub struct SerializedSidebar implements IClone {
pub:
	width             ?f64
	width_set_by_user bool
	active_view       string = 'ThreadList'
}

pub fn (s &Sidebar) serialized_state() ?string {
	value := SerializedSidebar{
		width:             if s.state.width_set_by_user {
			?f64(s.state.width)
		} else {
			none
		}
		width_set_by_user: s.state.width_set_by_user
		active_view:       if s.state.view == .archive {
			'History'
		} else {
			'ThreadList'
		}
	}
	return json2.encode(value)
}

pub fn (mut s Sidebar) restore_serialized_state(input string) {
	value := json2.decode[SerializedSidebar](input) or {
		s.log(err.msg())
		s.notify()
		return
	}
	if value.active_view !in ['ThreadList', 'History', 'Archive'] {
		s.log('unknown SerializedSidebarView: ' + value.active_view)
		s.notify()
		return
	}
	if width := value.width {
		if value.width_set_by_user || width != 300 {
			s.state.width = clamp(width, s.world.settings.min_width, s.world.settings.max_width)
			s.state.width_set_by_user = true
		}
	}
	if value.active_view in ['History', 'Archive'] {
		s.begin_task(Continuation{ kind: .defer_archive })
	}
	s.notify()
}

pub fn (s &Sidebar) focus_handle() u64 { return s.state.focus_handle }

pub fn (s &Sidebar) retains_project_group(old WorktreePaths, new_git WorktreePaths) bool {
	old_group := old.main_paths()
	old_folders := old.folder_paths()
	mut old_git := []string{}
	mut complete := true
	for path in old_folders {
		mut found := false
		for pair in new_git.pairs {
			if pair.folder_path == path {
				old_git << pair.main_path.clone()
				found = true
				break
			}
		}
		if !found {
			complete = false
			break
		}
	}
	old_git = if complete {
		canonical_paths(old_git.clone())
	} else {
		legacy_delta_main_paths(&old) or { old.main_paths() }
	}
	changed := old_git != new_git.main_paths()
	for thread_row in s.world.threads {
		if thread_row.archived || thread_row.remote_snapshot() != none || thread_row.worktree_paths.main_paths() != old_group {
			continue
		}
		if thread_row.folder_paths() == old_folders { continue }
		git := legacy_delta_main_paths(&thread_row.worktree_paths) or { thread_row.worktree_paths.main_paths() }
		if changed && git == old_git { continue }
		if !thread_row.is_draft || s.world.drafts.any(it.thread_id == thread_row.thread_id && it.workspace == none && it.label != none) {
			return true
		}
	}
	for terminal in s.world.terminals {
		if terminal.remote_snapshot() != none || terminal.worktree_paths.main_paths() != old_group || terminal.folder_paths() == old_folders {
			continue
		}
		git := legacy_delta_main_paths(&terminal.worktree_paths) or { terminal.worktree_paths.main_paths() }
		if !changed || git != old_git { return true }
	}
	return false
}
