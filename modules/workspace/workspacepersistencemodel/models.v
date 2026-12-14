// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistencemodel

import sync.arc

pub type RemoteConnectionId = u64
pub type GroupId = i64
pub type PaneId = i64
pub type ItemId = u64
pub enum RemoteConnectionKind { ssh wsl docker }
pub enum Axis { horizontal vertical }
pub enum PathStyle { unix windows }
pub struct SerializedAxis { pub: axis Axis }

pub fn (kind RemoteConnectionKind) serialize() string {
	return match kind { .ssh { 'ssh' } .wsl { 'wsl' } .docker { 'docker' } }
}
pub fn deserialize_remote_connection_kind(text string) ?RemoteConnectionKind {
	return match text { 'ssh' { RemoteConnectionKind.ssh } 'wsl' { RemoteConnectionKind.wsl }
		'docker' { RemoteConnectionKind.docker } else { return none } }
}

// Opaque, lossless sibling payloads: this source only clones or transports them.
// Their native/Serde interpretation remains the named sibling's responsibility.
pub struct RemoteConnectionOptions implements Owned, IClone { pub: payload []u8 }
pub struct NativePath implements Owned, IClone { pub: bytes []u8 }
pub struct PathList implements Owned, IClone { pub: paths []NativePath order []u64 }
pub struct SerializedPathList implements Owned, IClone { pub: paths string order string }
pub struct SerializedWindowBounds implements Owned, IClone { pub: payload []u8 }
pub struct SerializedBookmark implements Owned, IClone { pub: payload []u8 }
pub struct SourceBreakpoint implements Owned, IClone { pub: payload []u8 }
pub struct ToolchainScope implements Owned, IClone { pub: payload []u8 }
pub struct Toolchain implements Owned, IClone { pub: payload []u8 }
// IndexSet insertion order and uniqueness, within BTreeMap scope order, are
// preserved by the sibling adapter supplying these uninterpreted records.
pub struct ScopedToolchains implements Owned, IClone { pub: scope ToolchainScope entries []Toolchain }
pub struct SerializedWorkspaceLocation implements Owned, IClone { pub: remote ?RemoteConnectionOptions }
pub struct ProjectGroupKey implements Owned, IClone { pub: host ?RemoteConnectionOptions paths PathList }
pub struct SerializedProjectGroupState implements Owned, IClone { pub: key ProjectGroupKey expanded bool }
pub interface PathListCodec {
	serialize(paths &PathList) SerializedPathList
	deserialize(paths &SerializedPathList) PathList
}

/// A workspace entry from a previous session, containing all the info needed
/// to restore it including which window it belonged to (for MultiWorkspace grouping).
pub struct SessionWorkspace implements Owned, IClone {
pub:
	workspace_id i64
	location SerializedWorkspaceLocation
	paths PathList
	window_id ?u64
}

pub fn default_expanded() bool { return true }
pub struct SerializedProjectGroup implements Owned, IClone {
pub:
	path_list SerializedPathList
	location SerializedWorkspaceLocation
	expanded bool = true
}

pub fn project_group_from_group(key &ProjectGroupKey, expanded bool, codec &PathListCodec) SerializedProjectGroup {
	mut location := SerializedWorkspaceLocation{}
	if host := key.host { location = SerializedWorkspaceLocation{remote: host.clone()} }
	return SerializedProjectGroup{path_list: codec.serialize(&key.paths), location: location, expanded: expanded}
}
pub fn (value SerializedProjectGroup) into_restored_state(codec &PathListCodec) SerializedProjectGroupState {
	paths := codec.deserialize(&value.path_list)
	return SerializedProjectGroupState{key: ProjectGroupKey{host: value.location.remote, paths: paths}, expanded: value.expanded}
}
pub fn project_group_key_from(value SerializedProjectGroup, codec &PathListCodec) ProjectGroupKey {
	return value.into_restored_state(codec).key
}

