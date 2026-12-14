// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (s &Sidebar) dispatch_context() []string {
	searching := s.world.window.focused == .filter || (s.state.view == .archive && s.world.window.archive_filter_focused)
	identifier := if searching {
		'searching'
	} else if s.world.window.focused == .rename {
		'editing'
	} else {
		'not_searching'
	}
	return [s.world.window.os, 'ThreadsSidebar', 'menu', identifier]
}

pub fn (mut s Sidebar) focus_in() {
	if s.world.window.focused != .sidebar { return }
	if s.state.view == .archive {
		if !s.world.window.archive_has_selection { s.focus(.archive_filter) }
	} else if s.selection() == none {
		s.focus(.filter)
	}
}

pub fn (mut s Sidebar) cancel() {
	if s.rename_target_snapshot() != none {
		s.finish_entry_rename()
		return
	}
	if s.world.window.focused == .filter {
		if s.reset_filter_editor_text() {
			s.state.selection = none
			s.update_entries()
			return
		}
		if s.selection() == none { s.select_first_entry() }
		if s.selection() != none {
			s.focus(.sidebar)
			s.notify()
		}
		return
	}
	if s.reset_filter_editor_text() {
		s.update_entries()
	} else {
		s.state.selection = none
		s.focus(.filter)
		s.notify()
	}
}

pub fn (mut s Sidebar) focus_sidebar_filter() {
	s.state.selection = none
	if s.state.view == .archive {
		window := s.world.window.clone()
		s.world.window = NativeWindow{ ...window, archive_has_selection: false }
		s.focus(.archive_filter)
	} else {
		s.focus(.filter)
	}
	s.notify()
}

pub fn (mut s Sidebar) reset_filter_editor_text() bool {
	if s.state.filter_text.len == 0 { return false }
	s.state.filter_text = ''
	s.schedule_update_entries(false)
	return true
}

pub fn (s &Sidebar) has_filter_query() bool { return s.state.filter_text.len > 0 }

pub fn (mut s Sidebar) start_renaming_entry(index int, target RenameTarget, title string) {
	if s.rename_target_snapshot() == ?RenameTarget(target) {
		s.effects << Effect{ kind: .native_call, text: 'rename-editor.select_all', id: s.state.rename_editor }
		s.focus(.rename)
		return
	}
	if s.rename_target_snapshot() != none { s.finish_entry_rename() }
	s.state.selection = index
	s.state.rename_target = target
	s.state.suppress_next_rename_edit = true
	s.scroll_reveal(index)
	s.state.rename_text = title
	s.effects << Effect{ kind: .native_call, text: 'rename-editor.set_text.select_all', id: s.state.rename_editor }
	s.focus(.rename)
	s.notify()
}

pub enum RenameEditorEvent {
	buffer_edited
	blurred
	other
}

pub fn (mut s Sidebar) handle_rename_editor_event(event RenameEditorEvent) {
	match event {
		.buffer_edited {
			if s.state.suppress_next_rename_edit {
				s.state.suppress_next_rename_edit = false
				return
			}
			if s.world.window.focused != .rename { return }
			target := s.rename_target_snapshot() or { return }
			title := s.state.rename_text.clone()
			if target.kind == .thread_row && title.len == 0 { return }
			if target.kind == .thread_row {
				s.apply_thread_rename(target.id, title)
			} else {
				s.apply_terminal_rename(target.id, title)
			}
		}
		.blurred { s.finish_entry_rename() }
		.other {}
	}
}

pub fn (mut s Sidebar) apply_thread_rename(thread_id u64, title string) {
	mut found := false
	if s.world.multi_workspace_alive {
		for id in s.world.workspace_order.clone() {
			ws := s.workspace_snapshot(id) or { continue }
			panel := ws.panel_snapshot() or { continue }
			for cv in panel.conversations {
				if cv.thread_id == thread_id && cv.has_root_thread {
					s.emit_call(NativeCall{ operation: .rename_thread, workspace: id, panel: panel.id, thread_id: thread_id, text: title.clone() })
					found = true
					break
				}
			}
		}
	}
	if !found {
		for mut m in s.world.threads { if m.thread_id == thread_id { m.title = title.clone() } }
		s.emit_call(NativeCall{ operation: .set_title_override, thread_id: thread_id, text: title })
	}
}

