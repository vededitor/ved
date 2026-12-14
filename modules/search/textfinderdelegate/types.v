// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

pub const search_debounce_ms = i64(100)
pub const click_threshold_ms = i64(50)
pub const double_click_threshold_ms = i64(300)
pub const search_results_batch_size = 256
pub const max_match_context_bytes = 512

pub enum EntityKind {
	project_search
	project
	workspace
	picker
	focus
	buffer
	pane
	editor
	language
	excerpts
	item
	results
}

pub struct Runtime implements Drop {
mut:
	hosts  []Host
	closed bool
}

pub fn new_runtime(api Host) arc.Arc[Runtime] { return arc.new(Runtime{ hosts: [api] }) }

pub fn (runtime &'a Runtime) api['a]() &'a Host { return &runtime.hosts[0] }

@[markused]
pub fn (mut runtime Runtime) drop() {
	if runtime.closed { return }
	runtime.closed = true
	if runtime.hosts.len > 0 {
		api := runtime.hosts.pop()
		api.release()
		// Destroy the concrete interface payload after releasing its native state.
		drop_owned(api)
	}
	runtime.hosts = []Host{}
}

pub struct Entity implements Drop {
pub:
	id      u64
	kind    EntityKind
	runtime arc.Arc[Runtime] @[required]
}

pub fn own_entity(runtime &arc.Arc[Runtime], id u64, kind EntityKind) arc.Arc[Entity] {
	return arc.new(Entity{ id: id, kind: kind, runtime: runtime.clone() })
}

@[markused]
pub fn (mut entity Entity) drop() {
	entity.runtime.get().api().release_entity(entity.kind, entity.id)
	entity.runtime.drop()
}

pub struct FlagState {
mut:
	value bool
}

pub struct Flag {
mut:
	state shared FlagState
}

pub fn new_flag(value bool) arc.Arc[Flag] {
	return arc.new(Flag{ state: FlagState{ value: value } })
}

pub fn (flag &Flag) load() bool {
	rlock flag.state {
		return flag.state.value
	}
}

