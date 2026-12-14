// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Source: crates/workspace/src/persistence.rs.
module workspacepersistence

import modules.workspace.workspace

// Reuse the workspace DTOs whose fields have exactly the source semantics.
// Rich persistence-only records retain optional columns that the older workspace
// projection intentionally does not expose.
pub type WorkspaceId = workspace.WorkspaceId
pub type SerializedItem = workspace.SerializedItem
pub type Bounds = workspace.Bounds

pub const max_query_placeholders = 32000
pub const default_window_bounds_key = 'default_window_bounds'
pub const default_dock_state_key = 'default_dock_state'

pub enum Axis {
	horizontal
	vertical
}

pub enum WindowState {
	windowed
	maximized
	fullscreen
}

pub enum PathStyle {
	windows
	unix
}

pub enum RemoteConnectionKind {
	ssh
	wsl
	docker
}

pub enum BreakpointState {
	enabled
	disabled
}

pub enum ToolchainScopeKind {
	subproject
	project
	global
}

pub struct SerializedAxis {
pub:
	value Axis
}

pub struct WindowBounds {
pub:
	state  WindowState
	bounds Bounds
}

pub struct SerializedWindowBounds {
pub:
	value WindowBounds
}

pub struct WindowBoundsJson {
pub:
	state  WindowState
	x      i32
	y      i32
	width  i32
	height i32
}

pub struct SerializedPixels {
pub:
	value f32
}

pub struct Bookmark implements IClone {
pub:
	row   u32
	label string
}

pub struct BreakpointStateWrapper {
pub:
	value BreakpointState
}

pub struct Breakpoint implements IClone {
pub:
	position      u32
	message       ?string
	condition     ?string
	hit_condition ?string
	state         BreakpointState
}

pub struct SourceBreakpoint implements IClone {
pub:
	row           u32
	path          string
	message       ?string
	condition     ?string
	hit_condition ?string
	state         BreakpointState
}

pub struct SerializedPathList implements IClone {
pub:
	paths string
	order string
}

pub struct PathListColumns implements IClone {
pub:
	value SerializedPathList
}

pub struct PathList implements IClone {
pub:
	paths []string
	order []u64
}

pub struct SshPortForward implements IClone {
pub:
	local_host  ?string
	local_port  u16
	remote_host ?string
	remote_port u16
}

pub struct RemoteConnectionOptions implements IClone {
pub:
	kind                           RemoteConnectionKind
	host                           string
	host_is_ip                     bool
	user                           ?string
	port                           ?u16
	password                       ?string
	args                           ?[]string
	port_forwards                  ?[]SshPortForward
	connection_timeout             ?u16
	nickname                       ?string
	upload_binary_over_ssh         bool
	distro_name                    string
	container_id                   string
	name                           string
	remote_user                    string
	upload_binary_over_docker_exec bool
	use_podman                     bool
	remote_env                     map[string]string
}

pub struct SerializedWorkspaceLocation implements IClone {
pub:
	remote ?RemoteConnectionOptions
}

pub struct RemoteConnectionIdentity implements IClone {
pub:
	kind RemoteConnectionKind
	host string
	user ?string
	port ?u16
}

pub struct RemoteIdentityColumns implements IClone {
pub:
	kind ?string
	host ?string
	user ?string
	port ?u16
}

// An outer missing value means corrupt data; identity == none means local.
pub struct DecodedIdentity implements IClone {
pub:
	identity ?RemoteConnectionIdentity
}

pub struct DockData implements IClone {
pub:
	visible      bool
	active_panel ?string
	zoom         bool
}

pub struct DockStructure implements IClone {
pub:
	left   DockData
	right  DockData
	bottom DockData
}

pub struct SerializedPaneGroup implements IClone {
pub:
	is_group bool
	axis     SerializedAxis
	flexes   ?[]f32
	children []SerializedPaneGroup
	pane     SerializedPane
}

pub struct Toolchain implements IClone {
pub:
	name          string
	path          string
	language_name string
	// Canonical, validated serde_json-compatible JSON, not an opaque host result.
	as_json string = 'null'
}

pub struct ToolchainScope implements IClone {
pub:
	kind                   ToolchainScopeKind
	worktree_root_path     string
	relative_worktree_path string
}

