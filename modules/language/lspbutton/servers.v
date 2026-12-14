// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

pub fn new_process_memory_cache(host &Host) ProcessMemoryCache {
	return ProcessMemoryCache{ system: host.new_system() }
}

pub fn (mut cache ProcessMemoryCache) get_memory_usage(process_id u32, host &Host) u64 {
	expired := !cache.has_last_refresh || host.now_ms() - cache.last_refresh_ms >= process_memory_cache_duration_ms
	if expired {
		cache.processes = host.refresh_processes(&cache.system, ProcessRefreshOptions{})
		cache.memory_usage.clear()
		cache.last_refresh_ms = host.now_ms()
		cache.has_last_refresh = true
	}
	if memory := cache.memory_usage[process_id] { return memory }
	mut parents := map[u32]u32{}
	for process in cache.processes {
		if parent := process.parent { parents[process.pid] = parent }
	}
	mut total := u64(0)
	for process in cache.processes {
		if cache.is_descendant_of(process.pid, process_id, &parents) { total += process.memory }
	}
	cache.memory_usage[process_id] = total
	return total
}

pub fn (_ &ProcessMemoryCache) is_descendant_of(pid u32, root_pid u32, parent_map &map[u32]u32) bool {
	mut current := pid
	mut visited := map[u32]bool{}
	for current != root_pid {
		if current in visited { return false }
		visited[current] = true
		if parent := (*parent_map)[current] { current = parent } else { return false }
	}
	return true
}

pub fn (state &LanguageServerState) debug() string {
	return 'LanguageServerState { items: ${state.items}, workspace: WeakEntity<Workspace>, lsp_store: WeakEntity<LspStore>, active_editor: ${if state.active_editor.len == 0 {
		'None'
	} else {
		state.active_editor[0].debug()
	}}, language_servers: ${state.language_servers}, .. }'
}

pub fn (editor &ActiveEditor) debug() string {
	handle := weak_resource_debug(&editor.editor, 'Editor')
	return 'ActiveEditor { editor: ${handle}, editor_buffers: ${editor.editor_buffers.keys()}, .. }'
}

pub fn (info &ServerInfo) server_selector() LanguageServerSelector {
	return LanguageServerSelector{ kind: .id, id: info.id }
}

pub fn (info &ServerInfo) can_stop() bool {
	return info.binary_status.len == 0 || info.binary_status[0].status.kind in [.idle, .starting]
}

pub fn (status &LanguageServerHealthStatus) health() ?ServerHealth {
	if status.has_health { return status.current_health }
	return none
}

pub fn (status &LanguageServerHealthStatus) message() OptionalText {
	if status.has_health { return status.current_message.clone() }
	return OptionalText{}
}

pub fn (servers &LanguageServers) health_index(id u64) ?int {
	for i, entry in servers.health_statuses { if entry.id == id { return i } }
	return none
}

pub fn (servers &LanguageServers) binary_index(name &string) ?int {
	for i, entry in servers.binary_statuses { if entry.name == *name { return i } }
	return none
}

pub fn (servers &LanguageServers) path_index(path &string) ?int {
	for i, entry in servers.servers_per_buffer_abs_path { if entry.path == *path { return i } }
	return none
}

pub fn (servers &'a LanguageServers) binary_status['a](name &string) ?&'a LanguageServerBinaryStatus {
	if index := servers.binary_index(name) { return &servers.binary_statuses[index].value }
	return none
}

pub fn (mut servers LanguageServers) update_binary_status(status BinaryStatus, message &OptionalText, name string) {
	if status.kind in [.stopped, .failed] {
		for i := servers.health_statuses.len - 1; i >= 0; i-- {
			if servers.health_statuses[i].value.name == name { servers.health_statuses.delete(i) }
		}
	}
	value := LanguageServerBinaryStatus{ status: status, message: message.clone() }
	if index := servers.binary_index(&name) {
		servers.binary_statuses[index].value = value
	} else {
		servers.binary_statuses << BinaryEntry{ name: name, value: value }
	}
}

