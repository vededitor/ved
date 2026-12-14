// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:6498
pub fn (panel &AgentPanel) render_drag_target(cx &PanelContext) conversation.UiElement {
	mut drag_types := ['DraggedTab', 'DraggedSelection']
	if panel.project.is_local() { drag_types << 'ExternalPaths' }
	return conversation.UiElement{
		kind:    'div'
		style:   {
			'visibility':            'invisible'
			'position':              'absolute'
			'top':                   '0'
			'right':                 '0'
			'bottom':                '0'
			'left':                  '0'
			'background':            cx.ui.theme.drop_target_background.clone()
			'visible_when_dragging': drag_types.join(',')
		}
		actions: [ui_action('drop_dragged_tab', {}), ui_action('drop_dragged_selection', {}),
			ui_action('drop_external_paths', {})]
	}
}

// agent_panel.rs:6539
pub fn (mut panel AgentPanel) handle_external_paths_drop(paths []string, mut window conversation.Window, mut cx PanelContext) {
	if panel.base_view.kind == .terminal {
		// Terminal drops should match normal terminal views by pasting raw OS paths.
		// The agent-thread path below converts paths to project paths, which can add
		// worktrees and is only needed when attaching files to a conversation.
		panel.paste_external_paths_into_active_terminal(paths, mut window, mut cx)
		return
	}
	if panel.base_view.kind != .agent_thread { return }
	id := cx.allocate_task_id()
	cx.ui.drop_requests[id] = UiDropRequest{ conversation: panel.base_view.conversation, window: window.id.clone(), paths: paths.clone() }
	cx.ui_effect(PanelUiEffect{
		kind:    .resolve_external_paths
		task_id: id
		window:  window.id.clone()
		value:   panel.project.id.clone()
		paths:   paths
		payload: {
			'visible': 'false'
			'join':    'all_in_input_order'
		}
	})
}

pub fn (mut cx PanelContext) complete_external_paths_drop(task_id u64, results []UiResolvedDropPath, mut window conversation.Window) ! {
	request := cx.ui.drop_requests[task_id] or { return error('Unknown external path drop') }
	if request.window != window.id { return error('External path drop belongs to another window') }
	if results.len != request.paths.len {
		return error('External path drop requires one completion per requested path')
	}
	for result in results {
		if result.failure == none && (result.project_path == none || result.added_worktree == none) {
			return error('Successful path resolution requires both a worktree and project path')
		}
	}
	cx.ui.drop_requests.delete(task_id)
	mut paths := []string{}
	mut worktrees := []string{}
	for result in results {
		if message := result.failure {
			cx.log_error(message.clone())
			continue
		}
		paths << (result.project_path or { '' }).clone()
		worktrees << (result.added_worktree or { '' }).clone()
	}
	request.conversation.insert_dragged_files(paths, worktrees, mut window, mut cx.conv)
}

// agent_panel.rs:6581
pub fn (mut panel AgentPanel) paste_external_paths_into_active_terminal(paths []string, mut window conversation.Window, mut cx PanelContext) {
	if panel.base_view.kind != .terminal || !panel.project.is_local() { return }
	terminal := panel.terminals[panel.base_view.terminal_id] or { return }
	ui_add_paths_to_terminal(terminal.view, paths, mut window, mut cx)
}

// TerminalView::add_paths_to_terminal lives outside this source module.
fn ui_add_paths_to_terminal(view &TerminalView, paths []string, mut window conversation.Window, mut cx PanelContext) {
	cx.ui_effect(PanelUiEffect{ kind: .add_terminal_paths, window: window.id.clone(), value: view.id.clone(), paths: paths })
}

// agent_panel.rs:6608
pub fn (mut panel AgentPanel) handle_dragged_terminal_tab(tab &UiDraggedTab, mut window conversation.Window, mut cx PanelContext) bool {
	if !panel.supports_terminal(&cx) { return false }
	mut view := tab.terminal or { return false }
	for id, terminal in panel.terminals {
		if terminal.view.id == view.id {
			panel.activate_terminal(id.clone(), true, mut window, mut cx)
			return true
		}
	}
	working_directory := view.terminal.working_directory
	custom_title := view.custom_title
	initial_title := terminal_title_for_view(view)
	cx.ui_effect(PanelUiEffect{
		kind:    .remove_pane_item
		window:  window.id.clone()
		value:   tab.item_id.clone()
		payload: {
			'pane':                tab.pane_id.clone()
			'activate':            'false'
			'close_pane_if_empty': 'true'
		}
	})
	view.show_workspace_actions = false
	cx.ui_effect(PanelUiEffect{
		kind:    .terminal_workspace_actions
		value:   view.id.clone()
		payload: {
			'show': 'false'
		}
	})
	id := new_terminal_id().str()
	panel.set_last_created_entry_kind_from_user_action(.terminal, mut cx)
	panel.insert_terminal(id, view, working_directory, custom_title, initial_title, none, true, true, .agent_panel, mut window, mut cx)
	return true
}

// agent_panel.rs:6673
pub fn (mut panel AgentPanel) handle_drop(paths []string, added_worktrees []string, mut window conversation.Window, mut cx PanelContext) {
	match panel.base_view.kind {
		.agent_thread {
			panel.base_view.conversation.insert_dragged_files(paths, added_worktrees, mut window, mut cx.conv)
		}
		.terminal {
			mut absolute_paths := []string{}
			for path in paths {
				if absolute := panel.project.absolute_paths[path] {
					absolute_paths << absolute.clone()
				}
			}
			if absolute_paths.len == 0 { return }
			if terminal := panel.terminals[panel.base_view.terminal_id] {
				ui_add_paths_to_terminal(terminal.view, absolute_paths, mut window, mut cx)
			}
		}
		.uninitialized {}
	}
}

pub fn (mut panel AgentPanel) handle_dragged_tab_drop(tab &UiDraggedTab, mut window conversation.Window, mut cx PanelContext) {
	if panel.handle_dragged_terminal_tab(tab, mut window, mut cx) { return }
	mut paths := []string{}
	if path := tab.project_path { paths << path.clone() }
	panel.handle_drop(paths, [], mut window, mut cx)
}

pub fn (mut panel AgentPanel) handle_dragged_selection_drop(entry_ids []string, mut window conversation.Window, mut cx PanelContext) {
	mut paths := []string{}
	for id in entry_ids {
		if path := cx.ui.project_paths_for_entry[id] { paths << path.clone() }
	}
	panel.handle_drop(paths, [], mut window, mut cx)
}
