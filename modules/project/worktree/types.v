// SPDX-License-Identifier: GPL-3.0-or-later
// Modified from Zed crates/worktree/src/worktree.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module worktree

import modules.project.gitstore

pub const fs_watch_latency = i64(100)
pub const root_path_check_interval = i64(5000)
pub const project_entry_id_max = ~u64(0)
pub const project_entry_id_min = u64(0)

pub enum EntryKind {
	unloaded_dir
	pending_dir
	dir
	file
}

pub enum PathChange {
	added
	removed
	updated
	added_or_updated
	loaded
}

pub enum WorktreeKind {
	local
	remote
}

pub enum DiskStateKind {
	new_file
	present
	deleted
	historic
}

pub enum LineEnding {
	unix
	windows
}

pub enum TaskStatus {
	pending
	ready
	failed
	cancelled
}

pub enum BackgroundScannerPhase {
	initial_scan
	events_received_during_initial_scan
	events
}

pub enum ScanStateKind {
	started
	updated
	root_updated
	root_deleted
}

pub enum EventKind {
	updated_entries
	updated_git_repositories
	updated_root_repo_common_dir
	deleted_entry
	deleted
}

pub enum PathEventKind {
	unknown
	created
	changed
	removed
	rescan
}

pub enum IgnoreKind {
	global
	repo_exclude
	gitignore
}

pub struct EntryCounter implements IClone {
pub mut:
	value u64 = 1
}

pub struct ProjectEntryId implements IClone {
pub mut:
	value u64
}

pub struct CharBag implements IClone {
pub mut:
	counts map[rune]int
}

pub struct Metadata implements IClone {
pub mut:
	inode       u64
	mtime       i64
	len         u64
	is_dir      bool
	is_symlink  bool
	is_fifo     bool
	is_writable bool = true
}

pub struct Entry implements IClone {
pub mut:
	id                 ProjectEntryId
	kind               EntryKind
	path               string
	inode              u64
	mtime              ?i64
	canonical_path     ?string
	is_ignored         bool
	is_hidden          bool
	is_always_included bool
	is_external        bool
	is_private         bool
	size               u64
	char_bag           CharBag
	is_fifo            bool
}

pub struct ProtoEntry implements IClone {
pub mut:
	id             u64
	is_dir         bool
	path           string
	inode          u64
	mtime          ?i64
	is_ignored     bool
	is_hidden      bool
	is_external    bool
	is_fifo        bool
	size           ?u64
	canonical_path ?string
	is_unloaded    bool
}

pub struct PathEntry implements IClone {
pub mut:
	id      ProjectEntryId
	path    string
	scan_id u64
}

pub struct PathKey implements IClone {
pub mut:
	path string
}

pub struct PathEntrySummary implements IClone {
pub mut:
	max_id ProjectEntryId
}

pub struct EntrySummary implements IClone {
pub mut:
	max_path                string
	count                   int
	non_ignored_count       int
	file_count              int
	non_ignored_file_count  int
	deferred_scan_dir_count int
}

pub struct PathSummary implements IClone {
pub mut:
	max_path     string
	item_summary gitstore.GitSummary
}

pub struct PathProgress implements IClone {
pub mut:
	max_path string
}

pub struct TraversalProgress implements IClone {
pub mut:
	max_path               string
	total_count            int
	non_ignored_count      int
	file_count             int
	non_ignored_file_count int
}

pub struct WorkDirectory implements IClone {
pub mut:
	above_project    bool
	relative_path    string
	absolute_path    string
	location_in_repo string
}

pub struct Snapshot implements IClone {
pub mut:
	worktree_id         u64
	root_path           string
	style               gitstore.PathStyle
	root_label          string
	root_char_bag       CharBag
	entries_by_path     map[string]Entry
	entries_by_id       map[u64]PathEntry
	common_dir          ?string
	linked_worktree     bool
	repo_work_directory ?string
	source_common_dir   ?string
	current_scan_id     u64 = 1
	completed_scan_id   u64
	logs                []string
}

pub struct PathMatcherSource implements IClone {
pub:
	pattern            string
	normalized_path    string
	trailing_separator bool
}

pub struct PathMatcher {
pub:
	sources    []PathMatcherSource
	native_id  u64
	owner      OwnedNativeResource
	match_path fn (u64, string) bool = missing_path_matcher
}

pub struct WorktreeSettings implements IClone {
pub mut:
	prevent_sharing_in_public_channels bool
	read_only_files                    PathMatcher
	file_scan_exclusions               PathMatcher
	file_scan_inclusions               PathMatcher
	parent_dir_scan_inclusions         PathMatcher
	private_files                      PathMatcher
	hidden_files                       PathMatcher
	file_scan_depth                    ?u32
	scan_symlinks_always               bool
}

pub struct IgnoreRule {
pub mut:
	kind       IgnoreKind
	root       string
	native_id  u64
	owner      OwnedNativeResource
	match_path fn (u64, string, bool) int = missing_ignore_matcher
}

pub struct IgnoreStack implements IClone {
pub mut:
	all_ignored        bool
	rules              []IgnoreRule
	global_ignore_root ?string
	repo_root          ?string
}

pub struct IgnoreRecord implements IClone {
pub mut:
	rule         IgnoreRule
	needs_update bool
}

