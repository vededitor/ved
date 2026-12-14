// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation
import json2
import strconv

pub struct SerializedPathList implements IClone {
pub mut:
	paths string
	order string
}

pub struct SerializedActiveThread implements IClone {
pub mut:
	session_id ?string
	thread_id  ?string
	agent_type Agent
	title      ?string
	work_dirs  ?SerializedPathList
}

pub struct SerializedAgentPanel implements IClone {
pub mut:
	selected_agent          ?Agent
	last_created_entry_kind AgentPanelEntryKind
	last_active_thread      ?SerializedActiveThread
	last_active_terminal_id ?string
	new_draft_thread_id     ?string
}

struct IndexedPanelPath implements IClone {
	path     string
	index    u64
	position int
}

// PathList is external to this source. Preserve its sorted paths and display
// order, including the legacy deserializer's invalid-order fallback.
pub fn serialize_panel_paths(paths []string) SerializedPathList {
	mut indexed := []IndexedPanelPath{}
	for index, path in paths {
		indexed << IndexedPanelPath{ path: path.clone(), index: u64(index), position: index }
	}
	indexed.sort_with_compare(fn (a &IndexedPanelPath, b &IndexedPanelPath) int {
		if a.path < b.path { return -1 }
		if a.path > b.path { return 1 }
		return if a.position < b.position {
			-1
		} else if a.position > b.position {
			1
		} else {
			0
		}
	})
	mut sorted := []string{}
	mut order := []string{}
	for entry in indexed {
		sorted << entry.path.clone()
		order << entry.index.str()
	}
	return SerializedPathList{ paths: sorted.join('\n'), order: order.join(',') }
}

pub fn deserialize_panel_paths(serialized &SerializedPathList) []string {
	mut paths := if serialized.paths == '' { []string{} } else { serialized.paths.split('\n') }
	mut order := []u64{}
	for value in serialized.order.split(',') {
		// Rust usize::from_str accepts an optional leading plus and the full
		// unsigned pointer-width range on the source's 64-bit platforms.
		digits := if value.starts_with('+') { value[1..].clone() } else { value.clone() }
		parsed := strconv.parse_uint(digits, 10, 64) or { continue }
		order << parsed
	}
	mut sorted := paths.clone()
	sorted.sort()
	if paths != sorted || order.len != paths.len { return sorted }
	mut indexed := []IndexedPanelPath{}
	for index, path in paths {
		indexed << IndexedPanelPath{ path: path.clone(), index: order[index], position: index }
	}
	indexed.sort_with_compare(fn (a &IndexedPanelPath, b &IndexedPanelPath) int {
		if a.index < b.index { return -1 }
		if a.index > b.index { return 1 }
		return if a.position < b.position {
			-1
		} else if a.position > b.position {
			1
		} else {
			0
		}
	})
	return indexed.map(it.path.clone())
}

fn agent_json(agent &Agent) json2.Any {
	if agent.is_native() { return json2.Any('native_agent') }
	return json2.Any({
		'custom': json2.Any({
			'name': json2.Any(agent.external_id.clone())
		})
	})
}

fn parse_agent_json(value json2.Any) !Agent {
	if value is string {
		if value in ['native_agent', 'NativeAgent', 'TextThread'] { return Agent{} }
		return error('unknown agent variant ${value}')
	}
	if value is map[string]json2.Any {
		if value.len != 1 { return error('expected one agent variant') }
		for key, variant in value {
			if key !in ['custom', 'Custom'] { return error('unknown agent variant ${key}') }
			if variant is map[string]json2.Any {
				if name := variant['name'] {
					if name is string { return Agent{ kind: .external, external_id: name.clone() } }
				}
			}
		}
	}
	return error('invalid serialized agent')
}

fn entry_kind_json(kind AgentPanelEntryKind) string {
	return if kind == .terminal { 'Terminal' } else { 'Thread' }
}

fn parse_entry_kind_json(value json2.Any) !AgentPanelEntryKind {
	if value is string {
		if value == 'Thread' { return .thread }
		if value == 'Terminal' { return .terminal }
	}
	return error('invalid panel entry kind')
}

struct NullablePanelString {
	value ?string
}

fn parse_nullable_panel_string(value json2.Any) !NullablePanelString {
	if value is json2.Null { return NullablePanelString{} }
	if value is string { return NullablePanelString{ value: value.clone() } }
	return error('expected a string or null')
}

