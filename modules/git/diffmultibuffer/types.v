// SPDX-License-Identifier: GPL-3.0-or-later
// crates/git_ui/src/diff_multibuffer.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module diffmultibuffer

import modules.project.lsplogstore as native

/// Loading every changed file at once makes the first one land no sooner than the
/// last, leaving a large diff on a spinner. Throughput flattens past this point.
pub const max_concurrent_buffer_loads = 16
pub const conflict_sort_prefix = u64(1)
pub const tracked_sort_prefix = u64(2)
pub const new_sort_prefix = u64(3)

pub enum Capability {
	read_only
	read_write
}

pub enum GroupBy {
	none
	status
}

pub enum SortBy {
	path
	name
}

pub enum StatusKind {
	tracked
	untracked
	ignored
	unmerged
}

pub enum StatusCode {
	unchanged
	added
	deleted
	modified
	renamed
	copied
	type_changed
}

pub enum Side {
	primary
	focused
}

pub enum PollState {
	pending
	ready
}

pub enum EventKind {
	selections_changed
	saved
	review_comments_changed
	other
}

pub enum BranchEvent {
	file_list_changed
	diff_base_changed
}

pub enum BufferEvent {
	diff_changed
	base_text_changed
	conflict_changed
}

pub enum BindingKind {
	editor
	review
	branch
	settings
	diff
	conflict
}

pub enum ScrollEffect {
	default_effect
	focused
	no_scroll
}

pub enum AnchorKind {
	minimum
	normal
	maximum
}

pub enum DiffBaseKind {
	head
	index
	staged
	merge
}

pub struct FileStatus {
pub:
	kind     StatusKind
	index    StatusCode
	worktree StatusCode
}

pub fn (status FileStatus) is_created() bool {
	return status.kind == .untracked || (status.kind == .tracked && (status.index == .added || status.worktree == .added))
}

pub fn (status FileStatus) is_deleted() bool {
	return status.kind == .tracked && ((status.index == .deleted && status.worktree != .added) || status.worktree == .deleted)
}

pub fn (status FileStatus) is_untracked() bool { return status.kind == .untracked }

pub struct Settings {
pub:
	sort_by                 SortBy
	group_by                GroupBy
	tree_view               bool
	collapse_untracked_diff bool
}

pub struct PathKey implements IClone {
pub:
	sort_prefix ?u64
	path        string
}

pub fn (key &PathKey) identity() string {
	if prefix := key.sort_prefix { return 'some:${prefix}:${key.path}' }
	return 'none:${key.path}'
}