pub struct ScopedToolchains implements IClone {
pub:
	scope      ToolchainScope
	toolchains []Toolchain
}

pub struct SavedToolchain implements IClone {
pub:
	toolchain              Toolchain
	worktree_root_path     string
	relative_worktree_path string
}

pub struct SerializedWorkspace implements IClone {
pub:
	id                        WorkspaceId
	location                  SerializedWorkspaceLocation
	paths                     PathList
	identity_paths            ?PathList
	center_group              SerializedPaneGroup
	window_bounds             ?SerializedWindowBounds
	centered_layout           bool
	display                   ?string
	docks                     DockStructure
	session_id                ?string
	bookmarks                 map[string][]Bookmark
	breakpoints               map[string][]SourceBreakpoint
	user_toolchains           []ScopedToolchains
	recent_navigation_history []string
	window_id                 ?u64
	path_style                PathStyle
}

pub struct SessionWorkspace implements IClone {
pub:
	workspace_id WorkspaceId
	location     SerializedWorkspaceLocation
	paths        PathList
	window_id    ?u64
}

pub struct SerializedProjectGroup implements IClone {
pub:
	path_list SerializedPathList
	location  SerializedWorkspaceLocation
	expanded  bool = true
}

pub struct MultiWorkspaceState implements IClone {
pub:
	active_workspace_id ?WorkspaceId
	sidebar_open        bool
	project_groups      []SerializedProjectGroup
	sidebar_state       ?string
}

pub struct SerializedMultiWorkspace implements IClone {
pub:
	active_workspace SessionWorkspace
	state            MultiWorkspaceState
}

pub struct ProjectGroupKey implements IClone {
pub:
	host  ?RemoteConnectionOptions
	paths PathList
}

pub struct RecentWorkspace implements IClone {
pub:
	workspace_id   WorkspaceId
	location       SerializedWorkspaceLocation
	paths          PathList
	identity_paths PathList
	path_style     ?PathStyle
	// UTC seconds and subsecond precision, including malformed-date fallbacks.
	timestamp UtcTimestamp
}

pub struct RecentWorkspaceRow implements IClone {
pub:
	id                   WorkspaceId
	paths                PathList
	identity_paths       ?PathList
	remote_connection_id ?u64
	session_id           ?string
	path_style           ?PathStyle
	timestamp            UtcTimestamp
}

pub struct SessionWorkspaceRow implements IClone {
pub:
	id                   WorkspaceId
	paths                PathList
	window_id            ?u64
	remote_connection_id ?u64
}

pub struct TrustedPathGroup implements IClone {
pub:
	identity ?RemoteConnectionIdentity
	paths    []string
}

pub struct TrustedPathRow implements IClone {
pub:
	path    ?string
	columns RemoteIdentityColumns
}

pub struct ParentGroup {
pub:
	group_id i64
	position u64
}

pub struct NativeWindowState implements IClone {
pub:
	display ?string
	state   ?[]u8
}

pub fn local_path_style() PathStyle {
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

// Rust: persistence.rs:3030
pub fn serialize_path_style(style PathStyle) string {
	return match style {
		.windows { 'windows' }
		.unix { 'unix' }
	}
}

// Rust: persistence.rs:3037
pub fn deserialize_path_style(value string) ?PathStyle {
	return match value {
		'windows' { PathStyle.windows }
		'unix' { PathStyle.unix }
		else { none }
	}
}

// UTC retains nanoseconds for the Utc::now fallback on malformed stored dates.
pub struct UtcTimestamp {
pub:
	seconds     i64
	nanoseconds u32
}

pub fn (a UtcTimestamp) is_after(b UtcTimestamp) bool {
	return a.seconds > b.seconds || (a.seconds == b.seconds && a.nanoseconds > b.nanoseconds)
}

pub fn (older UtcTimestamp) at_least_seconds_before(newer UtcTimestamp, duration i64) bool {
	delta := newer.seconds - older.seconds
	return delta > duration || (delta == duration && newer.nanoseconds >= older.nanoseconds)
}

// Pane item DTOs are shared; the persistence pinned count retains Rust usize width.
pub struct SerializedPane implements IClone {
pub:
	items        []SerializedItem
	active       bool
	pinned_count u64
}
