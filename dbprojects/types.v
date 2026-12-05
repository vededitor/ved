// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

import sync.arc

pub enum Role {
	admin
	member
	talker
	guest
	banned
}

pub enum Capability {
	read_only
	read_write
}

pub enum PathStyle {
	unix
	windows
}

pub enum ScopeKind {
	database
	room
	project
}

pub enum PayloadKind {
	branch_summary
	head_commit_details
	linked_worktree
	branch
	stash
}

pub struct ConnectionId implements IClone {
pub:
	id u32
	owner_id u32
}

pub struct Scope implements IClone {
pub:
	kind ScopeKind
	id i64
}

pub struct ProjectRow implements IClone {
pub:
	id i64
	room_id ?i64
	host_user_id ?i64
	host_connection_id ?i32
	host_connection_server_id ?i32
	windows_paths bool
	features string
}

pub struct Participant implements IClone {
pub:
	room_id i64
	user_id i64
	answering_connection_id ?i32
	answering_connection_server_id ?i32
	role ?Role
}

pub struct Collaborator implements IClone {
pub:
	project_id i64
	connection_id i32
	connection_server_id i32
	user_id i64
	replica_id int
	is_host bool
	committer_name ?string
	committer_email ?string
}

pub struct Room implements IClone {
pub:
	id i64
	payload string
}

pub struct WorktreeMetadata implements IClone {
pub:
	id u64
	abs_path string
	root_name string
	visible bool
}

pub struct Timestamp implements IClone {
pub:
	seconds u64
	nanos u32
}

pub struct Entry implements IClone {
pub:
	id u64
	is_dir bool
	path string
	inode u64
	mtime ?Timestamp
	canonical_path ?string
	is_ignored bool
	is_external bool
	is_hidden bool
	size ?u64
	is_fifo bool
	is_unloaded bool
}

pub struct WorktreeRow implements IClone {
pub:
	id i64
	project_id i64
	abs_path string
	root_name string
	visible bool
	scan_id i64
	completed_scan_id i64
	root_repo_common_dir ?string
}

pub struct EntryRow implements IClone {
pub:
	project_id i64
	worktree_id i64
	id i64
	is_dir bool
	path string
	inode i64
	mtime_seconds i64
	mtime_nanos i32
	canonical_path ?string
	is_ignored bool
	is_external bool
	is_hidden bool
	is_fifo bool
	is_unloaded bool
}

pub struct UpdateWorktree implements IClone {
pub:
	project_id u64
	worktree_id u64
	root_name string
	abs_path string
	scan_id u64
	is_last_update bool
	root_repo_common_dir ?string
	updated_entries []Entry
	removed_entries []u64
}

pub struct ProtoPayload implements IClone {
pub:
	kind PayloadKind
	encoded string
}

pub struct StatusEntry implements IClone {
pub:
	repo_path string
	status_kind int
	first_status int
	second_status int
	diff_stat_added ?u32
	diff_stat_deleted ?u32
}

pub struct StatusRow implements IClone {
pub:
	project_id i64
	repository_id i64
	repo_path string
	status_kind int
	first_status int
	second_status int
	lines_added ?i32
	lines_deleted ?i32
}

pub struct RepositoryRow implements IClone {
pub:
	project_id i64
	id i64
	legacy_worktree_id ?i64
	abs_path string
	entry_ids string
	scan_id i64
	branch_summary ?string
	head_commit_details ?string
	current_merge_conflicts ?string
	merge_message ?string
	remote_upstream_url ?string
	remote_origin_url ?string
	repository_dir_abs_path ?string
	common_dir_abs_path ?string
	linked_worktrees ?string
}

pub struct UpdateRepository implements IClone {
pub:
	project_id u64
	id u64
	abs_path string
	entry_ids []u64
	scan_id u64
	is_last_update bool
	branch_summary []ProtoPayload
	head_commit_details []ProtoPayload
	current_merge_conflicts []string
	merge_message ?string
	remote_upstream_url ?string
	remote_origin_url ?string
	repository_dir_abs_path ?string
	common_dir_abs_path ?string
	linked_worktrees []ProtoPayload
	updated_statuses []StatusEntry
	removed_statuses []string
	branch_list []ProtoPayload
	branch_list_error ?string
	remote_default_branch ?string
	stash_entries []ProtoPayload
}

