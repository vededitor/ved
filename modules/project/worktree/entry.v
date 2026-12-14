// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

import modules.project.gitstore

fn missing_path_matcher(_ u64, _ string) bool {
	panic('worktree PathMatcher adapter is not installed')
}

fn missing_ignore_matcher(_ u64, _ string, _ bool) int {
	panic('worktree Gitignore adapter is not installed')
}

pub fn (matcher &PathMatcher) clone() PathMatcher {
	return PathMatcher{ sources: matcher.sources.clone(), native_id: matcher.native_id, owner: matcher.owner.clone(), match_path: matcher.match_path }
}

pub fn (rule &IgnoreRule) clone() IgnoreRule {
	return IgnoreRule{ kind: rule.kind, root: rule.root.clone(), native_id: rule.native_id, owner: rule.owner.clone(), match_path: rule.match_path }
}

pub fn (left PathMatcher) == (right PathMatcher) bool {
	return left.sources == right.sources
}

pub fn (matcher &PathMatcher) is_match(path string) bool {
	if matcher.owner.value == none && matcher.sources.len == 0 { return false }
	lease := matcher.owner.require_kind(.path_matcher) or { panic('PathMatcher has no owning native reference: ${err}') }
	return matcher.match_path(lease.resource, path)
}

pub fn (settings &WorktreeSettings) is_path_excluded(path string) bool {
	for ancestor in path_ancestors(path) {
		if settings.file_scan_exclusions.is_match(ancestor) { return true }
	}
	return false
}

pub fn (settings &WorktreeSettings) is_path_private(path string) bool {
	for ancestor in path_ancestors(path) {
		if settings.private_files.is_match(ancestor) { return true }
	}
	return false
}

pub fn (settings &WorktreeSettings) is_path_hidden(path string) bool {
	for ancestor in path_ancestors(path) {
		if settings.hidden_files.is_match(ancestor) { return true }
	}
	return false
}

pub fn (settings &WorktreeSettings) is_path_always_included(path string, is_dir bool) bool {
	return if is_dir {
		settings.parent_dir_scan_inclusions.is_match(path)
	} else {
		settings.file_scan_inclusions.is_match(path)
	}
}

pub fn valid_rel_path(path string) !string {
	bytes := path.bytes()
	if utf8_prefix_length(&bytes, true) != bytes.len { return error('non utf-8 relative path') }
	mut trimmed := path.clone()
	for trimmed.starts_with('./') { trimmed = trimmed[2..].clone() }
	for trimmed.ends_with('/') && trimmed.len > 1 { trimmed = trimmed[..trimmed.len - 1].clone() }
	if trimmed.starts_with('/') { return error('invalid relative path: ${path}') }
	if trimmed.len > 0 {
		for component in trimmed.split('/') {
			if component.len == 0 || component in ['.', '..'] {
				return error('invalid relative path: ${path}')
			}
		}
	}
	return trimmed
}

pub fn path_starts_with(path string, prefix string) bool {
	return prefix.len == 0 || path == prefix || path.starts_with(prefix + '/')
}

pub fn path_parent(path string) ?string {
	if path.len == 0 { return none }
	if index := path.last_index('/') { return path[..index].clone() }
	return ''
}

pub fn path_name(path string) string {
	if index := path.last_index('/') { return path[index + 1..].clone() }
	return path.clone()
}

pub fn path_join(left string, right string) string {
	if left.len == 0 { return right.clone() }
	if right.len == 0 { return left.clone() }
	return left + '/' + right
}

pub fn path_ancestors(path string) []string {
	mut result := [path.clone()]
	mut current := path.clone()
	for {
		current = path_parent(current.clone()) or { break }
		result << current.clone()
	}
	return result
}

// RelPath ordering compares components, so an entire subtree precedes the
// next sibling even where the slash's byte value would sort differently.
pub fn compare_paths(left string, right string) int {
	if left == right { return 0 }
	if left.len == 0 { return -1 }
	if right.len == 0 { return 1 }
	a := left.split('/')
	b := right.split('/')
	for i in 0 .. if a.len < b.len { a.len } else { b.len } {
		if a[i] < b[i] { return -1 }
		if a[i] > b[i] { return 1 }
	}
	return if a.len < b.len { -1 } else { 1 }
}

pub fn char_bag_for_path(root CharBag, path string) CharBag {
	mut result := root.clone()
	for ch in path.runes() {
		lower := if ch >= `A` && ch <= `Z` { ch + 32 } else { ch }
		result.counts[lower] = (result.counts[lower] or { 0 }) + 1
	}
	return result
}

