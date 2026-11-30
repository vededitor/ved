// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_deploy_context_menu(mut view TerminalView, position PixelPoint, has_selection bool, mut host Host) ! {
	assistant := assistant_enabled(upgrade_native(&view.workspace), mut host)!
	actions := context_menu_actions(view, has_selection, assistant)
	menu_reply := host.call(HostCall{ kind: .create_context_menu, menu: [MenuSpec{ focus: clone_native(&view.focus_handle), actions: actions }] })!
	if menu_reply.handles.len != 2 {
		return error('context menu adapter must return its entity and focus owner')
	}
	focus(&menu_reply.handles[1], mut host)!
	subscription := reply_handle(host.call(HostCall{ kind: .subscribe_context_menu_dismiss, handles: [clone_native(&menu_reply.handles[0])], view: view.self_handle.clone() })!)!
	view.context_menu = [ContextMenuState{ menu: clone_native(&menu_reply.handles[0]), focus: clone_native(&menu_reply.handles[1]), position: position, subscription: subscription }]
}

fn assistant_enabled(workspaces []NativeHandle, mut host Host) !bool {
	defer { drop_owned(workspaces) }
	if workspaces.len == 0 { return false }
	panel := host.call(HostCall{ kind: .workspace_panel, handles: [clone_native(&workspaces[0])] })!
	if panel.handles.len == 0 { return false }
	state := host.call(HostCall{ kind: .panel_snapshot, handles: panel.handles.clone() })!
	return state.panels.len > 0 && state.panels[0].assistant_enabled
}

pub fn context_menu_actions(view &TerminalView, has_selection bool, assistant bool) []MenuAction {
	mut actions := []MenuAction{}
	workspace_actions := terminal_view_shows_workspace_actions(view)
	standalone := view.mode.kind != .embedded
	if workspace_actions {
		actions << MenuAction{ label: 'New Terminal', action: 'workspace::NewTerminal' }
		actions << MenuAction{ label: 'New Center Terminal', action: 'workspace::NewCenterTerminal' }
		actions << MenuAction{ separator: true }
	}
	actions << MenuAction{ label: 'Copy', action: 'terminal::Copy' }
	if !view.read_only && standalone {
		actions << MenuAction{ label: 'Paste', action: 'terminal::Paste' }
		actions << MenuAction{ label: 'Paste Text', action: 'terminal::PasteText' }
	}
	actions << MenuAction{ label: 'Select All', action: 'editor::SelectAll' }
	if !view.read_only && standalone {
		actions << MenuAction{ label: 'Clear', action: 'terminal::Clear' }
	}
	if assistant && standalone {
		actions << MenuAction{ separator: true }
		if !view.read_only {
			actions << MenuAction{ label: 'Inline Assist', action: 'assistant::InlineAssist' }
		}
		if has_selection && workspace_actions {
			actions << MenuAction{ label: 'Add to Agent Thread', action: 'agent::AddSelectionToThread' }
		}
	}
	if workspace_actions {
		actions << MenuAction{ separator: true }
		actions << MenuAction{ label: 'Close Terminal Tab', action: 'pane::CloseActiveItem', payload: '{"save_intent":null,"close_pinned":true}' }
	}
	return actions
}

pub fn context_menu_dismissed(mut view TerminalView, mut host Host) ! {
	if view.context_menu.len > 0 && host.contains_focus(view.context_menu[0].focus.id, host.focused) {
		focus(&view.focus_handle, mut host)!
	}
	view.context_menu.clear()
	notify(view, mut host)!
}

pub fn right_mouse_down(mut view TerminalView, event MouseEvent, mut host Host) ! {
	reply := host.terminal_call(&view.terminal, TerminalCall{ kind: .mouse_mode, mouse: event, mouse_mode: terminal_view_mouse_input_mode(view) })!
	if reply.handled { return }
	before := host.read_terminal(&view.terminal)!
	had_selection := before.selection != none
	if !had_selection {
		terminal_effect(view, TerminalCall{ kind: .select_word, mouse: event }, mut host)!
	}
	mut has_selection := !had_selection
	if had_selection {
		after := host.read_terminal(&view.terminal)!
		has_selection = after.selection_text.len > 0 && after.selection_text[0].len > 0
	}
	terminal_view_deploy_context_menu(mut view, event.position, has_selection, mut host)!
	notify(view, mut host)!
}
