// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

import sync.arc

pub fn display_host(entry &RemoteEntry) string {
	if entry.kind == .ssh_config { return entry.host.clone() }
	return match entry.connection.kind {
		.ssh {
			if entry.connection.nickname.present {
				entry.connection.nickname.value.clone()
			} else {
				entry.connection.host.clone()
			}
		}
		.wsl { entry.connection.distro_name.clone() }
		else { entry.connection.name.clone() }
	}
}

pub fn host_alias(entry &RemoteEntry) Text {
	if entry.kind == .project && entry.connection.kind == .ssh && entry.connection.nickname.present {
		return Text{ present: true, value: entry.connection.host.clone() }
	}
	return Text{}
}

pub fn entry_connection(entry &RemoteEntry) Connection {
	if entry.kind == .project { return entry.connection.clone() }
	return Connection{ kind: .ssh, host: entry.host.clone() }
}

pub fn sorted_unique(values &[]string) []string {
	mut result := values.clone()
	result.sort()
	mut unique := []string{}
	for text in result {
		if unique.len == 0 || unique[unique.len - 1] != text { unique << text.clone() }
	}
	return unique
}

pub fn default_state_new(settings &Settings, config_hosts &[]string) DefaultState {
	mut servers := []RemoteEntry{}
	for ix, connection in settings.ssh_connections {
		servers << RemoteEntry{ kind: .project, connection: connection.clone(), index: ServerIndex{ kind: .ssh, value: ix }, projects: sorted_projects(&connection.projects) }
	}
	for ix, connection in settings.wsl_connections {
		servers << RemoteEntry{ kind: .project, connection: connection.clone(), index: ServerIndex{ kind: .wsl, value: ix }, projects: sorted_projects(&connection.projects) }
	}
	if settings.read_ssh_config {
		ordered := sorted_unique(config_hosts)
		for host in ordered {
			mut saved := false
			for connection in settings.ssh_connections {
				if connection.host == host {
					saved = true
					break
				}
			}
			if !saved { servers << RemoteEntry{ kind: .ssh_config, host: host.clone() } }
		}
	}
	return DefaultState{ servers: servers.clone(), filter_data: arc.new(FilterData{ servers: servers.clone() }) }
}

pub fn filter_sync(mut state DefaultState, query &string, host &Host) ! {
	if query.len == 0 {
		state.filter_active = false
		state.filtered_servers.clear()
		return
	}
	reply := call(host, Request{ op: .filter_sync, text: query.clone(), servers: state.filter_data.get().servers.clone() })!
	state.filter_active = true
	state.filtered_servers = reply.filters.clone()
}

pub fn picker_new(settings &Settings, config_hosts &[]string, has_open_project bool, is_local bool, is_windows bool) RemoteServerPickerDelegate {
	mut picker := RemoteServerPickerDelegate{ state: default_state_new(settings, config_hosts), has_open_project: has_open_project, is_local: is_local, is_windows: is_windows }
	rebuild_matches(mut picker)
	return picker
}

pub fn picker_reload(mut picker RemoteServerPickerDelegate, settings &Settings, config_hosts &[]string, has_open_project bool, is_local bool, host &Host) ! {
	picker.has_open_project = has_open_project
	picker.is_local = is_local
	picker.state = default_state_new(settings, config_hosts)
	query := rust_trim(&picker.query)
	filter_sync(mut picker.state, &query, host)!
	rebuild_matches(mut picker)
}

fn push_server(mut matches []RemoteMatch, index int, server &RemoteEntry, positions &[]int, projects &[]ProjectMatch) {
	if matches.len > 0 { matches << RemoteMatch{ kind: .separator } }
	matches << RemoteMatch{ kind: .server_header, server: index, positions: positions.clone() }
	if server.kind == .project {
		for project in projects {
			matches << RemoteMatch{ kind: .project, server: index, project: project.project_index, positions: project.path_positions.clone() }
		}
		matches << RemoteMatch{ kind: .open_folder, server: index }
		matches << RemoteMatch{ kind: .view_server_options, server: index }
	} else {
		matches << RemoteMatch{ kind: .open_folder, server: index }
	}
}