fn parse_nullable_panel_thread_id(value json2.Any) !NullablePanelString {
	parsed := parse_nullable_panel_string(value)!
	if id := parsed.value {
		// ThreadId derives serde through uuid::Uuid. Reuse the same UUID
		// parser as TerminalId and retain its canonical hyphenated form.
		uuid := terminal_id_from_key_string(id)!
		return NullablePanelString{ value: string(uuid).clone() }
	}
	return NullablePanelString{}
}

fn panel_json_field(data map[string]json2.Any, key string) json2.Any {
	return data[key] or { json2.Null{} }
}

fn parse_active_thread_json(value json2.Any) !SerializedActiveThread {
	if value !is map[string]json2.Any { return error('expected active thread object') }
	data := value.as_map()
	agent := panel_json_field(data, 'agent_type')
	mut result := SerializedActiveThread{
		agent_type: parse_agent_json(agent)!
		session_id: parse_nullable_panel_string(panel_json_field(data, 'session_id'))!.value
		thread_id:  parse_nullable_panel_thread_id(panel_json_field(data, 'thread_id'))!.value
		title:      parse_nullable_panel_string(panel_json_field(data, 'title'))!.value
	}
	paths := panel_json_field(data, 'work_dirs')
	if paths !is json2.Null {
		if paths !is map[string]json2.Any { return error('expected work_dirs object') }
		p := paths.as_map()
		path_value := p['paths'] or { return error('missing serialized paths') }
		order_value := p['order'] or { return error('missing serialized path order') }
		if path_value !is string || order_value !is string {
			return error('invalid serialized path list')
		}
		result.work_dirs = SerializedPathList{ paths: path_value.str(), order: order_value.str() }
	}
	return result
}

pub fn decode_serialized_agent_panel(text string) !SerializedAgentPanel {
	root := json2.decode[json2.Any](text)!
	if root !is map[string]json2.Any { return error('expected panel object') }
	data := root.as_map()
	mut result := SerializedAgentPanel{
		last_active_terminal_id: parse_nullable_panel_string(panel_json_field(data, 'last_active_terminal_id'))!.value
		new_draft_thread_id:     parse_nullable_panel_thread_id(panel_json_field(data, 'new_draft_thread_id'))!.value
	}
	if kind := data['last_created_entry_kind'] {
		result.last_created_entry_kind = parse_entry_kind_json(kind)!
	}
	agent := panel_json_field(data, 'selected_agent')
	if agent !is json2.Null { result.selected_agent = parse_agent_json(agent)! }
	active := panel_json_field(data, 'last_active_thread')
	if active !is json2.Null { result.last_active_thread = parse_active_thread_json(active)! }
	return result
}

fn active_thread_json(active &SerializedActiveThread) json2.Any {
	mut paths := json2.Any(json2.Null{})
	if dirs := active.work_dirs {
		paths = json2.Any({
			'paths': json2.Any(dirs.paths.clone())
			'order': json2.Any(dirs.order.clone())
		})
	}
	return json2.Any({
		'session_id': optional_json_string(active.session_id)
		'thread_id':  optional_json_string(active.thread_id)
		'agent_type': agent_json(&active.agent_type)
		'title':      optional_json_string(active.title)
		'work_dirs':  paths
	})
}

pub fn encode_serialized_agent_panel(panel &SerializedAgentPanel) string {
	mut selected := json2.Any(json2.Null{})
	if agent := panel.selected_agent { selected = agent_json(&agent) }
	mut active := json2.Any(json2.Null{})
	if value := panel.last_active_thread { active = active_thread_json(&value) }
	result := json2.Any({
		'selected_agent':          selected
		'last_created_entry_kind': json2.Any(entry_kind_json(panel.last_created_entry_kind))
		'last_active_thread':      active
		'last_active_terminal_id': optional_json_string(panel.last_active_terminal_id)
		'new_draft_thread_id':     optional_json_string(panel.new_draft_thread_id)
	})
	return result.json_str()
}

fn read_panel_kvp(key string, scoped bool, mut cx PanelContext) ?string {
	if !cx.root.kvp_available { return none }
	lookup := if scoped { agent_panel_key + '/' + key } else { key.clone() }
	if failure := cx.root.kvp_read_errors[lookup] {
		cx.log_error(failure.clone())
		return none
	}
	if scoped {
		if value := cx.root.scoped_kvp[key] { return value.clone() }
	} else {
		if value := cx.root.kvp[key] { return value.clone() }
	}
	return none
}

