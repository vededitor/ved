// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub const min_parked_repository_depth = 2
pub const max_concurrent_object_reads = 16
pub const max_scoped_status_paths = 64

pub enum GitStoreMode {
	local
	remote
}

pub struct ParkedRepository implements IClone {
pub mut:
	worktree_id             u64
	work_directory_abs_path string
	dot_git_abs_path        string
	repository_dir_abs_path string
	common_dir_abs_path     string
}

pub enum DownstreamUpdateKind {
	repository
	remove
}

pub struct DownstreamUpdate implements IClone {
pub mut:
	kind          DownstreamUpdateKind
	repository_id u64
	snapshot      RepositorySnapshot
}

pub struct DownstreamClient implements IClone {
pub mut:
	client_id  u64
	project_id u64
	generation u64
	snapshots  map[u64]RepositorySnapshot
	updates    []DownstreamUpdate
	waiting    ?u64
}

pub struct GitStoreState implements IClone {
pub mut:
	mode                GitStoreMode
	next_repository_id  u64 = 1
	environment_id      u64
	fs_id               u64
	upstream_client     u64
	upstream_project_id u64
	upstream_is_collab  bool
	downstream          ?DownstreamClient
}

pub struct GitStoreOptions {
pub mut:
	id                u64
	buffer_store_id   u64
	worktree_store_id u64
	environment_id    u64
	fs_id             u64
	client_id         u64
	project_id        u64
	via_collab        bool
}

pub enum GitStoreEventKind {
	active_repository_changed
	repository_updated
	repository_added
	repository_removed
	index_write_error
	jobs_updated
	conflicts_updated
	global_configuration_updated
	diff_base_changed
}

pub struct GitStoreEvent implements IClone {
pub mut:
	kind             GitStoreEventKind
	repository_id    ?u64
	repository_event ?RepositoryEvent
	is_active        bool
	message          string
}

pub enum WorktreeEventKind {
	updated_entries
	updated_repositories
	removed
	other
}

pub struct UpdatedGitRepository implements IClone {
pub mut:
	old_work_directory_abs_path ?string
	new_work_directory_abs_path ?string
	dot_git_abs_path            ?string
	repository_dir_abs_path     ?string
	common_dir_abs_path         ?string
}

pub struct UpdatedEntry implements IClone {
pub mut:
	path     string
	entry_id u64
	change   string
}

pub struct WorktreeStoreEvent implements IClone {
pub mut:
	kind         WorktreeEventKind
	worktree_id  u64
	entries      []UpdatedEntry
	repositories []UpdatedGitRepository
}

pub enum BufferStoreEventKind {
	added
	shared_closed
	dropped
	changed_file_path
	language_changed
}

pub struct BufferStoreEvent {
pub mut:
	kind      BufferStoreEventKind
	buffer_id u64
	peer_id   u64
}

pub struct TrustedWorktreesEvent implements IClone {
pub mut:
	trusted      bool
	worktree_ids []u64
}

pub struct LineRange {
pub mut:
	start u32
	end   u32
}

pub enum PermalinkTargetKind {
	buffer
	file
}

pub struct PermalinkTarget implements IClone {
pub mut:
	kind         PermalinkTargetKind
	buffer_id    u64
	range        LineRange
	project_path ProjectPath
}

pub struct CoreResult implements IClone {
pub mut:
	id      u64
	text    string
	flag    bool
	blame   ?Blame
	buffer  ?BufferSnapshot
	payload string
	data    map[string]string
}

pub struct CoreOperation implements IClone {
pub mut:
	id               u64
	kind             string
	phase            string
	repository_id    u64
	buffer_id        u64
	path             string
	remote           string
	target           PermalinkTarget
	buffer           BufferSnapshot
	version          map[u64]u64
	request_id       u64
	child_id         u64
	client_id        u64
	project_id       u64
	generation       u64
	result           ?CoreResult
	failure          ?string
	complete         bool
	payload          string
	state_key        string
	flag             bool
	detached         bool
	repository_state ?RepositoryState
	bridge_id        ?u64
}

// Store values own the authoritative entity state. Native entity/task handles
// are identities; callbacks resolve those identities before mutating a value.
pub struct GitStore implements IClone {
pub mut:
	id                                 u64
	alive                              bool = true
	state                              GitStoreState
	project_id                         ?u64
	buffer_store_id                    u64
	worktree_store_id                  u64
	repositories                       map[u64]Repository
	parked_repositories                []ParkedRepository
	diff_base_setting                  GitDiffBaseSetting
	display_diffs                      map[u64]DisplayDiff
	worktree_ids                       map[u64][]u64
	active_repo_id                     ?u64
	loading_diffs                      map[string]u64
	diffs                              map[u64]BufferGitState
	buffer_ids_by_index_text_buffer_id map[u64]u64
	shared_diffs                       map[u64]map[u64]SharedDiffs
	subscriptions                      []u64
	diff_operations                    map[u64]DiffOperation
	core_operations                    map[u64]CoreOperation
	rpc_operations                     map[u64]RpcOperation
	rpc_streams                        map[u64]RpcStream
	effect_cursor                      int
	store_effect_cursor                int
	events                             []GitStoreEvent
	downstream_generation              u64
}
