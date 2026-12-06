// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

import json2
import math

fn object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any { return value.clone() }
	return error('Expected a JSON object')
}

fn json_array_values(value &json2.Any) ![]json2.Any {
	if value is []json2.Any { return value.clone() }
	return error('Expected a JSON array')
}

fn field(value &map[string]json2.Any, key string) !json2.Any {
	return value[key] or { return error('Missing JSON field ${key}') }
}

fn text_value(value &json2.Any) !string {
	if value is string { return value.clone() }
	return error('Expected a JSON string')
}

fn bool_value(value &json2.Any) !bool {
	if value is bool { return value }
	return error('Expected a JSON boolean')
}

fn int_value(value &json2.Any) !i64 {
	match value {
		i64 { return value }
		int { return i64(value) }
		u64 {
			if value > u64(9223372036854775807) { return error('JSON integer is out of range') }
			return i64(value)
		}
		else { return error('Expected a JSON integer') }
	}
}

fn json_optional_text(value ?string) json2.Any {
	if text := value { return json2.Any(text.clone()) }
	return json2.Null{}
}

fn json_optional_u16(value ?u16) json2.Any {
	if number := value { return json2.Any(u64(number)) }
	return json2.Null{}
}

fn optional_json_text(value &map[string]json2.Any, key string) !OptionalValue[string] {
	item := value[key] or { return OptionalValue[string]{} }
	if item is json2.Null { return OptionalValue[string]{} }
	return OptionalValue[string]{ value: text_value(item)! }
}

fn optional_json_u16(value &map[string]json2.Any, key string) !OptionalValue[u16] {
	item := value[key] or { return OptionalValue[u16]{} }
	if item is json2.Null { return OptionalValue[u16]{} }
	number := int_value(item)!
	if number < 0 || number > 65535 { return error('JSON port is out of range') }
	return OptionalValue[u16]{ value: u16(number) }
}

fn canonical_json(source string) !string {
	parsed := json2.decode[json2.Any](source)!
	return json2.encode(canonical_json_value(parsed))
}

fn canonical_json_value(value &json2.Any) json2.Any {
	match value {
		map[string]json2.Any {
			mut fields := map[string]json2.Any{}
			mut keys := value.keys()
			keys.sort()
			for key in keys { fields[key] = canonical_json_value(value[key] or { json2.Null{} }) }
			return fields
		}
		[]json2.Any {
			mut children := []json2.Any{}
			for child in value { children << canonical_json_value(child) }
			return children
		}
		string { return value.clone() }
		else { return *value }
	}
}

fn window_bounds_json_value(bounds WindowBoundsJson) json2.Any {
	name := match bounds.state {
		.windowed { 'Windowed' }
		.maximized { 'Maximized' }
		.fullscreen { 'Fullscreen' }
	}
	mut fields := map[string]json2.Any{}
	fields['x'] = i64(bounds.x)
	fields['y'] = i64(bounds.y)
	fields['width'] = i64(bounds.width)
	fields['height'] = i64(bounds.height)
	mut result := map[string]json2.Any{}
	result[name] = fields.clone()
	return result
}

fn decode_window_bounds_json(value json2.Any) !WindowBoundsJson {
	outer := object(value)!
	if outer.len != 1 { return error('WindowBoundsJson must have one enum variant') }
	for name, entry in outer {
		state := match name {
			'Windowed' { WindowState.windowed }
			'Maximized' { WindowState.maximized }
			'Fullscreen' { WindowState.fullscreen }
			else { return error('Unknown WindowBoundsJson variant') }
		}
		fields := object(entry)!
		mut values := []i32{}
		for key in ['x', 'y', 'width', 'height'] {
			integer := int_value(field(fields, key)!)!
			if integer < -2147483648 || integer > 2147483647 {
				return error('WindowBoundsJson coordinate is out of range')
			}
			values << i32(integer)
		}
		return WindowBoundsJson{ state: state, x: values[0], y: values[1], width: values[2], height: values[3] }
	}
	return error('Missing WindowBoundsJson variant')
}

pub struct DefaultWindowBounds implements IClone {
pub:
	display_uuid string
	bounds       WindowBounds
}

// Rust: persistence.rs:188
pub fn read_default_window_bounds(mut kvp KeyValueStore) ?DefaultWindowBounds {
	value := kvp.read(none, default_window_bounds_key) or {
		kvp.logs << err.msg()
		return none
	}
	text := value.value or { return none }
	json := json2.decode[json2.Any](text) or { return none }
	entries := json_array_values(json) or { return none }
	if entries.len != 2 { return none }
	uuid_text := text_value(entries[0]) or { return none }
	uuid := parse_uuid(uuid_text) or { return none }
	stored := decode_window_bounds_json(entries[1]) or { return none }
	return DefaultWindowBounds{ display_uuid: uuid, bounds: window_bounds_from_json(stored) }
}