// Rust read_global_last_used_agent, agent_panel.rs:269.
pub fn read_global_last_used_agent(mut cx PanelContext) ?Agent {
	global_agent_json := read_panel_kvp(last_used_agent_key, false, mut cx) or { return none }
	root := json2.decode[json2.Any](global_agent_json) or {
		cx.log_error(err.msg())
		return none
	}
	if root !is map[string]json2.Any {
		cx.log_error('expected last-used agent object')
		return none
	}
	value := root.as_map()['agent'] or {
		cx.log_error('missing last-used agent')
		return none
	}
	return parse_agent_json(value) or {
		cx.log_error(err.msg())
		return none
	}
}

// Rust write_global_last_used_agent, agent_panel.rs:279.
pub fn write_global_last_used_agent(agent Agent, mut cx PanelContext) u64 {
	value := json2.Any({
		'agent': agent_json(&agent)
	})
	return queue_panel_write(PanelWriteRequest{ key: last_used_agent_key, value: value.json_str() }, mut cx)
}

// Rust read_global_last_created_entry_kind, agent_panel.rs:287.
pub fn read_global_last_created_entry_kind(mut cx PanelContext) ?AgentPanelEntryKind {
	global_kind_json := read_panel_kvp(last_created_entry_kind_key, false, mut cx) or { return none }
	root := json2.decode[json2.Any](global_kind_json) or {
		cx.log_error(err.msg())
		return none
	}
	if root !is map[string]json2.Any {
		cx.log_error('expected last entry kind object')
		return none
	}
	value := root.as_map()['entry_kind'] or {
		cx.log_error('missing entry_kind')
		return none
	}
	return parse_entry_kind_json(value) or {
		cx.log_error(err.msg())
		return none
	}
}

// Rust write_global_last_created_entry_kind, agent_panel.rs:390.
pub fn write_global_last_created_entry_kind(kind AgentPanelEntryKind, mut cx PanelContext) {
	value := json2.Any({
		'entry_kind': json2.Any(entry_kind_json(kind))
	})
	queue_panel_write(PanelWriteRequest{ key: last_created_entry_kind_key, value: value.json_str() }, mut cx)
}

// Rust read_serialized_panel, agent_panel.rs:398.
pub fn read_serialized_panel(workspace_id i64, mut cx PanelContext) ?SerializedAgentPanel {
	workspace_panel_json := read_panel_kvp(workspace_id.str(), true, mut cx) or { return none }
	return decode_serialized_agent_panel(workspace_panel_json) or {
		cx.log_error(err.msg())
		return none
	}
}

// Rust save_serialized_panel, agent_panel.rs:411. Returns a pending write ID;
// complete_panel_write supplies the external database future's actual result.
pub fn save_serialized_panel(workspace_id i64, panel SerializedAgentPanel, mut cx PanelContext) u64 {
	return queue_panel_write(PanelWriteRequest{ scope: workspace_id, key: workspace_id.str(), value: encode_serialized_agent_panel(&panel) }, mut cx)
}

// Rust read_legacy_serialized_panel, agent_panel.rs:422.
pub fn read_legacy_serialized_panel(mut cx PanelContext) ?SerializedAgentPanel {
	legacy_panel_json := read_panel_kvp(agent_panel_key, false, mut cx) or { return none }
	return decode_serialized_agent_panel(legacy_panel_json) or {
		cx.log_error(err.msg())
		return none
	}
}

fn queue_panel_write(request PanelWriteRequest, mut cx PanelContext) u64 {
	id := cx.allocate_task_id()
	cx.root.write_requests[id] = request.clone()
	cx.effect(conversation.HostEffect{
		kind:    'kvp.write'
		task_id: id
		payload: {
			'scope': if request.scope != none { agent_panel_key } else { '' }
			'key':   request.key.clone()
			'value': request.value.clone()
		}
	})
	return id
}

pub fn (mut cx PanelContext) complete_panel_write(task_id u64, failure ?string) ! {
	request := cx.root.write_requests[task_id] or { return error('unknown panel write') }
	cx.root.write_requests.delete(task_id)
	if message := failure {
		cx.log_error(message.clone())
		return error(message)
	}
	if request.scope != none {
		cx.root.scoped_kvp[request.key] = request.value.clone()
	} else {
		cx.root.kvp[request.key] = request.value.clone()
	}
}

