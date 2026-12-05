// SPDX-License-Identifier: GPL-3.0-or-later
// Typed adapters for generated protobuf data used by proto.rs.
module protocore

import sync.arc

pub const remote_server_peer_id = PeerId{}
pub const remote_server_project_id = u64(0)
pub const dap_tcp_proxy_startup_prefix = '\x00zed-dap-proxy-startup:'

pub struct PeerId implements Copy {
pub:
	owner_id u32
	id       u32
}

pub struct Timestamp implements Copy {
pub:
	seconds u64
	nanos   u32
}

pub struct Nonce implements Copy {
pub:
	upper_half u64
	lower_half u64
}

pub struct Uint128 implements Copy {
pub:
	high u64
	low  u64
}

pub struct SystemTime implements Copy {
pub:
	before_epoch bool
	seconds      u64
	nanos        u32
}

// Native SystemTime ranges are platform-specific. The port normalizes Duration
// before asking the adapter to implement UNIX_EPOCH.checked_add.
pub interface SystemTimeAdapter {
	checked_add_epoch(seconds u64, nanos u32) ?SystemTime
}

pub struct VectorClockEntry implements Copy {
pub:
	replica_id u32
	timestamp  u32
}

pub enum MessagePriority {
	foreground
	background
}

pub enum EntityKind {
	none
	project
	channel
}

pub struct MessageDescriptor implements IClone {
pub:
	kind                   MessageKind
	name                   string
	priority               MessagePriority
	response               ?MessageKind
	entity                 EntityKind
	lsp_request            bool
	lsp_response           ?MessageKind
	stop_previous_requests bool
	requires_write         bool
}

// Generated schemas are an imported dependency. Their decoder supplies the
// complete wire body and fields required by the local macro adapters.
pub struct MessageBody implements IClone {
pub:
	encoded    []u8
	project_id u64
	channel_id u64
	buffer_id  u64
	version    []VectorClockEntry
}

pub struct Payload implements IClone {
pub:
	kind MessageKind
	body arc.Arc[MessageBody] @[required]
}

pub fn new_payload(kind MessageKind, body MessageBody) Payload {
	return Payload{ kind: kind, body: arc.new(body) }
}

pub struct BufferVersionView implements IClone {
	owner arc.Arc[MessageBody] @[required]
}

pub fn (view &'a BufferVersionView) get['a]() &'a MessageBody { return view.owner.get() }

pub struct Envelope implements IClone {
pub:
	id                 u32
	responding_to      ?u32
	original_sender_id ?PeerId
	ack_id             ?u32
mut:
	payloads []Payload
}

pub struct TypedEnvelope implements IClone {
pub:
	sender_id          PeerId
	original_sender_id ?PeerId
	message_id         u32
	payload            Payload @[required]
	received_at_nanos  u64
}

pub struct LspQuery implements IClone {
pub:
	project_id     u64
	lsp_request_id u64
	server_id      ?u64
mut:
	requests []Payload
}

pub struct LspResponse implements IClone {
pub:
	server_id u64
	payload   Payload @[required]
}

// Required native prost/generated-schema boundary, with no successful stubs.
pub interface EnvelopeCodec {
	decode(buffer &[]u8) !Envelope
	encode(envelope &Envelope, mut buffer []u8) !
	encoded_len(envelope &Envelope) uint
}

pub struct GitUpstream implements IClone {
pub:
	ref_name string
	tracking ?UpstreamTracking
}

pub struct UpstreamTracking implements Copy {
pub:
	ahead  u64
	behind u64
}

pub struct CommitSummary implements IClone {
pub:
	sha              string
	subject          string
	commit_timestamp i64
	author_name      string
}

pub struct Branch implements IClone {
pub:
	is_head            bool
	ref_name           string
	unix_timestamp     ?u64
	upstream           ?GitUpstream
	most_recent_commit ?CommitSummary
}

// GitFileStatus is a generated nested oneof; retain its complete wire value.
pub struct GitFileStatus implements IClone {
pub:
	encoded []u8
}

pub struct StatusEntry implements IClone {
pub:
	repo_path                  string
	simple_status              int
	status                     ?GitFileStatus
	diff_stat_added            ?u32
	diff_stat_deleted          ?u32
	staged_diff_stat_added     ?u32
	staged_diff_stat_deleted   ?u32
	unstaged_diff_stat_added   ?u32
	unstaged_diff_stat_deleted ?u32
}

pub struct Entry implements IClone {
pub:
	id             u64
	is_dir         bool
	path           string
	inode          u64
	mtime          ?Timestamp
	is_ignored     bool
	is_external    bool
	is_fifo        bool
	size           ?u64
	canonical_path ?string
	is_hidden      bool
	is_unloaded    bool
}

pub struct RepositoryEntry implements IClone {
pub:
	repository_id           u64
	branch_summary          ?Branch
	current_merge_conflicts []string
pub mut:
	updated_statuses []StatusEntry
	removed_statuses []string
}

pub struct UpdateWorktree implements IClone {
pub:
	project_id                   u64
	worktree_id                  u64
	root_name                    string
	abs_path                     string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
	scan_id                      u64
	is_last_update               bool
pub mut:
	updated_entries      []Entry
	removed_entries      []u64
	updated_repositories []RepositoryEntry
	removed_repositories []u64
}

pub struct GitCommitDetails implements IClone {
pub:
	sha              string
	message          string
	commit_timestamp i64
	author_email     string
	author_name      string
}

pub struct StashEntry implements IClone {
pub:
	oid       []u8
	message   string
	branch    ?string
	index     u64
	timestamp i64
}

pub struct Worktree implements IClone {
pub:
	path     string
	ref_name string
	sha      string
	is_main  bool
	is_bare  bool
}

pub struct UpdateRepository implements IClone {
pub:
	project_id              u64
	id                      u64
	abs_path                string
	entry_ids               []u64
	branch_summary          ?Branch
	current_merge_conflicts []string
	scan_id                 u64
	is_last_update          bool
	head_commit_details     ?GitCommitDetails
	merge_message           ?string
	stash_entries           []StashEntry
	remote_upstream_url     ?string
	remote_origin_url       ?string
	linked_worktrees        []Worktree
	repository_dir_abs_path ?string
	common_dir_abs_path     ?string
	remote_default_branch   ?string
pub mut:
	updated_statuses  []StatusEntry
	removed_statuses  []string
	branch_list       []Branch
	branch_list_error ?string
}
