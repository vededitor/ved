// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Domain records corresponding to the external git/path/protocol crates. Oids
// are canonical hex strings; wire readers validate their binary/text lengths.
pub enum PathStyle {
	posix
	windows
}

pub enum GitAccess {
	yes
	no
}

pub enum StatusCode {
	unmodified
	modified
	type_changed
	added
	deleted
	renamed
	copied
}

pub enum UnmergedStatusCode {
	added
	deleted
	updated
}

pub enum FileStatusKind {
	untracked
	ignored
	unmerged
	tracked
}

pub enum StageStatus {
	staged
	unstaged
	partially_staged
}

pub struct FileStatus {
pub mut:
	kind            FileStatusKind
	index_status    StatusCode
	worktree_status StatusCode
	first_head      UnmergedStatusCode
	second_head     UnmergedStatusCode
}

pub struct TrackedSummary {
pub mut:
	added    int
	modified int
	deleted  int
}

pub struct GitSummary {
pub mut:
	index     TrackedSummary
	worktree  TrackedSummary
	conflict  int
	untracked int
	count     int
}

pub struct DiffStat {
pub mut:
	added   u32
	deleted u32
}

pub struct StatusEntry implements IClone {
pub mut:
	repo_path          string
	status             FileStatus
	diff_stat          ?DiffStat
	staged_diff_stat   ?DiffStat
	unstaged_diff_stat ?DiffStat
}

pub struct StatusPathSummary implements IClone {
pub mut:
	max_path     string
	item_summary GitSummary
}

pub enum UpstreamTrackingKind {
	tracked
	gone
}

pub struct UpstreamTracking {
pub mut:
	kind   UpstreamTrackingKind
	ahead  u32
	behind u32
}

pub struct Upstream implements IClone {
pub mut:
	ref_name string
	tracking UpstreamTracking
}

pub struct CommitSummary implements IClone {
pub mut:
	sha              string
	subject          string
	commit_timestamp i64
	author_name      string
	has_parent       bool
}

pub struct Branch implements IClone {
pub mut:
	is_head            bool
	ref_name           string
	upstream           ?Upstream
	most_recent_commit ?CommitSummary
}

pub struct BranchesScanResult implements IClone {
pub mut:
	branches              []Branch
	error                 ?string
	remote_default_branch ?string
}

pub struct GitWorktree implements IClone {
pub mut:
	path     string
	ref_name ?string
	sha      string
	is_main  bool
	is_bare  bool
}

pub struct StashEntry implements IClone {
pub mut:
	oid       string
	message   string
	branch    ?string
	index     u64
	timestamp i64
}

pub struct GitStash implements IClone {
pub mut:
	entries []StashEntry
}

pub struct CommitDetails implements IClone {
pub mut:
	sha              string
	message          string
	commit_timestamp i64
	author_email     string
	author_name      string
}

pub struct CommitData implements IClone {
pub mut:
	sha              string
	parents          []string
	author_name      string
	author_email     string
	commit_timestamp i64
	subject          string
	message          string
}

pub struct InitialGraphCommitData implements IClone {
pub mut:
	sha       string
	parents   []string
	ref_names []string
}

pub enum LogSourceKind {
	all
	branch
	sha
	path
}

pub struct LogSource implements IClone {
pub mut:
	kind  LogSourceKind
	value string
}

pub enum LogOrder {
	date_order
	topo_order
	author_date_order
	reverse_chronological
}

pub struct OptionalString implements IClone {
pub mut:
	value ?string
}

pub struct MergeDetails implements IClone {
pub mut:
	merge_heads_by_conflicted_path map[string][]OptionalString
	message                        ?string
}

pub struct MergeDetailsInput implements IClone {
pub mut:
	message       ?string
	heads         []OptionalString
	heads_failure ?string
}

pub struct RepositorySnapshot implements IClone {
pub mut:
	id                      u64
	statuses_by_path        []StatusEntry
	work_directory_abs_path string
	dot_git_abs_path        string
	repository_dir_abs_path string
	common_dir_abs_path     string
	path_style              PathStyle
	branch                  ?Branch
	branch_list             []Branch
	branch_list_error       ?string
	remote_default_branch   ?string
	head_commit             ?CommitDetails
	scan_id                 u64
	merge                   MergeDetails
	remote_origin_url       ?string
	remote_upstream_url     ?string
	stash_entries           GitStash
	linked_worktrees        []GitWorktree
}

pub struct DeltaClone implements IClone {
pub mut:
	path               string
	is_linked_worktree bool
	checkout_path      ?string
}

pub struct DeltaCheckout implements IClone {
pub mut:
	clone          DeltaClone
	repository_dir string
	is_delta_clone bool
}

pub struct BlameEntry implements IClone {
pub mut:
	sha                  string
	start_line           u32
	end_line             u32
	original_line_number u32
	author               ?string
	author_mail          ?string
	author_time          ?i64
	author_tz            ?string
	committer_name       ?string
	committer_email      ?string
	committer_time       ?i64
	committer_tz         ?string
	summary              ?string
	previous             ?string
	filename             string
	boundary             bool
}