pub fn (mut servers LanguageServers) update_server_health(id u64, health ServerHealth, message &OptionalText, name &OptionalText) {
	if index := servers.health_index(id) {
		servers.health_statuses[index].value.has_health = true
		servers.health_statuses[index].value.current_health = health
		servers.health_statuses[index].value.current_message = message.clone()
		if name.present { servers.health_statuses[index].value.name = name.text.clone() }
	} else if name.present {
		servers.health_statuses << HealthEntry{
			id:    id
			value: LanguageServerHealthStatus{
				name:            name.text.clone()
				has_health:      true
				current_health:  health
				current_message: message.clone()
			}
		}
	}
}

pub fn (servers &LanguageServers) is_empty() bool {
	return servers.binary_statuses.len == 0 && servers.health_statuses.len == 0
}

// Drop all id-keyed state for a server that has been removed (stopped or
// reaching end-of-life via restart). `binary_statuses` is intentionally
// preserved — it is keyed by name and shared across restart cycles to
// drive the "Downloading… → Starting…" status UX.
pub fn (mut servers LanguageServers) remove_server(server_id u64) {
	if index := servers.health_index(server_id) { servers.health_statuses.delete(index) }
	for p := servers.servers_per_buffer_abs_path.len - 1; p >= 0; p-- {
		for i := servers.servers_per_buffer_abs_path[p].value.servers.len - 1; i >= 0; i-- {
			if servers.servers_per_buffer_abs_path[p].value.servers[i].id == server_id {
				servers.servers_per_buffer_abs_path[p].value.servers.delete(i)
			}
		}
		if servers.servers_per_buffer_abs_path[p].value.servers.len == 0 {
			servers.servers_per_buffer_abs_path.delete(p)
		}
	}
}

pub fn (item &LspMenuItem) server_info() ?ServerInfo {
	match item.kind {
		.header, .toggle_servers_button { return none }
		.with_health_check {
			return ServerInfo{
				name:          item.health_status.name.clone()
				id:            item.server_id
				has_health:    item.health_status.has_health
				health:        item.health_status.current_health
				binary_status: item.binary_status.clone()
				message:       item.health_status.message()
			}
		}
		.with_binary_status {
			assert item.binary_status.len == 1
			return ServerInfo{
				name:          item.server_name.clone()
				id:            item.server_id
				binary_status: item.binary_status.clone()
				message:       item.binary_status[0].message.clone()
			}
		}
	}
}

pub fn (data ServerData) into_lsp_item() LspMenuItem {
	mut binary := []LanguageServerBinaryStatus{}
	if status := data.binary_status { binary << status.clone() }
	match data.kind {
		.with_health_check {
			health := data.health or { panic('lspbutton: missing borrowed health payload') }
			return LspMenuItem{
				kind:          .with_health_check
				server_id:     data.server_id
				health_status: health.clone()
				binary_status: binary
			}
		}
		.with_binary_status {
			name := data.server_name or { panic('lspbutton: missing borrowed server name') }
			return LspMenuItem{
				kind:          .with_binary_status
				server_id:     data.server_id
				server_name:   name.clone()
				binary_status: binary
			}
		}
		else { panic('lspbutton: ServerData has only server variants') }
	}
}

pub fn tooltip_for_server_binary(binary &LanguageServerBinary, path_style PathStyle, host &Host) string {
	name := host.file_name(&binary.path, path_style)
	mut runtime := ''
	if name.present {
		for candidate in ['node', 'python'] {
			if name.text.starts_with(candidate) {
				runtime = candidate.clone()
				break
			}
		}
	}
	mut target := binary.path.clone()
	if runtime.len > 0 {
		for argument in binary.arguments {
			if !argument.starts_with('-') {
				target = argument.clone()
				break
			}
		}
	}
	display := host.compact_normalized_path(&target, path_style)
	if runtime.len > 0 { return '${display} (${runtime})' }
	return display
}

fn weak_resource_debug(weak &arc.Weak[lspbutton.Resource], kind string) string {
	if owner := weak.upgrade() {
		id := owner.get().id
		drop_owned(owner)
		return 'WeakEntity<${kind}>(${id})'
	}
	return 'WeakEntity<${kind}>(expired)'
}