pub fn (left &PathKey) cmp(right &PathKey) int {
	if prefix := left.sort_prefix {
		other := right.sort_prefix or { return 1 }
		if prefix < other { return -1 }
		if prefix > other { return 1 }
	} else if _ := right.sort_prefix {
		return -1
	}
	return compare_path(&left.path, &right.path)
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct StatusEntry implements IClone {
pub:
	repo_path string
	status    FileStatus
}

pub struct DiffBase implements IClone {
pub:
	kind DiffBaseKind
	base string
	name string
}

pub struct DiffBaseView {
	value DiffBase
pub:
	owner native.Entity @[required]
}

pub fn diff_base_view(owner native.Entity, value DiffBase) DiffBaseView {
	return DiffBaseView{ owner: owner, value: value }
}

pub fn (view &'a DiffBaseView) get['a]() &'a DiffBase { return &view.value }

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct TextAnchor {
pub:
	buffer_id u64
	token     u64
}

pub struct TextRange {
pub:
	start TextAnchor
	end   TextAnchor
}

pub struct MultiAnchor {
pub:
	kind       AnchorKind = .normal
	buffer_id  u64
	token      u64
	excerpt_id u64
	path_index u64
}

pub struct MultiRange {
pub:
	start MultiAnchor
	end   MultiAnchor
}

pub struct SelectionState implements IClone {
pub:
	ranges []MultiRange
	head   MultiAnchor
}

pub struct SelectedRanges {
pub:
	has_selection bool
	ranges        []MultiRange
}

pub struct BufferPath implements IClone {
pub:
	path      PathKey
	buffer_id u64
}

pub struct Snapshot {
pub:
	buffer_paths []BufferPath
	excerpts     []TextRange
pub mut:
	owner native.Entity @[required]
}

pub struct BufferSnapshot {
pub:
	remote_id u64
pub mut:
	owner native.Entity @[required]
}

pub struct BufferState {
pub:
	empty         bool
	dirty         bool
	has_conflict  bool
	added_lines   u32
	deleted_lines u32
}

pub struct FocusState {
pub:
	editor_contains_focused bool
	view_focused            bool
}

pub struct EditorEvent implements IClone {
pub:
	kind          EventKind
	local         bool
	total_count   u64
	other_payload []native.Entity
}

pub struct LoadedBuffer implements IClone, Drop {
pub mut:
	display_buffer native.Entity @[required]
	main_buffer    native.Entity @[required]
	diff           native.Entity @[required]
	conflict_set   []native.Entity
}

pub struct BufferBinding implements IClone {
pub:
	kind        BindingKind
	view        native.WeakEntity @[required]
	repo_path   string
	path_key    PathKey
	file_status FileStatus
	loaded      LoadedBuffer @[required]
}

pub struct Binding {
pub:
	kind   BindingKind
	target []native.Entity
	view   native.WeakEntity @[required]
}

pub struct BufferSubscriptions {
pub:
	diff                  native.Entity @[required]
	display_buffer        native.Entity @[required]
	diff_subscription     native.Entity @[required]
	conflict_set          []native.Entity
	conflict_subscription []native.Entity
}

pub struct LoadEntry {
pub:
	repo_path string
	status    FileStatus
	load      native.Entity @[required]
}

pub struct LoadBatch {
pub:
	was_loading bool
pub mut:
	repo    []native.Entity
	entries []LoadEntry
}

pub struct QueuedLoad {
pub:
	path_key  PathKey
	repo_path string
	status    FileStatus
pub mut:
	load          native.Entity @[required]
	ready         bool
	loaded        []LoadedBuffer
	error_message ?string
}

pub struct LoadPoll {
pub:
	state         PollState
	error_message ?string
pub mut:
	loaded []LoadedBuffer
}

pub struct Work implements Drop {
pub mut:
	view            native.WeakEntity @[required]
	started         bool
	done            bool
	error_message   string
	entries         []QueuedLoad
	index           int
	yield_task      []native.Entity
	was_loading     bool
	buffers_to_fold []u64
}

pub struct RenderPlan implements IClone {
pub:
	kind             string
	text             string
	id               string
	key_context      string
	background       string
	color            string
	size             string
	rotation_seconds int
	flex             bool
	items_center     bool
	justify_center   bool
	justify_around   bool
	size_full        bool
	gap              int
	margin_top       int
	key_binding      string
	children         []RenderPlan
	owners           []native.Entity
	close_focus      []native.Entity
}

pub struct SaveOptions {
pub:
	format       bool = true
	force_format bool
	autosave     bool
}

pub struct ProjectItem {
pub:
	id    u64
	value native.Entity @[required]
}

pub interface ItemVisitor {
mut:
	visit(id u64, item &native.Entity)
}

pub struct DiffMultibuffer {
pub:
	identity     native.WeakEntity @[required]
	workspace    native.WeakEntity @[required]
	focus        native.Entity     @[required]
	buffer       native.Entity     @[required]
	diff_list    native.Entity     @[required]
	split_editor native.Entity     @[required]
	subscription native.Entity     @[required]
	empty_label  string
pub mut:
	buffer_subscriptions map[string]BufferSubscriptions
	pending_scroll       ?PathKey
	review_comment_count u64
	task                 []native.Entity
	previous_settings    Settings
}

// Native handles retain GPUI/async resources; the host must own each binding
// until its subscription is released, and each lazy load until it completes
// or is dropped. No source-local ordering or refresh logic is delegated.
pub interface Host {
mut:
	create_focus() native.Entity
	create_multibuffer(capability Capability) native.Entity
	expand_all_hunks(buffer &native.Entity)
	editor_style() string
	create_editor(style string, buffer native.Entity, project native.Entity, workspace native.Entity) native.Entity
	configure(editor &native.Entity, configuration native.Entity)
	show_review_button(editor &native.Entity, show bool)
	primary_editor(editor &native.Entity) native.Entity
	bind(binding Binding) native.Entity
	bind_buffer(binding BufferBinding) native.Entity
	join_subscriptions(subscriptions []native.Entity) native.Entity
	detach(subscription native.Entity)
	settings() Settings
	spawn(work Work) native.Entity
	diff_base(branch &native.Entity) DiffBaseView
	repository(branch &native.Entity) ?native.Entity
	set_repository(branch &native.Entity, repo []native.Entity)
	buffer_state(buffer &native.Entity) BufferState
	project_to_repo(repo &native.Entity, path &ProjectPath) ?string
	status_for_path(repo &native.Entity, path &string) ?FileStatus
	had_conflict(repo &native.Entity, path &string) bool
	location(buffer &native.Entity, path &PathKey) ?MultiAnchor
	select(editor &native.Entity, ranges []MultiRange, effect ScrollEffect)
	autoscroll_fit(editor &native.Entity)
	selections(editor &native.Entity, side Side) SelectionState
	editor_buffer(editor &native.Entity, side Side) native.Entity
	snapshot(buffer &native.Entity) Snapshot
	excerpt_containing(snapshot &Snapshot, range MultiRange) ?TextRange
	anchor_in_buffer(snapshot &Snapshot, anchor TextAnchor) ?MultiAnchor
	anchor_to_buffer(snapshot &Snapshot, anchor MultiAnchor) ?TextAnchor
	path_for_buffer(snapshot &Snapshot, id u64) ?PathKey
	buffer_for_id(buffer &native.Entity, id u64) ?native.Entity
	file_path(buffer &native.Entity) ?ProjectPath
	stage_hunks(editor &native.Entity, stage bool, ranges []MultiRange)
	restore_hunks(editor &native.Entity, ranges []MultiRange) []native.Entity
	apply_restore(editor &native.Entity, hunks []native.Entity)
	go_to_hunk(editor &native.Entity)
	focus_state(editor &native.Entity, focus &native.Entity) FocusState
	emit(event EditorEvent)
	select_git_panel_entry(workspace &native.Entity, path ProjectPath)
	focus_handle(handle &native.Entity)
	editor_focus(editor &native.Entity) native.Entity
	buffer_snapshot(buffer &native.Entity) BufferSnapshot
	diff_ranges(diff &native.Entity, snapshot &BufferSnapshot) []PointRange
	conflict_ranges(conflicts &native.Entity, snapshot &BufferSnapshot) []PointRange
	context_lines() u32
	update_excerpts(editor &native.Entity, path PathKey, buffer native.Entity, ranges []PointRange, context_lines u32, diff native.Entity) bool
	conflict_ranges_updated(editor &native.Entity, conflicts native.Entity)
	remove_conflict_buffers(editor &native.Entity, ids []u64)
	remove_excerpts(editor &native.Entity, path PathKey)
	remote_id(buffer &native.Entity) u64
	load_buffers(branch &native.Entity) LoadBatch
	poll_load(load &native.Entity) LoadPoll
	yield_now() native.Entity
	poll_yield(task &native.Entity) PollState
	window_available() bool
	fold_buffers(editor &native.Entity, ids []u64)
	notify()
	log_error(message string)
	added_to_workspace(editor &native.Entity, workspace &native.Entity)
	deactivate(editor &native.Entity)
	navigate(editor &native.Entity, data native.Entity) bool
	set_nav_history(editor &native.Entity, history native.Entity)
	project_items(editor &native.Entity) []ProjectItem
	save(editor &native.Entity, options SaveOptions, project native.Entity) native.Entity
	reload(editor &native.Entity, project native.Entity) native.Entity
	base_loading(branch &native.Entity) bool
	task_ready(task &native.Entity) bool
	remote_button(workspace &native.Entity) ?RenderPlan
	close_keybinding(focus &native.Entity) string
	dispatch_close()
}