pub fn (mut s Sidebar) apply_terminal_rename(terminal_id u64, title string) {
	mut found := false
	if s.world.multi_workspace_alive {
		for id in s.world.workspace_order.clone() {
			ws := s.workspace_snapshot(id) or { continue }
			panel := ws.panel_snapshot() or { continue }
			reply := s.invoke(NativeCall{ operation: .rename_terminal, workspace: id, panel: panel.id, terminal_id: terminal_id, text: title.clone() }) or { return }
			if reply.bool_value { found = true }
		}
	}
	if !found {
		for mut m in s.world.terminals {
			if m.terminal_id == terminal_id {
				m.custom_title = if title.len == 0 { none } else { ?string(title.clone()) }
			}
		}
		s.emit_call(NativeCall{ operation: .rename_terminal, terminal_id: terminal_id, text: title })
	}
}

pub fn (mut s Sidebar) finish_entry_rename() bool {
	if s.rename_target_snapshot() == none { return false }
	s.state.rename_target = none
	s.focus(.sidebar)
	s.update_entries()
	return true
}

pub fn (mut s Sidebar) editor_move_down() {
	s.select_next()
	if s.selection() != none { s.focus(.sidebar) }
}

pub fn (mut s Sidebar) editor_move_up() {
	s.select_previous()
	if s.selection() != none { s.focus(.sidebar) }
}

pub fn (mut s Sidebar) editor_confirm() {
	if s.selection() == none { s.select_next() }
	if s.selection() != none { s.focus(.sidebar) }
}

pub fn (mut s Sidebar) select_next() {
	count := s.state.contents.entries.len
	if count == 0 { return }
	next := if index := s.selection() {
		if index + 1 < count { index + 1 } else { 0 }
	} else {
		0
	}
	s.state.selection = next
	s.scroll_reveal(next)
	s.notify()
}

pub fn (mut s Sidebar) select_previous() {
	if index := s.selection() {
		if index == 0 {
			s.state.selection = none
			s.focus(.filter)
		} else {
			s.state.selection = index - 1
			s.scroll_reveal(index - 1)
		}
		s.notify()
	} else if s.state.contents.entries.len > 0 {
		s.state.selection = s.state.contents.entries.len - 1
		s.scroll_reveal(s.state.contents.entries.len - 1)
		s.notify()
	}
}

pub fn (mut s Sidebar) select_first() {
	if s.state.contents.entries.len > 0 {
		s.state.selection = 0
		s.scroll_reveal(0)
		s.notify()
	}
}

pub fn (mut s Sidebar) select_last() {
	if s.state.contents.entries.len > 0 {
		index := s.state.contents.entries.len - 1
		s.state.selection = index
		s.scroll_reveal(index)
		s.notify()
	}
}

pub fn (mut s Sidebar) confirm() {
	if s.finish_entry_rename() { return }
	index := s.selection() or { return }
	entry := s.entry_snapshot(index) or { return }
	s.activate_list_row(entry, false, false)
}

pub fn (mut s Sidebar) activate_list_row(entry ListEntry, retain bool, clear_selection bool) {
	if clear_selection { s.state.selection = none }
	match entry.kind {
		.project_header { s.toggle_collapse(entry.header.key) }
		.thread_row {
			if id := entry.thread_row.get().workspace.open_id() {
				s.activate_thread(entry.thread_row.get().metadata, id, retain)
			} else {
				s.open_workspace_and_activate_thread(entry.thread_row.get().metadata, entry.thread_row.get().workspace.folder_paths, entry.thread_row.get().workspace.project_group_key)
			}
		}
		.terminal {
			s.activate_terminal_entry(entry.terminal.metadata, entry.terminal.workspace, retain)
		}
	}
}

pub fn (mut s Sidebar) toggle_collapse(key ProjectGroupKey) {
	collapsed := s.is_group_collapsed(&key)
	s.set_group_expanded(&key, collapsed)
	s.update_entries()
}

pub fn (mut s Sidebar) expand_selected_entry() {
	index := s.selection() or { return }
	entry := s.entry_snapshot(index) or { return }
	if entry.kind != .project_header { return }
	if s.is_group_collapsed(&entry.header.key) {
		s.set_group_expanded(&entry.header.key, true)
		s.update_entries()
	} else if index + 1 < s.state.contents.entries.len {
		s.state.selection = index + 1
		s.scroll_reveal(index + 1)
		s.notify()
	}
}

