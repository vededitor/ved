module gitstatus

import sync.arc
import encoding.utf8

// Production comments from the pinned source are retained in source_comments.v.
// RepoPath and Oid are narrow, owned adapters for repository/rel_path and git IDs.
pub struct RepoPath implements IClone {
pub:
	value string
}

pub fn new_repo_path(value &string) !RepoPath {
	if !utf8.validate_str(*value) { return error('non utf-8 path') }
	mut path := value.clone()
	for path.starts_with('./') { path = path[2..] }
	for path.len > 1 && path.ends_with('/') { path = path[..path.len - 1] }
	if path.starts_with('/') { return error('absolute path not allowed') }
	if path.len > 0 {
		for component in path.split('/') {
			if component in ['', '.', '..'] { return error('invalid relative path') }
		}
	}
	return RepoPath{ value: path }
}

pub enum FileStatusKind {
	untracked
	ignored
	unmerged
	tracked
}

pub enum StatusCode {
	modified
	type_changed
	added
	deleted
	renamed
	copied
	unmodified
}

pub enum UnmergedStatusCode {
	added
	deleted
	updated
}

pub struct UnmergedStatus {
pub:
	first_head  UnmergedStatusCode
	second_head UnmergedStatusCode
}

pub struct TrackedStatus {
pub:
	index_status    StatusCode = .unmodified
	worktree_status StatusCode = .unmodified
}

pub struct FileStatus {
pub:
	kind     FileStatusKind
	unmerged UnmergedStatus
	tracked  TrackedStatus
}

pub fn from_unmerged(value UnmergedStatus) FileStatus {
	return FileStatus{ kind: .unmerged, unmerged: value }
}

pub fn from_tracked(value TrackedStatus) FileStatus {
	return FileStatus{ kind: .tracked, tracked: value }
}

pub fn file_status_worktree(code StatusCode) FileStatus {
	return from_tracked(TrackedStatus{ worktree_status: code })
}

pub fn file_status_index(code StatusCode) FileStatus {
	return from_tracked(TrackedStatus{ index_status: code })
}

pub enum StageStatus {
	staged
	unstaged
	partially_staged
}

pub fn (s StageStatus) is_fully_staged() bool { return s == .staged }

pub fn (s StageStatus) is_fully_unstaged() bool { return s == .unstaged }

pub fn (s StageStatus) has_staged() bool { return s in [.staged, .partially_staged] }

pub fn (s StageStatus) has_unstaged() bool { return s in [.unstaged, .partially_staged] }

pub fn (s StageStatus) as_bool() ?bool {
	return match s {
		.staged { true }
		.unstaged { false }
		.partially_staged { none }
	}
}

pub fn file_status_from_bytes(bytes [2]u8) !FileStatus {
	x, y := bytes[0], bytes[1]
	if x == `?` && y == `?` { return FileStatus{ kind: .untracked } }
	if x == `!` && y == `!` { return FileStatus{ kind: .ignored } }
	if x == `A` && y == `A` {
		return from_unmerged(UnmergedStatus{ first_head: .added, second_head: .added })
	}
	if x == `D` && y == `D` {
		return from_unmerged(UnmergedStatus{ first_head: .deleted, second_head: .deleted })
	}
	if y == `U` {
		return from_unmerged(UnmergedStatus{ first_head: unmerged_status_code_from_byte(x)!, second_head: .updated })
	}
	if x == `U` {
		return from_unmerged(UnmergedStatus{ first_head: .updated, second_head: unmerged_status_code_from_byte(y)! })
	}
	return from_tracked(TrackedStatus{ index_status: status_code_from_byte(x)!, worktree_status: status_code_from_byte(y)! })
}

pub fn (s FileStatus) staging() StageStatus {
	if s.kind != .tracked || s.tracked.index_status == .unmodified { return .unstaged }
	if s.tracked.worktree_status == .unmodified { return .staged }
	return .partially_staged
}

pub fn (s FileStatus) is_conflicted() bool { return s.kind == .unmerged }

pub fn (s FileStatus) is_ignored() bool { return s.kind == .ignored }

pub fn (s FileStatus) has_changes() bool {
	return s.is_modified() || s.is_created() || s.is_deleted() || s.is_untracked() || s.is_conflicted()
}

