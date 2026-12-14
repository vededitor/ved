// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogview

import modules.project.lsplogstore
import strings
import sync.arc

pub fn open(bridge &arc.Arc[Bridge], store &lsplogstore.Entity, workspace lsplogstore.WeakEntity, server lsplogstore.ServerSelector) {
	bridge.get().api.spawn_open(OpenRequest{ bridge: bridge.clone(), log_store: store.downgrade(), workspace: workspace, server: server })
}

// The asynchronous native scheduler consumes the request and invokes this once.
pub fn (request OpenRequest) run() {
	mut store := request.log_store.upgrade() or { return }
	workspace := request.workspace.upgrade() or {
		store.release()
		return
	}
	project := request.bridge.get().api.project_for_workspace(&workspace)
	info := request.bridge.get().api.project_info(&project)
	weak_project := project.downgrade()
	weak_lsp := info.lsp_store.downgrade()
	servers := request.bridge.get().api.servers(&store)
	mut selected := []lsplogstore.LanguageServerLogKey{}
	mut priority := 2
	for state in servers {
		if !state.key.is_for_project(&weak_project, &weak_lsp) { continue }
		matches := if id := request.server.id {
			state.key.server_id == id
		} else if name := request.server.name {
			if server_name := state.name { server_name == name } else { false }
		} else {
			false
		}
		if !matches { continue }
		p := if (state.key.kind.tag == .local && info.local) || (state.key.kind.tag == .remote && !info.local) {
			0
		} else {
			1
		}
		if p < priority {
			selected = [state.key.clone()]
			priority = p
		}
	}
	request.bridge.get().api.open_tool(ToolRequest{ bridge: request.bridge.clone(), workspace: workspace, project: project, log_store: store, selected_key: selected })
}

pub fn init(headless bool, bridge &arc.Arc[Bridge]) {
	store := bridge.get().api.init_log_store(headless)
	bridge.get().api.observe_workspaces(InitHandler{ bridge: bridge.clone(), log_store: store })
}

pub fn (handler &InitHandler) workspace_created(workspace &lsplogstore.Entity) {
	project := handler.bridge.get().api.project_for_workspace(workspace)
	handler.bridge.get().api.add_project(&handler.log_store, &project)
	handler.bridge.get().api.register_open(workspace, WorkspaceOpenHandler{ bridge: handler.bridge.clone(), log_store: handler.log_store.clone() })
}

pub fn (handler &WorkspaceOpenHandler) invoke(workspace &lsplogstore.Entity) {
	project := handler.bridge.get().api.project_for_workspace(workspace)
	handler.bridge.get().api.open_tool(ToolRequest{ bridge: handler.bridge.clone(), workspace: workspace.clone(), project: project, log_store: handler.log_store.clone() })
}

pub fn new_view(bridge arc.Arc[Bridge], project lsplogstore.Entity, store lsplogstore.Entity, identity lsplogstore.Entity) LspLogView {
	focus := bridge.get().api.new_identity('lsp-log-focus')
	editor, editor_subscriptions := editor_for_logs(&bridge, &identity, ''.to_owned())
	subscriptions := [
		bridge.get().api.observe(identity.downgrade(), &store, .store_changed),
		bridge.get().api.observe(identity.downgrade(), &store, .new_entry),
		bridge.get().api.observe(identity.downgrade(), &focus, .focused),
	]
	mut view := LspLogView{ bridge: bridge, project: project, log_store: store, identity: identity, editor: editor, editor_subscriptions: editor_subscriptions, focus: focus, log_store_subscriptions: subscriptions }
	keys := view.project_server_keys()
	if keys.len > 0 { view.show_logs_for_server(keys[0].clone()) }
	return view
}

pub fn (view &LspLogView) project_server_keys() []lsplogstore.LanguageServerLogKey {
	info := view.bridge.get().api.project_info(&view.project)
	project := view.project.downgrade()
	lsp := info.lsp_store.downgrade()
	servers := view.bridge.get().api.servers(&view.log_store)
	mut keys := []lsplogstore.LanguageServerLogKey{}
	for state in servers {
		if state.key.is_for_project(&project, &lsp) { keys << state.key.clone() }
	}
	return keys
}

