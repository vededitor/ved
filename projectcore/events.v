// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

pub enum BufferEventKind {
	edited
	reloaded
	reload_needed
	operation
	other
}

pub struct BufferEvent implements Owned, IClone {
pub:
	kind      BufferEventKind
	local     bool
	source    string
	operation Operation
}

pub enum BufferStoreEventKind {
	buffer_added
	buffer_dropped
	other
}

pub struct BufferStoreEvent implements Owned, IClone {
pub:
	kind      BufferStoreEventKind
	buffer    Buffer
	buffer_id u64
}

pub enum WorktreeStoreEventKind {
	added
	removed
	released
	order_changed
	update_sent
	updated_entries
	deleted_entry
	updated_git_repositories
	updated_root_repo_common_dir
}

pub struct WorktreeStoreEvent implements Owned, IClone {
pub:
	kind        WorktreeStoreEventKind
	tree        Worktree
	worktree_id u64
	entry_id    u64
	changes     string
}

pub enum SettingsEventKind {
	local_settings
	local_tasks
	local_debug_scenarios
	global_tasks
	global_debug_scenarios
}

pub struct SettingsEvent implements Owned, IClone {
pub:
	kind           SettingsEventKind
	success        bool
	matching_error bool
	path           string
	message        string
}

pub enum LspEventKind {
	diagnostics_updated
	language_server_added
	supplementary_language_server_added
	language_server_removed
	supplementary_language_server_removed
	language_server_log
	language_detected
	refresh_inlay_hints
	refresh_semantic_tokens
	refresh_code_lens
	refresh_document_colors
	refresh_document_links
	refresh_document_highlights
	refresh_folding_ranges
	refresh_document_symbols
	language_server_prompt
	language_server_show_document
	disk_based_diagnostics_started
	disk_based_diagnostics_finished
	language_server_update
	notification
	snippet_edit
	workspace_edit_applied
}

pub enum ServerUpdateKind {
	metadata_updated
	registered_for_buffer
	other
}

pub struct LspEvent implements Owned, IClone {
pub:
	kind                   LspEventKind
	event                  Event
	language_present       bool
	update_kind            ServerUpdateKind
	server_id              u64
	buffer_id              u64
	name                   Text
	binary_path            Text
	arguments              []string
	configuration          Text
	workspace_folders      []string
	capabilities           []ServerCapabilities
	most_recent_replica_id u16
}

pub fn (mut project Project) on_buffer_store_event(event &BufferStoreEvent) ! {
	match event.kind {
		.buffer_added { project.register_buffer(&event.buffer)! }
		.buffer_dropped {
			if project.is_via_remote_server() {
				project.call(.remote, .close_buffer, NativeRequest{ id: 0, id2: event.buffer_id }) or { project.log(err.msg()) }
			}
		}
		.other {}
	}
}

pub fn (project &Project) on_image_store_event(image Native) ! {
	project.call(.image, .subscribe_image_events, NativeRequest{ handles: [image] })!
}

pub fn (mut project Project) on_dap_store_event(notification Text) {
	if notification.present {
		project.emit(Event{ kind: .toast, text: 'dap', text2: notification.value.clone() })
	}
}