pub fn (s FileStatus) is_modified() bool {
	return s.kind == .tracked && (s.tracked.index_status == .modified || s.tracked.worktree_status == .modified)
}

pub fn (s FileStatus) is_created() bool {
	return s.kind == .untracked || (s.kind == .tracked && (s.tracked.index_status == .added || s.tracked.worktree_status == .added))
}

pub fn (s FileStatus) is_deleted() bool {
	if s.kind != .tracked { return false }
	return (s.tracked.index_status == .deleted && s.tracked.worktree_status != .added) || s.tracked.worktree_status == .deleted
}

pub fn (s FileStatus) is_untracked() bool { return s.kind == .untracked }

pub fn (s FileStatus) summary() GitSummary {
	return match s.kind {
		.ignored { git_unchanged }
		.untracked { git_untracked }
		.unmerged { git_conflict }
		.tracked {
			GitSummary{ index: s.tracked.index_status.to_summary(), worktree: s.tracked.worktree_status.to_summary(), count: 1 }
		}
	}
}

pub fn status_code_from_byte(byte u8) !StatusCode {
	return match byte {
		`M` { StatusCode.modified }
		`T` { StatusCode.type_changed }
		`A` { StatusCode.added }
		`D` { StatusCode.deleted }
		`R` { StatusCode.renamed }
		`C` { StatusCode.copied }
		` ` { StatusCode.unmodified }
		else { return error('Invalid status code: ${byte}') }
	}
}

pub fn (s StatusCode) to_summary() TrackedSummary {
	return match s {
		.modified, .type_changed { tracked_modified }
		.added { tracked_added }
		.deleted { tracked_deleted }
		else { tracked_unchanged }
	}
}

pub fn (s StatusCode) index() FileStatus { return file_status_index(s) }

pub fn (s StatusCode) worktree() FileStatus { return file_status_worktree(s) }

pub fn unmerged_status_code_from_byte(byte u8) !UnmergedStatusCode {
	return match byte {
		`A` { UnmergedStatusCode.added }
		`D` { UnmergedStatusCode.deleted }
		`U` { UnmergedStatusCode.updated }
		else { return error('Invalid unmerged status code: ${byte}') }
	}
}

pub struct TrackedSummary {
pub mut:
	added    u64
	modified u64
	deleted  u64
}

pub const tracked_unchanged = TrackedSummary{}
pub const tracked_added = TrackedSummary{ added: 1 }
pub const tracked_modified = TrackedSummary{ modified: 1 }
pub const tracked_deleted = TrackedSummary{ deleted: 1 }

pub fn (mut s TrackedSummary) add_assign(rhs TrackedSummary) {
	s.added += rhs.added
	s.modified += rhs.modified
	s.deleted += rhs.deleted
}

pub fn (s TrackedSummary) add(rhs TrackedSummary) TrackedSummary {
	return TrackedSummary{ added: s.added + rhs.added, modified: s.modified + rhs.modified, deleted: s.deleted + rhs.deleted }
}

pub fn (s TrackedSummary) sub(rhs TrackedSummary) TrackedSummary {
	return TrackedSummary{ added: s.added - rhs.added, modified: s.modified - rhs.modified, deleted: s.deleted - rhs.deleted }
}

pub struct GitSummary {
pub mut:
	index     TrackedSummary
	worktree  TrackedSummary
	conflict  u64
	untracked u64
	count     u64
}

pub const git_unchanged = GitSummary{}
pub const git_conflict = GitSummary{ conflict: 1, count: 1 }
pub const git_untracked = GitSummary{ untracked: 1, count: 1 }

pub fn summary_from_status(status FileStatus) GitSummary { return status.summary() }

pub fn summary_zero() GitSummary { return GitSummary{} }

pub fn (mut s GitSummary) add_summary(rhs &GitSummary) { s.add_assign(*rhs) }

pub fn (s GitSummary) add(rhs GitSummary) GitSummary {
	mut result := s
	result.add_assign(rhs)
	return result
}

pub fn (mut s GitSummary) add_assign(rhs GitSummary) {
	s.index.add_assign(rhs.index)
	s.worktree.add_assign(rhs.worktree)
	s.conflict += rhs.conflict
	s.untracked += rhs.untracked
	s.count += rhs.count
}