// Rust: persistence.rs:199
pub fn write_default_window_bounds(mut db WorkspaceDb, kvp KeyValueStore, bounds WindowBounds, display_uuid string) !TaskHandle {
	stored := window_bounds_to_json(bounds)
	uuid := parse_uuid(display_uuid)!
	values := [json2.Any(uuid), window_bounds_json_value(stored)]
	json_string := json2.encode(values)
	return db.enqueue(WriteJob{ kind: .kvp_write, kvp: kvp.clone(), key: default_window_bounds_key, text: json_string })
}

fn dock_json(dock DockData) json2.Any {
	mut result := map[string]json2.Any{}
	result['visible'] = dock.visible
	result['active_panel'] = json_optional_text(dock.active_panel)
	result['zoom'] = dock.zoom
	return result
}

fn docks_json(docks DockStructure) json2.Any {
	mut result := map[string]json2.Any{}
	result['left'] = dock_json(docks.left)
	result['right'] = dock_json(docks.right)
	result['bottom'] = dock_json(docks.bottom)
	return result
}

fn decode_dock(value json2.Any) !DockData {
	fields := object(value)!
	return DockData{ visible: bool_value(field(fields, 'visible')!)!, active_panel: optional_json_text(fields, 'active_panel')!.value, zoom: bool_value(field(fields, 'zoom')!)! }
}

fn decode_docks(value json2.Any) !DockStructure {
	fields := object(value)!
	return DockStructure{ left: decode_dock(field(fields, 'left')!)!, right: decode_dock(field(fields, 'right')!)!, bottom: decode_dock(field(fields, 'bottom')!)! }
}

// Rust: persistence.rs:378
pub fn read_default_dock_state(mut kvp KeyValueStore) ?DockStructure {
	value := kvp.read(none, default_dock_state_key) or {
		kvp.logs << err.msg()
		return none
	}
	text := value.value or { return none }
	json := json2.decode[json2.Any](text) or { return none }
	return decode_docks(json) or { return none }
}

// Rust: persistence.rs:384
pub fn write_default_dock_state(mut db WorkspaceDb, kvp KeyValueStore, docks DockStructure) TaskHandle {
	return db.enqueue(WriteJob{ kind: .kvp_write, kvp: kvp.clone(), key: default_dock_state_key, text: json2.encode(docks_json(docks)) })
}

fn remote_json(options RemoteConnectionOptions) json2.Any {
	mut fields := map[string]json2.Any{}
	mut outer := map[string]json2.Any{}
	match options.kind {
		.ssh {
			mut host := map[string]json2.Any{}
			host[if options.host_is_ip { 'IpAddr' } else { 'Hostname' }] = options.host.clone()
			fields['host'] = host.clone()
			fields['username'] = json_optional_text(options.user)
			fields['port'] = json_optional_u16(options.port)
			fields['password'] = json_optional_text(options.password)
			fields['args'] = json2.Null{}
			if arguments := options.args { fields['args'] = arguments.map(json2.Any(it)) }
			fields['port_forwards'] = json2.Null{}
			if forwards := options.port_forwards {
				mut values := []json2.Any{}
				for forward in forwards {
					mut item := map[string]json2.Any{}
					item['local_host'] = json_optional_text(forward.local_host)
					item['local_port'] = u64(forward.local_port)
					item['remote_host'] = json_optional_text(forward.remote_host)
					item['remote_port'] = u64(forward.remote_port)
					values << item.clone()
				}
				fields['port_forwards'] = values.clone()
			}
			fields['connection_timeout'] = json_optional_u16(options.connection_timeout)
			fields['nickname'] = json_optional_text(options.nickname)
			fields['upload_binary_over_ssh'] = options.upload_binary_over_ssh
			outer['Ssh'] = fields.clone()
		}
		.wsl {
			fields['distro_name'] = options.distro_name.clone()
			fields['user'] = json_optional_text(options.user)
			outer['Wsl'] = fields.clone()
		}
		.docker {
			fields['name'] = options.name.clone()
			fields['container_id'] = options.container_id.clone()
			fields['remote_user'] = options.remote_user.clone()
			fields['upload_binary_over_docker_exec'] = options.upload_binary_over_docker_exec
			fields['use_podman'] = options.use_podman
			mut environment := map[string]json2.Any{}
			for key, val in options.remote_env { environment[key] = val.clone() }
			fields['remote_env'] = environment.clone()
			outer['Docker'] = fields.clone()
		}
	}
	return outer
}

