// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogview

import modules.project.lsplogstore
import sync.arc

pub fn new_toolbar() LspLogToolbarItemView { return LspLogToolbarItemView{} }

pub fn (mut toolbar LspLogToolbarItemView) set_active_pane_item(bridge &arc.Arc[Bridge], identity &lsplogstore.Entity, item &[]lsplogstore.Entity, is_log_view bool) ToolbarLocation {
	if item.len > 0 && is_log_view {
		selected := item[0].clone()
		toolbar.log_view = [selected.clone()]
		toolbar.log_view_subscription = [bridge.get().api.observe(identity.downgrade(), &selected, .toolbar_view_changed)]
		return .primary_left
	}
	toolbar.log_view = []lsplogstore.Entity{}
	toolbar.log_view_subscription = []lsplogstore.Entity{}
	return .hidden
}

pub fn (toolbar &LspLogToolbarItemView) toggle_rpc_logging_for_server(mut view LspLogView, identity &lsplogstore.Entity, key lsplogstore.LanguageServerLogKey, enabled bool) {
	if toolbar.log_view.len > 0 && toolbar.log_view[0].same(&view.identity) {
		view.toggle_rpc_trace_for_server(key.clone(), enabled)
		if !enabled && view.is_current(&key) {
			view.show_logs_for_server(key.clone())
			view.bridge.get().api.notify(&view.identity)
		} else if enabled {
			view.show_rpc_trace_for_server(key.clone())
			view.bridge.get().api.notify(&view.identity)
		}
		view.bridge.get().api.focus_handle(&view.focus)
	}
	view.bridge.get().api.notify(identity)
}

fn menu_button(id string, text string) Element {
	return Element{ kind: .button, id: id, text: text, icon: 'ChevronDown', icon_small: true, icon_muted: true }
}

fn action(view &LspLogView, key &lsplogstore.LanguageServerLogKey, kind ActionKind, log_kind lsplogstore.LogKind) UiAction {
	return UiAction{ kind: kind, view: view.identity.clone(), key: [key.clone()], log_kind: log_kind }
}

pub fn (toolbar &LspLogToolbarItemView) render(view &LspLogView, identity &lsplogstore.Entity) Element {
	if toolbar.log_view.len == 0 || !toolbar.log_view[0].same(&view.identity) { return Element{} }
	rows := view.menu_items() or { []LogMenuItem{} }
	mut server_header := 'No server selected'.to_owned()
	mut server_entries := []Element{}
	mut current := []LogMenuItem{}
	for row in rows {
		label := '${row.server_name} (${row.worktree_root_name})'
		if view.is_current(&row.key_value) {
			server_header = label.clone()
			current = [row.clone()]
		}
		server_entries << Element{ kind: .entry, text: label, actions: [action(view, &row.key_value, .select_server, row.selected_entry)] }
	}
	mut selectors := [Element{
		kind:            .popover
		id:              'LspLogView'
		anchor_top_left: true
		children:        [
			menu_button('language_server_menu_header', server_header),
			Element{ kind: .menu, children: server_entries },
		]
	}]
	if current.len > 0 {
		row := current[0].clone()
		label := match row.selected_entry {
			.rpc { rpc_messages }
			.trace { server_trace }
			.logs { server_logs }
			.server_info { server_info }
		}
		checkbox := Element{ kind: .checkbox, id: 'LspLogEnableRpcTrace', selected: row.rpc_trace_enabled, actions: [UiAction{ kind: .toggle_rpc, view: view.identity.clone(), toolbar: [identity.downgrade()], key: [row.key_value.clone()], enabled: !row.rpc_trace_enabled, stop_propagation: true }] }
		entries := [
			Element{ kind: .entry, text: server_logs, actions: [action(view, &row.key_value, .show_kind, .logs)] },
			Element{ kind: .entry, text: server_trace, actions: [action(view, &row.key_value, .show_kind, .trace)] },
			Element{ kind: .entry, text: rpc_messages, full_width: true, justify_between: true, children: [checkbox], actions: [action(view, &row.key_value, .show_kind, .rpc)] },
			Element{ kind: .entry, text: server_info, actions: [action(view, &row.key_value, .show_kind, .server_info)] },
		]
		selectors << Element{
			kind:            .popover
			id:              'LspViewSelector'
			anchor_top_left: true
			children:        [
				menu_button('language_server_menu_header', label),
				Element{ kind: .menu, children: entries },
			]
		}
	}
	mut levels := []Element{}
	if view.current_server_key.len > 0 {
		if state := view.state(&view.current_server_key[0]) {
			if view.active_entry_kind == .trace {
				mut entries := []Element{}
				for i, label in ['Off', 'Messages', 'Verbose'] {
					entries << Element{ kind: .entry, text: label, selected: i == int(state.trace_level), actions: [UiAction{ kind: .trace_level, view: view.identity.clone(), level: i }] }
				}
				levels << Element{
					kind:            .popover
					id:              'lsp-trace-level-menu'
					anchor_top_left: true
					children:        [
						menu_button('language_server_trace_level_selector', 'Trace level'),
						Element{ kind: .menu, children: entries },
					]
				}
			} else if view.active_entry_kind == .logs {
				mut entries := []Element{}
				for i, label in ['Log', 'Info', 'Warning', 'Error'] {
					entries << Element{ kind: .entry, text: label, selected: 3 - i == int(state.log_level), actions: [UiAction{ kind: .log_level, view: view.identity.clone(), level: 3 - i }] }
				}
				levels << Element{
					kind:            .popover
					id:              'lsp-log-level-menu'
					anchor_top_left: true
					children:        [
						menu_button('language_server_log_level_selector', 'Log level'),
						Element{ kind: .menu, children: entries },
					]
				}
			}
		}
	}
	selectors << Element{ children: levels }
	return Element{
		kind:            .horizontal
		full_size:       true
		gap:             1
		justify_between: true
		children:        [
			Element{ kind: .horizontal, gap: 0.5, children: selectors },
			Element{ kind: .button, id: 'clear_log_button', text: 'Clear', actions: [UiAction{ kind: .clear, view: view.identity.clone() }] },
		]
	}
}