pub fn (s GitSummary) sub(rhs GitSummary) GitSummary {
	return GitSummary{ index: s.index.sub(rhs.index), worktree: s.worktree.sub(rhs.worktree), conflict: s.conflict - rhs.conflict, untracked: s.untracked - rhs.untracked, count: s.count - rhs.count }
}

pub struct StatusEntry implements IClone {
pub:
	path RepoPath
pub mut:
	status FileStatus
}

pub struct GitStatus {
pub:
	entries arc.Arc[[]StatusEntry]
}

pub fn (s &GitStatus) clone() GitStatus { return GitStatus{ entries: s.entries.clone() } }

pub fn default_git_status() GitStatus { return GitStatus{ entries: arc.new([]StatusEntry{}) } }

pub fn git_status_from_str(source &string) !GitStatus {
	mut entries := []StatusEntry{}
	for entry in source.split('\x00') {
		if entry.len < 3 || entry[2] != ` ` { continue }
		path_text := entry[3..]
		// We compute directory summaries ourselves; directory entries interfere
		// with nested repositories and must not be inserted into the tree.
		if path_text.ends_with('/') { continue }
		status := file_status_from_bytes([entry[0], entry[1]]!) or {
			eprintln(err.msg())
			continue
		}
		path := new_repo_path(&path_text) or {
			eprintln(err.msg())
			continue
		}
		entries << StatusEntry{ path: path, status: status }
	}
	entries.sort_with_compare(compare_status_entries)
	mut unique := []StatusEntry{}
	for entry in entries {
		if unique.len > 0 && unique[unique.len - 1].path.value == entry.path.value {
			prior := unique[unique.len - 1].status
			deleted := file_status_index(.deleted)
			if (prior == deleted && entry.status.is_untracked()) || (entry.status == deleted && prior.is_untracked()) {
				unique[unique.len - 1].status = from_tracked(TrackedStatus{ index_status: .deleted, worktree_status: .added })
			}
			if prior != entry.status && !((prior == deleted && entry.status.is_untracked()) || (entry.status == deleted && prior.is_untracked())) {
				eprintln('Unexpected duplicated status entries: ${entry.status} and ${prior}')
			}
			// Equal and unexpected duplicates both retain the first status, as dedup_by does.
			continue
		}
		unique << entry.clone()
	}
	return GitStatus{ entries: arc.new(unique) }
}

pub enum DiffTreeKind {
	merge_base
	merge_base_with_worktree
	since
}

pub struct DiffTreeType {
pub:
	kind DiffTreeKind
	base arc.Arc[string]
	head ?arc.Arc[string]
}

pub enum TreeDiffStatusKind {
	added
	modified
	deleted
}

pub struct Oid {
pub:
	bytes [20]u8
}

pub fn parse_oid(value &string) !Oid {
	if value.len != 40 { return error('invalid object id length') }
	mut bytes := [20]u8{}
	for i in 0 .. 20 {
		bytes[i] = (hex_digit((*value)[i * 2])! << 4) | hex_digit((*value)[i * 2 + 1])!
	}
	return Oid{ bytes: bytes }
}

fn hex_digit(byte u8) !u8 {
	if byte >= `0` && byte <= `9` { return byte - `0` }
	if byte >= `a` && byte <= `f` { return byte - `a` + 10 }
	if byte >= `A` && byte <= `F` { return byte - `A` + 10 }
	return error('invalid object id hex digit')
}

pub struct TreeDiffStatus {
pub:
	kind TreeDiffStatusKind
	old  Oid
}

pub struct TreeDiff {
pub:
	entries map[string]TreeDiffStatus
}