pub fn (mut project Project) on_lsp_store_event(event &LspEvent) ! {
	match event.kind {
		.language_detected {
			if !event.language_present {
				project.emit(Event{ kind: .language_not_found, id: event.buffer_id })
			}
			return
		}
		.language_server_removed {
			remote := project.remote_id()
			if project.is_local() && remote.present {
				project.call(.client, .update_language_server, NativeRequest{ id: remote.value, id2: event.server_id, payload: 'removed' }) or { project.log(err.msg()) }
			}
			project.emit(Event{ ...event.event, kind: .language_server_removed, id: event.server_id })
			return
		}
		.language_server_update {
			if project.is_local() && event.update_kind != .metadata_updated {
				project.enqueue_buffer_ordered_message(BufferOrderedMessage{ kind: .language_server_update, language_server_id: event.server_id, name: event.name.clone(), message: event.event.data.clone() }) or {}
			}
			if event.update_kind == .metadata_updated {
				if event.capabilities.len > 0 {
					project.call(.lsp, .insert_synced_server_capabilities, NativeRequest{ id: event.server_id, capabilities: event.capabilities.clone() })!
				}
				exists := project.call(.lsp, .language_server_status, NativeRequest{ id: event.server_id })!
				if exists.present {
					mut configuration := Text{}
					if event.configuration.present {
						parsed := project.call(.lsp, .parse_json, NativeRequest{ text: event.configuration.value.clone() }) or { NativeReply{} }
						if parsed.present { configuration = some_text(parsed.payload.clone()) }
					}
					mut folders := []string{}
					for uri in event.workspace_folders {
						parsed := project.call(.lsp, .parse_uri, NativeRequest{ text: uri.clone() }) or { continue }
						folders << parsed.text.clone()
					}
					project.call(.lsp, .update_server_metadata, NativeRequest{ id: event.server_id, flag: event.binary_path.present, text: event.binary_path.value.clone(), texts: event.arguments.clone(), flag2: configuration.present, payload: configuration.value.clone(), paths: []ProjectPath{}, language_servers: [LanguageServerStatus{ id: event.server_id, binary_path: event.binary_path.clone(), arguments: event.arguments.clone(), configuration: configuration, workspace_folders: folders }] })!
				}
			} else if event.update_kind == .registered_for_buffer && event.buffer_id != 0 {
				project.emit(Event{ kind: .language_server_buffer_registered, id: event.server_id, id2: event.buffer_id, text: event.event.text.clone(), text2: event.name.value.clone() })
			}
			return
		}
		.notification {
			project.emit(Event{ kind: .toast, text: 'lsp', text2: event.event.text.clone() })
			return
		}
		.snippet_edit {
			if event.most_recent_replica_id == project.replica_id() {
				project.emit(Event{ ...event.event, kind: .snippet_edit })
			}
			return
		}
		else {}
	}
	kind := match event.kind {
		.diagnostics_updated { EventKind.diagnostics_updated }
		.language_server_added { .language_server_added }
		.supplementary_language_server_added { .supplementary_language_server_added }
		.supplementary_language_server_removed { .supplementary_language_server_removed }
		.language_server_log { .language_server_log }
		.refresh_inlay_hints { .refresh_inlay_hints }
		.refresh_semantic_tokens { .refresh_semantic_tokens }
		.refresh_code_lens { .refresh_code_lens }
		.refresh_document_colors { .refresh_document_colors }
		.refresh_document_links { .refresh_document_links }
		.refresh_document_highlights { .refresh_document_highlights }
		.refresh_folding_ranges { .refresh_folding_ranges }
		.refresh_document_symbols { .refresh_document_symbols }
		.language_server_prompt { .language_server_prompt }
		.language_server_show_document { .language_server_show_document }
		.disk_based_diagnostics_started { .disk_based_diagnostics_started }
		.disk_based_diagnostics_finished { .disk_based_diagnostics_finished }
		.workspace_edit_applied { .workspace_edit_applied }
		else { return }
	}
	project.emit(Event{ ...event.event, kind: kind })
}

pub fn (mut project Project) on_remote_client_event(disconnected bool, server_not_running bool) ! {
	project.remote_disconnected = disconnected
	if !disconnected { return }
	for service in [Service.worktree, .buffer] {
		project.call(service, .disconnected_from_host, NativeRequest{})!
	}
	project.call(.lsp, .disconnected_from_ssh_remote, NativeRequest{})!
	project.emit(Event{ kind: .disconnected_from_remote, bool_value: server_not_running })
}

pub fn (mut project Project) on_settings_observer_event(event &SettingsEvent) {
	if event.kind in [.global_tasks, .global_debug_scenarios] { return }
	group := match event.kind {
		.local_settings { 'settings' }
		.local_tasks { 'tasks' }
		else { 'debug-scenarios' }
	}
	name := match event.kind {
		.local_settings { 'settings' }
		.local_tasks { 'tasks' }
		else { 'debug scenarios' }
	}
	notification := 'local-${group}-${event.path}'
	if event.success {
		project.emit(Event{ kind: .hide_toast, text: notification })
	} else if event.matching_error {
		mut links := []ToastLink{}
		if event.kind == .local_tasks {
			links << ToastLink{ label: 'Open Tasks Documentation', url: 'https://zed.dev/docs/tasks' }
		}
		project.emit(Event{ kind: .toast, text: notification, text2: 'Failed to set local ${name} in ${event.path}:\n${event.message}', link: links })
	}
}

