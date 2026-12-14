// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed open_listener.rs at 1ee5d079.
module openlistener

pub enum OpenBehavior { default_behavior existing_window prefer_new_window always_new reuse add }
pub enum BehaviorSetting { existing_window new_window }
pub enum WorkspaceMatching { match_exact match_subpaths match_subdirectory no_match }
pub enum RequestKind { none cli_connection focus_app extension agent_panel install_skill dock_menu_action builtin_json_schema setting git_clone git_commit }
pub enum RemoteKind { none ssh wsl }
pub enum CliKind { open set_open_behavior debug_state }
pub enum ResponseKind { exit stderr stdout prompt_open_behavior ping }

pub struct Text implements Owned, IClone {
pub:
	present bool
	value string
}
pub struct Number implements Copy {
pub:
	present bool
	value u32
}
pub struct BehaviorOption implements Copy {
pub:
	present bool
	value OpenBehavior
}
pub struct DiffPair implements Owned, IClone {
pub:
	old_path string
	new_path string
}
pub struct ChannelNotes implements Owned, IClone {
pub:
	channel_id u64
	heading Text
}
pub struct RemoteConnection implements Owned, IClone {
pub mut:
	kind RemoteKind
	host string
	port Number
	username Text
	password Text
	distro_name string
	// Native RemoteSettings retains every additional SshConnectionOptions field.
	settings []string
}
pub struct ParsedUrl implements Owned, IClone {
pub:
	host string
	host_present bool
	username string
	password Text
	port Number
	path string
	serialized string
}
pub struct OpenKind implements Owned {
pub mut:
	tag RequestKind
	text string
	optional_text Text
	index u64
	connections []CliConnection
}
pub struct OpenRequest implements Owned {
pub mut:
	kind OpenKind
	open_paths []string
	diff_paths []DiffPair
	diff_all bool
	dev_container bool
	open_channel_notes []ChannelNotes
	join_channel_present bool
	join_channel u64
	remote_connection RemoteConnection
	open_behavior BehaviorOption
}
pub struct RawOpenRequest implements Owned, IClone {
pub:
	urls []string
	diff_paths []DiffPair
	diff_all bool
	dev_container bool
	wsl Text
	open_behavior BehaviorOption
}
pub struct PathWithPosition implements Owned, IClone {
pub mut:
	path string
	row Number
	column Number
}
pub struct Position implements Copy {
pub:
	present bool
	row u32
	column u32
}
pub struct OpenOptions implements Owned, IClone {
pub mut:
	workspace_matching WorkspaceMatching
	add_dirs_to_sidebar bool
	requesting_window []Native
	wait bool
	env_present bool
	env map[string]string
	open_in_dev_container bool
}
pub struct Location implements Owned, IClone {
pub:
	remote RemoteConnection
}
pub struct ItemResult implements Owned, IClone {
pub mut:
	present bool
	failed bool
	error_text string
	items []Native
}
pub struct OpenResult implements Owned {
pub:
	window Native
pub mut:
	items []ItemResult
}
pub struct CliRequest implements Owned, IClone {
pub:
	kind CliKind
	urls []string
	paths []string
	diff_paths []DiffPair
	diff_all bool
	wait bool
	wsl Text
	open_behavior OpenBehavior
	env_present bool
	env map[string]string
	dev_container bool
	cwd Text
	behavior BehaviorSetting
}
pub struct CliResponse implements Owned, IClone {
pub:
	kind ResponseKind
	status int
	message string
}
pub struct CliConnection implements Owned {
pub mut:
	requests Receiver
pub:
	responses Native
}
pub enum MessageKind { raw cli }
pub struct Message implements Owned, IClone {
pub:
	kind MessageKind
	raw RawOpenRequest
	cli CliRequest
}
pub struct Received implements Owned {
pub:
	present bool
	message Message
}
pub struct WindowSnapshot implements Owned, IClone {
pub:
	owner Native
	multi_workspace bool
}

// Each operation is a native/sibling-module leaf, never a source-local algorithm.
pub enum HostOp {
	parse_url valid_url_host connection_options parse_zed_link decode_skill external_prompt
	url_path_to_path parse_path_position path_file_name is_file is_directory canonicalize
	begin_canonicalize finish_canonicalize workspace_open_paths workspace_weak open_multi_diff
	open_file_diff navigate_positions begin_app_update all_windows window_workspaces project_visibility begin_is_directory
	any_directory load_settings save_cli_behavior default_open_behavior cli_default_open_behavior
	windows_for_location active_window restore_workspace first_open_missing onboarding
	open_new path_list fill_remote_options open_remote subscribe_window_release subscribe_item_release
	wait_release_or_tick send_response activate debug_state_json
	ipc_connect ipc_channel ipc_handshake ipc_receive datagram_connect remove_file datagram_bind
	datagram_receive log_error
}
pub struct HostRequest implements Owned {
pub:
	op HostOp
	text string
	texts []string
	handles []Native
	weak_handles []WeakNative
	paths []PathWithPosition
	diff_pairs []DiffPair
	items []ItemResult
	connection RemoteConnection
	options OpenOptions
	position Position
	response CliResponse
	behavior BehaviorSetting
	// Timeout is 1 second for wait pings; native receive buffers are 1024 bytes.
	number int
}
pub struct HostReply implements Owned {
pub:
	available bool
	boolean bool
	code int
	text string
	texts []string
	handles []Native
	items []ItemResult
	windows []WindowSnapshot
	connection RemoteConnection
	url ParsedUrl
	path PathWithPosition
	request CliRequest
	channel_id u64
	heading Text
	// parse_zed_link: 0=None, 1=Channel, 2=ChannelNotes.
	tag int
}
pub struct Host implements Owned, IClone {
pub:
	owner Native
	request fn (u64, &HostRequest) !HostReply = missing_host
	// Consumes the request (including a unique IPC receiver) and its AppState lease.
	dispatch_open fn (Native, OpenRequest) ! = missing_open_request
	windows bool
}