pub fn tree_diff_from_str(source &string) !TreeDiff {
	fields := source.split('\x00')
	mut parsed := map[string]TreeDiffStatus{}
	mut i := 0
	for i + 1 < fields.len {
		path := new_repo_path(&fields[i + 1])!
		status_fields := fields[i].split(' ')
		i += 2
		if status_fields.len < 3 { return error('expected to find old_sha') }
		old_sha := parse_oid(&status_fields[2])!
		if status_fields.len < 4 { return error('expected to find new_sha') }
		if status_fields.len < 5 || status_fields[4].len != 1 {
			return error('expected to find status')
		}
		code := status_code_from_byte(status_fields[4][0])!
		kind := match code {
			.modified { TreeDiffStatusKind.modified }
			.added { TreeDiffStatusKind.added }
			.deleted { TreeDiffStatusKind.deleted }
			else { continue }
		}
		parsed[path.value] = TreeDiffStatus{
			kind: kind
			old:  if kind == .added {
				Oid{}
			} else {
				old_sha
			}
		}
	}
	return TreeDiff{ entries: parsed }
}

pub struct DiffStat {
pub:
	added   u32
	deleted u32
}

pub struct DiffStatEntry implements IClone {
pub:
	path RepoPath
	stat DiffStat
}

pub struct GitDiffStat {
pub:
	entries arc.Arc[[]DiffStatEntry]
}

pub fn (s &GitDiffStat) clone() GitDiffStat { return GitDiffStat{ entries: s.entries.clone() } }

pub fn default_git_diff_stat() GitDiffStat {
	return GitDiffStat{ entries: arc.new([]DiffStatEntry{}) }
}

fn parse_u32(value &string) !u32 {
	mut offset := 0
	if value.starts_with('+') { offset++ }
	if offset == value.len { return error('empty integer') }
	mut result := u64(0)
	for i in offset .. value.len {
		byte := (*value)[i]
		if byte < `0` || byte > `9` { return error('invalid integer') }
		result = result * 10 + u64(byte - `0`)
		if result > 0xffffffff { return error('integer overflow') }
	}
	return u32(result)
}

pub fn parse_numstat(output &string) GitDiffStat {
	mut entries := []DiffStatEntry{}
	for raw_line in rust_lines(output) {
		line := rust_trim(&raw_line)
		if line.len == 0 { continue }
		parts := line.split_nth('\t', 3)
		if parts.len != 3 { continue }
		added := parse_u32(&parts[0]) or { continue }
		deleted := parse_u32(&parts[1]) or { continue }
		path := new_repo_path(&parts[2]) or { continue }
		entries << DiffStatEntry{ path: path, stat: DiffStat{ added: added, deleted: deleted } }
	}
	entries.sort_with_compare(compare_diff_stat_entries)
	mut unique := []DiffStatEntry{}
	for entry in entries {
		if unique.len > 0 && unique[unique.len - 1].path.value == entry.path.value { continue }
		unique << entry.clone()
	}
	return GitDiffStat{ entries: arc.new(unique) }
}

// Rust str::lines accepts LF and CRLF, preserving isolated CR inside a filename.
fn rust_lines(value &string) []string {
	mut lines := []string{}
	mut begin := 0
	for index, byte in *value {
		if byte == `\n` {
			end := if index > begin && (*value)[index - 1] == `\r` { index - 1 } else { index }
			lines << (*value)[begin..end]
			begin = index + 1
		}
	}
	if begin < value.len { lines << (*value)[begin..] }
	return lines
}

fn rust_whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

fn rust_trim(value &string) string {
	runes := value.runes()
	mut begin := 0
	mut end := runes.len
	for begin < end && rust_whitespace(runes[begin]) { begin++ }
	for end > begin && rust_whitespace(runes[end - 1]) { end-- }
	return runes[begin..end].string()
}

// RelPath::Ord ranks the separator below all other bytes, ordering by component.
pub fn (path &RepoPath) cmp(other &RepoPath) int {
	common := if path.value.len < other.value.len { path.value.len } else { other.value.len }
	for i in 0 .. common {
		left := if path.value[i] == `/` { 0 } else { int(path.value[i]) + 1 }
		right := if other.value[i] == `/` { 0 } else { int(other.value[i]) + 1 }
		if left < right { return -1 }
		if left > right { return 1 }
	}
	return if path.value.len < other.value.len {
		-1
	} else if path.value.len > other.value.len {
		1
	} else {
		0
	}
}

fn compare_status_entries(a &StatusEntry, b &StatusEntry) int { return a.path.cmp(&b.path) }

fn compare_diff_stat_entries(a &DiffStatEntry, b &DiffStatEntry) int { return a.path.cmp(&b.path) }