fn decode_remote_json(raw json2.Any) !RemoteConnectionOptions {
	outer := object(raw)!
	if outer.len != 1 { return error('RemoteConnectionOptions must have one variant') }
	for name, value in outer {
		fields := object(value)!
		match name {
			'Ssh' {
				host := object(field(fields, 'host')!)!
				if host.len != 1 { return error('Invalid SSH host') }
				mut host_text := ''
				mut is_ip := false
				for kind, value in host {
					if kind !in ['IpAddr', 'Hostname'] { return error('Invalid SSH host variant') }
					host_text = text_value(value)!
					is_ip = kind == 'IpAddr'
					if is_ip {
						canonical, valid := normalize_ssh_host(host_text.clone())
						if !valid { return error('Invalid IP address in SSH host') }
						host_text = canonical
					}
				}
				mut ssh_args := ?[]string(none)
				if args_value := fields['args'] {
					if args_value !is json2.Null {
						mut list := []string{}
						for arg in json_array_values(args_value)! { list << text_value(arg)! }
						ssh_args = list.clone()
					}
				}
				mut forwards := ?[]SshPortForward(none)
				if forwards_value := fields['port_forwards'] {
					if forwards_value !is json2.Null {
						mut list := []SshPortForward{}
						for entry in json_array_values(forwards_value)! {
							item := object(entry)!
							local_port := optional_json_u16(item, 'local_port')!.value or { return error('Missing SSH local port') }
							remote_port := optional_json_u16(item, 'remote_port')!.value or { return error('Missing SSH remote port') }
							list << SshPortForward{ local_host: optional_json_text(item, 'local_host')!.value, local_port: local_port, remote_host: optional_json_text(item, 'remote_host')!.value, remote_port: remote_port }
						}
						forwards = list.clone()
					}
				}
				return RemoteConnectionOptions{ kind: .ssh, host: host_text, host_is_ip: is_ip, user: optional_json_text(fields, 'username')!.value, port: optional_json_u16(fields, 'port')!.value, password: optional_json_text(fields, 'password')!.value, args: ssh_args, port_forwards: forwards, connection_timeout: optional_json_u16(fields, 'connection_timeout')!.value, nickname: optional_json_text(fields, 'nickname')!.value, upload_binary_over_ssh: bool_value(field(fields, 'upload_binary_over_ssh')!)! }
			}
			'Wsl' {
				return RemoteConnectionOptions{ kind: .wsl, distro_name: text_value(field(fields, 'distro_name')!)!, user: optional_json_text(fields, 'user')!.value }
			}
			'Docker' {
				mut environment := map[string]string{}
				for key, value in object(field(fields, 'remote_env')!)! {
					environment[key] = text_value(value)!
				}
				return RemoteConnectionOptions{ kind: .docker, container_id: text_value(field(fields, 'container_id')!)!, name: text_value(field(fields, 'name')!)!, remote_user: text_value(field(fields, 'remote_user')!)!, use_podman: bool_value(field(fields, 'use_podman')!)!, upload_binary_over_docker_exec: bool_value(field(fields, 'upload_binary_over_docker_exec')!)!, remote_env: environment }
			}
			else { return error('Unknown remote connection kind') }
		}
	}
	return error('Missing remote connection kind')
}

fn location_json(location SerializedWorkspaceLocation) json2.Any {
	if remote := location.remote {
		mut result := map[string]json2.Any{}
		result['Remote'] = remote_json(remote)
		return result
	}
	return json2.Any('Local')
}

fn decode_location_json(value json2.Any) !SerializedWorkspaceLocation {
	if value is string {
		if value == 'Local' { return SerializedWorkspaceLocation{} }
		return error('Unknown workspace location')
	}
	fields := object(value)!
	if fields.len != 1 { return error('Workspace location has invalid enum representation') }
	return SerializedWorkspaceLocation{ remote: decode_remote_json(field(fields, 'Remote')!)! }
}

pub fn multi_workspace_state_json(state MultiWorkspaceState) string {
	mut result := map[string]json2.Any{}
	result['active_workspace_id'] = json2.Null{}
	if id := state.active_workspace_id { result['active_workspace_id'] = id.value }
	result['sidebar_open'] = state.sidebar_open
	mut groups := []json2.Any{}
	for group in state.project_groups {
		mut paths := map[string]json2.Any{}
		paths['paths'] = group.path_list.paths.clone()
		paths['order'] = group.path_list.order.clone()
		mut value := map[string]json2.Any{}
		value['path_list'] = paths.clone()
		value['location'] = location_json(group.location)
		value['expanded'] = group.expanded
		groups << value.clone()
	}
	result['project_groups'] = groups.clone()
	result['sidebar_state'] = json_optional_text(state.sidebar_state)
	return json2.encode(result)
}