pub struct RemoveRepository implements IClone {
pub:
	project_id u64
	id u64
}

pub struct DiagnosticSummary implements IClone {
pub:
	path string
	language_server_id u64
	error_count u32
	warning_count u32
}

pub struct DiagnosticRow implements IClone {
pub:
	worktree_id i64
	path string
	language_server_id i64
	error_count i32
	warning_count i32
}

pub struct UpdateDiagnosticSummary implements IClone {
pub:
	project_id u64
	worktree_id u64
	summary []DiagnosticSummary
}

pub struct LanguageServer implements IClone {
pub:
	id u64
	name string
	language_name string
	worktree_id ?u64
}

pub struct LanguageServerRow implements IClone {
pub:
	id i64
	name string
	language_name string
	worktree_id ?i64
	capabilities string
}

pub struct StartLanguageServer implements IClone {
pub:
	project_id u64
	server []LanguageServer
	capabilities string
}

pub struct UpdateWorktreeSettings implements IClone {
pub:
	project_id u64
	worktree_id u64
	kind ?int
	path string
	content ?string
	outside_worktree ?bool
}

pub struct SettingsFile implements IClone {
pub:
	worktree_id i64
	path string
	content string
	kind int
	outside_worktree bool
}

pub struct LegacyRepositoryEntry implements IClone {
pub:
	repository_id u64
	updated_statuses []StatusEntry
	removed_statuses []string
	current_merge_conflicts []string
	branch_summary []ProtoPayload
}

pub struct ProjectCollaborator implements IClone {
pub:
	connection_id ConnectionId
	user_id i64
	replica_id int
	is_host bool
	committer_name ?string
	committer_email ?string
}

pub struct ProjectLanguageServer implements IClone {
pub:
	server LanguageServer
	capabilities string
}

pub struct Project implements IClone {
pub:
	id i64
	role Role
	collaborators []ProjectCollaborator
	worktrees []Worktree
	repositories []UpdateRepository
	language_servers []ProjectLanguageServer
	path_style PathStyle
	features []string
}

pub struct LeftProject implements IClone {
pub:
	id i64
	should_unshare bool
	connection_ids []ConnectionId
}

pub struct SharedProject implements IClone {
pub:
	id i64
	room Room
}

pub struct UnsharedProject implements IClone {
pub:
	unshared bool
	rooms []Room
	guests []ConnectionId
}

pub struct UpdatedProject implements IClone {
pub:
	rooms []Room
	guests []ConnectionId
}

pub struct JoinedProject implements IClone {
pub:
	project Project
	replica_id int
}

pub struct LeftProjectResult implements IClone {
pub:
	rooms []Room
	project LeftProject
}

pub struct ConnectionSet implements IClone {
pub:
	values []ConnectionId
}

pub struct BufferConnections implements IClone {
pub:
	host ConnectionId
	guests []ConnectionId
}

pub struct OptionalRoomId implements IClone {
pub:
	value ?i64
}

pub struct AccessResult implements IClone {
pub:
	project ProjectRow
	role Role
}

pub struct ReplicaIds implements IClone {
pub:
	local int
	remote_server int
	first_collab int
}

pub struct Rows implements IClone {
pub:
	projects []ProjectRow
	participants []Participant
	collaborators []Collaborator
	worktrees []WorktreeRow
	entries []EntryRow
	repositories []RepositoryRow
	statuses []StatusRow
	diagnostics []DiagnosticRow
	settings []SettingsFile
	language_servers []LanguageServerRow
	count ?i64
	affected u64
}

pub struct Worktree implements IClone {
pub:
 id u64
 abs_path string
 root_name string
 visible bool
 scan_id u64
 completed_scan_id u64
 root_repo_common_dir ?string
pub mut:
 entries []Entry
 diagnostic_summaries []DiagnosticSummary
 settings_files []SettingsFile
 legacy_repository_entries map[u64]LegacyRepositoryEntry
}