pub fn (mut s Sidebar) collapse_selected_entry() {
	index := s.selection() or { return }
	entry := s.entry_snapshot(index) or { return }
	if entry.kind == .project_header {
		if !s.is_group_collapsed(&entry.header.key) {
			s.set_group_expanded(&entry.header.key, false)
			s.update_entries()
		}
		return
	}
	for i := index - 1; i >= 0; i-- {
		header := s.entry_snapshot(i) or { continue }
		if header.kind == .project_header {
			s.state.selection = i
			s.set_group_expanded(&header.header.key, false)
			s.update_entries()
			break
		}
	}
}

pub fn (mut s Sidebar) toggle_selected_fold() {
	index := s.selection() or { return }
	if s.entry_snapshot(index) == none { return }
	for i := index; i >= 0; i-- {
		entry := s.entry_snapshot(i) or { continue }
		if entry.kind != .project_header { continue }
		if s.is_group_collapsed(&entry.header.key) {
			s.set_group_expanded(&entry.header.key, true)
		} else {
			s.state.selection = i
			s.set_group_expanded(&entry.header.key, false)
		}
		s.update_entries()
		return
	}
}

pub fn (mut s Sidebar) fold_all() {
	if s.world.multi_workspace_alive {
		for mut group in s.world.groups { group.expanded = false }
	}
	s.update_entries()
}

pub fn (mut s Sidebar) unfold_all() {
	if s.world.multi_workspace_alive {
		for mut group in s.world.groups { group.expanded = true }
	}
	s.update_entries()
}

pub fn (mut s Sidebar) stop_thread(id u64) {
	if !s.world.multi_workspace_alive { return }
	for workspace in s.world.workspace_order.clone() {
		ws := s.workspace_snapshot(workspace) or { continue }
		panel := ws.panel_snapshot() or { continue }
		if reply := s.invoke(NativeCall{ operation: .cancel_thread, workspace: workspace, panel: panel.id, thread_id: id }) {
			if reply.bool_value { return }
		}
	}
}

pub fn (s &Sidebar) neighboring_activatable_entry(current int) ?ActivatableEntry {
	entries := s.state.contents.entries
	if current < 0 || current >= entries.len { return none }
	mut start := 0
	mut end := entries.len
	for i := current - 1; i >= 0; i-- {
		if entries[i].kind == .project_header {
			start = i + 1
			break
		}
	}
	for i in current + 1 .. entries.len {
		if entries[i].kind == .project_header {
			end = i
			break
		}
	}
	for pass in 0 .. 2 {
		lo := if pass == 0 { start } else { 0 }
		hi := if pass == 0 { end } else { entries.len }
		for i in current + 1 .. hi {
			if entry := activatable_entry_from_list_entry(&entries[i]) { return entry }
		}
		for i := current - 1; i >= lo; i-- {
			if entry := activatable_entry_from_list_entry(&entries[i]) { return entry }
		}
	}
	return none
}

pub fn (mut s Sidebar) activate_entry(entry ActivatableEntry) bool {
	if entry.kind == .thread_row {
		id := s.workspace_for_paths(entry.metadata.folder_paths(), none) or { return false }
		s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: entry.metadata.thread_id, session_id: entry.metadata.session_snapshot(), workspace_id: id })
		s.activate_workspace(id)
		s.load_agent_thread_in_workspace(id, entry.metadata, true)
		return true
	}
	s.activate_terminal_entry(entry.terminal_metadata, entry.workspace, false)
	return true
}

pub fn (s &Sidebar) active_workspace() ?u64 {
	if s.world.multi_workspace_alive { return s.world.active_workspace }
	return none
}

pub fn (s &Sidebar) workspace_for_paths(paths []string, remote ?RemoteConnection) ?u64 {
	if !s.world.multi_workspace_alive { return none }
	for id in s.world.workspace_order {
		if ws := s.world.workspace_snapshot(id) {
			if workspace_path_list(&ws) == paths && ws.remote_snapshot() == remote { return id }
		}
	}
	return none
}

