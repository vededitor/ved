// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// Rust AgentPanel::edit_terminal_title, agent_panel.rs:2639.
pub fn (mut panel AgentPanel) edit_terminal_title(terminal_id string, mut window conversation.Window, mut cx PanelContext) {
	mut terminal := panel.terminals[terminal_id] or { return }
	if editor := terminal.title_editor {
		window.focus(editor.focus_handle.clone(), mut cx.conv)
		return
	}
	title := terminal.editable_title(cx)
	editor_id := cx.allocate_task_id()
	subscription := cx.allocate_task_id()
	editor := &TerminalTitleEditor{
		id:              'terminal-title-${editor_id}'
		focus_handle:    'terminal-title-focus-${editor_id}'
		text:            title.clone()
		selection_start: 0
		selection_end:   title.len
	}
	cx.effect(conversation.HostEffect{
		kind:    'create_single_line_editor'
		payload: {
			'editor':     editor.id.clone()
			'text':       title.clone()
			'select_all': 'true'
		}
	})
	cx.effect(conversation.HostEffect{
		kind:    'subscribe_terminal_title_editor'
		payload: {
			'subscription': subscription.str()
			'editor':       editor.id.clone()
			'terminal_id':  terminal_id.clone()
		}
	})
	window.focus(editor.focus_handle.clone(), mut cx.conv)
	terminal.title_editor = editor
	terminal.title_editor_initial_title = title.clone()
	terminal.title_editor_subscription = subscription
	cx.notify()
}

// Rust AgentPanel::stop_editing_terminal_title, agent_panel.rs:2684.
pub fn (mut panel AgentPanel) stop_editing_terminal_title(terminal_id string, focus_terminal bool, mut window conversation.Window, mut cx PanelContext) {
	mut terminal := panel.terminals[terminal_id] or { return }
	focus_handle := terminal.view.focus_handle.clone()
	if subscription := terminal.title_editor_subscription {
		cx.effect(conversation.HostEffect{
			kind:    'unsubscribe'
			payload: {
				'subscription': subscription.str()
			}
		})
	}
	terminal.title_editor = none
	terminal.title_editor_initial_title = none
	terminal.title_editor_subscription = none
	title_changed := terminal.refresh_title(mut cx)
	if focus_terminal { window.focus(focus_handle, mut cx.conv) }
	if title_changed { cx.emit(AgentPanelEvent{ kind: .entry_changed }) }
	cx.notify()
}

// Rust AgentPanel::handle_terminal_title_editor_event, agent_panel.rs:2709.
pub fn (mut panel AgentPanel) handle_terminal_title_editor_event(terminal_id string, title_editor &TerminalTitleEditor, event TerminalTitleEditorEvent, mut window conversation.Window, mut cx PanelContext) {
	match event {
		.buffer_edited {
			if !window.is_focused(title_editor.focus_handle) { return }
			terminal := panel.terminals[terminal_id] or { return }
			current_editor := terminal.title_editor or { return }
			if current_editor.id != title_editor.id { return }
			if initial := terminal.title_editor_initial_title {
				if initial == title_editor.text { return }
			}
			custom_title := normalize_terminal_custom_title(terminal.terminal_title(cx), title_editor.text)
			defer_terminal_custom_title(terminal_id.clone(), terminal.view, custom_title, mut cx)
		}
		.blurred {
			terminal := panel.terminals[terminal_id] or { return }
			if editor := terminal.title_editor {
				if editor.id == title_editor.id {
					panel.stop_editing_terminal_title(terminal_id.clone(), false, mut window, mut cx)
				}
			}
		}
		.other {}
	}
}

// Rust AgentPanel::rename_terminal, agent_panel.rs:3479.
pub fn (mut panel AgentPanel) rename_terminal(terminal_id string, title string, mut cx PanelContext) bool {
	terminal := panel.terminals[terminal_id] or { return false }
	custom_title := normalize_terminal_custom_title(terminal.terminal_title(cx), title)
	defer_terminal_custom_title(terminal_id.clone(), terminal.view, custom_title, mut cx)
	return true
}

fn defer_terminal_custom_title(terminal_id string, terminal_view &TerminalView, custom_title ?string, mut cx PanelContext) u64 {
	task_id := cx.allocate_task_id()
	cx.terminal_host.deferred_titles[task_id] = DeferredTerminalTitle{
		task_id:      task_id
		terminal_id:  terminal_id.clone()
		view_id:      terminal_view.id.clone()
		view:         terminal_view
		custom_title: custom_title
	}
	cx.effect(conversation.HostEffect{
		kind:    'defer_terminal_title'
		payload: {
			'task_id': task_id.str()
		}
	})
	return task_id
}

// Completes both source cx.defer callbacks. Capturing the view by reference
// keeps its entity identity, even if the panel entry is closed before this turn.
pub fn complete_terminal_title(task_id u64, mut cx PanelContext) {
	request := cx.terminal_host.deferred_titles[task_id] or { return }
	cx.terminal_host.deferred_titles.delete(task_id)
	mut view := request.view
	mut payload := {
		'view': view.id.clone()
	}
	if title := request.custom_title {
		view.custom_title = title.clone()
		payload['title'] = title.clone()
		payload['has_title'] = 'true'
	} else {
		view.custom_title = none
		payload['has_title'] = 'false'
	}
	cx.effect(conversation.HostEffect{ kind: 'terminal_set_custom_title', payload: payload })
}
