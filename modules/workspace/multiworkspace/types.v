// SPDX-License-Identifier: GPL-3.0-or-later
// crates/workspace/src/multi_workspace.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module multiworkspace

import sync.arc

pub enum SidebarSide {
	left
	right
}

pub enum RemovalIntent {
	keep_project
	close_project
}

pub enum OpenMode {
	activate
	new_window
}

pub enum CloseIntent {
	close_window
	replace_window
}

pub enum DockPosition {
	left
	bottom
	right
}

pub enum EventKind {
	active_workspace_changed
	workspace_added
	workspace_removed
	project_groups_changed
}

pub enum SidebarEvent {
	serialize_needed
}

pub enum Status {
	pending
	ready
	failed
}

pub struct SidebarRenderState implements Copy {
pub:
	open bool
	side SidebarSide
}

pub struct Settings implements Copy {
pub:
	disable_ai    bool
	agent_enabled bool
	position      SidebarSide
}

// identity is the lossless native PathBuf equality key, supplied by the path
// adapter; display is Path::to_string_lossy, used only by remote resolution.
pub struct Path implements Owned, IClone, Drop {
pub mut:
	identity string
	display  string
	native   []Native
}

// A PathList is the sibling's sanitized, sorted paths and original input-order
// permutation. Equality deliberately ignores order and preserves duplicates.
pub struct PathList implements Owned, IClone, Drop {
pub mut:
	paths []Path
	order []int
}

pub fn (a &PathList) equal(b &PathList) bool {
	if a.paths.len != b.paths.len { return false }
	for i in 0 .. a.paths.len { if a.paths[i].identity != b.paths[i].identity { return false } }
	return true
}

pub fn (a &PathList) ordered_paths() []Path {
	mut indices := []int{len: a.paths.len, init: index}
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 && a.order[indices[j]] < a.order[indices[j - 1]] {
			indices[j], indices[j - 1] = indices[j - 1], indices[j]
			j--
		}
	}
	mut result := []Path{}
	for i in indices { result << a.paths[i].clone() }
	return result
}

pub struct RemoteOptions implements Owned, IClone, Drop {
pub mut:
	identity string
	native   []Native
}

pub struct ProjectGroupKey implements Owned, IClone, Drop {
pub mut:
	paths PathList
	host  []RemoteOptions
}

pub fn (a &ProjectGroupKey) equal(b &ProjectGroupKey) bool {
	return a.paths.equal(&b.paths) && remote_equal(&a.host, &b.host)
}

fn remote_equal(a &[]RemoteOptions, b &[]RemoteOptions) bool {
	return a.len == b.len && (a.len == 0 || a[0].identity == b[0].identity)
}

pub struct WorktreePaths implements Owned, IClone, Drop {
pub mut:
	main   PathList
	native []Native
}

pub struct ProjectGroupState implements Owned, IClone, Drop {
pub mut:
	key      ProjectGroupKey
	expanded bool
}

pub struct SerializedProjectGroupState implements Owned, IClone, Drop {
pub mut:
	key      ProjectGroupKey
	expanded bool
}

pub struct ProjectGroup implements Owned, IClone, Drop {
pub mut:
	key        ProjectGroupKey
	workspaces []Native
	expanded   bool
}

pub struct HeldWorkspace implements Owned, IClone, Drop {
pub mut:
	workspace    Native
	pinned       bool
	activated_at ?u64
}

pub struct SerializedState implements Owned, IClone, Drop {
pub mut:
	active_workspace_id ?u64
	project_groups      []SerializedProjectGroupState
	sidebar_open        bool
	sidebar_state       []string
}

// These fields are projections of existing Workspace/Project APIs, not local
// replacement implementations of those modules.
pub struct WorkspaceSnapshot implements Owned, IClone, Drop {
pub mut:
	project                Native
	key                    ProjectGroupKey
	root_paths             PathList
	remote                 []RemoteOptions
	git_paths              WorktreePaths
	app_state              Native
	is_local               bool
	disconnected           bool
	visible_worktree_count int
	database_id            ?u64
	has_title_bar          bool
	has_status_bar         bool
	modal_layer            []Native
	key_context            string
}

pub struct State implements Owned, IClone, Drop {
pub mut:
	held                   []HeldWorkspace
	project_groups         []ProjectGroupState
	sidebar                []SidebarHandle
	sidebar_open           bool
	sidebar_overlay        []Native
	pending_bindings_popup []Native
	pending_removal_tasks  []Native
	serialize_task         []Native
	subscriptions          []Native
	previous_focus_handle  []Native
	previous_enabled       bool
}

pub struct Session implements Owned, Drop {
pub:
	window_id           u64
	host                arc.Arc[Backend]
	state               Shared[State]
	active_workspace_id Shared[u64]
}

pub struct MultiWorkspace implements Owned, IClone, Drop {
	owner arc.Arc[Session]
}

pub fn (value &MultiWorkspace) clone() MultiWorkspace {
	return MultiWorkspace{ owner: value.owner.clone() }
}

pub fn (value &'a MultiWorkspace) session['a]() &'a Session { return value.owner.get() }

pub fn (value &MultiWorkspace) snapshot() State { return value.owner.get().state.snapshot() }

pub fn (value &MultiWorkspace) active_id() u64 {
	return value.owner.get().active_workspace_id.snapshot()
}

pub fn (mut value MultiWorkspace) drop() { value.owner.drop() }

pub struct WeakMultiWorkspace implements Owned, IClone, Drop {
	owner arc.Weak[Session]
}

pub fn (value &MultiWorkspace) downgrade() WeakMultiWorkspace {
	return WeakMultiWorkspace{ owner: value.owner.downgrade() }
}

pub fn (value &WeakMultiWorkspace) clone() WeakMultiWorkspace {
	return WeakMultiWorkspace{ owner: value.owner.clone() }
}

pub fn (value &WeakMultiWorkspace) upgrade() ?MultiWorkspace {
	if owner := value.owner.upgrade() { return MultiWorkspace{ owner: owner } }
	return none
}

pub fn (mut value WeakMultiWorkspace) drop() { value.owner.drop() }

fn same_workspace(a &Native, b &Native) bool { return a.resource().id == b.resource().id }

fn contains_workspace(values &[]Native, workspace &Native) bool {
	for i in 0 .. values.len { if same_workspace(unsafe { &values[i] }, workspace) { return true } }
	return false
}

fn key_index(groups &[]ProjectGroupState, key &ProjectGroupKey) ?int {
	for i in 0 .. groups.len { if groups[i].key.equal(key) { return i } }
	return none
}

fn keys_contain(keys &[]ProjectGroupKey, key &ProjectGroupKey) bool {
	for i in 0 .. keys.len { if keys[i].equal(key) { return true } }
	return false
}

pub struct NativeList implements Owned, IClone, Drop {
pub mut:
	values []Native
}

pub struct KeyList implements Owned, IClone, Drop {
pub mut:
	values []ProjectGroupKey
}

pub struct TaskList implements Owned, IClone, Drop {
pub mut:
	values []Task
}

pub struct PathBatch implements Owned, IClone, Drop {
pub mut:
	values []Path
}

pub struct DatabaseIdResult implements Copy {
pub:
	value ?u64
}