pub fn rebuild_matches(mut picker RemoteServerPickerDelegate) {
	mut matches := []RemoteMatch{}
	if rust_trim(&picker.query).len == 0 {
		matches << RemoteMatch{ kind: .add_server }
		if picker.has_open_project && picker.is_local {
			matches << RemoteMatch{ kind: .add_dev_container }
		}
		if picker.is_windows { matches << RemoteMatch{ kind: .add_wsl } }
	}
	if !picker.state.filter_active {
		for ix, server in picker.state.servers {
			mut projects := []ProjectMatch{}
			if server.kind == .project {
				for p in 0 .. server.projects.len { projects << ProjectMatch{ project_index: p } }
			}
			positions := []int{}
			push_server(mut matches, ix, &server, &positions, &projects)
		}
	} else {
		for filtered in picker.state.filtered_servers {
			ix := filtered.server_index
			if ix < 0 || ix >= picker.state.servers.len { continue }
			push_server(mut matches, ix, &picker.state.servers[ix], &filtered.host_positions, &filtered.project_matches)
		}
	}
	picker.matches = matches.clone()
	picker.selected_index = 0
	for ix, item in picker.matches {
		if match_selectable(&item) {
			picker.selected_index = ix
			break
		}
	}
}

pub fn match_selectable(item &RemoteMatch) bool {
	return item.kind !in [.separator, .server_header]
}

pub fn picker_name() string { return 'RemoteServerPicker' }

pub fn picker_match_count(picker &RemoteServerPickerDelegate) int { return picker.matches.len }

pub fn picker_selected_index(picker &RemoteServerPickerDelegate) int {
	return picker.selected_index
}

pub fn picker_set_selected_index(mut picker RemoteServerPickerDelegate, index int) {
	picker.selected_index = index
}

pub fn picker_can_select(picker &RemoteServerPickerDelegate, index int) bool {
	return index >= 0 && index < picker.matches.len && match_selectable(&picker.matches[index])
}

pub fn picker_editor_position() string { return 'Start' }

pub fn picker_placeholder_text() string { return 'Search remote projects…' }

pub fn picker_no_matches_text() Text {
	return Text{ present: true, value: 'No matching remote projects.' }
}

pub fn picker_dismissed() {}

pub fn dev_picker_new(candidates []DevContainerConfig) DevContainerPickerDelegate {
	return DevContainerPickerDelegate{ candidates: candidates.clone(), matching_candidates: candidates.clone() }
}

pub fn dev_picker_name() string { return 'remote dev container picker' }

pub fn dev_picker_match_count(picker &DevContainerPickerDelegate) int {
	return picker.matching_candidates.len
}

pub fn dev_picker_selected_index(picker &DevContainerPickerDelegate) int {
	return picker.selected_index
}

pub fn dev_picker_set_selected_index(mut picker DevContainerPickerDelegate, ix int) {
	picker.selected_index = ix
}

pub fn dev_picker_placeholder_text() string { return 'Select Dev Container Configuration' }

pub fn dev_picker_update_matches(mut picker DevContainerPickerDelegate, query string, host &Host) ! {
	lower := rust_lowercase(&query, host)!
	mut matches := []DevContainerConfig{}
	for candidate in picker.candidates {
		name := rust_lowercase(&candidate.name, host)!
		path := rust_lowercase(&candidate.config_path, host)!
		if name.contains(lower) || path.contains(lower) { matches << candidate.clone() }
	}
	picker.matching_candidates = matches.clone()
	last := if matches.len == 0 { 0 } else { matches.len - 1 }
	picker.selected_index = if picker.selected_index < last { picker.selected_index } else { last }
}

pub fn project_compare(a &RemoteProject, b &RemoteProject) int {
	for i in 0 .. if a.paths.len < b.paths.len { a.paths.len } else { b.paths.len } {
		if a.paths[i] != b.paths[i] { return if a.paths[i] < b.paths[i] { -1 } else { 1 } }
	}
	return if a.paths.len == b.paths.len {
		0
	} else if a.paths.len < b.paths.len {
		-1
	} else {
		1
	}
}

pub fn sorted_projects(values &[]RemoteProject) []RemoteProject {
	mut sorted := []RemoteProject{}
	for item in values {
		mut position := sorted.len
		mut duplicate := false
		for ix, candidate in sorted {
			cmp := project_compare(item, &candidate)
			if cmp == 0 {
				duplicate = true
				break
			}
			if cmp < 0 {
				position = ix
				break
			}
		}
		if !duplicate { sorted.insert(position, item.clone()) }
	}
	return sorted
}

pub fn example_summary() string {
	settings := Settings{}
	hosts := ['alpha', 'beta']
	picker := picker_new(&settings, &hosts, true, true, false)
	return 'remoteservers: ${picker.matches.len} default actions; owned SSH/WSL/container continuations'
}
