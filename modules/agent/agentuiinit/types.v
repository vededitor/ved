// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

import modules.foundation.utilcore

pub const default_thread_title = 'New Agent Thread'
pub const parallel_agent_layout_backfill_key = 'parallel_agent_layout_backfilled'
// Pinned crates/agent/src/agent.rs:3235 imports this exact AgentId value.
pub const zed_agent_id = 'Zed Agent'

pub enum AgentThreadSource {
	agent_panel
	git_panel
	sidebar
}

pub fn (source AgentThreadSource) as_str() string {
	return match source {
		.agent_panel { 'agent_panel' }
		.git_panel { 'git_panel' }
		.sidebar { 'sidebar' }
	}
}

pub enum SidebarSide {
	left
	right
}

pub fn agent_sidebar_side(mut host SettingsHost) string {
	settings := host.agent_settings()
	return match settings.sidebar_side {
		.left { 'left' }
		.right { 'right' }
	}
}

pub struct Path implements Owned, IClone, Drop {
pub mut:
	display string
	native  []Handle
}

pub fn (mut path Path) drop() {
	unsafe {
		path.display.free()
		path.native.free()
	}
	path.display = ''
}

pub struct RelativePath implements Owned, IClone, Drop {
pub mut:
	value  string
	native []Handle
}

pub fn (mut path RelativePath) drop() {
	unsafe {
		path.value.free()
		path.native.free()
	}
	path.value = ''
}

pub struct ProjectPath implements Owned, IClone, Drop {
pub mut:
	worktree_id u64
	path        RelativePath
}

pub fn (mut path ProjectPath) drop() { path.path.drop() }

pub enum ImageKind {
	uri
	path
}

pub struct ImageSource implements Owned, IClone {
pub:
	kind  ImageKind
	uri   string
	paths []Path
}

pub enum PathStyle {
	posix
	windows
}

