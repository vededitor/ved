// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import modules.project.gitstore

pub const outline_panel_key = 'OutlinePanel'
pub const update_debounce = 50

pub enum Bias {
	left
	right
}

pub struct TextPoint {
pub mut:
	row    int
	column int
}

pub struct DisplayPoint {
pub mut:
	row    int
	column int
}

pub struct AnchorPosition {
pub mut:
	offset int
	point  TextPoint
	// Native comparison rank, including any ordering at equal text offsets.
	order int
}

pub struct HighlightStyle implements IClone {
pub mut:
	id      u64
	payload string
}

pub struct TextChunk implements IClone {
pub mut:
	text                string
	syntax_highlight_id ?u32
}

pub struct HostRequest implements IClone {
pub mut:
	id           u64
	kind         string
	panel_id     u64
	editor_id    u64
	item_id      u64
	buffer_id    u64
	worktree_id  u64
	project_id   u64
	workspace_id u64
	window_id    u64
	fs_id        u64
	payload      string
	message      string
	text         string
	path         string
	paths        []string
	ids          []u64
	flag         bool
	number       f64
	position     UiPoint
	// The host retains these strong native Entity<Editor> captures until the
	// completion callback returns or the task is canceled.
	retained_editor_ids []u64
	// Source-synchronous calls form a host event barrier until their reply and
	// translated continuation finish; other requests are asynchronous tasks.
	synchronous bool
}

pub struct HostEffect implements IClone {
pub mut:
	id           u64
	kind         string
	panel_id     u64
	editor_id    u64
	item_id      u64
	buffer_id    u64
	worktree_id  u64
	project_id   u64
	workspace_id u64
	window_id    u64
	fs_id        u64
	payload      string
	message      string
	text         string
	path         string
	paths        []string
	ids          []u64
	flag         bool
	number       f64
	position     UiPoint
}

pub struct HostReply implements IClone {
pub mut:
	payload   string
	failure   ?string
	cancelled bool
}

pub struct Pending[T] implements IClone {
pub mut:
	request_id u64
	value      ?T
}

pub struct Window implements IClone {
pub mut:
	id              u64
	focus_handle    u64
	focus_ancestors []u64
	width           f64
	height          f64
	em_size         f64 = 16
	rem_size        f64 = 16
}

pub fn (window &Window) is_focused(handle u64) bool { return window.focus_handle == handle }

pub fn (window &Window) contains_focus(handle u64) bool {
	return window.focus_handle == handle || handle in window.focus_ancestors
}

pub struct BufferFile implements IClone {
pub mut:
	worktree_id      u64
	project_entry_id ?u64
	path             string
	full_path        string
	name             string
	disk_state       DiskStateData
	is_local         bool = true
	is_project       bool = true
}

pub fn (file &BufferFile) file_name() string {
	return if file.name.len > 0 { file.name.clone() } else { file_name(file.path) }
}

// A host snapshot contains actual native anchor projections. Unknown anchors
// are errors: their coordinates are never replaced by zero or a guessed ID.
pub struct BufferSnapshot implements IClone {
pub mut:
	id               u64
	snapshot_id      u64
	text             string
	file             ?BufferFile
	title            string
	language_name    string
	anchor_positions map[string]AnchorPosition
	anchors_before   map[int]Anchor
	anchors_after    map[int]Anchor
	chunks_by_range  map[string][]TextChunk
}

pub struct MultiBufferSnapshot implements IClone {
pub mut:
	id               u64
	snapshot_id      u64
	singleton        bool
	text             string
	excerpts         []ExcerptRange
	buffers          map[u64]BufferSnapshot
	anchor_positions map[string]AnchorPosition
	anchors_before   map[int]Anchor
	anchors_after    map[int]Anchor
	chunks_by_range  map[string][]TextChunk
	// The native multi-buffer resolves overlapping excerpts and anchor bias.
	buffer_anchor_projections  map[string]Anchor
	multi_anchor_projections   map[string]Anchor
	excerpt_anchor_projections map[string]Anchor
}

