// SPDX-License-Identifier: GPL-3.0-or-later
module daplog

pub fn new_toolbar(identity &Entity) DapLogToolbarItemView {
	return DapLogToolbarItemView{ identity: identity.downgrade() }
}

fn view_label(view View) string {
	return match view {
		.adapter_logs { adapter_logs }
		.rpc_messages { rpc_messages }
		.initialization_sequence { initialization_sequence }
	}
}

pub fn (toolbar &DapLogToolbarItemView) render(view &DapLogView, store &LogStore, mut host Host) Node {
	if toolbar.log_view.len == 0 { return Node{} }
	rows := view.menu_items(store)
	mut label := 'No adapter selected'
	if current := view.current_view {
		for i in 0 .. rows.len {
			if rows[i].session_id == current.session_id {
				label = '${rows[i].adapter_name} - ${rows[i].session_label} - ${view_label(rows[i].selected_entry)}'
				break
			}
		}
	}
	return Node{
		kind:       .h_flex
		properties: {
			'size': 'full'
		}
		children:   [
			Node{
				kind:       .popover
				id:         'DapLogView'
				properties: {
					'anchor': 'top_left'
				}
				children:   [Node{ kind: .button, id: 'debug_client_menu_header', text: label }]
				menus:      [MenuFactory{ log_view: toolbar.log_view[0].clone(), rows: rows, project: view.project.downgrade() }]
			},
			Node{
				kind:       .div
				properties: {
					'margin_left': '2'
				}
				children:   [Node{ kind: .button, id: 'clear_log_button', text: 'Clear', clears: [ClearAction{ toolbar: toolbar.identity.clone() }] }]
			},
		]
	}
}

pub fn (factory &MenuFactory) build() []Node {
	mut rows := []Node{}
	for i in 0 .. factory.rows.len {
		row := &factory.rows[i]
		rows << Node{
			kind:       .div
			properties: {
				'width':        'full'
				'padding_left': '2'
			}
			children:   [Node{
				kind:       .label
				text:       '${row.adapter_name} - ${row.session_label}'
				properties: {
					'color': 'muted'
				}
			}]
		}
		if row.has_adapter_logs {
			rows << selection_row(row.session_id, .adapter_logs, &factory.log_view, &factory.project)
		}
		rows << selection_row(row.session_id, .rpc_messages, &factory.log_view, &factory.project)
		rows << selection_row(row.session_id, .initialization_sequence, &factory.log_view, &factory.project)
	}
	return rows
}

fn selection_row(session_id u64, kind View, view &Entity, project &WeakEntity) Node {
	return Node{
		kind:       .div
		properties: {
			'width':        'full'
			'padding_left': '4'
		}
		children:   [Node{ kind: .label, text: view_label(kind) }]
		selections: [SelectAction{ view: view.downgrade(), id: OwnedIdentifier{ session_id: session_id, project: project.clone() }, kind: kind }]
	}
}

pub fn (action &SelectAction) handle(mut view DapLogView, store &LogStore, mut host Host) {
	mut owner := action.view.upgrade() or { return }
	defer { owner.release() }
	id := action.id.borrowed()
	match action.kind {
		.adapter_logs { view.show_log_messages_for_adapter(&id, store, mut host) }
		.rpc_messages { view.show_rpc_trace_for_server(&id, store, mut host) }
		.initialization_sequence {
			view.show_initialization_sequence_for_server(&id, store, mut host)
		}
	}
}

pub fn (action &ClearAction) handle(toolbar &DapLogToolbarItemView, view &DapLogView, mut host Host) {
	mut owner := action.toolbar.upgrade() or { return }
	defer { owner.release() }
	if toolbar.log_view.len == 0 { return }
	host.set_read_only(&view.editor, false)
	host.clear_editor(&view.editor)
	host.set_read_only(&view.editor, true)
}

pub fn (mut toolbar DapLogToolbarItemView) set_active_pane_item(active &[]Entity, mut host Host) Location {
	if active.len > 0 {
		toolbar.log_view = [active[0].clone()]
		return .primary_left
	}
	toolbar.log_view = []Entity{}
	host.notify(&toolbar.identity)
	return .hidden
}