// project.rs adapted L4089:C135
// Listen to the GitStore instead.
// end project.rs adapted L4089:C135
pub fn (mut project Project) on_worktree_store_event(event &WorktreeStoreEvent) ! {
	match event.kind {
		.added {
			project.on_worktree_added(&event.tree)
			project.emit(Event{ kind: .worktree_added, id: event.tree.id })
			project.emit_group_key_changed_if_needed()
		}
		.removed {
			project.emit(Event{ kind: .worktree_removed, id: event.worktree_id })
			project.emit_group_key_changed_if_needed()
		}
		.released { project.on_worktree_released(event.worktree_id) }
		.order_changed { project.emit(Event{ kind: .worktree_order_changed }) }
		.updated_entries {
			project.call(.client, .report_discovered_project_type_events, NativeRequest{ id: event.worktree_id, payload: event.changes.clone() })!
			project.emit(Event{ kind: .worktree_updated_entries, id: event.worktree_id, data: event.changes.clone() })
		}
		.deleted_entry {
			project.emit(Event{ kind: .deleted_entry, id: event.worktree_id, id2: event.entry_id })
		}
		.updated_root_repo_common_dir {
			project.emit(Event{ kind: .worktree_updated_root_repo_common_dir, id: event.worktree_id })
			project.emit_group_key_changed_if_needed()
		}
		.updated_git_repositories {} // GitStore is the source of repository events.
		.update_sent {}
	}
}

pub fn (project &Project) on_worktree_added(tree &Worktree) {
	for native in tree.native { project.retained_models.retain_worktree(&native) }
}

pub fn (project &Project) on_worktree_released(id u64) {
	if project.is_via_remote_server() {
		project.call(.remote, .remove_remote_worktree, NativeRequest{ id: id }) or { project.log(err.msg()) }
	}
}

pub fn (mut project Project) on_buffer_event(buffer &Buffer, event &BufferEvent) ! {
	if event.kind in [.edited, .reloaded] { project.request_buffer_diff_recalculation(buffer)! }
	if event.kind == .edited {
		project.emit(Event{ kind: .buffer_edited, text: event.source.clone() })
	}
	match event.kind {
		.reload_needed {
			if !project.is_via_collab() {
				project.reload_buffers([buffer.clone()], true) or { project.log(err.msg()) }
			}
		}
		.operation {
			if event.local {
				if project.is_via_remote_server() {
					project.call(.remote, .update_buffer, NativeRequest{ id: 0, id2: buffer.id, operations: [event.operation.clone()] }) or {}
				}
				project.enqueue_buffer_ordered_message(BufferOrderedMessage{ kind: .operation, buffer_id: buffer.id, operation: event.operation.clone() }) or {}
			}
		}
		else {}
	}
}

// project.rs adapted L4176:C136
// TODO: handle image events from remote
// end project.rs adapted L4176:C136
pub fn (project &Project) on_image_event(image Native, reload_needed bool) ! {
	// TODO from upstream: handle remote image events.
	if reload_needed && !project.is_via_collab() { project.reload_images([image])! }
}

pub fn (mut project Project) set_agent_location(location []AgentLocation) {
	for old in project.agent_position {
		if buffer := old.buffer.upgrade() {
			project.call(.buffer, .remove_agent_selections, NativeRequest{ id: old.buffer_id, handles: [buffer] }) or {}
		}
	}
	for next in location {
		if buffer := next.buffer.upgrade() {
			project.call(.buffer, .set_agent_selections, NativeRequest{ id: next.buffer_id, number: next.position, range: Span{next.position, next.position}, text: 'hollow', flag: false, handles: [buffer] }) or {}
		}
	}
	project.agent_position = location
	project.emit(Event{ kind: .agent_location_changed })
}

pub fn (project &Project) agent_location() []AgentLocation { return project.agent_position.clone() }