// Rust AgentPanel::serialize, agent_panel.rs:1269.
pub fn (mut panel AgentPanel) serialize(mut cx PanelContext) {
	workspace_id := panel.workspace_id or { return }
	terminal_id := panel.active_terminal_id()
	mut active := ?SerializedActiveThread(none)
	if terminal_id == none {
		is_draft := panel.active_thread_is_draft(&cx)
		thread_id := panel.active_thread_id(&cx)
		mut agent := panel.selected_agent.clone()
		if view := panel.active_conversation_view() { agent = agent_from_id(view.agent.id.clone()) }
		if active_session := panel.active_agent_thread(&cx) {
			mut paths := ?SerializedPathList(none)
			if dirs := active_session.work_dirs() { paths = serialize_panel_paths(dirs) }
			mut session := ?string(none)
			if !is_draft { session = active_session.session_id() }
			active = SerializedActiveThread{ session_id: session, thread_id: thread_id, agent_type: agent.clone(), title: active_session.title(), work_dirs: paths }
		} else if !is_draft {
			if view := panel.active_conversation_view() {
				if session := view.root_session_id {
					mut restored := SerializedActiveThread{ session_id: session.clone(), thread_id: thread_id, agent_type: agent.clone() }
					if cx.threads.metadata_store_available {
						for _, metadata in cx.threads.metadata {
							if sid := metadata.session_id {
								if sid == session {
									restored.title = metadata.title
									restored.work_dirs = serialize_panel_paths(metadata.folder_paths.clone())
									break
								}
							}
						}
					}
					active = restored
				}
			}
		}
	}
	mut draft_id := ?string(none)
	if draft := panel.draft_thread { draft_id = draft.thread_id.clone() }
	serialized := SerializedAgentPanel{ selected_agent: panel.selected_agent.clone(), last_created_entry_kind: panel.last_created_entry_kind, last_active_thread: active, last_active_terminal_id: terminal_id, new_draft_thread_id: draft_id }
	if previous := panel.pending_serialization {
		if previous in cx.root.write_requests {
			cx.root.write_requests.delete(previous)
			cx.effect(conversation.HostEffect{ kind: 'cancel_task', task_id: previous })
		}
	}
	panel.pending_serialization = save_serialized_panel(workspace_id, serialized, mut cx)
}

// Rust AgentPanel::load, agent_panel.rs:1352. The returned task is completed in
// cx.root.loaded_panels after any metadata-store reload futures have completed.
pub fn load_agent_panel(workspace &PanelWorkspace, mut window conversation.Window, mut cx PanelContext) !u64 {
	if !workspace.available { return error('workspace is no longer available') }
	cx.workspaces[workspace.id.clone()] = workspace
	mut serialized := ?SerializedAgentPanel(none)
	if id := workspace.database_id { serialized = read_serialized_panel(id, mut cx) }
	if serialized == none { serialized = read_legacy_serialized_panel(mut cx) }
	global_agent := read_global_last_used_agent(mut cx)
	global_kind := read_global_last_created_entry_kind(mut cx)
	task_id := cx.allocate_task_id()
	cx.root.load_requests[task_id] = PanelLoadRequest{ workspace: workspace.id.clone(), window: window.id.clone(), serialized: serialized, global_agent: global_agent, global_entry_kind: global_kind }
	resume_agent_panel_load(task_id, mut window, mut cx)!
	return task_id
}

