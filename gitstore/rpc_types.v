// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// The native protobuf adapter decodes the selected message into this owning
// envelope. Fields with a protobuf name shared by different message types are
// disambiguated explicitly: options -> push_options / commit_options,
// path -> path / project_path, mode -> reset_mode / diff_mode, and the
// optional create-worktree commit -> optional_commit (other commits are strings).
pub struct RpcPayload implements IClone {
pub mut:
	project_id              u64
	repository_id           u64
	buffer_id               u64
	askpass_id              u64
	path                    string
	abs_path                string
	remote_repo             string
	branch                  string
	paths                   []string
	project_path            ?ProjectPath
	fallback_branch_name    string
	repo                    string
	remote                  ?string
	remote_name             string
	remote_url              string
	branch_name             ?string
	remote_branch_name      string
	unshallow               bool
	push_options            ?int
	rebase                  bool
	staged                  ?bool
	message                 ?string
	index                   ?u64
	text                    ?string
	hook                    int
	name                    ?string
	email                   ?string
	commit_options          ?CommitOptions
	is_push                 bool
	directory               string
	commit                  string
	optional_commit         ?string
	use_existing_branch     bool
	force                   bool
	old_path                string
	new_path                string
	worktree_path           string
	shas                    []string
	log_source              ?ProtoGitLogSource
	log_order               int
	query                   string
	case_sensitive          bool
	action                  ?RpcRefAction
	include_remote_name     bool
	base_branch             ?string
	new_name                string
	is_remote               bool
	staged_commit_sha       string
	unstaged_commit_sha     string
	ignore_shallow_boundary bool
	reset_mode              int
	is_dir                  bool
	prompt                  string
	diff_mode               int
	merge_base_ref          ?string
	includes_worktree       bool
	is_merge                bool
	base                    string
	head                    string
	oid                     string
	revision                string
	version                 map[u64]u64
	selection               ?RpcLineRange
	update                  ?UpdateRepository
	diff_bases              ?UpdateDiffBases
}

pub struct RpcLineRange {
pub mut:
	start u64
	end   u64
}

pub enum RpcRefActionKind {
	create_to_commit
	update_to_commit
	delete
}

pub struct RpcRefAction implements IClone {
pub mut:
	kind     RpcRefActionKind
	ref_name string
	sha      string
}

pub struct RpcEnvelope implements IClone {
pub mut:
	payload            RpcPayload
	sender_id          u64
	original_sender_id ?u64
}

pub struct RpcResponse implements IClone {
pub mut:
	payload string = '{}'
}

pub struct RpcRegistration implements IClone {
pub mut:
	name string
	kind string
}

pub struct RpcOperation implements IClone {
pub mut:
	id           u64
	kind         string
	phase        string
	envelope     RpcEnvelope
	child_id     u64
	request_id   u64
	result       ?RpcResponse
	failure      ?string
	complete     bool
	saved        RepositoryResult
	native_ready ?RepositoryResult
	opened       ?OpenedDiff
	waits        []u64
	commits      []ProtoCommitData
	stream_id    u64
}

pub struct RpcStreamChunk implements IClone {
pub mut:
	payload string
	failure ?string
}

pub struct RpcStream implements IClone {
pub mut:
	id               u64
	kind             string
	repository_id    u64
	child_id         u64
	log_source       LogSource
	log_order        LogOrder
	chunks           []RpcStreamChunk
	shas             []string
	closed           bool
	cancelled        bool
	graph_generation u64
}

pub struct RpcSuccessResponse {
pub mut:
	success bool
}

pub struct RpcRemotesResponse implements IClone {
pub mut:
	remotes []RpcRemote
}

pub struct RpcRemote implements IClone {
pub mut:
	name string
	url  ?string
}

pub struct RpcWorktreesResponse implements IClone {
pub mut:
	worktrees []ProtoWorktree
}

pub struct RpcBranchesResponse implements IClone {
pub mut:
	branches []ProtoBranch
	error    ?string
}

pub struct RpcHeadResponse implements IClone {
pub mut:
	sha ?string
}

pub struct RpcDefaultBranchResponse implements IClone {
pub mut:
	branch ?string
}

pub struct RpcCommitDataResponse implements IClone {
pub mut:
	commits []ProtoCommitData
}

pub struct RpcGraphResponse implements IClone {
pub mut:
	commits []ProtoInitialGraphCommit
}

pub struct RpcSearchResponse implements IClone {
pub mut:
	shas []string
}

pub struct RpcStreamResponse {
pub mut:
	stream_id u64
}

pub struct RpcTimestamp {
pub mut:
	seconds u64
	nanos   u32
}

pub struct RpcCreatedAtResponse {
pub mut:
	created_at ?RpcTimestamp
}

pub struct RpcCheckpoint implements IClone {
pub mut:
	staged_commit_sha   string
	unstaged_commit_sha string
}

pub struct RpcCommitDiffFile implements IClone {
pub mut:
	path      string
	old_text  ?string
	new_text  ?string
	is_binary bool
}

pub struct RpcCommitDiffResponse implements IClone {
pub mut:
	files               []RpcCommitDiffFile
	is_shallow_boundary bool
}

pub struct RpcBufferResponse {
pub mut:
	buffer_id u64
}

pub struct RpcPasswordResponse implements IClone {
pub mut:
	response string
}

pub struct RpcPushedResponse implements IClone {
pub mut:
	pushed_to []string
}

pub struct RpcDiffResponse implements IClone {
pub mut:
	diff string
}

pub struct NativeTreeDiffEntry implements IClone {
pub mut:
	path   string
	status CommitFileStatus
	old    ?string
}

pub struct NativeTreeDiff implements IClone {
pub mut:
	entries []NativeTreeDiffEntry
}

pub struct RpcTreeDiffEntry implements IClone {
pub mut:
	path   string
	status int
	oid    ?string
}

pub struct RpcTreeDiffResponse implements IClone {
pub mut:
	entries []RpcTreeDiffEntry
}

pub struct RpcBlobResponse implements IClone {
pub mut:
	content string
}

pub struct RpcTemplateResponse implements IClone {
pub mut:
	template ?string
}

pub struct RpcUnstagedResponse implements IClone {
pub mut:
	staged_text ?string
}

pub struct RpcUncommittedResponse implements IClone {
pub mut:
	mode           int
	committed_text ?string
	staged_text    ?string
}

pub struct RpcPermalinkResponse implements IClone {
pub mut:
	permalink string
}

pub struct RpcBlameAtRevisionResponse implements IClone {
pub mut:
	content   string
	entries   []ProtoBlameEntry
	messages  []ProtoCommitMessage
	tag_names []ProtoCommitTagNames
}