pub struct EditorSnapshot implements IClone {
pub mut:
	id                      u64
	alive                   bool = true
	full_mode               bool = true
	focus_handle            u64
	buffer                  MultiBufferSnapshot
	folded_buffers          map[u64]bool
	newest_selection        Anchor
	selection_display_point DisplayPoint
	display_points          map[string]DisplayPoint
	buffer_search_matches   []AnchorRange
	buffer_search_query     string
	buffer_search_bar_id    ?u64
	file_header_size        f64
}

pub fn (editor &EditorSnapshot) display_point(anchor Anchor) !DisplayPoint {
	return editor.display_points[anchor.key()] or { return error('missing native display projection') }
}

pub fn (editor &EditorSnapshot) is_buffer_folded(id u64) bool {
	return editor.folded_buffers[id] or { false }
}

pub struct WorktreeEntry implements IClone {
pub mut:
	id         u64
	path       string
	is_dir     bool
	is_ignored bool
}

pub struct WorktreeSnapshot implements IClone {
pub mut:
	id         u64
	abs_path   string
	root_name  string
	entries    []WorktreeEntry
	path_style gitstore.PathStyle
}

pub fn (worktree &WorktreeSnapshot) entry_for_id(id u64) ?WorktreeEntry {
	for entry in worktree.entries { if entry.id == id { return entry.clone() } }
	return none
}

pub fn (worktree &WorktreeSnapshot) entry_for_path(path string) ?WorktreeEntry {
	for entry in worktree.entries { if entry.path == path { return entry.clone() } }
	return none
}

pub fn (worktree &WorktreeSnapshot) absolutize(path string) string {
	return worktree.path_style.join(worktree.abs_path, path)
}

pub struct ItemSnapshot implements IClone {
pub mut:
	id             u64
	alive          bool = true
	editor_id      ?u64
	project_search bool
	search_matches []AnchorRange
	search_query   string
}

pub struct ProjectSnapshot implements IClone {
pub mut:
	id                   u64
	is_local             bool = true
	is_via_remote_server bool
	path_style           gitstore.PathStyle
}

pub struct WorkspaceSnapshot implements IClone {
pub mut:
	id             u64
	alive          bool = true
	project_id     u64
	fs_id          u64
	database_id    ?i64
	session_id     ?string
	active_item_id ?u64
}

pub enum DockSide {
	left
	right
}

pub enum DockPosition {
	left
	right
	bottom
}

pub enum FolderIndicator {
	icon
	chevron
	both
}

pub enum ShowIndentGuides {
	always
	never
}

pub struct IndentGuidesSettings {
pub mut:
	show ShowIndentGuides
}

pub struct ScrollbarSettings implements IClone {
pub mut:
	show ?string
}

// These are resolved native settings, after global Git/editor inheritance.
// The settings-module adapter supplies their values; this file does not
// silently replace a missing native setting with an invented configuration.
pub struct OutlinePanelSettings implements IClone {
pub mut:
	button                     bool
	default_width              f64
	dock                       DockSide
	file_icons                 bool
	folder_indicator           FolderIndicator
	git_status                 bool
	indent_size                f64
	indent_guides              IndentGuidesSettings
	auto_reveal_entries        bool
	auto_fold_dirs             bool
	scrollbar                  ScrollbarSettings
	expand_outlines_with_depth int
	multi_buffer_hide_symbols  bool
}

pub struct OutlineContext implements IClone {
pub mut:
	next_id                    u64 = 1
	panel_id                   u64
	requests                   []HostRequest
	effects                    []HostEffect
	replies                    map[u64]HostReply
	cancelled_requests         map[u64]bool
	editors                    map[u64]EditorSnapshot
	items                      map[u64]ItemSnapshot
	loads                      map[u64]PanelLoadOperation
	buffers                    map[u64]BufferSnapshot
	worktrees                  map[u64]WorktreeSnapshot
	project                    ProjectSnapshot
	workspace                  WorkspaceSnapshot
	settings                   OutlinePanelSettings
	theme_settings_key         string
	syntax_theme               map[u32]HighlightStyle
	document_symbols_by_buffer map[u64]string
	lsp_symbols_enabled        map[u64]bool
	buffer_git_status          map[u64]FileStatus
	buffer_base_text_exists    map[u64]bool
	repo_snapshots             []gitstore.RepositorySnapshot
	search_cache               SearchCache
	ui                         UiHost
	path_separator             string = '/'
	native_path_style          gitstore.PathStyle
	platform_key_context       []string
	file_manager_label         string
	editor_scrollbar_show      string
}

