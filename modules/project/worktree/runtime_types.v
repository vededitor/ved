// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub struct Worktree implements IClone {
pub:
	id   u64
	kind WorktreeKind
}

pub struct LocalWorktree implements IClone {
pub:
	id u64
}

pub struct RemoteWorktree implements IClone {
pub:
	id u64
}

pub struct UpdateObservationState implements IClone {
pub mut:
	id                 u64
	closed             bool
	project_id         u64
	callback           NativeLease
	updates            []UpdateWorktree
	waiting            ?u64
	paused             bool
	resume_generation  u64
	started_generation u64
	local              bool
}

pub struct WorktreeState implements IClone {
pub mut:
	handle                  Worktree
	local_snapshot          LocalSnapshot
	remote_snapshot         Snapshot
	background_snapshot     Snapshot
	background_updates      []UpdateWorktree
	fs                      FsBridge
	client                  NativeLease
	project_id              u64
	replica_id              u32
	visible                 bool
	scanning_enabled        bool
	force_defer_watch       bool
	fs_case_sensitive       bool
	settings                WorktreeSettings
	share_private           bool
	is_scanning             bool
	disconnected            bool
	received_initial_update bool
	snapshot_subscriptions  []SnapshotSubscription
	update_observer         ?UpdateObservationState
	scanner_generation      u64
	next_entry_counter      u64
	scan_waiters            []u64
}

pub enum NativeRequestKind {
	filesystem
	rpc
	observer
}

pub enum RpcOperation {
	create_entry
	trash_entry
	delete_entry
	restore_entry
	expand_entry
	expand_all_for_entry
}

pub struct RpcRequest implements IClone {
pub mut:
	operation    RpcOperation
	project_id   u64
	worktree_id  u64
	entry_id     u64
	path         string
	content      ?[]u8
	is_directory bool
	trash_id     string
	use_trash    bool
}

pub struct NativeRequest implements IClone {
pub mut:
	id          u64
	kind        NativeRequestKind
	worktree_id u64
	resource    NativeLease
	fs          FsRequest
	rpc         RpcRequest
	update      UpdateWorktree
	fs_execute  fn (FsRequest) !FsReply = missing_fs
}

pub struct NativeReply implements IClone {
pub mut:
	failure   string
	cancelled bool
	fs        FsReply
	entry     ?ProtoEntry
	scan_id   u64
	trash_id  string
	accepted  bool
}

pub enum TaskKind {
	raw_load
	raw_load_bytes
	load_file
	load_binary_file
	write_file
	create_entry
	trash_entry
	delete_entry
	restore_entry
	copy_external_entries
	expand_entry
	expand_all_for_entry
	refresh_entry
	barrier
	wait_snapshot
	scan_complete
	remote_insert
	handle_response
}

pub struct WorktreeTask implements IClone {
pub mut:
	id                u64
	path_excluded     bool
	file_private      bool
	root_path         string
	worktree_kind     WorktreeKind
	native_fs         FsBridge
	rpc_project_id    u64
	rpc_worktree_id   u64
	worktree_id       u64
	kind              TaskKind
	status            TaskStatus
	stage             int
	waiting           ?u64
	waits             []u64
	retained          []NativeLease
	path              string
	abs_path          string
	old_path          ?string
	text              string
	bytes             []u8
	encoding          string = 'UTF-8'
	has_bom           bool
	line_ending       LineEnding
	is_directory      bool
	entry_id          ProjectEntryId
	trash_id          string
	paths             []string
	targets           []string
	copy_index        int
	copy_requests     []RpcRequest
	scan_id           u64
	proto_entry       ?ProtoEntry
	metadata          ?Metadata
	is_writable       bool
	entry             ?Entry
	created           ?CreatedEntry
	file              ?File
	loaded            ?LoadedFile
	binary            ?LoadedBinaryFile
	entry_ids         []ProjectEntryId
	failure           string
	response_entry    ?ProtoEntry
	response_scan_id  u64
	response_trash_id string
	child             ?u64
	retain_worktree   bool
	entity_lease      u64
	source_fs         FsBridge
	source_items      []DirItem
	source_index      int
	source_item_index int
	rpc_operation     RpcOperation
}

pub struct WorktreeContext implements Owned, Drop {
mut:
	file_release_context    u64
	draining_file_releases  bool
	file_releases_in_flight []u64
	closed                  bool
pub mut:
	next_id               u64 = 1
	next_entry_id         EntryCounter
	states                map[u64]WorktreeState
	strong_refs           map[u64]int
	entity_leases         map[u64]u64
	tasks                 map[u64]WorktreeTask
	requests              []NativeRequest
	live_requests         map[u64]NativeRequest
	replies               map[u64]NativeReply
	scanners              map[u64]BackgroundScanner
	detached_observers    map[u64]DetachedUpdateObserver
	events                []Event
	notifications         []u64
	logs                  []string
	cancelled_requests    []u64
	now_ms                i64
	home_dir              string
	global_gitignore_path ?string
	update_chunk_size     int = 256
}

pub struct BackgroundScannerState implements IClone {
pub mut:
	snapshot                          LocalSnapshot
	symlink_paths_by_target           map[string][]string
	scanned_dirs                      map[u64]bool
	watched_dir_abs_paths_by_entry_id map[u64]string
	path_prefixes_to_scan             map[string]bool
	paths_to_scan                     map[string]bool
	removed_entries                   RemovedEntries
	changed_paths                     []string
	prev_snapshot                     Snapshot
	scanning_enabled                  bool
}

pub struct ScanJob implements IClone {
pub mut:
	abs_path        string
	path            string
	ignore_stack    IgnoreStack
	ancestor_inodes []u64
	is_external     bool
}

pub struct BackgroundScanner implements IClone {
pub mut:
	ignore_previous        ?LocalSnapshot
	ignore_jobs            []UpdateIgnoreStatusJob
	worktree_id            u64
	generation             u64
	state                  BackgroundScannerState
	fs                     FsBridge
	fs_case_sensitive      bool
	phase                  BackgroundScannerPhase
	watcher                Watcher
	settings               WorktreeSettings
	share_private_files    bool
	track_git_repositories bool
	is_single_file         bool
	defer_watch            bool
	initial_stage          int
	containing_repository  ?string
	scan_in_progress       bool
	event_scan_pending     bool
	global_scan_pending    bool
	pending_event_roots    []EventRoot
	after_scan_barriers    []u64
	initialized            bool
	stopped                bool
	next_entry_id          EntryCounter
	scan_requests          []ScanRequest
	prefix_requests        []PathPrefixScanRequest
	events                 []PathEvent
	global_ignore_events   bool
	global_ignore_path     ?string
	home_dir               string
	global_ignore_watcher  ?NativeLease
	jobs                   []ScanJob
	statuses               []ScanState
	logs                   []string
	root_path_missing      bool
	root_check_due         i64
	progress_due           i64
	now_ms                 i64
}
