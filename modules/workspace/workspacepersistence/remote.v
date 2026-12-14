// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

import json2
import net

pub fn (kind RemoteConnectionKind) serialize() string {
	return match kind {
		.ssh { 'ssh' }
		.wsl { 'wsl' }
		.docker { 'docker' }
	}
}

pub fn remote_connection_kind(text string) ?RemoteConnectionKind {
	return match text {
		'ssh' { RemoteConnectionKind.ssh }
		'wsl' { RemoteConnectionKind.wsl }
		'docker' { RemoteConnectionKind.docker }
		else { none }
	}
}

pub fn (options &RemoteConnectionOptions) identity() RemoteConnectionIdentity {
	return match options.kind {
		.ssh {
			RemoteConnectionIdentity{ kind: .ssh, host: options.host.clone(), user: options.user, port: options.port }
		}
		.wsl {
			RemoteConnectionIdentity{ kind: .wsl, host: options.distro_name.clone(), user: options.user }
		}
		.docker {
			RemoteConnectionIdentity{ kind: .docker, host: options.container_id.clone(), user: options.remote_user.clone() }
		}
	}
}

// Rust: persistence.rs:1759
pub fn (mut db WorkspaceDb) get_or_create_remote_connection(options RemoteConnectionOptions) TaskHandle {
	return db.enqueue(WriteJob{ kind: .remote_connection, remote: options.clone() })
}

// Rust: persistence.rs:1767
pub fn get_or_create_remote_connection_internal(connection &Connection, options RemoteConnectionOptions) !u64 {
	mut host := ?string(none)
	mut user := ?string(none)
	mut port := ?u16(none)
	mut distro := ?string(none)
	mut name := ?string(none)
	mut container_id := ?string(none)
	mut use_podman := ?bool(none)
	mut remote_env := ?string(none)
	match options.kind {
		.ssh {
			host = options.host.clone()
			port = options.port
			user = options.user
		}
		.wsl {
			distro = options.distro_name.clone()
			user = options.user
		}
		.docker {
			container_id = options.container_id.clone()
			user = options.remote_user.clone()
			name = options.name.clone()
			use_podman = options.use_podman
			mut environment := map[string]json2.Any{}
			for key, value in options.remote_env { environment[key] = value.clone() }
			remote_env = json2.encode(canonical_json_value(json2.Any(environment)))
		}
	}
	return get_or_create_remote_connection_query(connection, options.kind, host, port, user, distro, name, container_id, use_podman, remote_env)!
}

// Rust: persistence.rs:1823
pub fn get_or_create_remote_connection_query(connection &Connection, kind RemoteConnectionKind, host ?string, port ?u16, user ?string, distro ?string, name ?string, container_id ?string, use_podman ?bool, remote_env ?string) !u64 {
	mut args := [sql_text(kind.serialize()), sql_optional_text(host), sql_optional_u16(port),
		sql_optional_text(user), sql_optional_text(distro), sql_optional_text(name),
		sql_optional_text(container_id)]
	result := connection.select_one(sql_1835(), args.clone())!
	if row := result.value { return u64(row.integer(0)!) }
	args << [sql_optional_bool(use_podman), sql_optional_text(remote_env)]
	inserted := connection.select_one(sql_1858(), args)!
	row := inserted.value or { return error('failed to insert remote project') }
	return u64(row.integer(0)!)
}

// Rust: persistence.rs:1995
pub fn (db &WorkspaceDb) remote_connections() !map[u64]RemoteConnectionOptions {
	rows := db.connection.select(sql_1996(), []SqlValue{})!
	mut result := map[u64]RemoteConnectionOptions{}
	for row in rows {
		id := u64(row.integer(0)!)
		options := remote_connection_row(row, 1)!.value
		if value := options { result[id] = value.clone() }
	}
	return result
}

// Rust: persistence.rs:2024
pub fn (db &WorkspaceDb) remote_connection(id u64) !RemoteConnectionOptions {
	result := db.connection.select_one(sql_2029(), [sql_int(i64(id))])!
	row := result.value or { return error('no such remote connection') }
	options := remote_connection_row(row, 0)!.value
	return options or { return error('invalid remote_connection row') }
}

