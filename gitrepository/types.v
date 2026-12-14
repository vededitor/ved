// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed crates/git/src/repository.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gitrepository

import sync.arc
import strconv

pub const remote_cancelled_by_user = 'Operation cancelled by user'
pub const graph_commit_format = '--format=%H%x00%P%x00%D'
pub const search_commit_format = '--format=%H'
pub const graph_chunk_size = 1000
pub const default_worktree_directory = '../worktrees'
pub const short_sha_length = 7
pub const sha256_hex_length = 64

// Rust char::is_whitespace / str::trim use the Unicode White_Space property.
pub const rust_whitespace = ' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

// Explicit option carriers keep absence distinct from an empty string/blob.
pub struct Text implements IClone {
pub:
	present bool
	value string
}

pub fn some_text(value string) Text { return Text{present: true, value: value} }

pub struct Bytes implements IClone {
pub:
	present bool
	value []u8
}

pub fn some_bytes(value []u8) Bytes { return Bytes{present: true, value: value} }

pub struct OptionalIndex implements Copy {
pub:
	present bool
	value int
}

pub struct OptionalTime implements Copy {
pub:
	present bool
	nanoseconds i64
}

// Oid is a copyable value, like the sibling Rust SHA-1/SHA-256 identifier.
pub struct Oid implements Copy {
	hex [64]u8
	length int
}

pub fn Oid.from_str(value &string) !Oid {
	if value.len != 40 && value.len != 64 { return error('invalid object id length') }
	mut bytes := [64]u8{}
	for i, c in value.bytes() {
		if !is_hex_digit(c) { return error('invalid hexadecimal object id') }
		bytes[i] = if c >= `A` && c <= `F` { c + 32 } else { c }
	}
	return Oid{hex: bytes, length: value.len}
}

pub fn (oid Oid) str() string { return oid.hex[..oid.length].bytestr() }

fn is_hex_digit(c u8) bool {
	return (c >= `0` && c <= `9`) || (c >= `a` && c <= `f`) || (c >= `A` && c <= `F`)
}

pub struct CommitData implements IClone {
pub:
	sha Oid
	parents []Oid
	author_name string
	author_email string
	commit_timestamp i64
	subject string
	message string
}

pub struct InitialGraphCommitData implements IClone {
pub:
	sha Oid
	parents []Oid
	ref_names []string
}

pub struct GraphCommit implements Drop {
	core arc.Arc[InitialGraphCommitData]
}

pub fn (value &GraphCommit) clone() GraphCommit { return GraphCommit{core: value.core.clone()} }
@[markused]
pub fn (mut value GraphCommit) drop() { value.core.drop() }
pub fn (value &GraphCommit) snapshot() InitialGraphCommitData { return value.core.get().clone() }

// repository.rs adapted L100-L100
// Commit data needed for the git graph visualization.
// end repository.rs adapted L100-L100
// repository.rs adapted L104-L104
// Most commits have a single parent. The V parents array owns its Oid values;
// SmallVec's inline-allocation optimization is a Rust dependency detail.
// end repository.rs adapted L104-L104
pub fn (value &InitialGraphCommitData) tag_names() []string {
	mut names := []string{}
	for name in value.ref_names {
		if name.starts_with('tag: ') && name.len > 5 { names << name[5..].clone() }
	}
	return names
}

pub struct Branch implements IClone {
pub:
	is_head bool
	ref_name string
	upstream ?Upstream
	most_recent_commit ?CommitSummary
}

pub struct BranchesScanResult implements IClone {
pub:
	branches []Branch
	error Text
	remote_default_branch Text
}

pub fn (branch &Branch) name() string { return strip_branch_prefix(&branch.ref_name) }
pub fn (branch &Branch) is_remote() bool { return branch.ref_name.starts_with('refs/remotes/') }
pub fn (branch &Branch) remote_name() Text { return remote_name_from_ref(&branch.ref_name) }

fn strip_branch_prefix(name &string) string {
	if name.starts_with('refs/heads/') { return name[11..].clone() }
	if name.starts_with('refs/remotes/') { return name[13..].clone() }
	return name.clone()
}

fn remote_name_from_ref(name &string) Text {
	if !name.starts_with('refs/remotes/') { return Text{} }
	return some_text(name[13..].all_before('/'))
}

pub struct Worktree implements IClone {
pub mut:
	path string
	ref_name Text
	sha string
	is_main bool
	is_bare bool
}

pub enum WorktreeTargetKind { existing_branch new_branch detached }

pub struct CreateWorktreeTarget implements IClone {
pub:
	kind WorktreeTargetKind
	branch string
	base_sha Text
}