// Native event dispatch must resolve the captured entity identity before passing
// its mutable view here; expired weak toolbar listeners are ignored.
pub fn (event &UiAction) apply(mut view LspLogView, toolbar &LspLogToolbarItemView) bool {
	if !event.view.same(&view.identity) { return false }
	match event.kind {
		.select_server {
			if event.key.len == 0 { return false }
			view.current_server_key = [event.key[0].clone()]
			view.active_entry_kind = event.log_kind
			if event.log_kind == .rpc {
				view.toggle_rpc_trace_for_server(event.key[0].clone(), true)
			}
			view.show_entry(event.key[0].clone(), event.log_kind)
			view.bridge.get().api.notify(&view.identity)
		}
		.show_kind {
			if event.key.len == 0 { return false }
			view.show_entry(event.key[0].clone(), event.log_kind)
		}
		.toggle_rpc {
			if event.key.len == 0 || event.toolbar.len == 0 { return false }
			mut owner := event.toolbar[0].upgrade() or { return false }
			toolbar.toggle_rpc_logging_for_server(mut view, &owner, event.key[0].clone(), event.enabled)
			owner.release()
		}
		.trace_level {
			if view.current_server_key.len == 0 { return false }
			level := match event.level {
				0 { lsplogstore.TraceValue.off }
				1 { lsplogstore.TraceValue.messages }
				2 { lsplogstore.TraceValue.verbose }
				else { return false }
			}
			view.update_trace_level(view.current_server_key[0].clone(), level)
		}
		.log_level {
			if view.current_server_key.len == 0 { return false }
			level := match event.level {
				0 { lsplogstore.MessageType.error }
				1 { lsplogstore.MessageType.warning }
				2 { lsplogstore.MessageType.info }
				3 { lsplogstore.MessageType.log }
				else { return false }
			}
			view.update_log_level(view.current_server_key[0].clone(), level)
		}
		.clear {
			view.bridge.get().api.set_editor_read_only(&view.editor, false)
			view.bridge.get().api.set_editor_text(&view.editor, ''.to_owned(), false)
			view.bridge.get().api.set_editor_read_only(&view.editor, true)
		}
	}
	return event.stop_propagation
}
