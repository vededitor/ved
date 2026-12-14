// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub fn stash_to_proto(entry &StashEntry) ProtoStashEntry {
	return ProtoStashEntry{ oid: oid_bytes(entry.oid), message: entry.message.clone(), branch: entry.branch, index: entry.index, timestamp: entry.timestamp }
}

pub fn proto_to_stash(entry &ProtoStashEntry) !StashEntry {
	return StashEntry{ oid: oid_from_bytes(entry.oid.clone())!, message: entry.message.clone(), branch: entry.branch, index: entry.index, timestamp: entry.timestamp }
}

pub fn serialize_blame_buffer_response(blame ?Blame) BlameBufferResponse {
	if source := blame {
		return BlameBufferResponse{ blame_response: ProtoBlameResponse{ entries: source.entries.map(serialize_blame_entry(it)), messages: serialize_commit_messages(source.messages.clone()), tag_names: serialize_commit_tag_names(source.tag_names.clone()) } }
	}
	return BlameBufferResponse{}
}

pub fn serialize_blame_entry(entry BlameEntry) ProtoBlameEntry {
	return ProtoBlameEntry{
		sha:                  oid_bytes(entry.sha)
		start_line:           entry.start_line
		end_line:             entry.end_line
		original_line_number: entry.original_line_number
		author:               entry.author
		author_mail:          entry.author_mail
		author_time:          entry.author_time
		author_tz:            entry.author_tz
		committer:            entry.committer_name
		committer_mail:       entry.committer_email
		committer_time:       entry.committer_time
		committer_tz:         entry.committer_tz
		summary:              entry.summary
		previous:             entry.previous
		filename:             entry.filename.clone()
		boundary:             entry.boundary
	}
}

pub fn deserialize_blame_entry(entry ProtoBlameEntry) ?BlameEntry {
	sha := oid_from_bytes(entry.sha.clone()) or { return none }
	return BlameEntry{
		sha:                  sha
		start_line:           entry.start_line
		end_line:             entry.end_line
		original_line_number: entry.original_line_number
		author:               entry.author
		author_mail:          entry.author_mail
		author_time:          entry.author_time
		author_tz:            entry.author_tz
		committer_name:       entry.committer
		committer_email:      entry.committer_mail
		committer_time:       entry.committer_time
		committer_tz:         entry.committer_tz
		summary:              entry.summary
		previous:             entry.previous
		filename:             entry.filename.clone()
		boundary:             entry.boundary
	}
}

pub fn serialize_commit_messages(messages map[string]string) []ProtoCommitMessage {
	mut result := []ProtoCommitMessage{}
	for oid, message in messages {
		result << ProtoCommitMessage{ oid: oid_bytes(oid), message: message.clone() }
	}
	return result
}

pub fn deserialize_commit_message(message ProtoCommitMessage) ?CommitMessagePair {
	oid := oid_from_bytes(message.oid.clone()) or { return none }
	return CommitMessagePair{ oid: oid, message: message.message.clone() }
}

pub fn serialize_commit_tag_names(names map[string][]string) []ProtoCommitTagNames {
	mut result := []ProtoCommitTagNames{}
	for oid, tags in names {
		result << ProtoCommitTagNames{ oid: oid_bytes(oid), tag_names: tags.clone() }
	}
	return result
}

pub fn deserialize_commit_tag_names(names ProtoCommitTagNames) ?CommitTagsPair {
	oid := oid_from_bytes(names.oid.clone()) or { return none }
	return CommitTagsPair{ oid: oid, tag_names: names.tag_names.clone() }
}

pub fn blame_from_proto(entries []ProtoBlameEntry, messages []ProtoCommitMessage, names []ProtoCommitTagNames) Blame {
	mut result := Blame{}
	for entry in entries { if value := deserialize_blame_entry(entry) { result.entries << value } }
	for message in messages {
		if value := deserialize_commit_message(message) {
			result.messages[value.oid] = value.message.clone()
		}
	}
	for name in names {
		if value := deserialize_commit_tag_names(name) {
			result.tag_names[value.oid] = value.tag_names.clone()
		}
	}
	return result
}

pub fn deserialize_blame_buffer_response(response BlameBufferResponse) ?Blame {
	data := response.blame_response or { return none }
	return blame_from_proto(data.entries.clone(), data.messages.clone(), data.tag_names.clone())
}

pub fn log_source_to_proto(source &LogSource) ProtoGitLogSource {
	return ProtoGitLogSource{ source: ProtoLogSourceValue{ kind: source.kind, value: source.value.clone() } }
}

pub fn log_source_from_proto(source ProtoGitLogSource) !LogSource {
	value := source.source or { return error('git log source is missing source') }
	return match value.kind {
		.all { LogSource{ kind: .all } }
		.branch { LogSource{ kind: .branch, value: value.value.clone() } }
		.sha { LogSource{ kind: .sha, value: oid_from_str(value.value)! } }
		.path { LogSource{ kind: .path, value: repo_path_from_proto(value.value)! } }
	}
}

