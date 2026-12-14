// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc

// Value projections of the sibling git/fs records. Absence is distinct from an
// empty byte sequence or string. Oids remain copyable fixed-size identifiers.
pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub struct Bytes implements IClone {
pub:
	present bool
	value   []u8
}

pub fn some_bytes(value []u8) Bytes { return Bytes{ present: true, value: value } }

pub struct Oid implements Copy {
mut:
	bytes  [32]u8
	length int
}

pub fn parse_oid(text &string) !Oid {
	if text.len != 40 && text.len != 64 { return error('invalid object id length') }
	mut result := Oid{ length: text.len / 2 }
	for i in 0 .. result.length {
		first := hex_value((*text)[i * 2])!
		second := hex_value((*text)[i * 2 + 1])!
		result.bytes[i] = first * 16 + second
	}
	return result
}

fn hex_value(c u8) !u8 {
	if c >= `0` && c <= `9` { return c - `0` }
	if c >= `a` && c <= `f` { return c - `a` + 10 }
	if c >= `A` && c <= `F` { return c - `A` + 10 }
	return error('invalid hexadecimal object id')
}

pub fn (oid Oid) str() string {
	mut bytes := []u8{cap: oid.length * 2}
	for i in 0 .. oid.length {
		bytes << '0123456789abcdef'[oid.bytes[i] >> 4]
		bytes << '0123456789abcdef'[oid.bytes[i] & 15]
	}
	return bytes.bytestr()
}

pub fn (oid &Oid) copy() Oid { return Oid{ bytes: oid.bytes, length: oid.length } }

pub struct CommitData implements IClone {
pub:
	sha              Oid
	parents          []Oid
	author_name      string
	author_email     string
	commit_timestamp i64
	subject          string
	message          string
}

pub struct InitialGraphCommitData implements IClone {
pub:
	sha       Oid
	parents   []Oid
	ref_names []string
}

pub struct FakeCommitDataEntry implements IClone {
pub:
	success bool
	data    CommitData
}

pub struct FakeCommitSnapshot implements IClone {
pub:
	head_contents  map[string][]u8
	index_contents map[string][]u8
	sha            string
}

pub struct Blame implements IClone {
pub:
	lines []string
}

pub enum StatusCode {
	unmodified
	added
	deleted
	modified
}

pub struct UnmergedStatus implements Copy {
pub:
	first  StatusCode
	second StatusCode
}

pub enum FileStatusKind {
	untracked
	tracked
	unmerged
}

pub struct FileStatus implements Copy {
pub:
	kind            FileStatusKind
	index_status    StatusCode
	worktree_status StatusCode
	unmerged        UnmergedStatus
}

pub struct StatusEntry implements IClone {
pub:
	path   string
	status FileStatus
}

pub struct Upstream implements IClone {
pub:
	ref_name string
	ahead    u32
	behind   u32
	gone     bool
}

pub struct Branch implements IClone {
pub:
	is_head            bool
	ref_name           string
	upstream           []Upstream
	most_recent_commit []CommitData
}

pub struct BranchesScanResult implements IClone {
pub:
	branches              []Branch
	error                 Text
	remote_default_branch Text
}

pub struct Worktree implements IClone {
pub:
	path     string
	ref_name Text
	sha      string
	is_main  bool
	is_bare  bool
}

pub struct OptionalTime implements Copy {
pub:
	present     bool
	nanoseconds i64
}

pub enum CreateWorktreeKind {
	existing_branch
	new_branch
	detached
}

pub struct CreateWorktreeTarget implements IClone {
pub:
	kind        CreateWorktreeKind
	branch_name string
	base_sha    Text
}

pub enum RefEditKind {
	create
	update
	delete
}

pub struct RefEdit implements IClone {
pub:
	kind     RefEditKind
	ref_name string
	commit   string
}

pub enum ResetMode {
	soft
	mixed
}

pub struct CommitOptions implements Copy {
pub:
	allow_empty bool
	amend       bool
	signoff     bool
}

pub struct CommitDetails implements IClone {
pub:
	sha              string
	message          string
	author_name      string
	author_email     string
	commit_timestamp i64
}

pub struct CommitDiff implements IClone {
pub:
	files               []string
	is_shallow_boundary bool
}

pub enum DiffTreeType {
	merge_base
	merge_base_with_worktree
	since
}

pub enum TreeDiffKind {
	added
	modified
	deleted
}

pub struct TreeDiffStatus implements Copy {
pub:
	kind TreeDiffKind
	old  Oid
}

pub enum DiffStatType {
	head_to_index
	head_to_worktree
	index_to_worktree
}

pub struct DiffStatEntry implements IClone {
pub:
	path    string
	added   u32
	deleted u32
}

pub struct GitStash implements IClone {
pub:
	entries []StashEntry
}

pub struct StashEntry implements IClone {
pub:
	name      string
	sha       string
	message   string
	timestamp i64
}

pub enum FetchKind {
	all
	unshallow
	remote
}

pub struct FetchOptions implements IClone {
pub:
	kind   FetchKind
	remote string
	prune  bool
}

pub struct GitCommitTemplate implements IClone {
pub:
	path    string
	content string
}

pub struct Remote implements IClone {
pub:
	name string
}

pub struct RemoteCommandOutput implements IClone {
pub:
	stdout string
	stderr string
}

pub struct SearchCommitArgs implements IClone {
pub:
	query          string
	case_sensitive bool
}

pub struct FileHistoryChangedFileSets implements IClone {
pub:
	commits []Oid
	paths   []string
}

pub struct Checkpoint implements IClone {
pub:
	staged_sha   string
	unstaged_sha string
}

pub struct FetchLog implements IClone {
pub mut:
	entries []FetchOptions
}

pub struct FakeGitRepositoryState implements IClone {
pub mut:
	commit_history                      []FakeCommitSnapshot
	unmerged_paths                      map[string]UnmergedStatus
	head_contents                       map[string][]u8
	index_contents                      map[string][]u8
	merge_base_contents                 map[string]Oid
	oids                                map[string][]u8
	blames                              map[string]Blame
	blames_at_revision                  map[string]Blame
	current_branch_name                 Text
	default_branch_ref                  Text
	branches                            map[string]bool
	branch_upstreams                    map[string]Upstream
	remotes                             map[string]string
	simulated_index_write_error_message Text
	simulated_graph_error               Text
	simulated_unreadable_revisions      map[string]bool
	load_revisions_calls                [][]string
	branches_requiring_force_delete     map[string]bool
	worktrees_requiring_force_delete    map[string]bool
	refs                                map[string]string
	graph_commits                       []arc.Arc[InitialGraphCommitData]
	commit_data                         map[string]FakeCommitDataEntry
	stash_entries                       GitStash
	fetches                             SharedCell[FetchLog] = shared_cell(FetchLog{})
	commit_template                     []GitCommitTemplate
	blob_read_gate                      []FakeBlobReadGate
}

pub fn new_state() FakeGitRepositoryState {
	return FakeGitRepositoryState{
		default_branch_ref: some_text('refs/remotes/origin/main')
		refs:               {
			'HEAD': 'abc'
		}
	}
}

pub fn blame_revision_key(path &string, oid Oid) string {
	return '${path.len}:${*path}${oid.str()}'
}
