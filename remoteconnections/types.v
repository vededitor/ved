// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

import sync.arc

pub enum PathStyle { unix windows }
pub enum PathEncoding { unix_bytes windows_utf16 }

// The native path adapter owns OS-native bytes/code units, including non-UTF-8
// paths. Only the required conversion service interprets this representation.
pub struct Path implements IClone {
pub:
	encoding PathEncoding
	bytes []u8
}

pub struct PathWithPosition implements IClone {
pub:
	path Path
	row ?u32
	column ?u32
}

pub struct HostName implements IClone { pub: value string }
pub struct PortForward implements IClone { pub: local_host ?string; local_port u16; remote_host ?string; remote_port u16 }
pub struct SshConnection implements IClone {
pub:
	host string
	username ?string
	port ?u16
	nickname ?string
	upload_binary_over_ssh ?bool
	args []string
	port_forwards ?[]PortForward
}
pub struct WslConnection implements IClone { pub: distro_name string; user ?string }
pub struct DevContainerConnection implements IClone {
pub:
	name ?string
	remote_user ?string
	container_id string
	use_podman bool
	remote_env map[string]string
}
pub struct SshConnectionOptions implements IClone {
pub mut:
	host HostName
	username ?string
	port ?u16
	password ?string
	nickname ?string
	upload_binary_over_ssh bool
	args ?[]string
	port_forwards ?[]PortForward
}
pub struct WslConnectionOptions implements IClone { pub: distro_name string; user ?string }
pub struct DockerConnectionOptions implements IClone {
pub:
	name ?string
	remote_user ?string
	container_id string
	upload_binary_over_docker_exec bool
	use_podman bool
	remote_env map[string]string
}
pub type Connection = SshConnection | WslConnection | DevContainerConnection
pub type RemoteConnectionOptions = SshConnectionOptions | WslConnectionOptions | DockerConnectionOptions

pub struct RemoteSettings implements IClone {
pub:
	ssh []SshConnection
	wsl []WslConnection
	/// Whether to read ~/.ssh/config for ssh connection sources.
	read_ssh_config bool
}
pub struct SettingsContent implements IClone {
pub:
	ssh_connections ?[]SshConnection
	wsl_connections ?[]WslConnection
	read_ssh_config ?bool
}

pub interface SettingsAdapters {
	parse_host(string) HostName
	host_to_string(&HostName) string
	ssh_options(SshConnection) SshConnectionOptions
	wsl_options(WslConnection) WslConnectionOptions
}

pub interface NativeOwner { mut: drop() }

// GPUI Entity and Arc<AppState> share native identity and captured resources.
pub struct Entity implements Drop {
pub:
	id u64
mut:
	owners []NativeOwner
}
pub fn entity(id u64, owner NativeOwner) arc.Arc[Entity] { return arc.new(Entity{ id: id, owners: [owner] }) }
@[markused]
fn (mut value Entity) drop() {
	for value.owners.len > 0 { drop_owned(value.owners.pop()) }
	unsafe { value.owners.free() }
}

pub struct Window implements Copy { pub: id u64 }
pub struct OpenOptions implements IClone {
pub:
	requesting_window ?Window
	visible ?bool
	native []u8
}
pub struct ExistingWorkspace {
pub:
	window Window
	workspace arc.Arc[Entity]
	visible bool
}
pub struct WorkspacePosition implements IClone {
pub:
	display ?u64
	window_bounds ?Bounds
	centered_layout bool
}
pub struct Bounds implements Copy { pub: x f32; y f32; width f32; height f32 }
pub struct WindowOptions implements IClone { pub mut: bounds ?Bounds; native []u8 }
pub enum ConnectionState { connecting reconnecting connected disconnected }
pub enum Interactive { no yes }
pub struct Command {
pub:
	program string
	args []string
	env map[string]string
}
pub struct ExitStatus implements Copy { pub: success bool }
pub struct EncryptedPassword { pub: encrypted []u8 }

pub interface RemoteConnection {
	path_style() PathStyle
	build_command(?string, []string, map[string]string, ?Path, ?u64, Interactive) !Command
mut:
	drop()
}
pub struct RemoteConnectionState implements Drop {
mut:
	connections []RemoteConnection
}
pub fn remote_connection(connection RemoteConnection) arc.Arc[RemoteConnectionState] {
	return arc.new(RemoteConnectionState{ connections: [connection] })
}
fn (connection &RemoteConnectionState) native() &RemoteConnection { return &connection.connections[0] }
@[markused]
fn (mut connection RemoteConnectionState) drop() {
	for connection.connections.len > 0 { drop_owned(connection.connections.pop()) }
	unsafe { connection.connections.free() }
}

pub struct Item {
pub:
	native arc.Arc[Entity]
	is_editor bool
}
pub enum OpenItemStatus { missing opened failed }
pub struct OpenItemResult {
pub:
	status OpenItemStatus
	message string
pub mut:
	items []Item
}
pub struct OpenItems { pub mut: values []OpenItemResult }
pub struct ItemSlot { pub mut: items []Item }
pub struct OpenedProject { pub mut: items []ItemSlot }
// A concrete result carrier keeps native Future destruction monomorphic even
// though its payload itself is an Arc owner.
pub struct Connected { pub mut: connections []arc.Arc[RemoteConnectionState] }
pub struct ResolvedPaths { pub mut: paths []Path; positions []PathWithPosition }
pub struct Point implements Copy { pub: row u32; column u32 }

pub interface PathAdapters {
	path_to_utf8(&Path) ?string
	path_to_lossy(&Path) string
	path_from_text(string) Path
	parse_path_position(&string) PathWithPosition
	url_path_to_path(&string, PathStyle) string
}
