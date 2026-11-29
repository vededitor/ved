// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

import sync.arc

// These are GPUI/UI widget construction records, not rendered native widgets.
// A host renders the tree and dispatches event binding IDs into dispatch_binding.
pub struct Node implements IClone {
pub mut:
	kind                string
	id                  string
	text                string
	properties          map[string]string
	highlight_positions []int
	worktrees           []WorktreeInfo
	events              map[string]u64
	children            []Node
	native_call         ?NativeCall
}

pub struct OptionalNode implements IClone {
pub:
	value ?Node
}

pub struct RenderFrame implements Owned {
pub:
	id   u64
	root Node
}

pub enum ActionKind {
	select_next
	select_previous
	editor_move_down
	editor_move_up
	select_first
	select_last
	confirm
	expand
	collapse
	toggle_fold
	fold_all
	unfold_all
	cancel
	archive_selected
	rename_selected
	new_thread_in_group
	new_terminal
	toggle_archive
	focus_filter
	toggle_switcher
	next_project
	previous_project
	next_thread
	previous_thread
	recent_projects
	finish_rename
	editor_confirm
	clear_filter
	hover
	activate_row
	rename
	stop_thread
	archive_thread
	remove_draft
	close_terminal
	header_click
	header_context
	stop_propagation
	new_entry_in_group
	new_entry_in_workspace
	open_new_menu
	open_header_menu
	notify
	open_worktree_submenu
	create_worktree
	focus_group
	open_project_new_window
	activate_menu_workspace
	close_menu_workspace
	switch_worktree
	move_project_up
	move_project_down
	remove_project
	regenerate_title
	open_markdown
	close_sidebar
	open_project
	clone_repo
	acp_dismiss
	acp_import
	channel_dismiss
	channel_import
}

pub struct ActionBinding implements IClone {
pub:
	id                  u64
	owner               u64
	generation          u64
	view                ?arc.Weak[SidebarLifetime]
	kind                ActionKind
	index               int
	workspace           u64
	menu                u64
	key                 ProjectGroupKey
	row                 ListEntry
	text                string
	thread_id           u64
	session_id          ?string
	terminal_id         u64
	workspace_ids       []u64
	active_workspace    ?u64
	has_threads         bool
	is_active           bool
	can_open_markdown   bool
	independent_sidebar bool
	is_zed_thread       bool
	show_multi_projects bool
	held_entities       []u64
}

pub struct InputEvent {
pub:
	secondary   bool
	hovered     bool
	select_last bool
}

fn node(kind string, id string) Node { return Node{ kind: kind, id: id } }

fn label(text string, color string) Node {
	return Node{
		kind:       'Label'
		text:       text
		properties: {
			'color': color
		}
	}
}

fn icon(name string, size string, color string) Node {
	return Node{
		kind:       'Icon'
		text:       name
		properties: {
			'size':  size
			'color': color
		}
	}
}

fn button(id string, name string, tooltip string, binding u64) Node {
	return Node{
		kind:       'IconButton'
		id:         id
		text:       name
		properties: {
			'icon_size': 'Small'
			'tooltip':   tooltip
		}
		events:     {
			'click': binding
		}
	}
}

fn (mut s Sidebar) bind(input ActionBinding) u64 {
	id := s.allocate_id()
	captured := input.clone()
	mut held := input.held_entities.clone()
	if input.workspace != 0 && input.workspace !in held { held << input.workspace }
	if input.row.kind == .thread_row {
		if ws := input.row.thread_row.get().workspace.open_id() {
			if ws !in held { held << ws }
		}
	}
	if input.row.kind == .terminal {
		if ws := input.row.terminal.workspace.open_id() {
			if ws !in held { held << ws }
		}
	}
	for ws in input.workspace_ids { if ws !in held { held << ws } }
	if ws := input.active_id() {
		if ws !in held { held << ws }
	}
	for entity in held { s.retain_entity(entity) }
	independent := input.kind in [.create_worktree, .open_project_new_window, .activate_menu_workspace,
		.close_menu_workspace, .switch_worktree, .move_project_up, .move_project_down, .remove_project,
		.open_markdown, .open_worktree_submenu]
	s.bindings[id] = ActionBinding{ ...captured, id: id, owner: s.owner, generation: s.generation, view: s.downgrade(), held_entities: held, independent_sidebar: independent }
	return id
}

pub fn (mut s Sidebar) release_binding(id u64) {
	binding := s.bindings[id] or { return }
	for entity in binding.held_entities { s.release_entity(entity) }
	s.bindings.delete(id)
	s.binding_references.delete(id)
}