pub fn new_entry(path string, metadata Metadata, id ProjectEntryId, root CharBag, canonical ?string) Entry {
	return Entry{
		id:             id
		kind:           if metadata.is_dir { .pending_dir } else { .file }
		path:           path
		inode:          metadata.inode
		mtime:          metadata.mtime
		size:           metadata.len
		canonical_path: canonical
		char_bag:       char_bag_for_path(root, path)
		is_fifo:        metadata.is_fifo
	}
}

pub fn (entry &Entry) is_created() bool { return entry.mtime != none }

pub fn (entry &Entry) is_dir() bool { return entry.kind.is_dir() }

pub fn (entry &Entry) is_file() bool { return entry.kind.is_file() }

pub fn (kind EntryKind) is_dir() bool { return kind in [.unloaded_dir, .pending_dir, .dir] }

pub fn (kind EntryKind) is_unloaded() bool { return kind == .unloaded_dir }

pub fn (kind EntryKind) is_file() bool { return kind == .file }

pub fn (entry &Entry) key() PathKey { return PathKey{ path: entry.path } }

pub fn (entry &Entry) summary() EntrySummary {
	visible := if entry.is_ignored && !entry.is_always_included { 0 } else { 1 }
	return EntrySummary{
		max_path:                entry.path
		count:                   1
		non_ignored_count:       visible
		file_count:              if entry.is_file() { 1 } else { 0 }
		non_ignored_file_count:  if entry.is_file() { visible } else { 0 }
		deferred_scan_dir_count: if entry.kind == .unloaded_dir && !entry.is_ignored && !entry.is_external && entry.path.len > 0 {
			1
		} else {
			0
		}
	}
}

pub fn default_entry_summary() EntrySummary { return EntrySummary{} }

pub fn entry_summary_zero() EntrySummary { return default_entry_summary() }

pub fn (mut summary EntrySummary) add_summary(rhs EntrySummary) {
	summary.max_path = rhs.max_path
	summary.count += rhs.count
	summary.non_ignored_count += rhs.non_ignored_count
	summary.file_count += rhs.file_count
	summary.non_ignored_file_count += rhs.non_ignored_file_count
	summary.deferred_scan_dir_count += rhs.deferred_scan_dir_count
}

pub fn (entry &PathEntry) summary() PathEntrySummary { return PathEntrySummary{ max_id: entry.id } }

pub fn (entry &PathEntry) key() ProjectEntryId { return entry.id }

pub fn path_entry_summary_zero() PathEntrySummary { return PathEntrySummary{} }

pub fn (mut summary PathEntrySummary) add_summary(other PathEntrySummary) {
	summary.max_id = other.max_id
}

pub fn project_entry_id_zero() ProjectEntryId { return ProjectEntryId{} }

pub fn (mut id ProjectEntryId) add_summary(summary PathEntrySummary) { id = summary.max_id }

pub fn default_path_key() PathKey { return PathKey{} }

pub fn path_key_zero() PathKey { return default_path_key() }

pub fn (mut key PathKey) add_summary(summary EntrySummary) { key.path = summary.max_path }

pub fn (mut key PathKey) add_path_summary(summary PathSummary) { key.path = summary.max_path }

pub fn path_summary_zero() PathSummary { return PathSummary{} }

pub fn (mut summary PathSummary) add_summary(rhs PathSummary) {
	summary.max_path = rhs.max_path
	summary.item_summary.add(rhs.item_summary)
}

pub fn path_progress_zero() PathProgress { return PathProgress{} }

pub fn (mut progress PathProgress) add_summary(summary PathSummary) {
	progress.max_path = summary.max_path
}

pub fn git_summary_zero() gitstore.GitSummary { return gitstore.GitSummary{} }

pub fn add_git_path_summary(mut total gitstore.GitSummary, summary PathSummary) {
	total.add(summary.item_summary)
}

pub fn (directory &WorkDirectory) path_key() PathKey {
	return PathKey{ path: if directory.above_project { '' } else { directory.relative_path } }
}

pub fn (directory &WorkDirectory) directory_contains(path string) bool {
	return directory.above_project || path_starts_with(path, directory.relative_path)
}

pub fn default_work_directory() WorkDirectory { return WorkDirectory{} }

pub fn (entry &LocalRepositoryEntry) summary() PathSummary {
	return PathSummary{ max_path: entry.work_directory.path_key().path }
}

pub fn (entry &LocalRepositoryEntry) key() PathKey { return entry.work_directory.path_key() }

pub fn (entry &LocalRepositoryEntry) deref() WorkDirectory { return entry.work_directory.clone() }

