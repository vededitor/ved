// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

import rand
import encoding.hex
import time

pub const default_thread_title = 'New Agent Thread'
pub const zed_agent_id = 'zed'
pub const remote_migration_key = 'thread-metadata-remote-connection-backfill'
pub const thread_id_migration_key = 'thread-metadata-thread-id-backfill'

// UUID is a Copy value in Rust. Fixed 16-byte storage preserves that behavior.
pub struct ThreadId {
pub:
	bytes [16]u8
}

pub fn thread_id_new() ThreadId { return thread_id_from_string(rand.uuid_v4()) or { panic(err) } }

pub fn thread_id_from_string(value string) !ThreadId {
	compact := value.replace('-', '')
	if compact.len != 32 { return error('invalid UUID') }
	bytes := hex.decode(compact)!
	return ThreadId{ bytes: [16]u8{init: bytes[index]} }
}

pub fn thread_id_to_key_string(id ThreadId) string {
	text := hex.encode(id.bytes[..])
	return '${text[..8]}-${text[8..12]}-${text[12..16]}-${text[16..20]}-${text[20..]}'
}

// Chrono DateTime<Utc> is Copy; sorting uses instant/nanosecond, not its text.
pub struct Timestamp {
pub:
	seconds i64
	nanos   int
}

pub fn timestamp_parse(value string) !Timestamp {
	parsed := time.parse_rfc3339(value)!
	return Timestamp{ seconds: parsed.unix(), nanos: parsed.nanosecond }
}

pub fn timestamp_now() Timestamp {
	value := time.utc()
	return Timestamp{ seconds: value.unix(), nanos: value.nanosecond }
}

pub fn timestamp_rfc3339(value Timestamp) string {
	base := time.unix(value.seconds).format_ss().replace(' ', 'T')
	if value.nanos == 0 { return '${base}+00:00' }
	width := if value.nanos % 1000000 == 0 {
		3
	} else if value.nanos % 1000 == 0 {
		6
	} else {
		9
	}
	fraction := '${value.nanos:09}'
	return '${base}.${fraction[..width]}+00:00'
}

fn timestamp_after(a Timestamp, b Timestamp) bool {
	return a.seconds > b.seconds || (a.seconds == b.seconds && a.nanos > b.nanos)
}

pub enum RemoteKind {
	ssh
	wsl
	docker
}

// Native remote options retain their complete serde representation. The sibling
// codec supplies it together with the exact identity fields used by identity().
pub struct RemoteConnection implements IClone {
pub:
	kind         RemoteKind
	host         string
	username     OptionalText
	port         ?u16
	distro_name  string
	user         OptionalText
	container_id string
	remote_user  string
	serialized   string
}

pub struct OptionalRemote implements IClone {
	values []RemoteConnection
}

pub fn some_remote(value RemoteConnection) OptionalRemote {
	return OptionalRemote{ values: [value] }
}

pub fn has_remote(value &OptionalRemote) bool { return value.values.len == 1 }

pub fn remote_snapshot(value &OptionalRemote) []RemoteConnection { return value.values.clone() }

pub fn remote_identity_equal(a &RemoteConnection, b &RemoteConnection) bool {
	if a.kind != b.kind { return false }
	return match a.kind {
		.ssh {
			a.host == b.host && optional_text_equal(&a.username, &b.username) && a.port == b.port
		}
		.wsl { a.distro_name == b.distro_name && optional_text_equal(&a.user, &b.user) }
		.docker { a.container_id == b.container_id && a.remote_user == b.remote_user }
	}
}

pub fn optional_remote_equal(a &OptionalRemote, b &OptionalRemote) bool {
	if has_remote(a) != has_remote(b) { return false }
	if !has_remote(a) { return true }
	return remote_identity_equal(&a.values[0], &b.values[0])
}

