// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

import sync.arc

#flag -I @VMODROOT/modules/remote/remoteclient
#include "remoteclient_native.h"

fn C.zrc_lock()
fn C.zrc_unlock()
fn C.zrc_next_identifier() u64

pub const max_missed_heartbeats = 5
pub const max_reconnect_attempts = 3
pub const heartbeat_interval_ms = u64(5000)
pub const heartbeat_timeout_ms = u64(5000)

pub enum RemoteOs {
	linux
	macos
	windows
}

pub fn (value RemoteOs) as_str() string {
	return match value {
		.linux { 'linux' }
		.macos { 'macos' }
		.windows { 'windows' }
	}
}

pub fn (value RemoteOs) is_windows() bool { return value == .windows }

pub fn (value RemoteOs) display_name() string {
	return match value {
		.linux { 'Linux' }
		.macos { 'macOS' }
		.windows { 'Windows' }
	}
}

pub fn (value RemoteOs) str() string { return value.as_str() }

pub enum RemoteArch {
	x86_64
	aarch64
}

pub fn (value RemoteArch) as_str() string {
	return if value == .x86_64 { 'x86_64' } else { 'aarch64' }
}

pub fn (value RemoteArch) str() string { return value.as_str() }

pub struct RemotePlatform implements Copy {
pub mut:
	os   RemoteOs
	arch RemoteArch
}

pub enum PathStyle {
	unix
	windows
}

pub enum Interactive {
	yes
	no
}

pub enum ReleaseChannel {
	stable
	preview
	nightly
	dev
}

pub enum ConnectionKind {
	ssh
	wsl
	docker
}

pub enum IdentifierKind {
	setup
	workspace
}

pub struct ConnectionIdentifier implements Copy {
pub mut:
	kind IdentifierKind
	id   i64
}

pub fn setup_identifier() ConnectionIdentifier {
	return ConnectionIdentifier{ kind: .setup, id: i64(C.zrc_next_identifier()) }
}

pub fn (value ConnectionIdentifier) to_string(channel ReleaseChannel) string {
	prefix := if channel == .stable { '' } else { '${channel}-' }
	return '${prefix}${value.kind}-${value.id}'
}

pub struct CommandTemplate implements Owned, IClone {
pub mut:
	program string
	args    []string
	env     map[string]string
}

pub struct PortForward implements Owned, IClone {
pub:
	local_port  u16
	host        string
	remote_port u16
}

pub struct SocketAddress implements Owned, IClone {
pub:
	host      string
	port      u16
	ipv6      bool
	flow_info u32
	scope_id  u32
}

// The command enum/codec is in the sibling remote::command module.
pub struct RemoteCommand implements Owned, IClone {
pub:
	encoded []u8
}

pub struct StdioCommand implements Owned, IClone {
pub:
	command CommandTemplate
	input   []u8
}

pub struct RemoteConnectionOptions implements Owned, IClone, Drop {
pub mut:
	kind         ConnectionKind
	host_name    string
	username     ?string
	port         ?u16
	nickname     ?string
	distro       string
	user         ?string
	remote_user  string
	name         string
	container_id string
	use_podman   bool
	// Sibling SSH/WSL/Docker fields participate in equality and round-trip here.
	extra_identity string
}

@[markused]
pub fn (mut value RemoteConnectionOptions) drop() {
	value.host_name = ''
	value.username = none
	value.nickname = none
	value.distro = ''
	value.user = none
	value.remote_user = ''
	value.name = ''
	value.container_id = ''
	value.extra_identity = ''
}

pub fn (value &RemoteConnectionOptions) host_key() string {
	return match value.kind {
		.ssh {
			'ssh:${value.username or { '' }}@${value.host_name}:${if port := value.port {
				port.str()
			} else {
				''
			}}'
		}
		.wsl { 'wsl:${value.user or { '' }}@${value.distro}' }
		.docker { 'docker:${value.remote_user}@${value.name}:${value.container_id}' }
	}
}