// repository.rs adapted L273-L273
// todo(git_worktree) This type should be a Oid
// end repository.rs adapted L273-L273
// repository.rs adapted L279-L279
// Describes how a new worktree should choose or create its checked-out HEAD.
// end repository.rs adapted L279-L279
// repository.rs adapted L282-L282
// Check out an existing local branch in the new worktree.
// end repository.rs adapted L282-L282
// repository.rs adapted L284-L284
// The existing local branch to check out.
// end repository.rs adapted L284-L284
// repository.rs adapted L287-L287
// Create a new local branch for the new worktree.
// end repository.rs adapted L287-L287
// repository.rs adapted L289-L289
// The new local branch to create and check out.
// end repository.rs adapted L289-L289
// repository.rs adapted L291-L291
// The commit or ref to create the branch from. Uses `HEAD` when `an absent value`.
// end repository.rs adapted L291-L291
// repository.rs adapted L294-L294
// Check out a commit or ref in detached HEAD state.
// end repository.rs adapted L294-L294
// repository.rs adapted L296-L296
// The commit or ref to check out. Uses `HEAD` when `an absent value`.
// end repository.rs adapted L296-L296
pub fn (target &CreateWorktreeTarget) branch_name() Text {
	if target.kind == .detached { return Text{} }
	return some_text(target.branch.clone())
}

// repository.rs adapted L313-L313
// Returns the branch name if the worktree is attached to a branch.
// end repository.rs adapted L313-L313
pub fn (tree &Worktree) branch_name() Text {
	if !tree.ref_name.present { return Text{} }
	return some_text(strip_branch_prefix(&tree.ref_name.value))
}

// repository.rs adapted L323-L326
// Returns a display name for the worktree, suitable for use in the UI.
//
// If the worktree is attached to a branch, returns the branch name.
// Otherwise, returns the short SHA of the worktree's HEAD commit.
// end repository.rs adapted L323-L326
pub fn (tree &Worktree) display_name() string {
	branch := tree.branch_name()
	if branch.present { return branch.value.clone() }
	return tree.sha[..int_min(tree.sha.len, short_sha_length)].clone()
}

pub enum PathStyle { unix windows }

pub fn (tree &Worktree) directory_name(anchor &Text, style PathStyle) string {
	if tree.is_main { return 'main worktree'.to_owned() }
	mut name := path_file_name(&tree.path, style)
	if name == '' { name = tree.display_name() }
	if anchor.present && path_file_name(&anchor.value, style) == name {
		parent := path_parent(&tree.path, style)
		parent_name := path_file_name(&parent, style)
		if parent_name != '' { return parent_name.clone() }
	}
	return name
}

pub struct Upstream implements IClone {
pub:
	ref_name string
	tracking UpstreamTracking
}

pub fn (value &Upstream) is_remote() bool { return value.remote_name().present }
pub fn (value &Upstream) remote_name() Text { return remote_name_from_ref(&value.ref_name) }
pub fn (value &Upstream) branch_name() Text {
	if !value.ref_name.starts_with('refs/remotes/') { return Text{} }
	stripped := value.ref_name[13..]
	index := stripped.index('/') or { return Text{} }
	return some_text(stripped[index + 1..].clone())
}

pub struct CommitOptions implements Copy {
pub:
	amend bool
	signoff bool
	allow_empty bool
	no_verify bool
}

pub struct UpstreamTrackingStatus implements Copy {
pub:
	ahead u32
	behind u32
}

pub struct UpstreamTracking implements Copy {
pub:
	gone bool
	counts UpstreamTrackingStatus
}

// repository.rs adapted L462-L462
// Remote ref not present in local repository.
// end repository.rs adapted L462-L462
// repository.rs adapted L464-L464
// Remote ref present in local repository (fetched from remote).
// end repository.rs adapted L464-L464
pub fn UpstreamTracking.from(status UpstreamTrackingStatus) UpstreamTracking {
	return UpstreamTracking{counts: status}
}

pub fn (tracking UpstreamTracking) status() ?UpstreamTrackingStatus {
	if tracking.gone { return none }
	return tracking.counts
}

pub struct RemoteCommandOutput implements IClone {
pub:
	stdout string
	stderr string
}

pub fn (output &RemoteCommandOutput) is_empty() bool { return output.stdout == '' && output.stderr == '' }

pub struct CommitSummary implements IClone {
pub:
	sha string
	subject string
	commit_timestamp i64
	author_name string
	has_parent bool
}

pub struct CommitDetails implements IClone {
pub:
	sha string
	message string
	commit_timestamp i64
	author_email string
	author_name string
}

pub fn (details &CommitDetails) short_sha() string { return details.sha[..short_sha_length].clone() }

pub struct CommitDiff {
pub:
	files []CommitFile
	is_shallow_boundary bool
}

pub struct FileHistoryChangedFileSets implements IClone {
pub mut:
	file_sets [][]RepoPath
}

pub enum CommitFileStatus { added modified deleted }

pub struct CommitFile {
pub:
	path RepoPath
	old_content Bytes
	new_content Bytes
	is_binary bool
}

// repository.rs adapted L505-L505
// This is a unix timestamp
// end repository.rs adapted L505-L505
pub fn (file &CommitFile) status() CommitFileStatus {
	if !file.old_content.present && file.new_content.present { return .added }
	if file.old_content.present && !file.new_content.present { return .deleted }
	return .modified
}

pub fn is_binary_content(content &[]u8) bool {
	for i in 0 .. int_min(content.len, 8000) { if content[i] == 0 { return true } }
	return false
}

pub struct LoadedCommitObject {
pub:
	present bool
	content []u8
	is_binary bool
}

