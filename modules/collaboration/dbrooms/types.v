// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

import sync.arc

pub enum Role {
	admin
	member
	talker
	guest
	banned
}

pub struct ConnectionId implements IClone {
pub:
	id       u32
	owner_id u32
}

pub struct WorktreeMetadata implements IClone {
pub:
	id        u64
	abs_path  string
	root_name string
	visible   bool
}

pub struct Timestamp implements IClone {
pub:
	seconds u64
	nanos   u32
}

pub struct Entry implements IClone {
pub:
	id             u64
	is_dir         bool
	path           string
	inode          u64
	mtime          ?Timestamp
	canonical_path ?string
	is_ignored     bool
	is_external    bool
	is_hidden      bool
	size           ?u64
	is_fifo        bool
	is_unloaded    bool
}

pub struct WorktreeRow implements IClone {
pub:
	id                   i64
	project_id           i64
	abs_path             string
	root_name            string
	visible              bool
	scan_id              i64
	completed_scan_id    i64
	root_repo_common_dir ?string
}

pub struct EntryRow implements IClone {
pub:
	project_id     i64
	worktree_id    i64
	id             i64
	is_dir         bool
	path           string
	inode          i64
	mtime_seconds  i64
	mtime_nanos    i32
	canonical_path ?string
	is_ignored     bool
	is_external    bool
	is_hidden      bool
	is_fifo        bool
	is_unloaded    bool
	scan_id        i64
	is_deleted     bool
}

pub struct ProtoPayload implements IClone {
pub:
	kind    PayloadKind
	encoded string
}

pub enum PayloadKind {
	branch_summary
	head_commit_details
	linked_worktree
	branch
	stash
}

pub struct StatusEntry implements IClone {
pub:
	repo_path         string
	status_kind       int
	first_status      int
	second_status     int
	diff_stat_added   ?u32
	diff_stat_deleted ?u32
}

pub struct StatusRow implements IClone {
pub:
	project_id    i64
	repository_id i64
	repo_path     string
	status_kind   int
	first_status  int
	second_status int
	lines_added   ?i32
	lines_deleted ?i32
	scan_id       i64
	is_deleted    bool
}

pub struct RepositoryRow implements IClone {
pub:
	project_id              i64
	id                      i64
	legacy_worktree_id      ?i64
	abs_path                string
	entry_ids               string
	scan_id                 i64
	branch_summary          ?string
	head_commit_details     ?string
	current_merge_conflicts ?string
	merge_message           ?string
	remote_upstream_url     ?string
	remote_origin_url       ?string
	repository_dir_abs_path ?string
	common_dir_abs_path     ?string
	linked_worktrees        ?string
	is_deleted              bool
}

pub struct UpdateRepository implements IClone {
pub:
	project_id              u64
	id                      u64
	abs_path                string
	entry_ids               []u64
	scan_id                 u64
	is_last_update          bool
	branch_summary          []ProtoPayload
	head_commit_details     []ProtoPayload
	current_merge_conflicts []string
	merge_message           ?string
	remote_upstream_url     ?string
	remote_origin_url       ?string
	repository_dir_abs_path ?string
	common_dir_abs_path     ?string
	linked_worktrees        []ProtoPayload
	updated_statuses        []StatusEntry
	removed_statuses        []string
	branch_list             []ProtoPayload
	branch_list_error       ?string
	remote_default_branch   ?string
	stash_entries           []ProtoPayload
}

pub struct LanguageServer implements IClone {
pub:
	id            u64
	name          string
	language_name string
	worktree_id   ?u64
}

pub struct LanguageServerRow implements IClone {
pub:
	id            i64
	name          string
	language_name string
	worktree_id   ?i64
	capabilities  string
}

pub struct SettingsFile implements IClone {
pub:
	worktree_id      i64
	path             string
	content          string
	kind             int
	outside_worktree bool
}

pub struct LegacyRepositoryEntry implements IClone {
pub:
	repository_id           u64
	updated_statuses        []StatusEntry
	removed_statuses        []string
	current_merge_conflicts []string
	branch_summary          []ProtoPayload
}