pub fn editor_for_logs(bridge &arc.Arc[Bridge], identity &lsplogstore.Entity, content string) (lsplogstore.Entity, []lsplogstore.Entity) {
	editor := initialize_new_editor(bridge, content, true)
	return editor.clone(), [
		bridge.get().api.observe(identity.downgrade(), &editor, .editor_event),
		bridge.get().api.observe(identity.downgrade(), &editor, .search_event),
	]
}

pub fn editor_for_server_info(bridge &arc.Arc[Bridge], identity &lsplogstore.Entity, info ServerInfo) (lsplogstore.Entity, []lsplogstore.Entity) {
	version := info.status.version or { 'Unknown'.to_owned() }
	binary := info.status.binary_debug or { 'Unknown'.to_owned() }
	configuration := info.status.configuration_json or { 'Unknown'.to_owned() }
	// The LanguageServer adapter supplies valid file-URI paths and JSON pretty
	// serialization results (including the source's Failed to serialize messages).
	folders := info.status.workspace_folders.join(', ')
	text := '* Server: ${info.status.name} (id ${info.id})\n\n* Version: ${version}\n\n* Binary: ${binary}\n\n* Registered workspace folders:\n${folders}\n\n* Capabilities: ${info.capabilities_json}\n\n* Configuration: ${configuration}'
	editor := initialize_new_editor(bridge, text, false)
	return editor.clone(), [
		bridge.get().api.observe(identity.downgrade(), &editor, .editor_event),
		bridge.get().api.observe(identity.downgrade(), &editor, .search_event),
	]
}

pub fn initialize_new_editor(bridge &arc.Arc[Bridge], content string, move_to_end bool) lsplogstore.Entity {
	return bridge.get().api.new_editor(EditorConfig{ content: content, move_to_end: move_to_end })
}

pub fn (view &LspLogView) sync_copilot_for_project() {
	server := view.bridge.get().api.copilot_server(&view.project)
	project := view.project.downgrade()
	view.bridge.get().api.sync_copilot(&view.log_store, &project, server)
}

pub fn (view &LspLogView) menu_items() ?[]LogMenuItem {
	view.sync_copilot_for_project()
	info := view.bridge.get().api.project_info(&view.project)
	project := view.project.downgrade()
	lsp := info.lsp_store.downgrade()
	servers := view.bridge.get().api.servers(&view.log_store)
	mut rows := []LogMenuItem{}
	for state in servers {
		if !state.key.is_for_project(&project, &lsp) { continue }
		mut rpc_enabled := false
		if index := view.stream_index(&state.key) {
			rpc_enabled = view.enabled_streams[index].generation == state.generation && lsplogstore.LogKind.rpc in view.enabled_streams[index].kinds
		}
		name := state.name or { 'unknown server'.to_owned() }
		root := if state.key.kind.tag == .supplementary {
			'supplementary'.to_owned()
		} else {
			state.worktree_root or { 'Unknown worktree'.to_owned() }
		}
		rows << LogMenuItem{ key_value: state.key.clone(), server_name: name, worktree_root_name: root, rpc_trace_enabled: rpc_enabled, selected_entry: view.active_entry_kind, trace_level: .off }
	}
	rows.sort(a.key_value.server_id < b.key_value.server_id)
	return rows
}

pub fn (view &LspLogView) stream_index(key &lsplogstore.LanguageServerLogKey) ?int {
	for index in 0 .. view.enabled_streams.len {
		if view.enabled_streams[index].key.same(key) { return index }
	}
	return none
}

pub fn (view &LspLogView) stream_enabled(key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) bool {
	index := view.stream_index(key) or { return false }
	return kind in view.enabled_streams[index].kinds
}