pub struct LocalRepositoryEntry implements IClone {
pub mut:
	work_directory_id          ProjectEntryId
	work_directory             WorkDirectory
	work_directory_abs_path    string
	git_dir_scan_id            u64
	dot_git_abs_path           string
	common_dir_abs_path        string
	repository_dir_abs_path    string
	source_common_dir_abs_path ?string
}

pub struct LocalSnapshot implements IClone {
pub mut:
	snapshot                          Snapshot
	global_gitignore                  ?IgnoreRule
	repo_exclude_by_work_dir_abs_path map[string]IgnoreRecord
	ignores_by_parent_abs_path        map[string]IgnoreRecord
	git_repositories                  map[u64]LocalRepositoryEntry
	root_file_handle                  ?OwnedNativeResource
	external_canonical_to_relative    map[string]string
}

pub struct RemovedEntriesGeneration implements IClone {
pub mut:
	by_inode map[u64]Entry
	by_path  map[string]Entry
}

pub struct RemovedEntries implements IClone {
pub mut:
	current  RemovedEntriesGeneration
	previous RemovedEntriesGeneration
}

pub struct EventRoot implements IClone {
pub mut:
	path          string
	was_rescanned bool
}

pub struct ChangedEntry implements IClone {
pub mut:
	path     string
	entry_id ProjectEntryId
	change   PathChange
}

pub struct UpdatedGitRepository implements IClone {
pub mut:
	work_directory_id           ProjectEntryId
	old_work_directory_abs_path ?string
	new_work_directory_abs_path ?string
	dot_git_abs_path            ?string
	repository_dir_abs_path     ?string
	common_dir_abs_path         ?string
}

pub struct Event implements IClone {
pub mut:
	worktree_id              u64
	kind                     EventKind
	entries                  []ChangedEntry
	repositories             []UpdatedGitRepository
	old_root_repo_common_dir ?string
	entry_id                 ProjectEntryId
}

pub struct UpdateWorktree implements IClone {
pub mut:
	project_id                   u64
	worktree_id                  u64
	abs_path                     string
	root_name                    string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
	updated_entries              []ProtoEntry
	removed_entries              []u64
	scan_id                      u64
	is_last_update               bool
	updated_repositories         []ProtoRepositoryEntry
	removed_repositories         []u64
}

pub struct WorktreeMetadata implements IClone {
pub mut:
	id                           u64
	root_name                    string
	visible                      bool
	abs_path                     string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
}

pub struct SettingsLocation implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct CreatedEntry implements IClone {
pub mut:
	included ?Entry
	abs_path string
}

pub struct DiskState implements IClone {
pub mut:
	kind        DiskStateKind
	mtime       i64
	size        u64
	was_deleted bool
}

// File clones share a real Arc that retains its worktree until the last owner
// is dropped; the context drains that final release on its own thread.
pub struct File implements IClone {
pub mut:
	worktree      u64
	entry_id      ?ProjectEntryId
	relative_path string
	state         DiskState
	local         bool
	private       bool

mut:
	ownership FileOwnership
}

pub struct LoadedFile implements IClone {
pub mut:
	file        File
	text        string
	line_ending LineEnding
	encoding    string = 'UTF-8'
	has_bom     bool
	is_writable bool
}

pub struct LoadedBinaryFile implements IClone {
pub mut:
	file    File
	content []u8
}

pub struct ProtoFile implements IClone {
pub mut:
	worktree_id u64
	entry_id    ?u64
	path        string
	mtime       ?i64
	is_deleted  bool
	is_historic bool
	private     bool
}

pub struct PathEvent implements IClone {
pub mut:
	path string
	kind PathEventKind
}

pub struct ScanRequest implements IClone {
pub mut:
	relative_paths []string
	done           []u64
}

pub struct PathPrefixScanRequest implements IClone {
pub mut:
	path string
	done []u64
}

pub struct SnapshotSubscription implements IClone {
pub mut:
	scan_id u64
	task_id u64
}

pub struct ScanState implements IClone {
pub mut:
	kind     ScanStateKind
	snapshot LocalSnapshot
	changes  []ChangedEntry
	barriers []u64
	scanning bool
	new_path string
}

pub struct ChildEntriesOptions implements IClone {
pub:
	include_files   bool
	include_dirs    bool
	include_ignored bool
}

pub struct Traversal implements IClone {
pub mut:
	source          Snapshot
	ordered         []Entry
	index           int
	include_files   bool
	include_dirs    bool
	include_ignored bool
}

pub struct ChildEntriesIter implements IClone {
pub mut:
	parent_path string
	traversal   Traversal
}

pub struct PathTarget implements IClone {
pub:
	path      string
	successor bool
}

pub struct TraversalTarget implements IClone {
pub:
	is_count        bool
	path_target     PathTarget
	count           int
	include_files   bool
	include_dirs    bool
	include_ignored bool
}

pub struct RootRepoMetadata implements IClone {
pub mut:
	repository_dir     string
	common_dir         string
	is_linked_worktree bool
	source_common_dir  ?string
}

pub struct GitPaths implements IClone {
pub mut:
	git_dir    string
	common_dir string
}

pub struct RootGitPaths implements IClone {
pub mut:
	work_directory string
	dot_git        string
	git_dir        string
	common_dir     string
}
