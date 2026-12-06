// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

pub const remote_server_project_id = u64(0)

pub enum PathStyle {
	unix
	windows
}

pub struct ProjectPath implements Owned, IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Entry implements Owned, IClone {
pub:
	id         u64
	path       string
	is_private bool
}

pub struct WorktreeMetadata implements Owned, IClone {
pub:
	id                           u64
	root_name                    string
	visible                      bool
	abs_path                     string
	root_repo_common_dir         []string
	root_repo_is_linked_worktree bool
}

pub struct Snapshot implements Owned, IClone {
pub mut:
	id                u64
	entity_id         u64
	visible           bool
	single_file       bool
	remote            bool
	case_sensitive    bool = true
	path_style        PathStyle
	abs_path          string
	root_name         string
	entries           []Entry
	root_entry_id     ?u64
	scan_id           u64
	completed_scan_id u64
	visible_entries   u64
	common_dir        []string
	source_common_dir []string
	work_directory    []string
	linked_worktree   bool
}

pub struct LargestWorktreeDiagnostics implements Owned {
pub:
	path            string
	entries         u64
	visible_entries u64
}

pub struct WorktreeStoreDiagnostics implements Owned {
pub mut:
	worktree_slots    int
	live_worktrees    int
	visible_worktrees int
	strong_handles    int
	dead_weak_handles int
	loading_worktrees int
	total_entries     u64
	visible_entries   u64
	largest_worktree  []LargestWorktreeDiagnostics
}

pub enum EventKind {
	added
	removed
	released
	order_changed
	update_sent
	updated_entries
	updated_git_repositories
	deleted_entry
	updated_root_repo_common_dir
}

pub struct StoreEvent implements Owned {
pub:
	kind        EventKind
	worktree_id u64
	entity_id   u64
	entry_id    u64
	worktrees   []Worktree
	changes     []Resource
}

pub enum TreeEventKind {
	updated_entries
	updated_git_repositories
	deleted_entry
	deleted
	updated_root_repo_common_dir
}

pub struct TreeEvent implements Owned {
pub:
	kind     TreeEventKind
	entry_id u64
	changes  []Resource
}

pub enum StoreKind {
	local
	remote
}

pub enum RequestKind {
	create
	copy
	delete
	trash
	restore
	rename
	expand
	expand_all
	allocate
}

pub struct ProtocolRequest implements Owned, IClone {
pub:
	kind            RequestKind
	project_id      u64
	worktree_id     u64
	new_worktree_id u64
	entry_id        u64
	path            string
	new_path        string
	directory       bool
	recursive       bool
	payload         []Resource
}

pub struct ProtocolReply implements Owned, IClone {
pub:
	entries          []Entry
	worktree_scan_id u64
	id               u64
	payload          []Resource
}

pub enum TreeCallKind {
	wait_snapshot
	refresh_entry
	refresh_paths
	update_abs_path_refresh
	insert_entry
	disconnected
	stop_observing
	handle_create
	handle_delete
	handle_trash
	handle_restore
	handle_expand
	handle_expand_all
}

pub struct TreeCall implements Owned {
pub:
	kind     TreeCallKind
	path     string
	old_path []string
	paths    []string
	scan_id  u64
	entries  []Entry
	protocol []ProtocolRequest
}

pub struct TreeReply implements Owned, IClone {
pub:
	entries  []Entry
	protocol []ProtocolReply
}

pub enum NativeCall {
	allocate_worktree_id
	copy_recursive
	rename
	create_dir
	rpc_copy
	rpc_rename
	rpc_add
	new_local_worktree
	new_remote_worktree
	clear_local_settings
	resolve_trusted_path_casing
	can_trust
	add_recent_document
	send_project_update
	request_project_update
	send_worktree_update
	request_worktree_update
	sanitize_path
	strip_prefix
	join_path
	parent_path
	file_name
	validate_relative_path
	root_repository_group
	notify
}

pub struct Call implements Owned {
pub:
	kind                  NativeCall
	project_id            u64
	id                    u64
	other_id              u64
	text                  string
	other_text            string
	texts                 []string
	visible               bool
	scanning              bool
	overwrite             bool
	linked                bool
	style                 PathStyle
	replica_id            u64
	remote_server_replica bool
	stores                []WorktreeStore
	resources             []Resource
	counters              []WorktreeIdCounter
	metadata              []WorktreeMetadata
	protocol              []ProtocolRequest
	changes               []Resource
}

pub struct Reply implements Owned {
pub mut:
	id         u64
	text       []string
	bool_value bool
	worktrees  []Worktree
	metadata   []WorktreeMetadata
	protocol   []ProtocolReply
}

// The native adapters cover imported Fs/RPC/GPUI/Worktree/Path services.
// Calls finish their imported await before returning. The module's owned jobs
// execute outside store locks on the executor supplied by this adapter.
pub interface NativeApi {
	// Rust str::to_lowercase: full Unicode expansion and contextual casing.
	unicode_lowercase(text &string) string
	local_path_style() PathStyle
	invoke(call &Call) !Reply
	spawn(job Job)
	emit(event StoreEvent)
	register_handler(kind RequestKind)
	is_via_collab(client &Resource) bool
	is_not_found(failure &IError) bool
	log_error(message &string)
}

pub interface NativeWorktree {
	contains_entry(id u64) bool
	snapshot() Snapshot
	invoke(call &TreeCall) !TreeReply
	subscribe(listener TreeListener)
	observe_release(listener ReleaseListener)
	observe_updates(sink UpdateSink)
}
