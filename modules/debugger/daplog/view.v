// SPDX-License-Identifier: GPL-3.0-or-later
module daplog

pub fn new_log_view(identity &Entity, project Entity, log_store Entity, store &LogStore, mut host Host) DapLogView {
	mut setup := editor_for_logs('', identity.downgrade(), mut host)
	defer { setup.drop() }
	focus := host.focus_handle()
	subscription := host.subscribe_store(&log_store, LogEntryHandler{ view: identity.downgrade() })
	mut latest := ?SelectedView(none)
	for p in 0 .. store.projects.len {
		if store.projects[p].project.id == project.id() {
			count := store.projects[p].debug_sessions.len
			if count > 0 {
				session := &store.projects[p].debug_sessions[count - 1]
				latest = SelectedView{
					session_id: session.id
					kind:       if session.has_adapter_logs {
						.adapter_logs
					} else {
						.rpc_messages
					}
				}
			}
			break
		}
	}
	mut view := DapLogView{ identity: identity.downgrade(), editor: setup.editor.clone(), editor_subscriptions: setup.subscription_owners(), focus: focus, project: project, log_store: log_store, subscriptions: [subscription] }
	if choice := latest {
		weak := view.project.downgrade()
		id := identifier(choice.session_id, &weak)
		if choice.kind == .adapter_logs {
			view.show_log_messages_for_adapter(&id, store, mut host)
		} else {
			view.show_rpc_trace_for_server(&id, store, mut host)
		}
	}
	return view
}

pub fn editor_for_logs(contents string, identity WeakEntity, mut host Host) EditorSetup {
	editor := host.new_multiline_editor()
	host.set_editor_text(&editor, contents)
	host.move_to_end(&editor)
	host.set_editor_flags(&editor, EditorFlags{})
	return EditorSetup{
		editor:        editor
		subscriptions: [
			host.subscribe_editor(&editor, ForwardHandler{ view: identity.clone(), kind: .editor }),
			host.subscribe_search(&editor, ForwardHandler{ view: identity.clone(), kind: .search }),
		]
	}
}

pub fn (view &DapLogView) menu_items(store &LogStore) []DapMenuItem {
	mut rows := []DapMenuItem{}
	selected := if current := view.current_view { current.kind } else { View.adapter_logs }
	for p in 0 .. store.projects.len {
		if store.projects[p].project.id != view.project.id() { continue }
		for s := store.projects[p].debug_sessions.len - 1; s >= 0; s-- {
			state := &store.projects[p].debug_sessions[s]
			rows << DapMenuItem{ session_id: state.id, session_label: state.session_label.clone(), adapter_name: state.adapter_name.clone(), has_adapter_logs: state.has_adapter_logs, selected_entry: selected }
		}
		break
	}
	return rows
}

pub fn (mut view DapLogView) show_rpc_trace_for_server['a](id &LogStoreEntryIdentifier['a], store &LogStore, mut host Host) {
	if lines := store.rpc_messages_for_session(id) {
		contents := log_contents(lines.values())
		view.current_view = SelectedView{ session_id: id.session_id, kind: .rpc_messages }
		mut setup := editor_for_logs(contents, view.identity.clone(), mut host)
		defer { setup.drop() }
		request := host.begin_language(&view.project, 'JSON')
		mut buffer := host.singleton_buffer(&setup.editor) or { panic('log buffer should be a singleton') }
		host.spawn_language(LanguageTask{ request: request, weak_buffers: [buffer.downgrade()], log_errors: true })
		buffer.release()
		view.editor = setup.editor.clone()
		view.editor_subscriptions = setup.subscription_owners()
		host.notify(&view.identity)
	}
	host.focus_self(&view.identity)
}

pub fn (mut view DapLogView) show_log_messages_for_adapter['a](id &LogStoreEntryIdentifier['a], store &LogStore, mut host Host) {
	if lines := store.log_messages_for_session(id) {
		contents := log_contents(lines.values())
		view.current_view = SelectedView{ session_id: id.session_id, kind: .adapter_logs }
		mut setup := editor_for_logs(contents, view.identity.clone(), mut host)
		defer { setup.drop() }
		mut buffer := host.singleton_buffer(&setup.editor) or { panic('log buffer should be a singleton') }
		buffer.release()
		view.editor = setup.editor.clone()
		view.editor_subscriptions = setup.subscription_owners()
		host.notify(&view.identity)
	}
	host.focus_self(&view.identity)
}

