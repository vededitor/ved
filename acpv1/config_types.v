// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub enum AgentConfigValueKind {
	value_id
	boolean
}

pub struct AgentConfigOptionValue implements IClone {
pub:
	kind     AgentConfigValueKind
	value_id string
	boolean  bool
}

pub struct AgentDefaultSettings implements IClone {
pub:
	mode           ?string
	config_options map[string]AgentConfigOptionValue
}

// SettingsStore is outside this source. The host supplies its current snapshot
// and calls update_settings when its observation subscription fires.
pub struct SettingsSnapshot implements IClone {
pub:
	available bool
	agents    map[string]AgentDefaultSettings
}

pub struct DefaultsSubscription implements IClone {
pub:
	agent_id string
	active   bool
}

pub struct AcpConnectionDefaults implements IClone {
pub mut:
	mode_value    ?string
	config_values map[string]AgentConfigOptionValue
	subscription  DefaultsSubscription
}

// These cells have one canonical owner in AcpConnection. Public facades carry
// cell IDs rather than cloning Rust Rc<RefCell<_>> into disconnected copies.
pub struct ConfigOptions implements IClone {
pub mut:
	id       u64
	options  []json2.Any
	revision u64
}

pub struct SessionModeState implements IClone {
pub mut:
	current_mode_id string
	available_modes []json2.Any
}

pub struct SessionConfigState {
pub:
	mode_id   ?u64
	config_id ?u64
}

pub struct AcpSessionModes implements IClone {
pub:
	session_id string
	cell_id    u64
}

pub struct AcpSessionConfigOptions implements IClone {
pub:
	session_id string
	cell_id    u64
	read_only  bool
}

pub struct ConfigWatch {
pub:
	cell_id  u64
	revision u64
}

pub enum ConfigOperationKind {
	set_option
	set_mode
}

pub struct ConfigOperation implements IClone {
pub mut:
	kind        ConfigOperationKind
	cell_id     u64
	request_id  u64
	old_mode    string
	done        bool
	failure     ?string
	rpc_failure ?RpcFailure
	result      []json2.Any
}

pub struct ConfigOperationPoll implements IClone {
pub:
	ready   bool
	options []json2.Any
}

pub struct DefaultAttempt implements IClone {
pub:
	config_id string
	state     []json2.Any
}

pub struct DefaultConfigOperation implements IClone {
pub mut:
	session_id string
	cell_id    u64
	attempts   []DefaultAttempt
	waiting    ?u64
	done       bool
	cancelled  bool
}

pub struct AcpSessionList {}

pub enum SessionListUpdateKind {
	refresh
	session_info
}

pub struct SessionListUpdate implements IClone {
pub:
	kind       SessionListUpdateKind
	session_id string
	info       json2.Any = json2.Null{}
}

// A clone of the Rust async-channel Receiver consumes from this same queue.
pub struct SessionListWatch {}

pub struct AgentSessionListRequest implements IClone {
pub:
	cwd    ?string
	cursor ?string
}

pub struct AgentSessionInfo implements IClone {
pub:
	session_id string
	work_dirs  []string
	title      ?string
	updated_at ?string
	created_at ?string
	meta       ?json2.Any
}

pub struct AgentSessionListResponse implements IClone {
pub:
	sessions    []AgentSessionInfo
	next_cursor ?string
	meta        ?json2.Any
}

pub enum SessionListOperationKind {
	list
	delete
}

pub struct SessionListOperation implements IClone {
pub mut:
	kind        SessionListOperationKind
	done        bool
	failure     ?string
	rpc_failure ?RpcFailure
	response    AgentSessionListResponse
}

pub struct SessionListPoll implements IClone {
pub:
	ready    bool
	response AgentSessionListResponse
}

pub struct SessionDirectories implements IClone {
pub:
	cwd                    string
	additional_directories []string
}

pub enum McpConfigurationKind {
	custom
	extension
	http
}

// Adapter input for project::context_server_store. Only fields read by this
// source are required. No server is invented when the host has supplied none.
pub struct McpConfiguration implements IClone {
pub:
	name    string
	kind    McpConfigurationKind
	path    string
	args    []string
	env     map[string]string
	url     string
	headers map[string]string
}