pub fn (mut s Sidebar) activate_workspace(id u64) {
	if !s.world.multi_workspace_alive { return }
	s.world.active_workspace = id
	for mut group in s.world.groups { if id in group.workspaces { group.last_active = id } }
	s.emit_call(NativeCall{ operation: .activate_workspace, workspace: id })
}

pub fn (s &Sidebar) is_thread_active_in_workspace(thread_id u64, workspace u64) bool {
	if s.active_workspace() != ?u64(workspace) { return false }
	if active := s.active_entry_snapshot() {
		return active.is_active_thread(thread_id) && active.workspace_id == workspace
	}
	return false
}

pub fn (mut s Sidebar) activate_thread_locally(metadata ThreadMetadata, workspace u64, retain bool) {
	if !s.world.multi_workspace_alive { return }
	if s.is_thread_active_in_workspace(metadata.thread_id, workspace) {
		s.emit_call(NativeCall{ operation: .focus_panel, workspace: workspace + 0 })
		return
	}
	// Eager highlighting and pending activation precede workspace/panel events.
	s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: metadata.thread_id, session_id: metadata.session_snapshot(), workspace_id: workspace + 0 })
	s.record_thread_access(metadata.thread_id)
	s.state.pending_thread_activation = metadata.thread_id
	s.activate_workspace(workspace + 0)
	if retain {
		s.emit_call(NativeCall{ operation: .retain_active_workspace, workspace: workspace + 0 })
	}
	s.load_agent_thread_in_workspace(workspace, metadata, true)
	s.update_entries()
}

pub fn (mut s Sidebar) activate_thread_in_other_window(metadata ThreadMetadata, workspace u64, window u64) {
	reply := s.invoke(NativeCall{ operation: .activate_window, workspace: workspace, window: window }) or { return }
	if !reply.ok { return }
	s.emit_call(NativeCall{ operation: .activate_workspace, workspace: workspace, window: window })
	s.load_agent_thread_in_workspace_at_window(workspace, metadata.clone(), true, window)
	for target in s.world.windows {
		if target.id == window && target.has_sidebar {
			s.emit_call(NativeCall{ operation: .target_sidebar_activation, workspace: workspace, window: window, metadata: metadata, source: 'apply_remote_activation' })
			break
		}
	}
}

pub fn (mut s Sidebar) apply_remote_activation(metadata ThreadMetadata, workspace u64) {
	s.state.pending_thread_activation = metadata.thread_id
	s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: metadata.thread_id, session_id: metadata.session_snapshot(), workspace_id: workspace + 0 })
	s.record_thread_access(metadata.thread_id)
	s.update_entries()
}

pub fn (mut s Sidebar) activate_thread(metadata ThreadMetadata, workspace u64, retain bool) {
	if s.world.multi_workspace_alive && workspace in s.world.workspace_order {
		s.activate_thread_locally(metadata, workspace, retain)
		return
	}
	for window in s.world.windows.clone() {
		if workspace in window.workspaces {
			s.activate_thread_in_other_window(metadata, workspace, window.id)
			return
		}
	}
}

pub fn (s &Sidebar) find_open_workspace_for_thread(metadata &ThreadMetadata) ?WindowWorkspace {
	for window in s.world.windows {
		if id := find_workspace_for_thread(window.workspaces, metadata, &s.world) {
			return WindowWorkspace{window.id, id}
		}
	}
	return none
}

pub struct WindowWorkspace {
pub:
	window    u64
	workspace u64
}

pub fn (mut s Sidebar) activate_terminal_entry(metadata TerminalThreadMetadata, workspace ThreadEntryWorkspace, retain bool) {
	if id := workspace.open_id() {
		s.activate_terminal_in_workspace(id, metadata, retain)
	} else {
		s.open_workspace_and_activate_terminal(metadata, workspace.folder_paths, workspace.project_group_key)
	}
}

pub fn (mut s Sidebar) activate_terminal_in_workspace(workspace u64, metadata TerminalThreadMetadata, retain bool) {
	if !s.world.multi_workspace_alive { return }
	s.record_terminal_access(metadata.terminal_id)
	s.set_active_entry(ActiveEntry{ kind: .terminal, terminal_id: metadata.terminal_id, workspace_id: workspace + 0 })
	s.activate_workspace(workspace + 0)
	if retain {
		s.emit_call(NativeCall{ operation: .retain_active_workspace, workspace: workspace + 0 })
	}
	s.load_agent_terminal_in_workspace(workspace, metadata, true)
	s.update_entries()
}