pub fn (mut view LspLogView) prune_enabled_streams() {
	mut i := view.enabled_streams.len
	for i > 0 {
		i--
		current := view.bridge.get().api.server_generation(&view.log_store, &view.enabled_streams[i].key) or {
			view.enabled_streams.delete(i)
			continue
		}
		if current != view.enabled_streams[i].generation { view.enabled_streams.delete(i) }
	}
}

pub fn (mut view LspLogView) set_stream_enabled(key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind, enabled bool) {
	// A view can be released before the observer sees a removed or replaced registration.
	view.prune_enabled_streams()
	if enabled {
		if view.stream_enabled(key, kind) { return }
		generation := view.bridge.get().api.retain_stream(&view.log_store, key, kind) or { return }
		if index := view.stream_index(key) {
			view.enabled_streams[index].kinds << kind
		} else {
			view.enabled_streams << EnabledLogStreams{ key: key.clone(), generation: generation, kinds: [kind] }
		}
	} else {
		index := view.stream_index(key) or { return }
		kind_index := view.enabled_streams[index].kinds.index(kind)
		if kind_index < 0 { return }
		view.enabled_streams[index].kinds.delete(kind_index)
		if view.enabled_streams[index].kinds.len == 0 { view.enabled_streams.delete(index) }
		view.bridge.get().api.release_stream(&view.log_store, key, kind)
	}
}

pub fn (mut view LspLogView) set_visible_log_stream(key &lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) {
	view.set_stream_enabled(key, kind, true)
	if view.stream_enabled(key, kind) { view.disable_visible_log_streams([key.clone()], kind) }
}

pub fn (mut view LspLogView) disable_visible_log_streams(except &[]lsplogstore.LanguageServerLogKey, except_kind lsplogstore.LogKind) {
	mut keys := []lsplogstore.LanguageServerLogKey{}
	mut kinds := []lsplogstore.LogKind{}
	for stream in view.enabled_streams {
		for kind in stream.kinds {
			if kind !in [.logs, .trace] { continue }
			if except.len > 0 && except[0].same(&stream.key) && except_kind == kind { continue }
			keys << stream.key.clone()
			kinds << kind
		}
	}
	for i in 0 .. keys.len {
		key := keys[i].clone()
		view.set_stream_enabled(&key, kinds[i], false)
	}
}

pub fn (mut view LspLogView) store_changed() {
	view.prune_enabled_streams()
	keys := view.project_server_keys()
	mut next := []lsplogstore.LanguageServerLogKey{}
	if view.current_server_key.len > 0 {
		for key in keys {
			if key.same(&view.current_server_key[0]) {
				next = [key.clone()]
				break
			}
		}
	}
	if next.len == 0 && keys.len > 0 { next = [keys[0].clone()] }
	if next.len > 0 {
		key := next[0].clone()
		if view.is_current(&key) {
			if view.active_entry_kind != .server_info && !view.stream_enabled(&key, view.active_entry_kind) {
				// Rebuilding from the store would duplicate logs whose events are still queued.
				view.set_stream_enabled(&key, view.active_entry_kind, true)
			}
		} else {
			view.show_entry(next[0].clone(), view.active_entry_kind)
		}
	}
	view.bridge.get().api.notify(&view.identity)
}

pub fn (view &LspLogView) is_current(key &lsplogstore.LanguageServerLogKey) bool {
	return view.current_server_key.len > 0 && view.current_server_key[0].same(key)
}

pub fn (view &LspLogView) new_entry(event &lsplogstore.EntryEvent) {
	if !view.is_current(&event.key) || event.kind.kind != view.active_entry_kind { return }
	snapshot := view.bridge.get().api.editor_snapshot(&view.editor)
	last_offset := snapshot.text.len
	at_end := snapshot.newest_cursor_start >= last_offset
	view.bridge.get().api.set_editor_read_only(&view.editor, false)
	view.bridge.get().api.insert_editor(&view.editor, last_offset, event.text + '\n')
	if event.text.len > 1024 {
		mut boundary := 1024
		for boundary < event.text.len && event.text[boundary] & 0xc0 == 0x80 { boundary++ }
		view.bridge.get().api.fold_editor(&view.editor, TextRange{ start: last_offset + boundary, end: last_offset + event.text.len + 1 }, false)
	}
	if at_end { view.bridge.get().api.autoscroll_bottom(&view.editor) }
	view.bridge.get().api.set_editor_read_only(&view.editor, true)
}