// Typed native leases retain the database and transaction locks independently
// of an executor stack. Native completion must roll back when committed=false.
pub struct NativeDatabase implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
fn (mut value NativeDatabase) drop() { value.release(value.id) }
pub struct NativeLock implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
fn (mut value NativeLock) drop() { value.release(value.id) }
pub struct LockHandle implements Drop {
 owner arc.Arc[NativeLock] @[required]
}
pub fn new_lock(id u64, release fn (u64)) LockHandle {return LockHandle{arc.new(NativeLock{id,release})}}
pub fn (handle &LockHandle) clone() LockHandle {return LockHandle{handle.owner.clone()}}
@[markused]
pub fn (mut handle LockHandle) drop() {handle.owner.drop()}

pub struct Database implements Drop {
 owner arc.Arc[NativeDatabase] @[required]
}
pub fn new_database(id u64, release fn (u64)) Database {
 return Database{arc.new(NativeDatabase{id, release})}
}
pub fn (db &Database) clone() Database { return Database{db.owner.clone()} }
pub fn (db &Database) id() u64 { return db.owner.get().id }
pub fn (db &'a Database) native['a]() &'a NativeDatabase { return db.owner.get() }
@[markused]
pub fn (mut db Database) drop() { db.owner.drop() }

pub struct Transaction implements Drop {
pub:
 id u64
 finish fn (u64, bool) @[required]
pub mut:
 locks []LockHandle
 committed bool
}
@[markused]
pub fn (mut tx Transaction) drop() {
 tx.finish(tx.id, tx.committed)
 tx.locks = []LockHandle{}
}
pub struct Empty {}
pub struct SqlNull {}
pub type SqlValue = SqlNull | bool | i64 | string
pub struct Query implements Drop {
pub mut:
 sql string
 parameters []SqlValue
 stream bool
}
@[markused]
pub fn (mut query Query) drop() { query.sql = '' query.parameters = []SqlValue{} }
pub fn (query &'a Query) statement['a]() &'a string { return &query.sql }

pub type Outcome = Empty | u64 | ProjectRow | SharedProject | UnsharedProject | UpdatedProject | JoinedProject | LeftProjectResult | ConnectionId | ConnectionSet | BufferConnections | OptionalRoomId | Room | []ConnectionId
pub struct TransactionGuard implements Drop {
pub mut:
 value Outcome
 locks []LockHandle
}
@[markused]
pub fn (mut guard TransactionGuard) drop() { guard.value = Outcome(Empty{}) guard.locks = []LockHandle{} }
pub fn (guard &'a TransactionGuard) result['a]() &'a Outcome { return &guard.value }

pub fn (project &ProjectRow) host_connection() !ConnectionId {
 id := project.host_connection_id or { return error('project has no host connection') }
 owner := project.host_connection_server_id or { return error('project has no host connection server') }
 return ConnectionId{u32(id), u32(owner)}
}
pub fn (row &Collaborator) connection() ConnectionId {
 return ConnectionId{u32(row.connection_id), u32(row.connection_server_id)}
}

// Native dependencies are individual database and protobuf/serde operations.
// ProtoPayload retains all fields of missing generated protobuf records in
// encoded form. Host validates the corresponding PayloadKind on decode.
// The local code owns every query, conflict column, transaction scope,
// authorization decision, deserialization fallback, and result projection.
pub interface Host {
 max_worktree_update_chunk_size() int
 replica_ids() ReplicaIds
 can_edit_projects(role Role) bool
 can_read_projects(role Role) bool
 settings_kind(kind int) !int
 default_settings_kind() int
 encode_payload(payload &ProtoPayload) string
 encode_payloads(payloads &[]ProtoPayload) string
 decode_payload(kind PayloadKind, value &string) !ProtoPayload
 decode_payloads(kind PayloadKind, value &string) ![]ProtoPayload
 proto_status_to_db(status &StatusEntry) StatusRow
 db_status_to_proto(status &StatusRow) !StatusEntry
mut:
 begin(database &Database, scope Scope) !Transaction
 commit(tx &Transaction) !
 query(tx &Transaction, query Query) !Rows
 get_room(room_id i64, tx &Transaction) !Room
 log_error(message string)
}