pub fn (mut s Sidebar) archive_selected_thread() {
	index := s.selection() or { return }
	entry := s.entry_snapshot(index) or { return }
	match entry.kind {
		.thread_row {
			if entry.thread_row.get().status in [.running, .waiting_for_confirmation, .unconfirmed] {
				return
			}
			if entry.thread_row.get().draft != none {
				s.remove_draft(entry.thread_row.get().metadata.thread_id, entry.thread_row.get().workspace)
			} else if sid := entry.thread_row.get().metadata.session_snapshot() {
				s.archive_thread(sid)
			}
		}
		.terminal { s.close_terminal(entry.terminal.metadata, entry.terminal.workspace) }
		.project_header {}
	}
}

pub fn (mut s Sidebar) rename_selected_thread() {
	index := s.selection() or { return }
	entry := s.entry_snapshot(index) or { return }
	rename := rename_target_from_entry(&entry) or { return }
	s.start_renaming_entry(index, rename.target, rename.title)
}

pub fn (mut s Sidebar) record_thread_access(id u64) {
	s.state.thread_last_accessed[id] = s.world.now
}

pub fn (mut s Sidebar) record_terminal_access(id u64) {
	s.state.terminal_last_accessed[id] = s.world.now
}

pub fn (mut s Sidebar) record_thread_interacted(id u64) {
	for mut metadata in s.world.threads {
		if metadata.thread_id == id { metadata.interacted_at = s.world.now }
	}
	s.emit_call(NativeCall{ operation: .update_interacted_at, thread_id: id, persist_id: s.world.now })
}

pub fn (mut s Sidebar) new_thread_in_group() {
	if key := s.selected_group_key() {
		s.set_group_expanded(&key, true)
		s.state.selection = none
		if workspace := s.workspace_for_group(&key) {
			s.create_new_entry(workspace)
		} else {
			s.open_workspace_and_create_entry(key, .last_created_kind)
		}
	} else if workspace := s.active_workspace() {
		s.create_new_entry(workspace)
	}
}

pub fn (mut s Sidebar) new_terminal_thread() {
	s.effects << Effect{ kind: .stop_propagation }
	if key := s.selected_group_key() {
		s.set_group_expanded(&key, true)
		s.state.selection = none
		if workspace := s.workspace_for_group(&key) {
			s.create_new_terminal(workspace)
		} else {
			s.open_workspace_and_create_entry(key, .terminal)
		}
	} else if workspace := s.active_workspace() {
		s.create_new_terminal(workspace)
	}
}

pub fn (mut s Sidebar) create_new_entry(workspace u64) {
	ws := s.workspace_snapshot(workspace) or { return }
	if workspace_path_list(&ws).len == 0 { return }
	if s.should_create_terminal_for_workspace(workspace) {
		s.create_new_terminal(workspace)
	} else {
		s.create_new_thread(workspace)
	}
}

pub fn (s &Sidebar) should_create_terminal_for_workspace(id u64) bool {
	if ws := s.workspace_snapshot(id) {
		if panel := ws.panel_snapshot() { return panel.should_create_terminal }
	}
	return false
}

pub fn (mut s Sidebar) create_new_thread(id u64) {
	ws := s.workspace_snapshot(id) or { return }
	if ws.root_paths.len == 0 || !s.world.multi_workspace_alive { return }
	s.activate_workspace(id)
	panel := ws.panel_snapshot() or { return }
	reply := s.invoke(NativeCall{ operation: .activate_new_thread, workspace: id, panel: panel.id, focus: true, source: 'Sidebar' }) or { return }
	if updated := reply.panel_snapshot() {
		s.world.workspaces[id] = WorkspaceSnapshot{ ...ws, panel: updated }
	}
	s.emit_call(NativeCall{ operation: .focus_panel, workspace: id })
	if draft := reply.optional_thread_id() {
		s.set_active_entry(ActiveEntry{ kind: .thread_row, thread_id: draft, workspace_id: id })
	}
}

