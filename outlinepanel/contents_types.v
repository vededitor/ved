// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

// Owned continuations replace the source's cancellable tasks. Native timers,
// outline extraction and fuzzy matching must return an explicit completion.
pub struct ContentsRuntime implements IClone {
pub mut:
	fs_update     ?FsUpdateOperation
	cached_update ?CachedUpdateOperation
	outline_tasks map[u64]OutlineFetchOperation
	fetch_batches map[u64]bool
	generations   map[u64]GenerationOperation
}

pub struct FsUpdateOperation implements IClone {
pub mut:
	id        u64
	editor_id u64
	debounce  ?u64
	waiting   ?u64
}

pub struct CachedUpdateOperation implements IClone {
pub mut:
	id            u64
	debounce      ?u64
	phase         string
	waiting       ?u64
	generation_id u64
}

pub struct OutlineFetchOperation implements IClone {
pub mut:
	id        u64
	buffer_id u64
	batch_id  u64
	phase     string
	waiting   ?u64
}

pub struct NativeOutlineResult implements IClone {
pub mut:
	items []Outline
}

pub struct FuzzyMatchInput implements IClone {
pub mut:
	candidates      []StringMatchCandidate
	query           string
	smart_case      bool = true
	penalize_length bool = true
	limit           u64  = ~u64(0)
}

pub struct NativeFuzzyResult implements IClone {
pub mut:
	matches []StringMatch
}

pub struct WidthEstimate {
pub mut:
	width u64
	index int
}

pub struct GenerationState implements IClone {
pub mut:
	entries                      []CachedEntry
	match_candidates             []StringMatchCandidate
	max_width_estimate_and_index ?WidthEstimate
}

pub fn (mut state GenerationState) clear() {
	state.entries.clear()
	state.match_candidates.clear()
	state.max_width_estimate_and_index = none
}

pub struct GeneratedEntries implements IClone {
pub mut:
	entries              []CachedEntry
	max_width_item_index ?int
}

pub struct GenerationOperation implements IClone {
pub mut:
	id      u64
	waiting ?u64
	state   GenerationState
	result  ?GeneratedEntries
	failure ?string
}

struct FsBufferFile implements IClone {
mut:
	worktree WorktreeSnapshot
	entry    FsEntryPath
}

struct BufferExcerpts implements IClone {
mut:
	is_new     bool
	is_folded  bool
	excerpts   []ExcerptRange
	file       ?FsBufferFile
	is_deleted bool
}

struct ContentsProjectPath implements IClone {
mut:
	worktree_id u64
	path        string
}

struct FsCollection implements IClone {
mut:
	buffers           map[u64]BufferOutlines
	entries           []FsEntry
	children_count    map[u64]map[string]FsChildren
	collapsed_entries map[string]CollapsedEntry
	unfolded_dirs     map[u64][]string
}

struct ParentStats implements IClone {
mut:
	path        string
	folded      bool
	expanded    bool
	depth       int
	worktree_id u64
}

struct ContentsBufferOption implements IClone {
	value ?BufferSnapshot
}

fn (value &ContentsBufferOption) get() ?BufferSnapshot {
	if snapshot := value.value { return snapshot.clone() }
	return none
}

fn contents_u64_value[T](values &map[u64]T, key u64) ?T {
	if value := values[key] { return value.clone() }
	return none
}

fn contents_int_value[T](values &map[int]T, key int) ?T {
	if value := values[key] { return value.clone() }
	return none
}

fn contents_string_value[T](values &map[string]T, key string) ?T {
	if value := values[key] { return value.clone() }
	return none
}

struct FoldedGroup implements IClone {
mut:
	depth int
	entry FoldedDirsEntry
}

pub struct CachedSelection implements IClone {
pub mut:
	index int
	entry CachedEntry
}

fn (runtime &ContentsRuntime) generation(id u64) ?GenerationOperation {
	if op := runtime.generations[id] { return op.clone() }
	return none
}

fn (runtime &ContentsRuntime) outline_task(id u64) ?OutlineFetchOperation {
	if op := runtime.outline_tasks[id] { return op.clone() }
	return none
}

fn (runtime &ContentsRuntime) fs_task() ?FsUpdateOperation {
	if op := runtime.fs_update { return op.clone() }
	return none
}

fn (runtime &ContentsRuntime) cached_task() ?CachedUpdateOperation {
	if op := runtime.cached_update { return op.clone() }
	return none
}