pub fn (view &LspLogView) focused() { view.bridge.get().api.focus_editor(&view.editor) }

pub fn (view &LspLogView) editor_event(event EditorEvent, search bool) {
	view.bridge.get().api.emit(&view.identity, event, search)
}

pub fn log_contents(lines &[]lsplogstore.LogMessage, level lsplogstore.MessageType) string {
	mut out := strings.new_builder(0)
	for message in lines {
		if message.should_include(level) {
			out.write_string(message.message)
			out.write_u8(`\n`)
		}
	}
	return out.str()
}

pub fn trace_contents(lines &[]lsplogstore.TraceMessage, level lsplogstore.TraceValue) string {
	mut out := strings.new_builder(0)
	for message in lines {
		if message.should_include(level) {
			out.write_string(message.message)
			out.write_u8(`\n`)
		}
	}
	return out.str()
}

pub fn rpc_contents(lines &[]lsplogstore.RpcMessage) string {
	mut out := strings.new_builder(0)
	for message in lines {
		if message.should_include() {
			out.write_string(message.message)
			out.write_u8(`\n`)
		}
	}
	return out.str()
}

pub fn (view &LspLogView) state(key &lsplogstore.LanguageServerLogKey) ?ServerSnapshot {
	states := view.bridge.get().api.servers(&view.log_store)
	for value in states { if value.key.same(key) { return value.clone() } }
	return none
}

pub fn (mut view LspLogView) replace_editor(editor lsplogstore.Entity, subscriptions []lsplogstore.Entity) {
	view.editor_subscriptions = subscriptions
	view.editor = editor
}

pub fn (mut view LspLogView) show_logs_for_server(key lsplogstore.LanguageServerLogKey) {
	level := if state := view.state(&key) { state.log_level } else { lsplogstore.MessageType.log }
	if lines := view.bridge.get().api.logs(&view.log_store, &key) {
		view.current_server_key = [key.clone()]
		view.active_entry_kind = .logs
		editor, subscriptions := editor_for_logs(&view.bridge, &view.identity, log_contents(&lines, level))
		view.replace_editor(editor, subscriptions)
		view.set_visible_log_stream(&key, .logs)
		view.bridge.get().api.notify(&view.identity)
	}
	view.focused()
}

pub fn (view &LspLogView) update_log_level(key lsplogstore.LanguageServerLogKey, level lsplogstore.MessageType) {
	view.bridge.get().api.set_log_level(&view.log_store, &key, level)
	if lines := view.bridge.get().api.logs(&view.log_store, &key) {
		view.bridge.get().api.set_editor_text(&view.editor, log_contents(&lines, level), true)
		view.bridge.get().api.notify(&view.identity)
	}
	view.focused()
}

pub fn (mut view LspLogView) show_trace_for_server(key lsplogstore.LanguageServerLogKey) {
	level := if state := view.state(&key) {
		state.trace_level
	} else {
		lsplogstore.TraceValue.messages
	}
	if lines := view.bridge.get().api.traces(&view.log_store, &key) {
		view.current_server_key = [key.clone()]
		view.active_entry_kind = .trace
		editor, subscriptions := editor_for_logs(&view.bridge, &view.identity, trace_contents(&lines, level))
		view.replace_editor(editor, subscriptions)
		view.set_visible_log_stream(&key, .trace)
		view.bridge.get().api.notify(&view.identity)
	}
	view.focused()
}

