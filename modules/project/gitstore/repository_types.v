// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Repository values own snapshots and continuations. Native handles are opaque
// identities; no process, filesystem, or transport operation is assumed done.
pub enum RepositoryStateKind {
	local
	remote
}

pub struct LocalRepositoryState implements IClone {
pub mut:
	fs_id           u64
	backend_id      u64
	environment     map[string]string
	trusted         bool
	git_binary_path ?string
}

pub struct RemoteRepositoryState {
pub mut:
	project_id u64
	client_id  u64
}

pub struct RepositoryState implements IClone {
pub mut:
	kind    RepositoryStateKind
	local   LocalRepositoryState
	remote  RemoteRepositoryState
	ready   bool
	failure ?string
}

pub struct RepositoryOptions implements IClone {
pub mut:
	snapshot          RepositorySnapshot
	store_id          u64
	buffer_store_id   u64
	project_id        u64
	client_id         u64
	environment_id    u64
	fs_id             u64
	is_trusted        bool
	object_read_limit int = 16
}

// Shared<Task<Result<RepositoryState>>> is retained by its immutable generation
// key. A replacement worker must not invalidate futures captured by old reads.
pub struct RepositoryInitialization implements IClone {
pub mut:
	options    RepositoryOptions
	state      RepositoryState
	phase      string
	request_id u64
}

pub enum UnshallowState {
	idle
	in_progress
	unshallowed
}

pub enum RepositoryEventKind {
	statuses_changed
	head_changed
	branch_list_changed
	tags_changed
	stash_entries_changed
	git_worktree_list_changed
	pending_ops_changed
	graph_count_updated
	graph_fully_loaded
	graph_loading_error
}

pub struct RepositoryEvent implements IClone {
pub mut:
	kind        RepositoryEventKind
	pending_ops []PendingOps
	log_source  LogSource
	log_order   LogOrder
	count       int
}

pub struct StoreContinuation implements IClone {
pub mut:
	id              u64
	kind            string
	operation_id    u64
	paths           []string
	buffer_id       u64
	operation_count ?u64
	stage           bool
	success         bool
	payload         string
}

pub enum PendingGitStatus {
	staged
	unstaged
	reverted
	reverted_unstaged
	unchanged
}

pub enum PendingJobStatus {
	running
	finished
	skipped
	error
}

pub struct PendingOp {
pub mut:
	id         u64
	git_status PendingGitStatus
	job_status PendingJobStatus
}

pub struct PendingOps implements IClone {
pub mut:
	repo_path string
	ops       []PendingOp
}

pub struct PendingOpsSummary {
pub mut:
	staged_count  int
	staging_count int
	running       int
	finished      int
	skipped       int
	errors        int
}

pub struct PendingOpsPathSummary implements IClone {
pub mut:
	max_path     string
	item_summary PendingOpsSummary
}

pub struct PendingOpIdentity implements IClone {
pub mut:
	id   u64
	path string
}

pub struct JobInfo implements IClone {
pub mut:
	start   i64
	message string
}

pub enum GitJobKeyKind {
	write_index
	reload_buffer_diff_bases
	refresh_statuses
	reload_git_state
}

pub struct GitJobKey implements IClone {
pub mut:
	kind  GitJobKeyKind
	paths []string
}

pub enum GitJobStatus {
	queued
	running
	finished
	skipped
}

pub struct GitJobDebugEntry implements IClone {
pub mut:
	id          u64
	description string
	key         ?string
	status      GitJobStatus
}

pub struct GitJob implements IClone {
pub mut:
	id           u64
	operation_id u64
	key          ?GitJobKey
	description  string
	status       ?string
}

pub struct AutoFetchState {
pub mut:
	enabled       bool
	interval_secs u64 = 60
	generation    u64
	next_tick_ms  i64
	task          ?u64
}

pub enum FetchKind {
	all
	remote
	unshallow
}

pub enum ResetMode {
	soft
	mixed
}

pub enum PushKind {
	none
	set_upstream
	force
}

pub struct Remote implements IClone {
pub mut:
	name      string
	fetch_url ?string
	push_url  ?string
}

pub struct CommitOptions {
pub mut:
	amend       bool
	signoff     bool
	allow_empty bool
	no_verify   bool
}

pub struct RemoteCommandOutput implements IClone {
pub mut:
	stdout string
	stderr string
}

// Each method consumes only its documented fields. A single owning envelope
// lets the RPC dispatcher retain exactly the source arguments across awaits.
pub struct RepositoryRequest implements IClone {
pub mut:
	path                         string
	paths                        []string
	text                         ?string
	bytes                        []u8
	encoded_content              ?[]u8
	revision                     string
	commit                       ?string
	buffer_id                    u64
	languages                    bool
	encoding                     string = 'UTF-8'
	has_bom                      bool
	hunk_staging_operation_count ?u64
	name                         string
	new_name                     string
	url                          string
	branch                       string
	optional_branch              ?string
	remote                       string
	remote_branch                string
	remote_options               ?string
	index                        ?u64
	message                      ?string
	author_name                  ?string
	author_email                 ?string
	commit_options               CommitOptions
	reset_mode                   ResetMode
	push_options                 PushKind
	fetch_options                FetchKind
	askpass_id                   ?u64
	force                        bool
	rebase                       bool
	check_exists                 bool
	show_all                     bool
	is_push                      bool
	executable                   bool
	staged                       bool
	is_dir                       bool
	detach                       bool
	use_existing_branch          bool
	is_remote                    bool
	include_remote_name          bool
	diff_kind                    string
	base                         string
	head                         string
	includes_worktree            bool
	staged_sha                   string
	unstaged_sha                 string
	ignore_shallow_boundary      bool
	limit                        int
	start                        int
	end                          int
	query                        string
	case_sensitive               bool
	log_source                   LogSource
	log_order                    LogOrder
	payload                      string
	data                         map[string]string
	environment                  map[string]string
}