pub struct Blame implements IClone {
pub mut:
	entries   []BlameEntry
	messages  map[string]string
	tag_names map[string][]string
}

// Protobuf envelopes are typed in-memory contracts; transport encoding remains
// outside this source. Numeric GitStatus/LogOrder values match pinned git.proto.
pub enum ProtoFileStatusKind {
	untracked
	ignored
	unmerged
	tracked
}

pub struct ProtoFileStatusVariant {
pub mut:
	kind            ProtoFileStatusKind
	first_head      int
	second_head     int
	index_status    int
	worktree_status int
}

pub struct ProtoGitFileStatus {
pub mut:
	variant ?ProtoFileStatusVariant
}

pub struct ProtoStatusEntry implements IClone {
pub mut:
	repo_path                  string
	simple_status              int
	status                     ?ProtoGitFileStatus
	diff_stat_added            ?u32
	diff_stat_deleted          ?u32
	staged_diff_stat_added     ?u32
	staged_diff_stat_deleted   ?u32
	unstaged_diff_stat_added   ?u32
	unstaged_diff_stat_deleted ?u32
}

pub struct ProtoStashEntry implements IClone {
pub mut:
	oid       []u8
	message   string
	branch    ?string
	index     u64
	timestamp i64
}

pub struct ProtoUpstreamTracking {
pub mut:
	ahead  u64
	behind u64
}

pub struct ProtoGitUpstream implements IClone {
pub mut:
	ref_name string
	tracking ?ProtoUpstreamTracking
}

pub struct ProtoCommitSummary implements IClone {
pub mut:
	sha              string
	subject          string
	commit_timestamp i64
	author_name      string
}

pub struct ProtoBranch implements IClone {
pub mut:
	is_head            bool
	ref_name           string
	unix_timestamp     ?u64
	upstream           ?ProtoGitUpstream
	most_recent_commit ?ProtoCommitSummary
}

pub struct ProtoWorktree implements IClone {
pub mut:
	path     string
	ref_name string
	sha      string
	is_main  bool
	is_bare  bool
}

pub struct ProtoCommitDetails implements IClone {
pub mut:
	sha              string
	message          string
	commit_timestamp i64
	author_email     string
	author_name      string
}

pub struct UpdateRepository implements IClone {
pub mut:
	project_id              u64
	id                      u64
	abs_path                string
	entry_ids               []u64
	branch_summary          ?ProtoBranch
	updated_statuses        []ProtoStatusEntry
	removed_statuses        []string
	current_merge_conflicts []string
	scan_id                 u64
	is_last_update          bool
	head_commit_details     ?ProtoCommitDetails
	merge_message           ?string
	stash_entries           []ProtoStashEntry
	remote_upstream_url     ?string
	remote_origin_url       ?string
	linked_worktrees        []ProtoWorktree
	branch_list             []ProtoBranch
	repository_dir_abs_path ?string
	common_dir_abs_path     ?string
	branch_list_error       ?string
	remote_default_branch   ?string
}

pub struct ProtoBlameEntry implements IClone {
pub mut:
	sha                  []u8
	start_line           u32
	end_line             u32
	original_line_number u32
	author               ?string
	author_mail          ?string
	author_time          ?i64
	author_tz            ?string
	committer            ?string
	committer_mail       ?string
	committer_time       ?i64
	committer_tz         ?string
	summary              ?string
	previous             ?string
	filename             string
	boundary             bool
}

pub struct ProtoCommitMessage implements IClone {
pub mut:
	oid     []u8
	message string
}

pub struct ProtoCommitTagNames implements IClone {
pub mut:
	oid       []u8
	tag_names []string
}

pub struct ProtoBlameResponse implements IClone {
pub mut:
	entries   []ProtoBlameEntry
	messages  []ProtoCommitMessage
	tag_names []ProtoCommitTagNames
}

pub struct BlameBufferResponse implements IClone {
pub mut:
	blame_response ?ProtoBlameResponse
}

pub struct ProtoLogSourceValue implements IClone {
pub mut:
	kind  LogSourceKind
	value string
}

pub struct ProtoGitLogSource implements IClone {
pub mut:
	source ?ProtoLogSourceValue
}

pub struct ProtoInitialGraphCommit implements IClone {
pub mut:
	sha       string
	parents   []string
	ref_names []string
}

pub struct ProtoCommitData implements IClone {
pub mut:
	sha              string
	parents          []string
	author_name      string
	author_email     string
	commit_timestamp i64
	subject          string
	message          string
}

pub struct CommitMessagePair implements IClone {
pub mut:
	oid     string
	message string
}

pub struct CommitTagsPair implements IClone {
pub mut:
	oid       string
	tag_names []string
}