fn remote_connection_row(row &SqlRow, start int) !OptionalValue[RemoteConnectionOptions] {
	return OptionalValue[RemoteConnectionOptions]{ value: remote_connection_from_row(row.text(start)!, row.optional_text(start + 1)!.value, row.optional_u16(start + 2)!.value, row.optional_text(start + 3)!.value, row.optional_text(start + 4)!.value, row.optional_text(start + 5)!.value, row.optional_text(start + 6)!.value, row.optional_bool(start + 7)!.value, row.optional_text(start + 8)!.value) }
}

// Rust: persistence.rs:2049
pub fn remote_connection_from_row(kind_text string, host ?string, port ?u16, user ?string, distro ?string, container_id ?string, name ?string, use_podman ?bool, remote_env ?string) ?RemoteConnectionOptions {
	kind := remote_connection_kind(kind_text) or { return none }
	match kind {
		.wsl {
			return RemoteConnectionOptions{ kind: .wsl, distro_name: distro or { return none }, user: user }
		}
		.ssh {
			text := host or { return none }
			normalized, is_ip := normalize_ssh_host(text)
			return RemoteConnectionOptions{ kind: .ssh, host: normalized, host_is_ip: is_ip, port: port, user: user }
		}
		.docker {
			json_string := remote_env or { return none }
			parsed := json2.decode[json2.Any](json_string) or { return none }
			fields := object(parsed) or { return none }
			mut environment := map[string]string{}
			for key, value in fields { environment[key] = text_value(value) or { return none } }
			return RemoteConnectionOptions{ kind: .docker, container_id: container_id or { return none }, name: name or { return none }, remote_user: user or { return none }, upload_binary_over_docker_exec: false, use_podman: use_podman or { return none }, remote_env: environment }
		}
	}
}

// Rust: persistence.rs:2805
pub fn remote_identity_columns(identity ?RemoteConnectionIdentity) RemoteIdentityColumns {
	if value := identity {
		return RemoteIdentityColumns{
			kind: value.kind.serialize()
			host: value.host.clone()
			user: value.user
			port: if value.kind == .ssh {
				value.port
			} else {
				none
			}
		}
	}
	return RemoteIdentityColumns{}
}

// Rust: persistence.rs:2842
pub fn remote_identity_from_columns(kind ?string, host ?string, user ?string, port ?u16) ?DecodedIdentity {
	text := kind or { return DecodedIdentity{} }
	hostname := host or { return none }
	connection_kind := remote_connection_kind(text) or { return none }
	if connection_kind == .docker && user == none { return none }
	return DecodedIdentity{
		identity: RemoteConnectionIdentity{
			kind: connection_kind
			host: hostname
			user: user
			port: if connection_kind == .ssh {
				port
			} else {
				none
			}
		}
	}
}

fn identity_bindings(columns &RemoteIdentityColumns) []SqlValue {
	return [sql_optional_text(columns.kind), sql_optional_text(columns.host),
		sql_optional_text(columns.user), sql_optional_u16(columns.port)]
}

fn same_identity(a &?RemoteConnectionIdentity, b &?RemoteConnectionIdentity) bool {
	if left := *a {
		if right := *b {
			return left.kind == right.kind && left.host == right.host && left.user == right.user && left.port == right.port
		}
		return false
	}
	return *b == none
}

fn location_identity(location SerializedWorkspaceLocation) ?RemoteConnectionIdentity {
	if remote := location.remote { return remote.identity() }
	return none
}

// IP host classification belongs to the imported remote model. It is retained
// here solely to serialize the model's externally tagged host enum correctly.
fn is_ip_address(host string) bool {
	if host.contains(':') {
		if host.contains('%') || host.contains('[') || host.contains(']') { return false }
		net.canonical_ipv6(host) or { return false }
		return true
	}
	parts := host.split('.')
	if parts.len != 4 { return false }
	for part in parts {
		if part.len == 0 || part.len > 3 || (part.len > 1 && part[0] == `0`) { return false }
		for ch in part { if ch < `0` || ch > `9` { return false } }
		if part.int() > 255 { return false }
	}
	return true
}

fn normalize_ssh_host(host string) (string, bool) {
	if !is_ip_address(host.clone()) { return host.clone(), false }
	if host.contains(':') {
		canonical := net.canonical_ipv6(host.clone()) or { return host.clone(), false }
		return canonical, true
	}
	return host.clone(), true
}
