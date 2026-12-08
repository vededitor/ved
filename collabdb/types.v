// SPDX-License-Identifier: GPL-3.0-or-later
module collabdb

// Missing generated protobuf/ORM records retain their serialized payload.
// The database driver is responsible for decoding their original wire schema.
pub struct WireRecord implements IClone {
pub:
	encoded []u8
}

pub type ExternalChannelMemberModel = WireRecord
pub type ExternalChannelModel = WireRecord
pub type ExternalProtoChannelBufferVersion = WireRecord
pub type ExternalProtoChannelMemberKind = i32
pub type ExternalProtoCollaborator = WireRecord
pub type ExternalProtoDiagnosticSummary = WireRecord
pub type ExternalProtoEntry = WireRecord
pub type ExternalProtoLanguageServer = WireRecord
pub type ExternalProtoRejoinedChannelBuffer = WireRecord
pub type ExternalProtoRepositoryEntry = WireRecord
pub type ExternalProtoRoom = WireRecord
pub type ExternalProtoUpdateRepository = WireRecord
pub type ExternalProtoWorktreeMetadata = WireRecord

pub enum ChannelVisibility {
	public_channel
	members
}

pub enum ChannelRole {
	admin
	member
	talker
	guest
	banned
}

pub enum PathStyle {
	posix
	windows
}

pub enum LocalSettingsKind {
	settings
	tasks
	editorconfig
	debug
}

pub enum ProtoLocalSettingsKind {
	settings
	tasks
	editorconfig
	debug
}

pub struct ConnectionId {
pub:
	id       u32
	owner_id u32
}

pub struct IntRange {
pub:
	first i32
	last  i32
}

pub struct VersionRange implements IClone {
pub:
	first string
	last  string
}

pub struct Notification implements IClone {
pub:
	user_id      i64
	notification WireRecord
}

pub type NotificationBatch = []Notification

pub struct Invite implements IClone {
pub:
	email_address           string
	email_confirmation_code string
}

pub struct NewUserResult implements IClone {
pub:
	user_id i64
}

pub struct MembershipUpdated implements IClone {
pub:
	channel_id       i64
	new_channels     ChannelsForUser
	removed_channels []i64
}

pub struct InviteMemberResult implements IClone {
pub:
	channel       Channel
	notifications NotificationBatch
}

pub struct RespondToChannelInvite implements IClone {
pub:
	membership_update ?MembershipUpdated
	notifications     NotificationBatch
}

pub struct RemoveChannelMemberResult implements IClone {
pub:
	membership_update MembershipUpdated
	notification_id   ?i64
}

pub struct Channel implements IClone {
pub:
	id            i64
	name          string
	visibility    ChannelVisibility
	parent_path   []i64
	channel_order i32
}

pub struct ChannelMember implements IClone {
pub:
	role    ChannelRole
	user_id i64
	kind    ExternalProtoChannelMemberKind
}

pub struct ChannelsForUser implements IClone {
pub:
	channels                 []Channel
	channel_memberships      []ExternalChannelMemberModel
	channel_participants     map[i64][]i64
	invited_channels         []Channel
	observed_buffer_versions []ExternalProtoChannelBufferVersion
	latest_buffer_versions   []ExternalProtoChannelBufferVersion
}

pub struct RejoinedChannelBuffer implements IClone {
pub:
	buffer            ExternalProtoRejoinedChannelBuffer
	old_connection_id ConnectionId
}

pub struct JoinRoom implements IClone {
pub:
	room    ExternalProtoRoom
	channel ?ExternalChannelModel
}

pub struct RejoinedRoom implements IClone {
pub:
	room              ExternalProtoRoom
	rejoined_projects []RejoinedProject
	reshared_projects []ResharedProject
	channel           ?ExternalChannelModel
}

pub struct ResharedProject implements IClone {
pub:
	id                i64
	old_connection_id ConnectionId
	collaborators     []ProjectCollaborator
	worktrees         []ExternalProtoWorktreeMetadata
}

pub struct RejoinedProject implements IClone {
pub:
	id                   i64
	old_connection_id    ConnectionId
	collaborators        []ProjectCollaborator
	worktrees            []RejoinedWorktree
	updated_repositories []ExternalProtoUpdateRepository
	removed_repositories []u64
	language_servers     []LanguageServer
}