pub fn decode_multi_workspace_state(source string) !MultiWorkspaceState {
	fields := object(json2.decode[json2.Any](source)!)!
	mut active := ?WorkspaceId(none)
	if value := fields['active_workspace_id'] {
		if value !is json2.Null { active = WorkspaceId{ value: int_value(value)! } }
	}
	group_values := if value := fields['project_groups'] {
		value
	} else {
		field(fields, 'project_group_keys')!
	}
	if 'project_groups' in fields && 'project_group_keys' in fields {
		return error('Duplicate project_groups alias')
	}
	mut groups := []SerializedProjectGroup{}
	for value in json_array_values(group_values)! {
		group := object(value)!
		paths := object(field(group, 'path_list')!)!
		expanded := if expanded_value := group['expanded'] {
			bool_value(expanded_value)!
		} else {
			true
		}
		groups << SerializedProjectGroup{ path_list: SerializedPathList{ paths: text_value(field(paths, 'paths')!)!, order: text_value(field(paths, 'order')!)! }, location: decode_location_json(field(group, 'location')!)!, expanded: expanded }
	}
	return MultiWorkspaceState{ active_workspace_id: active, sidebar_open: bool_value(field(fields, 'sidebar_open')!)!, project_groups: groups, sidebar_state: optional_json_text(fields, 'sidebar_state')!.value }
}

// Rust: persistence.rs:304
pub fn read_multi_workspace_state(window_id u64, mut kvp KeyValueStore) MultiWorkspaceState {
	value := kvp.read('multi_workspace_state', window_id.str()) or {
		kvp.logs << err.msg()
		return MultiWorkspaceState{}
	}
	text := value.value or { return MultiWorkspaceState{} }
	return decode_multi_workspace_state(text) or { MultiWorkspaceState{} }
}

// Rust: persistence.rs:314
pub fn write_multi_workspace_state(mut db WorkspaceDb, kvp KeyValueStore, window_id u64, state MultiWorkspaceState) TaskHandle {
	return db.enqueue(WriteJob{ kind: .kvp_write, kvp: kvp.clone(), scope: 'multi_workspace_state', key: window_id.str(), text: multi_workspace_state_json(state), log_and_swallow: true })
}

// Rust: persistence.rs:327
pub fn read_serialized_multi_workspaces(session_workspaces []SessionWorkspace, mut kvp KeyValueStore) []SerializedMultiWorkspace {
	mut groups := [][]SessionWorkspace{}
	mut window_to_group := map[u64]int{}
	for session in session_workspaces {
		if window := session.window_id {
			mut index := window_to_group[window] or { -1 }
			if index < 0 {
				index = groups.len
				groups << []SessionWorkspace{}
				window_to_group[window] = index
			}
			groups[index] << session.clone()
		} else {
			groups << [session.clone()]
		}
	}
	mut result := []SerializedMultiWorkspace{}
	for group in groups {
		if group.len == 0 { continue }
		state := if window := group[0].window_id {
			read_multi_workspace_state(window, mut kvp)
		} else {
			MultiWorkspaceState{}
		}
		mut selected := -1
		if active_id := state.active_workspace_id {
			for index, item in group {
				if item.workspace_id.value == active_id.value {
					selected = index
					break
				}
			}
		}
		if selected < 0 {
			for index, item in group {
				if !item.paths.is_empty() {
					selected = index
					break
				}
			}
		}
		if selected < 0 { selected = 0 }
		result << SerializedMultiWorkspace{ active_workspace: group[selected].clone(), state: state }
	}
	return result
}

fn flexes_json(values []f32) string {
	mut encoded_flexes := []json2.Any{}
	for value in values {
		if math.is_nan(f64(value)) || math.is_inf(f64(value), 0) {
			encoded_flexes << json2.Null{}
		} else {
			encoded_flexes << f64(value)
		}
	}
	return json2.encode(encoded_flexes)
}

fn decode_flexes(source string) ![]f32 {
	mut result := []f32{}
	for value in json_array_values(json2.decode[json2.Any](source)!)! {
		match value {
			f64 { result << f32(value) }
			i64 { result << f32(value) }
			u64 { result << f32(value) }
			int { result << f32(value) }
			else { return error('Pane flex is not a number') }
		}
	}
	return result
}