pub fn (mut s Sidebar) release_frame(id u64) {
	bindings := s.frames[id] or { return }
	for binding in bindings {
		n := s.binding_references[binding] or { 0 }
		if n > 1 { s.binding_references[binding] = n - 1 } else { s.release_binding(binding) }
	}
	s.frames.delete(id)
	s.external_frames.delete(id)
	s.frame_leases[id].drop()
	s.frame_leases.delete(id)
	s.effects << Effect{ kind: .release_frame, id: id }
}

fn collect_bindings(node &Node, mut ids []u64) {
	for _, id in node.events { if id !in ids { ids << id } }
	for child in node.children { collect_bindings(&child, mut ids) }
}

pub fn (mut s Sidebar) frame(root Node) RenderFrame {
	id := s.allocate_id()
	mut ids := []u64{}
	collect_bindings(&root, mut ids)
	for binding in ids {
		s.binding_references[binding] = (s.binding_references[binding] or { 0 }) + 1
	}
	s.frames[id] = ids
	s.frame_leases[id] = NativeLease{ callback: s.adapters.lifecycle, kind: .release_frame, id: id }
	return RenderFrame{id, root}
}

// Native popup menus are retained by their window independently of the view.
// A right-click host passes the ContextMenu subtree here when deploying it.
pub fn (mut s Sidebar) retain_native_menu(root Node) RenderFrame {
	frame := s.frame(root)
	s.external_frames[frame.id] = true
	return frame
}

fn (mut s Sidebar) release_bindings_created_after(before []u64) {
	for id in s.bindings.keys() { if id !in before { s.release_binding(id) } }
}