pub struct RepositoryResult implements IClone {
pub mut:
	payload          string
	text             ?string
	bytes            []u8
	paths            []string
	ids              []u64
	id               u64
	flag             bool
	number           i64
	remote_output    RemoteCommandOutput
	remotes          []Remote
	branches         []Branch
	branch_scan      ?BranchesScanResult
	worktrees        []GitWorktree
	commit_details   ?CommitDetails
	commit_data      ?CommitData
	graph_commits    []InitialGraphCommitData
	diff_bases       ?DiffBasesChange
	commit_diff      ?CommitDiff
	blame            ?Blame
	stash            ?GitStash
	statuses         []StatusEntry
	diff_stats       map[string]DiffStat
	remote_urls      map[string]string
	optional_strings []OptionalString
	snapshot         ?RepositorySnapshot
	merge            ?MergeDetailsInput
	environment      map[string]string
}

pub struct RepositoryOperation implements IClone {
pub mut:
	id                    u64
	kind                  string
	request               RepositoryRequest
	phase                 string
	waits                 []u64
	child_ids             []u64
	job_id                ?u64
	worker_generation     u64
	state_key             string
	downstream_generation u64
	downstream_enabled    bool
	result                ?RepositoryResult
	failure               ?string
	cancelled             bool
	complete              bool
	tracked               []PendingOpIdentity
	askpass_operation     ?u64
	saved_result          ?RepositoryResult
	snapshot              ?RepositorySnapshot
	paths                 []string
	stage_counts          map[u64]u64
	load_ids              []u64
	limited               bool
	askpass_delegate      ?u64
	reserved_askpass_id   u64
	ignore_file           ?IgnoreFileOperation
	reload                ?RepositoryReload
}

pub struct RepositoryReload implements IClone {
pub mut:
	buffers   []ReloadBufferState
	loaded    []RevisionGroupResult
	position  int
	slot      int
	texts     []OptionalText
	decode_id u64
	changes   []BufferDiffBasesUpdate
}

pub struct RemoteAskPassDelegate implements IClone {
pub mut:
	delegate_id                 u64
	active_request_cancellation ?u64
}

pub struct RemoteAskPassOperation {
pub mut:
	askpass_id u64
	released   bool
}

pub struct InitialGitGraphData implements IClone {
pub mut:
	request_id          u64
	native_request_id   u64
	state_key           string
	generation          u64
	loading             bool
	error               ?string
	commit_data         []InitialGraphCommitData
	commit_oid_to_index map[string]int
	subscribers         []u64
}

pub struct GraphDataResponse implements IClone {
pub mut:
	commits    []InitialGraphCommitData
	is_loading bool
	error      ?string
}

pub enum CommitDataStateKind {
	loading
	loaded
}

pub struct CommitDataState implements IClone {
pub mut:
	kind       CommitDataStateKind
	request_id ?u64
	value      ?CommitData
}

pub enum CommitDataHandlerKind {
	closed
	open
}

pub struct CommitDataHandler implements IClone {
pub mut:
	kind               CommitDataHandlerKind
	generation         u64
	request_id         u64
	queue              []string
	pending_requests   []string
	completion_senders map[string][]u64
	idle_deadline_ms   i64
	read_request_id    u64
	in_flight          map[u64][]string
	reader_id          u64
	input_closed       bool
	batch_deadline_ms  i64
	state_key          string
}

pub struct SearchChunk implements IClone {
pub mut:
	request_id u64
	shas       []string
	done       bool
	failure    ?string
}

pub struct SearchState implements IClone {
pub mut:
	request   RepositoryRequest
	started   bool
	closed    bool
	state_key string
}

pub enum NextCommitDataRequestKind {
	request
	idle
	closed
	pending
}

pub struct NextCommitDataRequest implements IClone {
pub mut:
	kind       NextCommitDataRequestKind
	sha        string
	request_id u64
}

pub struct Repository implements IClone {
pub mut:
	snapshot_data                 RepositorySnapshot
	state                         RepositoryState
	alive                         bool = true
	store_alive                   bool = true
	git_store_id                  u64
	buffer_store_id               u64
	options                       RepositoryOptions
	unshallow                     UnshallowState
	commit_buffer                 ?u64
	paths_needing_status_update   [][]string
	jobs                          []GitJob
	active_job                    ?u64
	active_jobs                   map[u64]JobInfo
	debug_jobs                    []GitJobDebugEntry
	job_id                        u64
	worker_generation             u64
	worker_closed                 bool
	worker_initialization         ?u64
	initialization_phase          string = 'environment'
	operations                    map[u64]RepositoryOperation
	pending_operations            map[string]PendingOps
	pending_diff_base_job         ?u64
	pending_diff_base_next_job_id u64
	diff_base_loads               map[u64][]DiffBaseLoad
	askpass_delegates             map[u64]RemoteAskPassDelegate
	latest_askpass_id             u64
	initial_graph_data            map[string]InitialGitGraphData
	graph_sources                 map[string]LogSource
	graph_orders                  map[string]LogOrder
	closed_graph_subscribers      map[u64]bool
	commit_handler                CommitDataHandler
	commit_data                   map[string]CommitDataState
	search_operations             map[u64]SearchState
	search_chunks                 []SearchChunk
	auto_fetch_state              AutoFetchState
	auto_fetch_enabled            bool
	auto_fetch_interval_secs      u64 = 60
	object_read_limit             int = 16
	object_reads_running          int
	object_read_queue             []u64
	events                        []RepositoryEvent
	store_continuations           []StoreContinuation
	downstream_enabled            bool
	worktree_directory_setting    ?string
}