pub fn (mut s Sidebar) create_new_terminal(id u64) {
	ws := s.workspace_snapshot(id) or { return }
	if ws.root_paths.len == 0 || !s.world.multi_workspace_alive { return }
	s.activate_workspace(id)
	if panel := ws.panel_snapshot() {
		s.emit_call(NativeCall{ operation: .new_terminal, workspace: id, panel: panel.id, source: 'Sidebar', with_workspace: true })
	}
	s.emit_call(NativeCall{ operation: .focus_panel, workspace: id })
}

pub fn (s &Sidebar) selected_group_key() ?ProjectGroupKey {
	index := s.selection() or { return none }
	if index < 0 || index >= s.state.contents.entries.len { return none }
	for i := index; i >= 0; i-- {
		entry := s.state.contents.entries[i]
		if entry.kind == .project_header { return entry.header.key.clone() }
	}
	return none
}

pub fn (s &Sidebar) workspace_for_group(key &ProjectGroupKey) ?u64 {
	id := s.active_workspace() or { return none }
	if ws := s.workspace_snapshot(id) {
		if ws.group_key == *key { return id }
	}
	return s.workspace_for_paths(key.paths, key.remote_snapshot())
}

pub fn (mut s Sidebar) activate_or_open_workspace_for_group(key ProjectGroupKey) {
	mut workspace := s.last_active_for_group(&key)
	if workspace == none { workspace = s.workspace_for_group(&key) }
	if id := workspace {
		if s.is_active_workspace(id) { return }
		s.activate_workspace(id)
	} else {
		s.open_workspace_for_group(key)
	}
	s.state.selection = none
	s.set_active_entry(none)
}

pub fn (s &Sidebar) active_project_group_key() ?ProjectGroupKey {
	id := s.active_workspace() or { return none }
	for group in s.world.groups { if id in group.workspaces { return group.key.clone() } }
	if ws := s.workspace_snapshot(id) { return ws.group_key.clone() }
	return none
}

pub fn (s &Sidebar) active_project_header_position() ?int {
	key := s.active_project_group_key() or { return none }
	for position, index in s.state.contents.project_header_indices {
		entry := s.entry_snapshot(index) or { continue }
		if entry.kind == .project_header && entry.header.key == key { return position }
	}
	return none
}

pub fn (mut s Sidebar) cycle_project_impl(forward bool) {
	if !s.world.multi_workspace_alive { return }
	count := s.state.contents.project_header_indices.len
	if count == 0 { return }
	position := if old := s.active_project_header_position() {
		if forward { (old + 1) % count } else { (old + count - 1) % count }
	} else {
		0
	}
	entry := s.entry_snapshot(s.state.contents.project_header_indices[position]) or { return }
	if entry.kind != .project_header { return }
	key := entry.header.key
	s.set_group_expanded(&key, true)
	if workspace := s.workspace_for_paths(key.paths, key.remote_snapshot()) {
		s.activate_workspace(workspace + 0)
		s.emit_call(NativeCall{ operation: .retain_active_workspace, workspace: workspace + 0 })
	} else {
		s.open_workspace_for_group(key)
	}
}

pub fn (mut s Sidebar) on_next_project() { s.cycle_project_impl(true) }

pub fn (mut s Sidebar) on_previous_project() { s.cycle_project_impl(false) }

pub fn (mut s Sidebar) cycle_thread_impl(forward bool) {
	mut indices := []int{}
	for i in 0 .. s.state.contents.entries.len {
		entry := &s.state.contents.entries[i]
		if entry.kind != .project_header { indices << i }
	}
	if indices.len == 0 { return }
	mut current := ?int(none)
	if active := s.active_entry_snapshot() {
		for i, index in indices {
			entry := s.entry_snapshot(index) or { continue }
			if active.matches_entry(&entry) {
				current = i
				break
			}
		}
	}
	next := if pos := current {
		if forward { (pos + 1) % indices.len } else { (pos + indices.len - 1) % indices.len }
	} else {
		0
	}
	entry := s.entry_snapshot(indices[next]) or { return }
	s.activate_list_row(entry, true, false)
}

pub fn (mut s Sidebar) on_next_thread() { s.cycle_thread_impl(true) }

pub fn (mut s Sidebar) on_previous_thread() { s.cycle_thread_impl(false) }