/// Per-window state for a MultiWorkspace, persisted to KVP.
pub struct MultiWorkspaceState implements Owned, IClone {
pub:
	active_workspace_id ?i64
	sidebar_open bool
	// Serde alias: project_group_keys. sidebar_state defaults to None.
	project_groups []SerializedProjectGroup
	sidebar_state ?string
}
/// The serialized state of a single MultiWorkspace window from a previous session:
/// the active workspace to restore plus window-level state (project group keys,
/// sidebar).
pub struct SerializedMultiWorkspace implements Owned, IClone { pub: active_workspace SessionWorkspace state MultiWorkspaceState }

pub struct SerializedWorkspace implements Owned {
pub:
	id i64
	location SerializedWorkspaceLocation
	paths PathList
	/// The workspace's main worktree paths at the time this workspace was saved.
	///
	/// These paths are used for grouping, deduping, and display in recent-workspace
	/// UIs. They are not authoritative for reopening the workspace, because they may
	/// become stale if the repository layout changes after the save. Use `paths` when
	/// reopening the workspace.
	identity_paths ?PathList
	center_group SerializedPaneGroup
	window_bounds ?SerializedWindowBounds
	centered_layout bool
	display ?[16]u8
	docks DockStructure
	session_id ?string
	bookmarks Rows[SerializedBookmark]
	breakpoints Rows[SourceBreakpoint]
	user_toolchains []ScopedToolchains
	recent_navigation_history []NativePath
	window_id ?u64
	path_style PathStyle
}

pub struct SharedText implements Owned, Drop, IClone { mut: core arc.Arc[string] @[required] }
pub fn shared_text(text string) SharedText { return SharedText{core: arc.new(text.clone())} }
pub fn (text &SharedText) clone() SharedText { return SharedText{core: text.core.clone()} }
pub fn (mut text SharedText) drop() { text.core.drop() }
pub fn (text &'a SharedText) view['a]() &'a string { return text.core.get() }
pub fn (text &SharedText) strong_count() u64 { return text.core.strong_count() }
pub fn (text &SharedText) == (other &SharedText) bool { return *text.view() == *other.view() }

pub struct SerializedItem implements Owned, IClone {
pub:
	kind SharedText @[required]
	item_id u64
	active bool
	preview bool
}
pub fn new_item(kind string, item_id u64, active bool, preview bool) SerializedItem {
	return SerializedItem{kind: shared_text(kind), item_id: item_id, active: active, preview: preview}
}
pub fn serialized_item_column_count() uint { return 4 }
pub struct SerializedPane implements Owned, IClone {
pub mut:
	active bool
	children []SerializedItem
	pinned_count uint
}
pub fn new_pane(children []SerializedItem, active bool, pinned_count uint) SerializedPane {
	return SerializedPane{children: children, active: active, pinned_count: pinned_count}
}
pub enum GroupKind { group pane }
pub struct SerializedPaneGroup implements Owned {
pub mut:
	kind GroupKind
	axis SerializedAxis
	flexes ?[]f32
	children []SerializedPaneGroup
	pane SerializedPane
}
pub fn pane_group(pane SerializedPane) SerializedPaneGroup { return SerializedPaneGroup{kind: .pane, pane: pane} }
pub fn split_group(axis Axis, children []SerializedPaneGroup, flexes ?[]f32) SerializedPaneGroup {
	return SerializedPaneGroup{kind: .group, axis: SerializedAxis{axis}, children: children, flexes: flexes}
}
fn copy_flexes(value &SerializedPaneGroup) ?[]f32 { if flexes := value.flexes { return flexes.clone() }; return none }
pub fn (value &SerializedPaneGroup) clone() SerializedPaneGroup {
	mut children := []SerializedPaneGroup{}
	for index in 0 .. value.children.len { children << value.children[index].clone() }
	return SerializedPaneGroup{kind: value.kind, axis: value.axis, flexes: copy_flexes(value), children: children, pane: value.pane.clone()}
}
// Derived Serde must preserve the tagged location, project_group_keys alias,
// default expanded=true and optional sidebar_state.
pub interface SerdeAdapter {
	encode_state(state &MultiWorkspaceState) !string
	decode_state(text &string) !MultiWorkspaceState
}