pub struct ThreadMetadata implements IClone {
pub mut:
	thread_id         ThreadId
	session_id        OptionalText
	agent_id          OptionalText
	title             OptionalText
	title_override    OptionalText
	updated_at        Timestamp
	created_at        ?Timestamp
	interacted_at     ?Timestamp
	worktree_paths    WorktreePaths
	remote_connection OptionalRemote
	archived          bool
}

pub fn is_draft(metadata &ThreadMetadata) bool { return !has_text(&metadata.session_id) }

pub fn title(metadata &ThreadMetadata) OptionalText {
	if has_text(&metadata.title_override) { return metadata.title_override.clone() }
	return metadata.title.clone()
}

pub fn display_title(metadata &ThreadMetadata) string {
	value := title(metadata)
	if has_text(&value) { return optional_text_copy(&value) }
	return default_thread_title
}

pub fn folder_paths(metadata &ThreadMetadata) PathList {
	return metadata.worktree_paths.folders.clone()
}

pub fn main_worktree_paths(metadata &ThreadMetadata) PathList {
	return metadata.worktree_paths.mains.clone()
}

pub fn references_folder_path(metadata &ThreadMetadata, path &string) bool {
	return path_list_contains(&metadata.worktree_paths.folders, path)
}

pub fn matches_remote_connection(metadata &ThreadMetadata, remote &OptionalRemote) bool {
	return optional_remote_equal(&metadata.remote_connection, remote)
}

pub struct AgentSessionInfo implements IClone {
pub:
	session_id OptionalText
	work_dirs  []PathList
	title      OptionalText
	updated_at ?Timestamp
	created_at ?Timestamp
}

pub fn agent_session_info_from(metadata &ThreadMetadata) AgentSessionInfo {
	mut session_id := metadata.session_id.clone()
	if !has_text(&session_id) {
		session_id = some_text(thread_id_to_key_string(metadata.thread_id))
	}
	return AgentSessionInfo{ session_id: session_id, work_dirs: [folder_paths(metadata)], title: title(metadata), updated_at: metadata.updated_at, created_at: metadata.created_at }
}

pub struct ArchivedGitWorktree implements IClone {
pub:
	id                   i64
	worktree_path        string
	main_repo_path       string
	branch_name          OptionalText
	staged_commit_hash   string
	unstaged_commit_hash string
	original_commit_hash string
}

pub enum DbOperationKind {
	upsert
	delete
}

pub struct DbOperation implements IClone {
pub:
	kind      DbOperationKind
	thread_id ThreadId
	metadata  []ThreadMetadata
}

pub fn upsert_operation(metadata ThreadMetadata) DbOperation {
	return DbOperation{ kind: .upsert, thread_id: metadata.thread_id, metadata: [metadata] }
}

pub fn delete_operation(id ThreadId) DbOperation {
	return DbOperation{ kind: .delete, thread_id: id }
}

pub fn db_operation_id(operation &DbOperation) ThreadId { return operation.thread_id }

pub enum EffectKind {
	notify
	thread_archived
	delete_draft_prompt
	observe_new_conversations
	unsubscribe_conversation
	log_info
	log_error
}

pub struct Effect implements IClone {
pub:
	kind      EffectKind
	thread_id ThreadId
	entity_id u64
	message   string
}

pub struct ConversationSnapshot implements IClone {
pub:
	thread_id         ThreadId
	root_present      bool
	via_collab        bool
	is_draft          bool
	session_id        OptionalText
	agent_id          OptionalText
	title             OptionalText
	worktree_paths    WorktreePaths
	remote_connection OptionalRemote
	now               Timestamp
}

pub struct LegacyThreadEntry implements IClone {
pub:
	session_id   OptionalText
	title        OptionalText
	updated_at   Timestamp
	created_at   ?Timestamp
	folder_paths PathList
}

pub struct RecentWorkspace implements IClone {
pub:
	paths    PathList
	remote   OptionalRemote
	is_local bool
}
