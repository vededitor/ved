// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_ui/src/thread_import.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module agentthreadimport

import sync.arc

@[noinit]
pub struct NativeEntity implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut value NativeEntity) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeEntity] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeEntity{ id: id, release: release }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ owner: value.owner.clone() } }

pub fn (value &Handle) identity() u64 { return value.owner.get().id }

pub fn (value &Handle) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &'a Handle) native['a]() &'a NativeEntity { return value.owner.get() }

pub fn (mut value Handle) drop() { value.owner.drop() }

pub fn (value &Handle) downgrade() WeakHandle {
	return WeakHandle{ owner: value.owner.downgrade() }
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeEntity] @[required]
}

pub fn (value &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: value.owner.clone() } }

pub fn (mut value WeakHandle) drop() { value.owner.drop() }

pub fn (value &WeakHandle) upgrade() ?Handle {
	if owner := value.owner.upgrade() { return Handle{ owner: owner } }
	return none
}

pub enum ReleaseChannel {
	dev
	nightly
	preview
	stable
}

pub enum LogLevel {
	warning
	error
}

pub struct Timestamp implements Copy {
pub:
	seconds     i64
	nanoseconds u32
}

pub struct FolderPaths implements IClone {
pub:
	paths []string
}

pub struct WorktreePaths implements IClone {
pub:
	paths  []string
	native []Handle
}

pub struct SessionInfo implements Owned, IClone {
pub:
	session_id string
	work_dirs  ?FolderPaths
	title      ?string
	updated_at ?Timestamp
	created_at ?Timestamp
	native     []Handle
}

pub struct SessionByAgent implements Owned, IClone {
pub:
	agent_id          string
	remote_connection []Handle
	sessions          []SessionInfo
}

pub struct ThreadMetadata implements Owned, IClone {
pub:
	thread_id         string
	session_id        ?string
	agent_id          string
	title             ?string
	title_override    ?string
	updated_at        Timestamp
	created_at        ?Timestamp
	interacted_at     ?Timestamp
	worktree_paths    WorktreePaths
	remote_connection []Handle
	archived          bool
	native            []Handle
}

pub struct RegistryAgent implements Owned, IClone {
pub:
	display_name string
	icon_path    ?string
}

pub struct AgentEntry implements IClone {
pub:
	agent_id     string
	display_name string
	icon_path    ?string
}

pub enum ImportState {
	loading
	ready
	unsupported
	failed
}

pub struct AgentImportStatus implements IClone {
pub:
	kind             ImportState
	importable_count u64
	message          string
}

pub fn (status &AgentImportStatus) is_selectable() bool {
	return status.kind == .ready && status.importable_count > 0
}

pub fn (status &AgentImportStatus) tooltip_text() ?string {
	return match status.kind {
		.loading { 'Fetching Sessions…'.to_owned() }
		.ready { none }
		.unsupported {
			"Importing threads from this agent is not possible as it doesn't support ACP's session/list capability.".to_owned()
		}
		.failed { 'Failed to fetch sessions: ${status.message}' }
	}
}

pub struct WorkspaceInfo implements Owned {
pub:
	is_remote        bool
	is_local         bool
	connection_store []Handle
}

pub struct SessionListRequest implements IClone {
pub:
	cursor ?string
}

pub struct SessionListResponse implements Owned {
pub:
	sessions    []SessionInfo
	next_cursor ?string
}

pub struct ConnectionPoll implements Owned {
pub:
	pending     bool
	errors      []string
	connections []Handle
}

pub struct SessionPagePoll implements Owned {
pub:
	pending   bool
	responses []SessionListResponse
}

pub interface ConnectionFuture {
mut:
	poll() ConnectionPoll
	drop()
}

pub interface SessionPageFuture {
mut:
	poll() !SessionPagePoll
	drop()
}

pub struct AgentFetchResult implements Owned {
pub:
	agent_id          string
	sessions_by_agent []SessionByAgent
	status            AgentImportStatus
}

pub struct FetchStats {
pub mut:
	supported_attempt_count   u64
	successful_attempt_count  u64
	unsupported_attempt_count u64
	errors                    []string
}

pub enum ToastIcon {
	info
	check
}

pub enum UiColor {
	normal
	muted
	disabled
	warning
	error
	success
}

pub struct Toast implements Owned {
pub:
	message        string
	icon           ToastIcon
	color          UiColor
	small_icon     bool
	dismiss_button bool = true
}

pub struct ThreadImportModal implements Owned {
	focus           Handle     @[required]
	workspace       WeakHandle @[required]
	multi_workspace WeakHandle @[required]
pub mut:
	agent_entries         []AgentEntry
	unchecked_agents      map[string]bool
	agent_import_statuses map[string]AgentImportStatus
	sessions_by_agent     []SessionByAgent
	selected_index        ?int
	is_fetching_sessions  bool
	is_importing          bool
	last_error            ?string
}