pub fn log_order_to_proto(order LogOrder) int {
	return match order {
		.date_order { 0 }
		.topo_order { 1 }
		.author_date_order { 2 }
		.reverse_chronological { 3 }
	}
}

pub fn log_order_from_proto(order int) !LogOrder {
	return match order {
		0 { LogOrder.date_order }
		1 { .topo_order }
		2 { .author_date_order }
		3 { .reverse_chronological }
		else { return error('Invalid git log order: ${order}') }
	}
}

pub fn initial_graph_commit_to_proto(commit &InitialGraphCommitData) ProtoInitialGraphCommit {
	return ProtoInitialGraphCommit{ sha: commit.sha.clone(), parents: commit.parents.clone(), ref_names: commit.ref_names.clone() }
}

pub fn initial_graph_commit_from_proto(commit ProtoInitialGraphCommit) !InitialGraphCommitData {
	sha := oid_from_str(commit.sha)!
	mut parents := []string{}
	for parent in commit.parents { parents << oid_from_str(parent)! }
	return InitialGraphCommitData{ sha: sha, parents: parents, ref_names: commit.ref_names.clone() }
}

pub fn commit_data_to_proto(commit &CommitData) ProtoCommitData {
	return ProtoCommitData{ sha: commit.sha.clone(), parents: commit.parents.clone(), author_name: commit.author_name.clone(), author_email: commit.author_email.clone(), commit_timestamp: commit.commit_timestamp, subject: commit.subject.clone(), message: commit.message.clone() }
}

pub fn commit_data_from_proto(commit ProtoCommitData) !CommitData {
	sha := oid_from_str(commit.sha)!
	mut parents := []string{}
	for parent in commit.parents { parents << oid_from_str(parent)! }
	return CommitData{ sha: sha, parents: parents, author_name: commit.author_name.clone(), author_email: commit.author_email.clone(), commit_timestamp: commit.commit_timestamp, subject: commit.subject.clone(), message: commit.message.clone() }
}

pub fn branch_to_proto(branch &Branch) ProtoBranch {
	mut upstream := ?ProtoGitUpstream(none)
	if value := branch.upstream {
		upstream = ProtoGitUpstream{ ref_name: value.ref_name.clone(), tracking: if value.tracking.kind == .tracked {
			?ProtoUpstreamTracking(ProtoUpstreamTracking{ ahead: u64(value.tracking.ahead), behind: u64(value.tracking.behind) })
		} else {
			none
		} }
	}
	mut recent := ?ProtoCommitSummary(none)
	mut timestamp := ?u64(none)
	if commit := branch.most_recent_commit {
		timestamp = u64(commit.commit_timestamp)
		recent = ProtoCommitSummary{ sha: commit.sha.clone(), subject: commit.subject.clone(), commit_timestamp: commit.commit_timestamp, author_name: commit.author_name.clone() }
	}
	return ProtoBranch{ is_head: branch.is_head, ref_name: branch.ref_name.clone(), unix_timestamp: timestamp, upstream: upstream, most_recent_commit: recent }
}

pub fn worktree_to_proto(worktree &GitWorktree) ProtoWorktree {
	return ProtoWorktree{ path: worktree.path.clone(), ref_name: worktree.ref_name or { '' }, sha: worktree.sha.clone(), is_main: worktree.is_main, is_bare: worktree.is_bare }
}

pub fn proto_to_worktree(value &ProtoWorktree) GitWorktree {
	return GitWorktree{ path: value.path.clone(), ref_name: if value.ref_name.len == 0 {
		?string(none)
	} else {
		value.ref_name.clone()
	}, sha: value.sha.clone(), is_main: value.is_main, is_bare: value.is_bare }
}

pub fn proto_to_branch(value &ProtoBranch) Branch {
	mut upstream := ?Upstream(none)
	if item := value.upstream {
		tracking := if status := item.tracking {
			UpstreamTracking{ kind: .tracked, ahead: u32(status.ahead), behind: u32(status.behind) }
		} else {
			UpstreamTracking{ kind: .gone }
		}
		upstream = Upstream{ ref_name: item.ref_name.clone(), tracking: tracking }
	}
	mut recent := ?CommitSummary(none)
	if item := value.most_recent_commit {
		recent = CommitSummary{ sha: item.sha.clone(), subject: item.subject.clone(), commit_timestamp: item.commit_timestamp, author_name: item.author_name.clone(), has_parent: true }
	}
	return Branch{ is_head: value.is_head, ref_name: value.ref_name.clone(), upstream: upstream, most_recent_commit: recent }
}

pub fn commit_details_to_proto(commit &CommitDetails) ProtoCommitDetails {
	return ProtoCommitDetails{ sha: commit.sha.clone(), message: commit.message.clone(), commit_timestamp: commit.commit_timestamp, author_email: commit.author_email.clone(), author_name: commit.author_name.clone() }
}

pub fn proto_to_commit_details(value &ProtoCommitDetails) CommitDetails {
	return CommitDetails{ sha: value.sha.clone(), message: value.message.clone(), commit_timestamp: value.commit_timestamp, author_email: value.author_email.clone(), author_name: value.author_name.clone() }
}