pub fn (mut s Sidebar) dispatch_binding(id u64, event InputEvent) {
	binding := s.binding_snapshot(id) or { return }
	if binding.owner != s.owner { return }
	if !binding.independent_sidebar && (!binding.view_is_alive() || binding.generation != s.generation) { return }
	match binding.kind {
		.select_next { s.select_next() }
		.select_previous { s.select_previous() }
		.editor_move_down { s.editor_move_down() }
		.editor_move_up { s.editor_move_up() }
		.select_first { s.select_first() }
		.select_last { s.select_last() }
		.confirm { s.confirm() }
		.expand { s.expand_selected_entry() }
		.collapse { s.collapse_selected_entry() }
		.toggle_fold { s.toggle_selected_fold() }
		.fold_all { s.fold_all() }
		.unfold_all { s.unfold_all() }
		.cancel { s.cancel() }
		.archive_selected { s.archive_selected_thread() }
		.rename_selected { s.rename_selected_thread() }
		.new_thread_in_group { s.new_thread_in_group() }
		.new_terminal { s.new_terminal_thread() }
		.toggle_archive { s.toggle_archive() }
		.focus_filter { s.focus_sidebar_filter() }
		.toggle_switcher { s.toggle_thread_switcher_impl(event.select_last) }
		.next_project { s.on_next_project() }
		.previous_project { s.on_previous_project() }
		.next_thread { s.on_next_thread() }
		.previous_thread { s.on_previous_thread() }
		.recent_projects {
			s.effects << Effect{ kind: .native_call, id: s.state.recent_projects_popover_handle, text: 'PopoverMenuHandle.toggle' }
		}
		.finish_rename { s.finish_entry_rename() }
		.editor_confirm { s.editor_confirm() }
		.clear_filter {
			s.reset_filter_editor_text()
			s.update_entries()
		}
		.hover {
			if event.hovered {
				s.state.hovered_thread_index = binding.index
			} else if s.state.hovered_thread_index == ?int(binding.index) {
				s.state.hovered_thread_index = none
			}
			s.notify()
		}
		.activate_row { s.activate_list_row(binding.row, false, true) }
		.rename {
			if rename := rename_target_from_entry(&binding.row) {
				s.start_renaming_entry(binding.index, rename.target, binding.text)
			}
		}
		.stop_thread { s.stop_thread(binding.thread_id) }
		.archive_thread {
			if sid := binding.session_snapshot() { s.archive_thread(sid) }
		}
		.remove_draft { s.remove_draft(binding.thread_id, binding.row.thread_row.get().workspace) }
		.close_terminal {
			s.close_terminal(binding.row.terminal.metadata, binding.row.terminal.workspace)
		}
		.header_click {
			if event.secondary {
				s.activate_or_open_workspace_for_group(binding.key)
			} else if !s.has_filter_query() {
				s.toggle_collapse(binding.key)
			}
		}
		.header_context {
			s.effects << Effect{ kind: .stop_propagation }
			s.effects << Effect{ kind: .native_call, id: binding.menu, text: 'PopoverMenuHandle.toggle' }
		}
		.stop_propagation { s.effects << Effect{ kind: .stop_propagation } }
		.new_entry_in_group {
			s.set_group_expanded(&binding.key, true)
			s.state.selection = none
			if ws := s.workspace_for_group(&binding.key) {
				s.create_new_entry(ws)
			} else {
				s.open_workspace_and_create_entry(binding.key, .last_created_kind)
			}
		}
		.new_entry_in_workspace {
			s.set_group_expanded(&binding.key, true)
			s.state.selection = none
			s.create_new_entry(binding.workspace)
		}
		.open_new_menu, .open_header_menu, .open_worktree_submenu { s.notify() }
		.notify { s.notify() }
		.create_worktree { s.create_worktree_in_workspace(binding.workspace, binding.text) }
		.focus_group {
			if !binding.is_active { s.activate_or_open_workspace_for_group(binding.key) }
		}
		.open_project_new_window {
			if s.world.multi_workspace_alive {
				id2 := s.begin_task(Continuation{ kind: .native_detached })
				s.request(id2, NativeCall{ operation: .open_project_new_window, key: binding.key })
			}
		}
		.activate_menu_workspace {
			s.activate_workspace(binding.workspace)
			s.defer_menu_dismissal(binding.menu)
		}
		.close_menu_workspace {
			s.effects << Effect{ kind: .stop_propagation }
			s.effects << Effect{ kind: .prevent_default }
			if s.world.multi_workspace_alive {
				id2 := s.begin_task(Continuation{ kind: .native_detached, held_entities: [binding.workspace] })
				s.request(id2, NativeCall{ operation: .remove_workspaces, ids: [binding.workspace], removal_intent: 'CloseProject' })
			}
			s.emit_call(NativeCall{ operation: .dismiss_menu, entity: binding.menu })
		}
		.switch_worktree {
			s.begin_task(Continuation{ kind: .defer_picker, workspace: binding.menu, key: binding.key })
		}
		.move_project_up, .move_project_down {
			if s.world.multi_workspace_alive {
				s.emit_call(NativeCall{
					operation: if binding.kind == .move_project_up {
						.move_project_up
					} else {
						.move_project_down
					}
					key:       binding.key
				})
			}
			s.defer_menu_dismissal(binding.menu)
		}
		.remove_project {
			if s.world.multi_workspace_alive {
				id2 := s.begin_task(Continuation{ kind: .native_detached, key: binding.key })
				s.request(id2, NativeCall{ operation: .remove_project_group, key: binding.key })
			}
			s.defer_menu_dismissal(binding.menu)
		}
		.regenerate_title {
			if sid := binding.session_snapshot() {
				s.regenerate_thread_title(sid, binding.thread_id, binding.row.thread_row.get().metadata.folder_paths(), binding.row.thread_row.get().workspace.open)
			}
		}
		.open_markdown {
			if ws_id := binding.row.thread_row.get().workspace.open_id() {
				if ws := s.workspace_snapshot(ws_id + 0) {
					if panel := ws.panel_snapshot() {
						reply := s.invoke(NativeCall{ operation: .open_thread_as_markdown, workspace: ws_id, panel: panel.id, thread_id: binding.thread_id }) or { return }
						if reply.bool_value { return }
					}
				}
			}
			if binding.is_zed_thread {
				if ws := binding.active_id() {
					if sid := binding.session_snapshot() {
						s.open_closed_native_thread_as_markdown(sid, binding.row.thread_row.get().metadata.display_title(), ws)
					}
				}
			}
		}
		.close_sidebar {
			if s.world.multi_workspace_alive {
				s.emit_call(NativeCall{ operation: .close_sidebar })
			}
		}
		.open_project {
			s.effects << Effect{ kind: .telemetry, text: 'Sidebar Add Project Clicked', call: NativeCall{ text: s.side().str() } }
			s.emit_call(NativeCall{ operation: .dispatch_open, source: 'create_new_window=false' })
		}
		.clone_repo { s.emit_call(NativeCall{ operation: .dispatch_clone }) }
		.acp_dismiss {
			s.world.settings = NativeSettings{ ...s.world.settings, acp_onboarding_dismissed: true }
			s.emit_call(NativeCall{ operation: .dismiss_acp_onboarding })
		}
		.acp_import {
			s.show_archive()
			s.show_thread_import_modal('external_agent_onboarding')
		}
		.channel_dismiss {
			s.world.settings = NativeSettings{ ...s.world.settings, cross_channel_onboarding_dismissed: true }
			s.emit_call(NativeCall{ operation: .dismiss_channel_onboarding })
		}
		.channel_import {
			s.effects << Effect{ kind: .telemetry, text: 'Agent Threads Import Clicked', call: NativeCall{ source: 'cross_channel_onboarding', text: s.side().str() } }
			s.world.settings = NativeSettings{ ...s.world.settings, cross_channel_onboarding_dismissed: true }
			s.emit_call(NativeCall{ operation: .dismiss_channel_onboarding })
			if ws := s.active_workspace() {
				s.emit_call(NativeCall{ operation: .import_channels, workspace: ws })
			}
		}
	}
}