pub fn entry_to_proto(entry Entry) ProtoEntry {
	return ProtoEntry{
		id:             entry.id.to_proto()
		is_dir:         entry.is_dir()
		path:           entry.path
		inode:          entry.inode
		mtime:          entry.mtime
		is_ignored:     entry.is_ignored
		is_hidden:      entry.is_hidden
		is_external:    entry.is_external
		is_fifo:        entry.is_fifo
		size:           entry.size
		canonical_path: entry.canonical_path
		is_unloaded:    entry.kind == .unloaded_dir
	}
}

pub fn entry_from_proto(root CharBag, included PathMatcher, proto ProtoEntry) !Entry {
	path := valid_rel_path(proto.path)!
	return Entry{
		id:                 project_entry_id_from_proto(proto.id)
		kind:               if proto.is_dir {
			if proto.is_unloaded { .unloaded_dir } else { .dir }
		} else {
			.file
		}
		path:               path
		inode:              proto.inode
		mtime:              proto.mtime
		size:               proto.size or { 0 }
		canonical_path:     proto.canonical_path
		is_ignored:         proto.is_ignored
		is_hidden:          proto.is_hidden
		is_always_included: included.is_match(path)
		is_external:        proto.is_external
		char_bag:           char_bag_for_path(root, path)
		is_fifo:            proto.is_fifo
	}
}

pub fn new_project_entry_id(mut counter EntryCounter) ProjectEntryId {
	id := counter.value
	counter.value++
	return ProjectEntryId{ value: id }
}

pub fn project_entry_id_from_proto(id u64) ProjectEntryId { return ProjectEntryId{ value: id } }

pub fn (id &ProjectEntryId) to_proto() u64 { return id.value }

pub fn project_entry_id_from_usize(id u64) ProjectEntryId { return ProjectEntryId{ value: id } }

pub fn (id &ProjectEntryId) to_usize() u64 { return id.value }

pub fn (removed &RemovedEntries) is_empty() bool {
	return removed.current.is_empty() && removed.previous.is_empty()
}

pub fn (mut removed RemovedEntries) insert(entry Entry) { removed.current.insert(entry) }

pub fn (mut removed RemovedEntries) take_by_path(path string, inode u64) ?Entry {
	if entry := removed.current.take_by_path(path, inode) { return entry }
	return removed.previous.take_by_path(path, inode)
}

pub fn (mut removed RemovedEntries) take_by_inode(inode u64) ?Entry {
	if entry := removed.current.take_by_inode(inode) { return entry }
	return removed.previous.take_by_inode(inode)
}

pub fn (mut removed RemovedEntries) rotate() []Entry {
	mut dropped := []Entry{}
	for _, entry in removed.previous.by_inode { dropped << entry.clone() }
	for _, entry in removed.previous.by_path { dropped << entry.clone() }
	removed.previous = removed.current.clone()
	removed.current = RemovedEntriesGeneration{}
	return dropped
}

pub fn (generation &RemovedEntriesGeneration) is_empty() bool {
	return generation.by_inode.len == 0 && generation.by_path.len == 0
}

pub fn (mut generation RemovedEntriesGeneration) insert(entry Entry) {
	generation.by_path[entry.path] = entry.clone()
	if existing := generation.by_inode[entry.inode] {
		if entry.id.value > existing.id.value { generation.by_inode[entry.inode] = entry.clone() }
	} else {
		generation.by_inode[entry.inode] = entry.clone()
	}
}

pub fn (mut generation RemovedEntriesGeneration) take_by_path(path string, inode u64) ?Entry {
	entry := generation.by_path[path] or { return none }
	if entry.inode != inode { return none }
	generation.by_path.delete(path)
	if indexed := generation.by_inode[entry.inode] {
		if indexed.id == entry.id { generation.by_inode.delete(entry.inode) }
	}
	return entry.clone()
}

pub fn (mut generation RemovedEntriesGeneration) take_by_inode(inode u64) ?Entry {
	entry := generation.by_inode[inode] or { return none }
	generation.by_inode.delete(inode)
	if indexed := generation.by_path[entry.path] {
		if indexed.id == entry.id { generation.by_path.delete(entry.path) }
	}
	return entry.clone()
}

pub fn is_beyond_scan_depth(depth ?u32, path string) bool {
	if value := depth { return (if path.len == 0 { 0 } else { path.split('/').len }) >= int(value) }
	return false
}

pub fn swap_to_front(mut paths []string, file string, style gitstore.PathStyle) {
	for i, path in paths {
		if native_file_name(path.clone(), style) == ?string(file) {
			value := path.clone()
			paths.delete(i)
			paths.insert(0, value)
			return
		}
	}
}

pub fn (file &LoadedBinaryFile) debug_string() string {
	return 'LoadedBinaryFile { file: ${file.file.debug_string()}, content_bytes: ${file.content.len} }'
}