pub struct RejoinedWorktree implements IClone {
pub:
	id                   u64
	abs_path             string
	root_name            string
	visible              bool
	updated_entries      []ExternalProtoEntry
	removed_entries      []u64
	updated_repositories []ExternalProtoRepositoryEntry
	removed_repositories []u64
	diagnostic_summaries []ExternalProtoDiagnosticSummary
	settings_files       []WorktreeSettingsFile
	scan_id              u64
	completed_scan_id    u64
	root_repo_common_dir ?string
}

pub struct LeftRoom implements IClone {
pub:
	room                       ExternalProtoRoom
	channel                    ?ExternalChannelModel
	left_projects              map[i64]LeftProject
	canceled_calls_to_user_ids []i64
	deleted                    bool
}

pub struct RefreshedRoom implements IClone {
pub:
	room                       ExternalProtoRoom
	channel                    ?ExternalChannelModel
	stale_participant_user_ids []i64
	canceled_calls_to_user_ids []i64
}

pub struct RefreshedChannelBuffer implements IClone {
pub:
	connection_ids []ConnectionId
	collaborators  []ExternalProtoCollaborator
}

pub struct Project implements IClone {
pub:
	id               i64
	role             ChannelRole
	collaborators    []ProjectCollaborator
	worktrees        map[u64]Worktree
	repositories     []ExternalProtoUpdateRepository
	language_servers []LanguageServer
	path_style       PathStyle
	features         []string
}

pub struct ProjectCollaborator implements IClone {
pub:
	connection_id   ConnectionId
	user_id         i64
	replica_id      i32
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub struct LanguageServer implements IClone {
pub:
	server       ExternalProtoLanguageServer
	capabilities string
}

pub struct LeftProject implements IClone {
pub:
	id             i64
	should_unshare bool
	connection_ids []ConnectionId
}

pub struct Worktree implements IClone {
pub:
	id                        u64
	abs_path                  string
	root_name                 string
	visible                   bool
	entries                   []ExternalProtoEntry
	legacy_repository_entries map[u64]ExternalProtoRepositoryEntry
	diagnostic_summaries      []ExternalProtoDiagnosticSummary
	settings_files            []WorktreeSettingsFile
	scan_id                   u64
	completed_scan_id         u64
	root_repo_common_dir      ?string
}

pub struct WorktreeSettingsFile implements IClone {
pub:
	path             string
	content          string
	kind             LocalSettingsKind
	outside_worktree bool
}

pub struct NewExtensionVersion implements IClone {
pub:
	name             string
	version          string
	description      string
	authors          []string
	repository       string
	schema_version   i32
	wasm_api_version ?string
	provides         []string
	published_at     string
}

pub struct ExtensionVersionConstraints implements IClone {
pub:
	schema_versions   IntRange
	wasm_api_versions VersionRange
}

pub fn (value &ExternalChannelMemberModel) clone() ExternalChannelMemberModel {
	return ExternalChannelMemberModel(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalChannelModel) clone() ExternalChannelModel {
	return ExternalChannelModel(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoChannelBufferVersion) clone() ExternalProtoChannelBufferVersion {
	return ExternalProtoChannelBufferVersion(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoCollaborator) clone() ExternalProtoCollaborator {
	return ExternalProtoCollaborator(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoDiagnosticSummary) clone() ExternalProtoDiagnosticSummary {
	return ExternalProtoDiagnosticSummary(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoEntry) clone() ExternalProtoEntry {
	return ExternalProtoEntry(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoLanguageServer) clone() ExternalProtoLanguageServer {
	return ExternalProtoLanguageServer(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoRejoinedChannelBuffer) clone() ExternalProtoRejoinedChannelBuffer {
	return ExternalProtoRejoinedChannelBuffer(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoRepositoryEntry) clone() ExternalProtoRepositoryEntry {
	return ExternalProtoRepositoryEntry(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoRoom) clone() ExternalProtoRoom {
	return ExternalProtoRoom(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoUpdateRepository) clone() ExternalProtoUpdateRepository {
	return ExternalProtoUpdateRepository(WireRecord{value.encoded.clone()})
}

pub fn (value &ExternalProtoWorktreeMetadata) clone() ExternalProtoWorktreeMetadata {
	return ExternalProtoWorktreeMetadata(WireRecord{value.encoded.clone()})
}