fn resume_agent_panel_load(task_id u64, mut window conversation.Window, mut cx PanelContext) ! {
	request := cx.root.load_requests[task_id] or { return error('unknown panel load') }
	workspace := cx.workspaces[request.workspace] or { return error('workspace is no longer available') }
	if !workspace.available { return error('workspace is no longer available') }
	has_project := workspace.root_paths.len > 0
	mut terminal := ?TerminalThreadMetadata(none)
	mut stored_thread := SerializedActiveThread{}
	mut has_stored_thread := false
	mut restore_thread_id := ''
	if serialized := request.serialized {
		if has_project {
			if raw_id := serialized.last_active_terminal_id {
				if parsed_id := terminal_id_from_key_string(raw_id) {
					if cx.terminal_host.metadata_store_available {
						if !cx.root.terminal_metadata_loaded {
							cx.effect(conversation.HostEffect{ kind: 'terminal_metadata.reload', task_id: task_id })
							return
						}
						if failure := cx.root.terminal_metadata_error {
							cx.log_error('failed to access terminal metadata store: ${failure}')
						} else if metadata := cx.root.terminal_metadata[string(parsed_id)] {
							terminal = metadata.clone()
						} else {
							cx.log_error('last active terminal is missing, skipping restoration')
						}
					} else {
						cx.log_error('failed to restore active terminal: metadata store missing')
					}
				} else {
					cx.log_error('failed to parse last active terminal id: ${err}')
				}
			}
			if terminal == none {
				if info := serialized.last_active_thread {
					if cx.threads.metadata_store_available {
						if !cx.root.thread_metadata_loaded {
							cx.effect(conversation.HostEffect{ kind: 'thread_metadata.reload', task_id: task_id })
							return
						}
						if failure := cx.root.thread_metadata_error {
							cx.log_error('failed to access thread metadata store: ${failure}')
						} else {
							mut found := ?ThreadMetadata(none)
							if id := info.thread_id {
								if entry := cx.threads.metadata[id] { found = entry.clone() }
							}
							if found == none {
								if sid := info.session_id {
									for _, entry in cx.threads.metadata {
										if session := entry.session_id {
											if session == sid {
												found = entry.clone()
												break
											}
										}
									}
								}
							}
							if entry := found {
								if !entry.archived {
									stored_thread = info.clone()
									has_stored_thread = true
									restore_thread_id = entry.thread_id.clone()
								}
							}
							if !has_stored_thread {
								cx.log_error('last active thread is archived or missing, skipping restoration')
							}
						}
					} else {
						cx.log_error('failed to restore active thread: metadata store missing')
					}
				}
			}
		}
	}
	mut panel := new_agent_panel(workspace, mut window, mut cx)
	if serialized := request.serialized {
		panel.last_created_entry_kind = serialized.last_created_entry_kind
	} else if kind := request.global_entry_kind {
		panel.last_created_entry_kind = kind
	}
	mut selected := ?Agent(none)
	if has_stored_thread {
		info := stored_thread.clone()
		agent := clamp_panel_agent(info.agent_type.clone(), panel.project.via_collab)
		if info.session_id != none || panel.should_restore_agent(&agent, &cx) { selected = agent }
	}
	if selected == none {
		if serialized := request.serialized {
			if stored := serialized.selected_agent {
				agent := clamp_panel_agent(stored, panel.project.via_collab)
				if panel.should_restore_agent(&agent, &cx) { selected = agent }
			}
		}
	}
	if selected == none {
		if agent := request.global_agent {
			if (!panel.project.via_collab || agent.is_native()) && panel.should_restore_agent(&agent, &cx) {
				selected = agent.clone()
			}
		}
	}
	if agent := selected { panel.selected_agent = agent }
	if metadata := terminal {
		panel.restore_terminal_for_panel_load(metadata, false, .agent_panel, *workspace, mut window, mut cx)
	} else if has_stored_thread {
		info := stored_thread.clone()
		mut paths := ?[]string(none)
		if serialized := info.work_dirs { paths = deserialize_panel_paths(&serialized) }
		panel.load_agent_thread(panel.selected_agent.clone(), restore_thread_id, paths, info.title, false, .agent_panel, mut window, mut cx)
	}
	if serialized := request.serialized {
		if draft_id := serialized.new_draft_thread_id {
			panel.restore_new_draft(draft_id, mut window, mut cx)
		}
	}
	cx.root.loaded_panels[task_id] = panel
	cx.root.load_requests.delete(task_id)
	cx.notify()
}

fn clamp_panel_agent(agent Agent, via_collab bool) Agent {
	if via_collab && !agent.is_native() { return Agent{} }
	return agent
}

pub fn (mut cx PanelContext) complete_panel_metadata_reload(task_id u64, terminal bool, failure ?string, mut window conversation.Window) ! {
	if terminal {
		cx.root.terminal_metadata_loaded = true
		cx.root.terminal_metadata_error = failure
	} else {
		cx.root.thread_metadata_loaded = true
		cx.root.thread_metadata_error = failure
	}
	resume_agent_panel_load(task_id, mut window, mut cx)!
}