pub struct Entry implements Copy {
pub:
	is_file               bool
	is_dir                bool
	canonical_path_exists bool
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

/// Action to authorize a tool call with a specific permission option.
/// This is used by the permission granularity dropdown to authorize tool calls.
pub struct AuthorizeToolCall implements Owned, IClone {
pub:
	/// The tool call ID to authorize.
	tool_call_id string
	request_id   ?string
	session_id   ?string
	/// The permission option ID to use.
	option_id string
	/// The kind of permission option (serialized as string).
	option_kind string
}

/// Action to select a permission granularity option from the dropdown.
/// This updates the selected granularity without triggering authorization.
pub struct SelectPermissionGranularity implements Owned, IClone {
pub:
	/// The tool call ID for which to select the granularity.
	tool_call_id string
	request_id   ?string
	session_id   ?string
	/// The index of the selected granularity option.
	index u64
}

/// Action to toggle a command pattern checkbox in the permission dropdown.
pub struct ToggleCommandPattern implements Owned, IClone {
pub:
	/// The tool call ID for which to toggle the pattern.
	tool_call_id string
	request_id   ?string
	session_id   ?string
	/// The index of the command pattern to toggle.
	pattern_index u64
}

/// Creates a new conversation thread, optionally based on an existing thread.
pub struct NewThread implements Copy {}

/// Creates a new external agent conversation thread.
pub struct NewExternalAgentThread implements Owned, IClone {
pub:
	/// The agent id to use for the conversation.
	agent string
}

pub struct NewNativeAgentThreadFromSummary implements Owned, IClone {
pub:
	from_session_id string
}

pub enum AgentKind {
	native_agent
	custom
	stub
}

pub struct Agent implements Owned, IClone {
pub:
	kind      AgentKind
	custom_id string
}

pub fn agent_from(id string, test_support bool) Agent {
	if id == zed_agent_id { return Agent{} }
	if test_support && id == 'stub' { return Agent{ kind: .stub } }
	return Agent{ kind: .custom, custom_id: id }
}

pub fn (agent &Agent) id() string {
	return match agent.kind {
		.native_agent { zed_agent_id.clone() }
		.custom { agent.custom_id.clone() }
		.stub { 'stub'.to_owned() }
	}
}

pub fn (agent &Agent) is_native() bool { return agent.kind == .native_agent }

pub fn (agent &Agent) label() string {
	return match agent.kind {
		.native_agent { 'Zed Agent'.to_owned() }
		.custom { agent.custom_id.clone() }
		.stub { 'Stub Agent'.to_owned() }
	}
}

pub enum IconName {
	sparkle
}

pub fn (agent &Agent) icon() ?IconName {
	if agent.kind == .custom { return .sparkle }
	return none
}

pub interface AgentServerHost {
mut:
	native_agent_server(fs Handle, thread_store Handle) Handle
	custom_agent_server(id string) Handle
	stub_agent_server() Handle
}

pub fn (agent &Agent) server(fs Handle, thread_store Handle, mut host AgentServerHost) Handle {
	mut fs_owner := fs
	defer { fs_owner.drop() }
	mut store_owner := thread_store
	defer { store_owner.drop() }
	return match agent.kind {
		.native_agent { host.native_agent_server(fs_owner.clone(), store_owner.clone()) }
		.custom { host.custom_agent_server(agent.custom_id.clone()) }
		.stub { host.stub_agent_server() }
	}
}

pub fn deserialize_external_agent_id(value &utilcore.Json, test_support bool) !string {
	// Serde's untagged enum tries the legacy Agent representation before AgentId.
	if value.kind == .string {
		if value.text in ['native_agent', 'NativeAgent', 'TextThread'] {
			return zed_agent_id.clone()
		}
		return value.text.clone()
	}
	if value.kind == .object && value.properties.len == 1 {
		for variant, payload in value.properties {
			if variant in ['native_agent', 'NativeAgent', 'TextThread'] && payload.kind == .null {
				return zed_agent_id.clone()
			}
			if test_support && variant == 'stub' && payload.kind == .null {
				return 'stub'.to_owned()
			}
			if variant in ['custom', 'Custom'] && payload.kind == .object {
				if name := payload.properties['name'] {
					if name.kind == .string { return name.text.clone() }
				}
			}
		}
	}
	return error('data did not match any variant of untagged enum AgentIdOrLegacyAgent')
}

pub fn (agent &Agent) to_json() utilcore.Json {
	return match agent.kind {
		.native_agent { utilcore.Json{ kind: .string, text: 'native_agent' } }
		.stub { utilcore.Json{ kind: .string, text: 'stub' } }
		.custom {
			utilcore.Json{ kind: .object, properties: {
				'custom': utilcore.Json{ kind: .object, properties: {
					'name': utilcore.Json{ kind: .string, text: agent.custom_id.clone() }
				} }
			} }
		}
	}
}

/// Content to initialize new external agent with.
pub type AgentInitialContent = ThreadSummary | ContentBlock | FromExternalSource

pub struct ThreadSummary implements Owned {
pub:
	session_id string
	title      ?string
}

pub struct ContentBlock implements Owned {
pub:
	blocks      []Handle
	auto_submit bool
}

pub struct ExternalSourcePrompt implements Owned {
pub:
	native Handle @[required]
}

pub struct FromExternalSource implements Owned {
pub:
	prompt ExternalSourcePrompt @[required]
}

pub fn initial_content_from(prompt ExternalSourcePrompt) AgentInitialContent {
	return FromExternalSource{ prompt: prompt }
}

/// Opens the profile management interface for configuring agent tools and settings.
pub struct ManageProfiles implements Owned, IClone {
pub:
	customize_tools ?string
}

pub fn customize_tools(profile_id string) ManageProfiles {
	return ManageProfiles{ customize_tools: profile_id }
}

// The imported action/schema adapter applies these source derive rules.
pub struct ActionSchema implements IClone {
pub:
	namespace           string
	name                string
	unit                bool
	deny_unknown_fields bool
	fields              []string
	optional_fields     []string
}

pub fn action_schemas() []ActionSchema {
	return [
		ActionSchema{ namespace: 'agent', name: 'AuthorizeToolCall', deny_unknown_fields: true, fields: [
			'tool_call_id',
			'request_id',
			'session_id',
			'option_id',
			'option_kind',
		], optional_fields: [
			'request_id',
			'session_id',
		] },
		ActionSchema{ namespace: 'agent', name: 'SelectPermissionGranularity', deny_unknown_fields: true, fields: [
			'tool_call_id',
			'request_id',
			'session_id',
			'index',
		], optional_fields: [
			'request_id',
			'session_id',
		] },
		ActionSchema{ namespace: 'agent', name: 'ToggleCommandPattern', deny_unknown_fields: true, fields: [
			'tool_call_id',
			'request_id',
			'session_id',
			'pattern_index',
		], optional_fields: [
			'request_id',
			'session_id',
		] },
		ActionSchema{ namespace: 'agent', name: 'NewThread', unit: true, deny_unknown_fields: true },
		ActionSchema{ namespace: 'agent', name: 'NewExternalAgentThread', deny_unknown_fields: true, fields: ['agent'] },
		ActionSchema{ namespace: 'agent', name: 'NewNativeAgentThreadFromSummary', deny_unknown_fields: true, fields: ['from_session_id'] },
		ActionSchema{ namespace: 'agent', name: 'ManageProfiles', deny_unknown_fields: true, fields: ['customize_tools'], optional_fields: ['customize_tools'] },
	]
}

pub fn humanize_token_count(count u64) string {
	if count <= 999 { return count.str() }
	if count <= 9999 {
		thousands := count / 1000
		hundreds := (count % 1000 + 50) / 100
		if hundreds == 0 { return '${thousands}k' }
		if hundreds == 10 { return '${thousands + 1}k' }
		return '${thousands}.${hundreds}k'
	}
	if count <= 999999 { return '${(count + 500) / 1000}k' }
	if count <= 9999999 {
		millions := count / 1000000
		hundred_thousands := (count % 1000000 + 50000) / 100000
		if hundred_thousands == 0 { return '${millions}M' }
		if hundred_thousands == 10 { return '${millions + 1}M' }
		return '${millions}.${hundred_thousands}M'
	}
	return '${(count + 500000) / 1000000}M'
}
