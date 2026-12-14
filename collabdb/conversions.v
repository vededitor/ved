// SPDX-License-Identifier: GPL-3.0-or-later
module collabdb

pub enum ContactKind {
	accepted
	outgoing
	incoming
}

pub struct Contact {
pub:
	kind ContactKind
	id   i64
	busy bool
}

pub fn (contact &Contact) user_id() i64 { return contact.id }

pub struct InviteUpdated {
pub:
	channel Channel
}

pub type SetMemberRoleResult = InviteUpdated | MembershipUpdated

// ORM ancestors() is supplied as the parsed ordered path by the model adapter.
pub struct ChannelModel implements IClone {
pub:
	id            i64
	name          string
	visibility    ChannelVisibility
	ancestors     []i64
	channel_order i32
}

pub struct ProtoChannel implements IClone {
pub:
	id            u64
	name          string
	visibility    ProtoChannelVisibility
	parent_path   []u64
	channel_order i32
}

pub fn channel_from_model(value ChannelModel) Channel {
	return Channel{value.id, value.name, value.visibility, value.ancestors, value.channel_order}
}

pub fn (channel &Channel) to_proto() ProtoChannel {
	mut parents := []u64{cap: channel.parent_path.len}
	for parent in channel.parent_path { parents << u64(parent) }
	return ProtoChannel{u64(channel.id), channel.name.clone(), channel.visibility.to_proto(), parents, channel.channel_order}
}

pub fn (channel &Channel) root_id() i64 {
	return if channel.parent_path.len > 0 { channel.parent_path[0] } else { channel.id }
}

pub struct ProtoChannelMember implements IClone {
pub:
	role    ProtoChannelRole
	user_id u64
	kind    ExternalProtoChannelMemberKind
}

pub fn (member &ChannelMember) to_proto() ProtoChannelMember {
	return ProtoChannelMember{member.role.to_proto(), u64(member.user_id), member.kind}
}

pub struct ProtoCollaborator implements IClone {
pub:
	peer_id         ?ConnectionId
	replica_id      u32
	user_id         u64
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub fn (collaborator &ProjectCollaborator) to_proto() ProtoCollaborator {
	name := if value := collaborator.committer_name { ?string(value.clone()) } else { none }
	email := if value := collaborator.committer_email { ?string(value.clone()) } else { none }
	return ProtoCollaborator{collaborator.connection_id, u32(collaborator.replica_id), u64(collaborator.user_id), collaborator.is_host, name, email}
}

pub struct ProtoWorktreeMetadata implements IClone {
pub:
	id                           u64
	root_name                    string
	visible                      bool
	abs_path                     string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
}

pub struct ProtoRejoinedProject implements IClone {
pub:
	id                           u64
	worktrees                    []ProtoWorktreeMetadata
	collaborators                []ProtoCollaborator
	language_servers             []ExternalProtoLanguageServer
	language_server_capabilities []string
}

pub fn (project &RejoinedProject) to_proto() ProtoRejoinedProject {
	mut servers := []ExternalProtoLanguageServer{}
	mut capabilities := []string{}
	for index in 0 .. project.language_servers.len {
		servers << project.language_servers[index].server.clone()
		capabilities << project.language_servers[index].capabilities.clone()
	}
	mut trees := []ProtoWorktreeMetadata{}
	for index in 0 .. project.worktrees.len {
		worktree := &project.worktrees[index]
		// todo(collab): Get this field from database
		trees << ProtoWorktreeMetadata{worktree.id, worktree.root_name.clone(), worktree.visible, worktree.abs_path.clone(), none, false}
	}
	mut collaborators := []ProtoCollaborator{}
	for index in 0 .. project.collaborators.len {
		collaborators << project.collaborators[index].to_proto()
	}
	return ProtoRejoinedProject{u64(project.id), trees, collaborators, servers, capabilities}
}

pub fn local_settings_kind_from_proto(kind ProtoLocalSettingsKind) LocalSettingsKind {
	return match kind {
		.settings { .settings }
		.tasks { .tasks }
		.editorconfig { .editorconfig }
		.debug { .debug }
	}
}

pub fn (kind LocalSettingsKind) to_proto() ProtoLocalSettingsKind {
	return match kind {
		.settings { .settings }
		.tasks { .tasks }
		.editorconfig { .editorconfig }
		.debug { .debug }
	}
}

pub enum StatusKind {
	untracked
	ignored
	unmerged
	tracked
}

// GitStatus numeric values are passed in from the generated protobuf adapter.
pub struct StatusCodes {
pub:
	added      i32
	conflict   i32
	unmodified i32
}

pub struct StatusModel implements IClone {
pub:
	repo_path     string
	status_kind   StatusKind
	first_status  ?i32
	second_status ?i32
	lines_added   ?i32
	lines_deleted ?i32
}

pub struct FileStatus {
pub:
	kind   StatusKind
	first  i32
	second i32
}

pub struct StatusEntry implements IClone {
pub:
	repo_path                  string
	simple_status              i32
	status                     ?FileStatus
	diff_stat_added            ?u32
	diff_stat_deleted          ?u32
	staged_diff_stat_added     ?u32
	staged_diff_stat_deleted   ?u32
	unstaged_diff_stat_added   ?u32
	unstaged_diff_stat_deleted ?u32
}

pub fn db_status_to_proto(entry StatusModel, codes StatusCodes) !StatusEntry {
	mut simple := codes.added
	mut first := i32(0)
	mut second := i32(0)
	match entry.status_kind {
		.untracked, .ignored {
			if entry.first_status != none || entry.second_status != none {
				return error('Unexpected combination of status fields: ${entry}')
			}
		}
		.unmerged, .tracked {
			first = entry.first_status or { return error('Unexpected combination of status fields: ${entry}') }
			second = entry.second_status or { return error('Unexpected combination of status fields: ${entry}') }
			if entry.status_kind == .unmerged {
				simple = codes.conflict
			} else {
				simple = if second != codes.unmodified {
					second
				} else if first != codes.unmodified {
					first
				} else {
					codes.unmodified
				}
			}
		}
	}
	added := if n := entry.lines_added { ?u32(u32(n)) } else { none }
	deleted := if n := entry.lines_deleted { ?u32(u32(n)) } else { none }
	return StatusEntry{ repo_path: entry.repo_path, simple_status: simple, status: FileStatus{entry.status_kind, first, second}, diff_stat_added: added, diff_stat_deleted: deleted }
}

pub fn proto_status_to_db(entry StatusEntry) (string, StatusKind, ?i32, ?i32) {
	if status := entry.status {
		if status.kind in [.tracked, .unmerged] {
			return entry.repo_path, status.kind, status.first, status.second
		}
		return entry.repo_path, status.kind, none, none
	}
	return entry.repo_path, .untracked, none, none
}