pub fn (mut view DapLogView) show_initialization_sequence_for_server['a](id &LogStoreEntryIdentifier['a], store &LogStore, mut host Host) {
	if lines := store.initialization_sequence_for_session(id) {
		contents := log_contents(lines.values())
		view.current_view = SelectedView{ session_id: id.session_id, kind: .initialization_sequence }
		mut setup := editor_for_logs(contents, view.identity.clone(), mut host)
		defer { setup.drop() }
		request := host.begin_language(&view.project, 'JSON')
		buffer := host.singleton_buffer(&setup.editor) or { panic('log buffer should be a singleton') }
		host.spawn_language(LanguageTask{ request: request, buffers: [buffer] })
		view.editor = setup.editor.clone()
		view.editor_subscriptions = setup.subscription_owners()
		host.notify(&view.identity)
	}
	host.focus_self(&view.identity)
}

pub fn log_contents(lines &[]string) string {
	mut result := ''
	for i in 0 .. lines.len {
		result += lines[i]
		result += '\n'
	}
	return result
}

pub fn (view &DapLogView) render(mut host Host) Node {
	return Node{ kind: .native, native: [host.render_editor(&view.editor)] }
}

pub fn (handler &LogEntryHandler) handle(mut view DapLogView, event &EntryEvent, mut host Host) {
	mut owner := handler.view.upgrade() or { return }
	defer { owner.release() }
	current := view.current_view or { return }
	matches := (current.kind == .adapter_logs && event.kind == .adapter) || (current.kind == .rpc_messages && event.kind == .rpc)
	if !matches || current.session_id != event.id.session_id || view.project.id() != event.id.project.id {
		return
	}
	host.set_read_only(&view.editor, false)
	last := host.editor_length(&view.editor)
	host.edit_same_position(&view.editor, last, trim_entry(&event.entry), '\n')
	host.set_read_only(&view.editor, true)
}

fn whitespace(r rune) bool {
	return (r >= 0x9 && r <= 0xd) || r in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f,
		0x205f, 0x3000] || (r >= 0x2000 && r <= 0x200a)
}

fn trim_entry(text &string) string {
	values := text.runes()
	mut start := 0
	mut end := values.len
	for start < end && whitespace(values[start]) { start++ }
	for end > start && whitespace(values[end - 1]) { end-- }
	return values[start..end].string()
}

pub fn (handler &ForwardHandler) handle(event &Entity, mut host Host) {
	mut owner := handler.view.upgrade() or { return }
	defer { owner.release() }
	host.emit_forward(&handler.view, event.clone(), handler.kind)
}

pub fn (mut task LanguageTask) poll(mut host Host) PollState {
	if task.done { return .ready }
	mut result := host.poll_language(&task.request.native)
	defer { result.drop() }
	if result.state == .pending { return .pending }
	task.request.pending = false
	task.request.drop()
	task.done = true
	mut targets := []Entity{}
	defer { targets = []Entity{} }
	if task.buffers.len > 0 {
		targets << task.buffers.pop()
	} else if task.weak_buffers.len > 0 {
		if buffer := task.weak_buffers[0].upgrade() {
			targets << buffer
		} else {
			if task.log_errors {
				host.log_error('buffer entity was released before language update')
			}
		}
	}
	if targets.len > 0 {
		mut buffer := targets.pop()
		defer { buffer.release() }
		mut languages := []Entity{}
		if result.state == .ready && result.language.len > 0 { languages << result.language.pop() }
		host.set_buffer_language(&buffer, languages) or {
			if task.log_errors {
				host.log_error(err.msg())
			}
		}
	}
	task.weak_buffers = []WeakEntity{}
	return .ready
}

/// Opens the debug adapter protocol logs viewer.
pub fn init(mut host Host) {
	identity := host.allocate_identity('LogStore')
	store := new_log_store(&identity, mut host)
	host.observe_workspaces(WorkspaceHandler{ log_store: host.store_log_store(identity, store) })
}

pub fn (handler &WorkspaceHandler) handle(workspace &Entity, project &Entity, has_window bool, mut store LogStore, mut host Host) {
	if !has_window { return }
	store.add_project(project, mut host)
	host.register_open_logs(workspace, OpenLogsAction{ log_store: handler.log_store.clone() })
}

pub fn (action &OpenLogsAction) handle(workspace &Entity, project Entity, store &LogStore, mut host Host) {
	identity := host.allocate_identity('DapLogView')
	view := new_log_view(&identity, project, action.log_store.clone(), store, mut host)
	item := host.store_log_view(identity, view)
	host.add_active_pane_item(workspace, item, true)
}