pub struct Remote implements IClone {
pub:
	name string
}

pub enum ResetMode { soft mixed }
pub enum FetchKind { all unshallow remote }

pub struct FetchOptions implements IClone {
pub:
	kind FetchKind
	remote Remote
}

// repository.rs adapted L647-L648
// Reset the branch pointer, leave index and worktree unchanged (this will make it look like things that were
// committed are now staged).
// end repository.rs adapted L647-L648
// repository.rs adapted L650-L651
// Reset the branch pointer and index, leave worktree unchanged (this makes it look as though things that were
// committed are now unstaged).
// end repository.rs adapted L650-L651
pub fn (options &FetchOptions) to_proto() Text {
	if options.kind != .remote { return Text{} }
	return some_text(options.remote.name.clone())
}

pub fn FetchOptions.from_proto(remote_name Text, unshallow bool) FetchOptions {
	if unshallow { return FetchOptions{kind: .unshallow} }
	if remote_name.present { return FetchOptions{kind: .remote, remote: Remote{name: remote_name.value.clone()}} }
	return FetchOptions{}
}

pub fn (options &FetchOptions) name() string {
	return match options.kind {
		.all { 'Fetch all remotes'.to_owned() }
		.unshallow { 'Fetch missing history'.to_owned() }
		.remote { options.remote.name.clone() }
	}
}

pub fn (options &FetchOptions) str() string {
	return match options.kind { .all { '--all'.to_owned() } .unshallow { '--unshallow'.to_owned() } .remote { options.remote.name.clone() } }
}

pub enum LogOrder { date_order topo_order author_date_order reverse_chronological }

pub fn (order LogOrder) as_arg() string {
	return match order { .date_order { '--date-order' } .topo_order { '--topo-order' } .author_date_order { '--author-date-order' } .reverse_chronological { '--reverse' } }
}

pub enum LogSourceKind { all branch sha path }

pub struct LogSource implements IClone {
pub:
	kind LogSourceKind
	value string
}

// repository.rs adapted L732-L732
// needed in case of unborn HEAD
// end repository.rs adapted L732-L732
// repository.rs adapted L746-L748
// Without a terminator git cannot tell a branch named `docs/rewrite` from a
// `docs/rewrite` directory in the working tree, and refuses the argument as
// ambiguous. `Path` states its own separator before the path it passes.
// end repository.rs adapted L746-L748
pub fn (source &LogSource) get_args() []string {
	mut args := []string{}
	match source.kind {
		.all { args << ['--ignore-missing', '--branches', '--remotes', '--tags', 'HEAD'] }
		.branch, .sha { args << source.value.clone() }
		.path { args << ['--follow', '--', source.value.clone()] }
	}
	// Separate revision names from paths, including unborn HEAD; path mode already has --.
	if source.kind != .path { args << '--' }
	return args
}

pub struct SearchCommitArgs implements IClone {
pub:
	query string
	case_sensitive bool
}

pub fn commit_hash_search_query(query &string) Text {
	trimmed := query.trim(rust_whitespace)
	if trimmed.len < short_sha_length || trimmed.len > sha256_hex_length { return Text{} }
	for c in trimmed.bytes() { if !is_hex_digit(c) { return Text{} } }
	return some_text(trimmed.clone())
}

pub fn delete_branch_flag(is_remote bool, force bool) string {
	if is_remote { return if force { '-Dr' } else { '-dr' } }
	return if force { '-D' } else { '-d' }
}

pub enum DiffKind { head_to_index head_to_worktree merge_base }
pub struct DiffType implements IClone {
pub:
	kind DiffKind
	base_ref string
}
pub enum DiffStatType { head_to_index head_to_worktree index_to_worktree }
pub enum PushOptions { set_upstream force }
pub enum RefEditKind { create update delete }

pub struct RefEdit {
pub:
	kind RefEditKind
	ref_name string
	commit string
}

// repository.rs adapted L1152-L1152
// `an absent value` only for bare repositories, which do not have a working directory.
// end repository.rs adapted L1152-L1152
pub fn (edit RefEdit) into_args() []string {
	return match edit.kind {
		.create { ['update-ref', edit.ref_name.clone(), edit.commit.clone(), ''] }
		.update { ['update-ref', edit.ref_name.clone(), edit.commit.clone()] }
		.delete { ['update-ref', '-d', edit.ref_name.clone()] }
	}
}

pub struct GitCommitter implements IClone {
pub:
	name Text
	email Text
}

pub struct GitCommitTemplate implements IClone {
pub:
	present bool
	template string
}

pub struct Author implements IClone {
pub:
	present bool
	name string
	email string
}

pub struct Checkpoint implements IClone {
pub:
	staged_sha string
	unstaged_sha string
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn parse_size(value &string) !int {
	if value.len == 0 || value.starts_with('-') { return error('invalid object size: ${*value}') }
	n := strconv.parse_uint(*value, 10, 63) or { return error('invalid object size: ${*value}') }
	if n > u64(2147483647) { return error('object size too large') }
	return int(n)
}

pub struct OptionalRemote implements IClone {
pub:
	present bool
	value Remote
}