pub fn (mut view LspLogView) show_rpc_trace_for_server(key lsplogstore.LanguageServerLogKey) {
	view.toggle_rpc_trace_for_server(key.clone(), true)
	if lines := view.bridge.get().api.rpc(&view.log_store, &key) {
		view.disable_visible_log_streams([]lsplogstore.LanguageServerLogKey{}, .logs)
		view.current_server_key = [key.clone()]
		view.active_entry_kind = .rpc
		editor, subscriptions := editor_for_logs(&view.bridge, &view.identity, rpc_contents(&lines))
		view.bridge.get().api.set_json_language(editor.clone(), view.project.clone())
		view.replace_editor(editor, subscriptions)
		view.bridge.get().api.notify(&view.identity)
	}
	view.focused()
}

pub fn (mut view LspLogView) toggle_rpc_trace_for_server(key lsplogstore.LanguageServerLogKey, enabled bool) {
	view.set_stream_enabled(&key, .rpc, enabled)
	if !enabled && view.is_current(&key) {
		view.show_logs_for_server(key)
		view.bridge.get().api.notify(&view.identity)
	}
}

pub fn (view &LspLogView) update_trace_level(key lsplogstore.LanguageServerLogKey, level lsplogstore.TraceValue) {
	server := view.bridge.get().api.server_for_key(&view.log_store, &key) or { view.bridge.get().api.server_for_id(&view.project, key.server_id) or { return } }
	view.bridge.get().api.set_trace_level(&view.log_store, &key, level)
	view.bridge.get().api.notify_set_trace(&server, level) or {}
}

pub fn new_server_info(server &lsplogstore.Entity, bridge &arc.Arc[Bridge]) ServerInfo {
	snapshot := bridge.get().api.server_details(server)
	return ServerInfo{
		id:                snapshot.id
		capabilities_json: snapshot.capabilities_json.clone()
		status:            ServerStatus{
			name:               snapshot.status.name.clone()
			version:            snapshot.status.version
			readable_version:   snapshot.status.readable_version
			binary_debug:       snapshot.status.binary_debug
			configuration_json: snapshot.status.configuration_json
			workspace_folders:  snapshot.status.workspace_folders.clone()
			process_id:         snapshot.status.process_id
		}
	}
}

pub fn (mut view LspLogView) show_server_info(key lsplogstore.LanguageServerLogKey) {
	info := if server := view.bridge.get().api.server_for_key(&view.log_store, &key) {
		new_server_info(&server, &view.bridge)
	} else if server := view.bridge.get().api.server_for_id(&view.project, key.server_id) {
		new_server_info(&server, &view.bridge)
	} else {
		view.bridge.get().api.cached_server_details(&view.project, key.server_id) or { return }
	}
	view.current_server_key = [key]
	view.active_entry_kind = .server_info
	editor, subscriptions := editor_for_server_info(&view.bridge, &view.identity, info)
	view.replace_editor(editor, subscriptions)
	view.bridge.get().api.notify(&view.identity)
	view.focused()
	view.disable_visible_log_streams([]lsplogstore.LanguageServerLogKey{}, .logs)
}

pub fn (mut view LspLogView) show_entry(key lsplogstore.LanguageServerLogKey, kind lsplogstore.LogKind) {
	match kind {
		.logs { view.show_logs_for_server(key) }
		.trace { view.show_trace_for_server(key) }
		.rpc { view.show_rpc_trace_for_server(key) }
		.server_info { view.show_server_info(key) }
	}
}

@[markused]
pub fn (mut view LspLogView) drop() {
	view.prune_enabled_streams()
	for stream in view.enabled_streams {
		for kind in stream.kinds {
			view.bridge.get().api.release_stream(&view.log_store, &stream.key, kind)
		}
	}
	view.enabled_streams = []EnabledLogStreams{}
	view.current_server_key = []lsplogstore.LanguageServerLogKey{}
	view.log_store_subscriptions = []lsplogstore.Entity{}
	view.editor_subscriptions = []lsplogstore.Entity{}
	view.editor.release()
	view.focus.release()
	view.project.release()
	view.log_store.release()
	view.identity.release()
	view.bridge.drop()
}