pub fn (flag &Flag) store(value bool) {
	lock flag.state {
		flag.state.value = value
	}
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub fn (path &ProjectPath) same(other &ProjectPath) bool {
	return path.worktree_id == other.worktree_id && path.path == other.path
}

// The native snapshot adapter resolves its text::Anchors into this immutable
// snapshot's byte coordinates while retaining the original anchor identity.
pub struct Anchor implements Copy {
pub:
	offset int
	token  u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct MultiRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct BufferSnapshot implements IClone {
pub:
	text string
	path []ProjectPath
}

pub struct ResolvedRange implements IClone {
pub:
	buffer   arc.Arc[Entity] @[required]
	snapshot BufferSnapshot
	anchors  AnchorRange
}

pub struct SearchMatch implements IClone {
pub:
	path                    ProjectPath
	buffer                  arc.Arc[Entity] @[required]
	anchor_range            AnchorRange
	range                   ByteRange
	match_start_byte_column u32
	line_number             u32
}

pub struct SelectedMatch implements IClone {
pub:
	value SearchMatch @[required]
}

pub fn (selected &SelectedMatch) equals(other &SelectedMatch) bool {
	return selected.equals_match(&other.value)
}

pub fn (selected &SelectedMatch) equals_match(other &SearchMatch) bool {
	return selected.value.path.same(&other.path) && selected.value.range == other.range
}

pub enum EntryKind {
	header
	match_
	separator
}

pub struct Entry implements IClone {
pub:
	kind        EntryKind
	path        []ProjectPath
	match_index int
}

pub struct SearchOptions implements Copy {
pub mut:
	case_sensitive  bool
	whole_word      bool
	regex           bool
	include_ignored bool
}

pub enum SearchOption {
	case_sensitive
	whole_word
	regex
	include_ignored
}

pub fn (options SearchOptions) contains(option SearchOption) bool {
	return match option {
		.case_sensitive { options.case_sensitive }
		.whole_word { options.whole_word }
		.regex { options.regex }
		.include_ignored { options.include_ignored }
	}
}

pub fn (mut options SearchOptions) toggle(mask SearchOptions) {
	if mask.case_sensitive { options.case_sensitive = !options.case_sensitive }
	if mask.whole_word { options.whole_word = !options.whole_word }
	if mask.regex { options.regex = !options.regex }
	if mask.include_ignored { options.include_ignored = !options.include_ignored }
}

pub fn option_mask(option SearchOption) SearchOptions {
	return match option {
		.case_sensitive { SearchOptions{ case_sensitive: true } }
		.whole_word { SearchOptions{ whole_word: true } }
		.regex { SearchOptions{ regex: true } }
		.include_ignored { SearchOptions{ include_ignored: true } }
	}
}

pub struct SearchQuery implements IClone {
pub:
	text             string
	includes         string
	excludes         string
	match_full_paths bool
	options          SearchOptions
	open_buffers     []arc.Arc[Entity]
}

pub struct ViewState implements IClone, Drop {
pub mut:
	project              arc.Arc[Entity] @[required]
	workspace            arc.Weak[Entity]
	options              SearchOptions
	active_query         []SearchQuery
	has_existing_matches bool
}

@[markused]
pub fn (mut state ViewState) drop() {
	state.project.drop()
	state.workspace.drop()
	state.active_query = []SearchQuery{}
}

pub struct Filters implements IClone {
pub:
	include string
	exclude string
}

pub enum SplitDirection {
	left
	right
	up
	down
}

pub struct Click implements Copy {
pub:
	index   int
	time_ms i64
}

pub enum ResultKind {
	buffer
	limit_reached
	waiting_for_scan
	searching
}

pub struct SearchResult implements IClone, Drop {
pub mut:
	kind   ResultKind
	buffer []arc.Arc[Entity]
	ranges []AnchorRange
}

@[markused]
pub fn (mut result SearchResult) drop() {
	result.buffer = []arc.Arc[Entity]{}
	result.ranges = []AnchorRange{}
}

pub struct BatchPoll implements IClone, Drop {
pub mut:
	pending bool
	ended   bool
	results []SearchResult
}

@[markused]
pub fn (mut batch BatchPoll) drop() { batch.results = []SearchResult{} }

pub struct SearchResults implements IClone, Drop {
pub mut:
	owner arc.Arc[Entity] @[required]
}

@[markused]
pub fn (mut results SearchResults) drop() { results.owner.drop() }

pub fn new_results(owner arc.Arc[Entity]) SearchResults { return SearchResults{ owner: owner } }

pub enum OperationKind {
	pending_search
	open_preview
	split_preview
	set_excerpts
}

pub struct NativeRequest {
pub:
	kind          OperationKind
	owners        []arc.Arc[Entity]
	path          []ProjectPath
	pane          []arc.Weak[Entity]
	focus         bool
	direction     SplitDirection
	context_lines u32
	ranges        []AnchorRange
	permanent     bool
	allow_preview bool = true
}

pub struct NativePoll {
pub mut:
	pending   bool
	results   []SearchResults
	item      []arc.Arc[Entity]
	is_editor bool
	ranges    []MultiRange
}

pub struct Operation implements Drop {
pub mut:
	runtime arc.Arc[Runtime] @[required]
	id      u64
	request []NativeRequest
}

pub fn start_operation(runtime &arc.Arc[Runtime], request NativeRequest) !Operation {
	id := runtime.get().api().start(&request)!
	return Operation{ runtime: runtime.clone(), id: id, request: [request] }
}

pub fn (operation &Operation) poll() !NativePoll {
	return operation.runtime.get().api().poll(operation.id)
}

pub fn (mut operation Operation) complete() {
	if operation.id != 0 {
		operation.runtime.get().api().release_operation(operation.id, false)
		operation.id = 0
	}
	operation.request = []NativeRequest{}
}

@[markused]
pub fn (mut operation Operation) drop() {
	if operation.id != 0 {
		operation.runtime.get().api().release_operation(operation.id, true)
		operation.id = 0
	}
	operation.request = []NativeRequest{}
	operation.runtime.drop()
}