pub fn (mut cx OutlineContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx OutlineContext) request(input HostRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	if request.panel_id == 0 { request.panel_id = cx.panel_id }
	id := request.id
	cx.requests << request
	return id
}

pub fn (mut cx OutlineContext) emit(input HostEffect) u64 {
	mut effect := input.clone()
	if effect.id == 0 { effect.id = cx.allocate_id() }
	if effect.panel_id == 0 { effect.panel_id = cx.panel_id }
	id := effect.id
	if effect.kind == 'task.cancel' {
		cx.cancelled_requests[id] = true
		cx.replies.delete(id)
	}
	cx.effects << effect
	return id
}

pub fn (mut cx OutlineContext) notify() {
	cx.emit(HostEffect{ kind: 'notify' })
}

pub fn (cx &OutlineContext) reply(id u64) ?HostReply {
	if value := cx.replies[id] { return value.clone() }
	return none
}

pub fn (mut cx OutlineContext) take_reply(id u64) ?HostReply {
	value := cx.reply(id) or { return none }
	cx.replies.delete(id)
	return value
}

pub fn (mut cx OutlineContext) complete(id u64, reply HostReply) {
	if id in cx.cancelled_requests { return }
	cx.replies[id] = reply.clone()
}

pub fn (cx &OutlineContext) editor(id u64) ?EditorSnapshot {
	if value := cx.editors[id] {
		if value.alive { return value.clone() }
	}
	return none
}

pub fn (cx &OutlineContext) item(id u64) ?ItemSnapshot {
	if value := cx.items[id] {
		if value.alive { return value.clone() }
	}
	return none
}

pub fn (cx &OutlineContext) buffer(id u64) ?BufferSnapshot {
	if value := cx.buffers[id] { return value.clone() }
	for editor_id in cx.editors.keys() {
		editor := cx.editor(editor_id) or { continue }
		if value := editor.buffer.buffer_for_id(id) { return value }
	}
	return none
}

pub fn (cx &OutlineContext) worktree(id u64) ?WorktreeSnapshot {
	if value := cx.worktrees[id] { return value.clone() }
	return none
}

pub fn (mut cx OutlineContext) focus(handle u64, mut window Window) {
	window.focus_handle = handle
	window.focus_ancestors.clear()
	cx.emit(HostEffect{ kind: 'focus', id: handle, window_id: window.id })
}

pub fn (cx &OutlineContext) directory_git_summary(worktree_id u64, path string) GitSummary {
	worktree := cx.worktree(worktree_id) or { return GitSummary{} }
	abs_path := worktree.absolutize(path)
	mut repositories := cx.repo_snapshots.clone()
	repositories.sort(a.work_directory_abs_path < b.work_directory_abs_path)
	mut query := abs_path.clone()
	for {
		mut index := -1
		for i, repo in repositories {
			if repo.work_directory_abs_path <= query { index = i } else { break }
		}
		if index < 0 { return GitSummary{} }
		repo := repositories[index].clone()
		if relative := repo.abs_path_to_repo_path(abs_path.clone()) {
			mut result := gitstore.GitSummary{}
			for entry in repo.statuses_by_path {
				if relative.len == 0 || entry.repo_path == relative || entry.repo_path.starts_with(relative + '/') {
					result.add(entry.status.summary())
				}
			}
			return GitSummary(result)
		}
		query = worktree.path_style.parent(query) or { break }
	}
	return GitSummary{}
}