pub struct ProjectCollaborator implements IClone {
pub:
	connection_id   ConnectionId
	user_id         i64
	replica_id      int
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub struct ProjectLanguageServer implements IClone {
pub:
	server       LanguageServer
	capabilities string
}

pub struct ProjectRow implements IClone {
pub:
	id                        i64
	room_id                   ?i64
	host_user_id              ?i64
	host_connection_id        ?i32
	host_connection_server_id ?i32
	windows_paths             bool
	features                  string
}

pub struct Collaborator implements IClone {
pub:
	project_id           i64
	connection_id        i32
	connection_server_id i32
	user_id              i64
	replica_id           int
	is_host              bool
	committer_name       ?string
	committer_email      ?string
}

pub struct NativeDatabase implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub struct NativeLock implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub struct LockHandle implements Drop {
	owner arc.Arc[NativeLock] @[required]
}

pub struct Database implements Drop {
	owner arc.Arc[NativeDatabase] @[required]
}

pub struct Transaction implements Drop {
pub:
	id     u64
	finish fn (u64, bool) @[required]
pub mut:
	locks     []LockHandle
	committed bool
	closed    bool
}

pub struct SqlNull {}

pub type SqlValue = SqlNull | bool | i64 | string

pub struct Query implements Drop {
pub mut:
	sql        string
	parameters []SqlValue
	stream     bool
}

pub struct RoomRow implements IClone {
pub:
	id           i64
	livekit_room string
	channel_id   ?i64
}

pub struct Channel implements IClone {
pub:
	id           i64
	requires_cla bool
	ancestors    []i64
	name         string
}

pub struct ParticipantRow implements IClone {
pub:
	id                             i64
	room_id                        i64
	user_id                        i64
	answering_connection_id        ?i32
	answering_connection_server_id ?i32
	answering_connection_lost      bool
	calling_user_id                i64
	calling_connection_id          i32
	calling_connection_server_id   ?i32
	participant_index              ?int
	role                           ?Role
	location_kind                  ?int
	location_project_id            ?i64
	initial_project_id             ?i64
}

pub fn (row &ParticipantRow) answering_connection() ?ConnectionId {
	id := row.answering_connection_id or { return none }
	owner := row.answering_connection_server_id or { return none }
	return ConnectionId{u32(id), u32(owner)}
}

pub fn (row &Collaborator) connection() ConnectionId {
	return ConnectionId{u32(row.connection_id), u32(row.connection_server_id)}
}

pub fn (project &ProjectRow) host_connection() !ConnectionId {
	id := project.host_connection_id or { return error('project has no host connection') }
	owner := project.host_connection_server_id or { return error('project has no host connection server') }
	return ConnectionId{u32(id), u32(owner)}
}

pub struct Follower implements IClone {
pub:
	room_id    i64
	project_id i64
	leader     ConnectionId
	follower   ConnectionId
}

pub enum LocationKind {
	shared_project
	unshared_project
	external
}

pub struct Location {
pub:
	kind       LocationKind
	project_id ?i64
}

pub struct ParticipantProject implements IClone {
pub:
	id                  i64
	worktree_root_names []string
}

pub struct Participant implements IClone {
pub:
	user_id           i64
	peer_id           ConnectionId
	participant_index int
	role              Role
	location          Location
pub mut:
	projects []ParticipantProject
}

pub struct PendingParticipant implements IClone {
pub:
	user_id            i64
	calling_user_id    i64
	initial_project_id ?i64
}

pub struct Room implements IClone {
pub:
	id                   i64
	livekit_room         string
	participants         []Participant
	pending_participants []PendingParticipant
	followers            []Follower
}

pub struct IncomingCall implements IClone {
pub:
	room_id              i64
	calling_user_id      i64
	participant_user_ids []i64
	initial_project      ?ParticipantProject
}

pub struct JoinRoom implements IClone {
pub:
	room    Room
	channel ?Channel
}

pub struct RefreshedRoom implements IClone {
pub:
	room                       Room
	channel                    ?Channel
	stale_participant_user_ids []i64
	canceled_calls_to_user_ids []i64
}

pub struct LeftProject implements IClone {
pub:
	id i64
pub mut:
	connection_ids []ConnectionId
	should_unshare bool
}

pub struct LeftRoom implements IClone {
pub:
	room                       Room
	channel                    ?Channel
	left_projects              []LeftProject
	canceled_calls_to_user_ids []i64
	deleted                    bool
}

pub struct RejoinedWorktree implements IClone {
pub:
	id                   u64
	abs_path             string
	root_name            string
	visible              bool
	scan_id              u64
	completed_scan_id    u64
	root_repo_common_dir ?string
pub mut:
	updated_entries      []Entry
	removed_entries      []u64
	updated_repositories []LegacyRepositoryEntry
	removed_repositories []u64
	diagnostic_summaries []string
	settings_files       []SettingsFile
}

pub struct RejoinedProject implements IClone {
pub:
	id                   i64
	old_connection_id    ConnectionId
	collaborators        []ProjectCollaborator
	updated_repositories []UpdateRepository
	removed_repositories []u64
	worktrees            []RejoinedWorktree
	language_servers     []ProjectLanguageServer
}

pub struct ResharedProject implements IClone {
pub:
	id                i64
	old_connection_id ConnectionId
	collaborators     []ProjectCollaborator
	worktrees         []WorktreeMetadata
}

pub struct RejoinedRoom implements IClone {
pub:
	room              Room
	channel           ?Channel
	rejoined_projects []RejoinedProject
	reshared_projects []ResharedProject
}

pub struct Scan {
pub:
	id      u64
	scan_id i64
}

pub struct RejoinProject implements IClone {
pub:
	id           i64
	worktrees    []Scan
	repositories []Scan
}

pub struct Reshare implements IClone {
pub:
	project_id i64
	worktrees  []WorktreeMetadata
}

pub struct RejoinRoom implements IClone {
pub:
	id                        i64
	reshared_projects         []Reshare
	rejoined_projects         []RejoinProject
	resends_worktree_settings bool
}

pub struct Rows implements IClone {
pub:
	rooms            []RoomRow
	participants     []ParticipantRow
	projects         []ProjectRow
	collaborators    []Collaborator
	worktrees        []WorktreeRow
	entries          []EntryRow
	repositories     []RepositoryRow
	statuses         []StatusRow
	settings         []SettingsFile
	language_servers []LanguageServerRow
	followers        []Follower
	channels         []Channel
	count            i64
	affected         u64
}

pub struct Empty {}

pub struct OptionalRoom {
pub:
	value ?Room
}

pub struct OptionalCall {
pub:
	value ?IncomingCall
}

pub struct OptionalConnection {
pub:
	value ?ConnectionId
}

pub struct OptionalChannelId {
pub:
	value ?i64
}

pub struct CallResult {
pub:
	room          Room
	incoming_call IncomingCall
}

pub type Outcome = Empty
	| Room
	| RefreshedRoom
	| OptionalCall
	| CallResult
	| OptionalRoom
	| JoinRoom
	| OptionalConnection
	| OptionalChannelId
	| RejoinedRoom
	| LeftRoom
	| []ConnectionId

pub struct TransactionGuard implements Drop {
pub mut:
	value  Outcome
	locks  []LockHandle
	closed bool
}

@[markused]
pub fn (mut guard TransactionGuard) drop() {
	if guard.closed { return }
	guard.closed = true
	guard.value = Outcome(Empty{})
	for mut lease in guard.locks { lease.drop() }
	guard.locks = []LockHandle{}
}

pub fn (guard &'a TransactionGuard) result['a]() &'a Outcome { return &guard.value }

fn (mut value NativeDatabase) drop() { value.release(value.id) }

fn (mut value NativeLock) drop() { value.release(value.id) }

pub fn new_lock(id u64, release fn (u64)) LockHandle {
	return LockHandle{arc.new(NativeLock{id, release})}
}

pub fn (handle &LockHandle) clone() LockHandle { return LockHandle{handle.owner.clone()} }

@[markused]
pub fn (mut handle LockHandle) drop() { handle.owner.drop() }

pub fn new_database(id u64, release fn (u64)) Database {
	return Database{arc.new(NativeDatabase{id, release})}
}

pub fn (db &Database) clone() Database { return Database{db.owner.clone()} }

pub fn (db &Database) id() u64 { return db.owner.get().id }

@[markused]
pub fn (mut db Database) drop() { db.owner.drop() }

@[markused]
pub fn (mut tx Transaction) drop() {
	if tx.closed { return }
	tx.closed = true
	tx.finish(tx.id, tx.committed)
	for mut lease in tx.locks { lease.drop() }
	tx.locks = []LockHandle{}
}

@[markused]
pub fn (mut query Query) drop() {
	query.sql = ''
	query.parameters = []SqlValue{}
}

// Missing SeaORM/native executor/protobuf/channel services are typed contracts.
// Queries retain the exact predicates and projections; all room authorization,
// mutations, filtering and response construction remain local to this module.
pub interface Host {
	requires_cla(role Role) bool
	decode_strings(value &string) ![]string
	decode_ids(value &string) ![]u64
	decode_payloads(kind PayloadKind, value &string) ![]ProtoPayload
	db_status_to_proto(status &StatusRow) !StatusEntry
mut:
	begin(database &Database, room_id ?i64, optional bool) !Transaction
	commit(tx &Transaction) !
	query(tx &Transaction, query Query) !Rows
	update_project_worktrees(project_id i64, worktrees &[]WorktreeMetadata, tx &Transaction) !
	channel_buffer_connection_lost(connection ConnectionId, tx &Transaction) !
	remove_room_cache(room_id i64)
}

pub struct OptionalRejoinedProject {
pub:
	value ?RejoinedProject
}