pub fn (value &RemoteConnectionOptions) display_name() string {
	return match value.kind {
		.ssh {
			if nickname := value.nickname { nickname.clone() } else { value.host_name.clone() }
		}
		.wsl { value.distro.clone() }
		.docker {
			if value.use_podman { '[podman] ${value.name}' } else { value.name.clone() }
		}
	}
}

pub fn (value &RemoteConnectionOptions) connection_type() string {
	return match value.kind {
		.ssh { 'ssh' }
		.wsl { 'wsl' }
		.docker {
			if value.use_podman { 'podman' } else { 'docker' }
		}
	}
}

pub fn (value &'a RemoteConnectionOptions) host['a]() &'a string {
	return match value.kind {
		.ssh { &value.host_name }
		.wsl { &value.distro }
		.docker { &value.name }
	}
}

pub fn from_ssh(options RemoteConnectionOptions) RemoteConnectionOptions {
	mut result := options
	result.kind = .ssh
	return result
}

pub fn from_wsl(options RemoteConnectionOptions) RemoteConnectionOptions {
	mut result := options
	result.kind = .wsl
	return result
}

fn (value &RemoteConnectionOptions) pool_key() string {
	// Length delimiters retain absent/empty distinctions without a lossy host-key cache.
	mut fields := [int(value.kind).str(), value.host_name.clone(), value.distro.clone(),
		value.remote_user.clone(), value.name.clone(), value.container_id.clone(),
		value.use_podman.str(), value.extra_identity.clone()]
	fields << if text := value.username { '1${text}' } else { '0' }
	fields << if text := value.nickname { '1${text}' } else { '0' }
	fields << if text := value.user { '1${text}' } else { '0' }
	fields << if port := value.port { '1${port}' } else { '0' }
	mut key := ''
	for field in fields { key += '${field.len}:${field}' }
	return key
}

pub struct NativeResource implements Owned, Drop {
pub mut:
	id      u64
	name    string
	pointer voidptr              = unsafe { nil }
	release fn (&NativeResource) = no_release
}

fn no_release(_ &NativeResource) {}

@[markused]
pub fn (mut value NativeResource) drop() {
	value.release(&value)
	unsafe { value.name.free() }
}

pub struct NativeHandle implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource]
}

pub fn native_handle(value NativeResource) NativeHandle {
	return NativeHandle{ owner: arc.new(value) }
}

pub fn (value &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: value.owner.clone() }
}

@[markused]
pub fn (mut value NativeHandle) drop() { value.owner.drop() }

pub fn (value &'a NativeHandle) resource['a]() &'a NativeResource { return value.owner.get() }

pub fn (value &NativeHandle) strong_count() u64 { return value.owner.strong_count() }

pub enum PayloadKind {
	absent
	ack
	remote_started
	flush_buffered_messages
	ping
	shutdown_remote_server
	rpc_error
	end_stream
	message
}

pub struct Envelope implements Owned, IClone, Drop {
pub mut:
	id                     u32
	responding_to          ?u32
	ack_id                 ?u32
	kind                   PayloadKind
	type_name              string
	expected_response_type string
	body                   []u8
	error_message          string
	resources              []NativeHandle
}

@[markused]
pub fn (mut value Envelope) drop() {
	value.type_name = ''
	value.expected_response_type = ''
	value.body = []u8{}
	value.error_message = ''
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []NativeHandle{}
}

pub fn envelope(kind PayloadKind, name string) Envelope {
	return Envelope{ kind: kind, type_name: name }
}

pub enum PollStatus {
	pending
	ready
	closed
}

pub enum EventKind {
	disconnected
	reconnected
}

pub struct RemoteEvent implements Copy {
pub:
	kind               EventKind
	server_not_running bool
}

pub struct Telemetry implements Owned, IClone {
pub mut:
	name              string
	connection_type   string
	remote_os         string
	remote_os_version ?string
	remote_arch       string
	remote            bool = true
}
