// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed sidebar.rs at the commit in docs/sidebar_upstream.json.
module sidebar

import sync.arc

pub enum EntryKind {
	project_header
	thread_row
	terminal
}

pub enum ThreadStatus {
	completed
	running
	waiting_for_confirmation
	unconfirmed
	error
}

pub enum DraftKind {
	with_content
	empty
}

pub enum SidebarView {
	thread_list
	archive
}

pub enum SidebarSide {
	left
	right
}

pub enum NewEntryTarget {
	last_created_kind
	terminal
}

pub enum WorktreeLabelMode {
	both
	worktree
	branch
}

pub enum RemoteKind {
	ssh
	wsl
	docker
	other
}

pub enum FocusTarget {
	none
	sidebar
	filter
	rename
	archive_filter
	switcher
	agent_panel
}

pub enum OpenMode {
	activate
	add
}

pub enum RegenerationResult {
	started
	already_generating
	no_model
	not_open
}

pub enum ArchiveWorktreeOutcome {
	success
	cancelled
}

pub struct RemoteConnection implements IClone {
pub:
	kind     RemoteKind
	identity string
}

pub struct PathPair implements IClone {
pub mut:
	main_path   string
	folder_path string
	delta_clone ?string
	// Repository identity of delta_clone, supplied by project::repo_identity_path.
	legacy_main_path ?string
}

pub struct WorktreePaths implements IClone {
pub mut:
	pairs []PathPair
}

pub fn (p &WorktreePaths) folder_paths() []string {
	return canonical_paths(p.pairs.map(it.folder_path))
}

pub fn (p &WorktreePaths) main_paths() []string {
	return canonical_paths(p.pairs.map(it.main_path))
}

pub fn canonical_paths(paths []string) []string {
	mut result := paths.clone()
	result.sort()
	mut unique := []string{}
	for path in result { if unique.len == 0 || unique.last() != path { unique << path } }
	return unique
}

pub struct ProjectGroupKey implements IClone {
pub:
	host  ?RemoteConnection
	paths []string
}

pub fn (k &ProjectGroupKey) token() string {
	host := if h := k.remote_snapshot() {
		'${int(h.kind)}:${h.identity.len}:${h.identity}'
	} else {
		'-'
	}
	mut parts := []string{}
	for p in k.paths { parts << '${p.len}:${p}' }
	return host + '|' + parts.join('|')
}

pub fn key_from_paths(paths WorktreePaths, host ?RemoteConnection) ProjectGroupKey {
	return ProjectGroupKey{ host: host, paths: paths.main_paths() }
}

pub struct DiffStats {
pub:
	lines_added   int
	lines_removed int
}

pub struct WorktreeInfo implements IClone {
pub mut:
	worktree_name       ?string
	branch_name         ?string
	highlight_positions []int
	path                string
}

pub struct ThreadMetadata implements IClone {
pub mut:
	thread_id         u64
	session_id        ?string
	agent_id          string = 'Zed Agent'
	title             ?string
	worktree_paths    WorktreePaths
	remote_connection ?RemoteConnection
	archived          bool
	is_draft          bool
	updated_at        i64
	interacted_at     ?i64
}

pub fn (m &ThreadMetadata) display_title() string { return m.title or { default_thread_title } }

pub fn (m &ThreadMetadata) folder_paths() []string { return m.worktree_paths.folder_paths() }

pub struct TerminalThreadMetadata implements IClone {
pub mut:
	terminal_id       u64
	title             string
	custom_title      ?string
	worktree_paths    WorktreePaths
	remote_connection ?RemoteConnection
	created_at        i64
}

pub fn (m &TerminalThreadMetadata) display_title() string {
	return m.custom_title or { m.title.clone() }
}

pub fn (m &TerminalThreadMetadata) editable_title() string { return m.custom_title or { '' } }

pub fn (m &TerminalThreadMetadata) folder_paths() []string {
	return m.worktree_paths.folder_paths()
}

pub struct ThreadEntryWorkspace implements IClone {
	// Rust Entity<Workspace>: clones share a retained native resource. The ID
	// is only an input/dispatch key; published rows own this lease.
	native_lease ?arc.Arc[NativeLease]
pub:
	// Open is a native routing ID; closed owns exact paths and group.
	open              ?u64
	folder_paths      []string
	project_group_key ProjectGroupKey
}

pub struct ActiveEntry implements IClone {
pub:
	kind         EntryKind = .thread_row
	thread_id    u64
	terminal_id  u64
	session_id   ?string
	workspace_id u64
}

pub fn (a &ActiveEntry) workspace() u64 { return a.workspace_id }

pub fn (a &ActiveEntry) is_active_thread(id u64) bool {
	return a.kind == .thread_row && a.thread_id == id
}

pub fn (a &ActiveEntry) is_active_terminal(id u64) bool {
	return a.kind == .terminal && a.terminal_id == id
}

pub fn (a &ActiveEntry) matches_entry(entry &ListEntry) bool {
	if a.kind == .thread_row && entry.kind == .thread_row {
		if a.thread_id == entry.thread_row.get().metadata.thread_id { return true }
		if sid := a.session_snapshot() {
			if other := entry.thread_row.get().metadata.session_snapshot() { return sid == other }
		}
	}
	return a.kind == .terminal && entry.kind == .terminal && a.terminal_id == entry.terminal.metadata.terminal_id
}

pub struct ActiveThreadInfo implements IClone {
pub:
	session_id             string
	title                  string
	status                 ThreadStatus
	icon                   string
	icon_from_external_svg ?string
	is_background          bool
	is_title_generating    bool
	diff_stats             DiffStats
}

pub struct ThreadEntry implements IClone {
pub mut:
	metadata               ThreadMetadata
	icon                   string
	icon_from_external_svg ?string
	status                 ThreadStatus
	workspace              ThreadEntryWorkspace
	is_live                bool
	is_background          bool
	is_title_generating    bool
	draft                  ?DraftKind
	highlight_positions    []int
	worktrees              []WorktreeInfo
	diff_stats             DiffStats
}

pub fn (mut entry ThreadEntry) apply_active_info(info &ActiveThreadInfo) {
	entry.metadata.title = info.title.clone()
	entry.status = info.status
	entry.icon = info.icon.clone()
	entry.icon_from_external_svg = info.svg_snapshot()
	entry.is_live = true
	entry.is_background = info.is_background
	entry.is_title_generating = info.is_title_generating
	entry.diff_stats = info.diff_stats
}

pub struct TerminalEntry implements IClone {
pub mut:
	metadata            TerminalThreadMetadata
	workspace           ThreadEntryWorkspace
	worktrees           []WorktreeInfo
	has_notification    bool
	highlight_positions []int
}

pub struct ProjectHeader implements IClone {
pub:
	key                  ProjectGroupKey
	label                string
	highlight_positions  []int
	has_running_threads  bool
	waiting_thread_count int
	has_notifications    bool
	is_active            bool
	has_threads          bool
}

pub struct ListEntry implements IClone {
pub:
	kind       EntryKind
	header     ProjectHeader
	thread_row arc.Arc[ThreadEntry] = arc.new(ThreadEntry{})
	terminal   TerminalEntry
}

pub fn list_entry_from_thread(thread_row ThreadEntry) ListEntry {
	return ListEntry{ kind: .thread_row, thread_row: arc.new(thread_row) }
}

pub fn list_entry_from_terminal(terminal TerminalEntry) ListEntry {
	return ListEntry{ kind: .terminal, terminal: terminal }
}

pub struct RenameTarget {
pub:
	kind EntryKind
	id   u64
}

pub struct RenameEntry implements IClone {
pub:
	target RenameTarget
	title  string
}

pub fn rename_target_from_entry(entry &ListEntry) ?RenameEntry {
	return match entry.kind {
		.thread_row {
			RenameEntry{RenameTarget{.thread_row, entry.thread_row.get().metadata.thread_id}, entry.thread_row.get().metadata.display_title()}
		}
		.terminal {
			RenameEntry{RenameTarget{.terminal, entry.terminal.metadata.terminal_id}, entry.terminal.metadata.editable_title()}
		}
		.project_header { none }
	}
}

pub struct ActivatableEntry implements IClone {
pub:
	kind              EntryKind = .thread_row
	metadata          ThreadMetadata
	terminal_metadata TerminalThreadMetadata
	workspace         ThreadEntryWorkspace
}

pub fn activatable_entry_from_list_entry(entry &ListEntry) ?ActivatableEntry {
	return match entry.kind {
		.thread_row {
			ActivatableEntry{ kind: .thread_row, metadata: entry.thread_row.get().metadata.clone() }
		}
		.terminal {
			ActivatableEntry{ kind: .terminal, terminal_metadata: entry.terminal.metadata.clone(), workspace: entry.terminal.workspace.clone() }
		}
		.project_header { none }
	}
}

pub struct SidebarContents implements IClone {
pub mut:
	entries                []ListEntry
	notified_threads       map[u64]bool
	notified_terminals     map[u64]bool
	project_header_indices []int
	has_open_projects      bool
}

pub fn (c &SidebarContents) is_thread_notified(id u64) bool { return id in c.notified_threads }

pub fn (c &SidebarContents) is_terminal_notified(id u64) bool { return id in c.notified_terminals }

pub struct EntryShape implements IClone {
pub:
	kind         EntryKind
	key          ProjectGroupKey
	id           u64
	has_threads  bool
	is_collapsed bool
}

pub struct LinkedWorktree implements IClone {
pub:
	path        string
	branch_name ?string
}

pub struct RepositorySnapshot implements IClone {
pub:
	id                      u64
	work_directory_abs_path string
	linked_worktrees        []LinkedWorktree
	branch                  ?string
	is_linked               bool
	main_worktree_abs_path  ?string
}

pub struct WorktreeSnapshot implements IClone {
pub:
	id      u64
	path    string
	visible bool = true
}

pub struct PaneItem {
pub:
	id          u64
	worktree_id ?u64
}

pub struct PaneSnapshot implements IClone {
pub:
	id    u64
	items []PaneItem
}

pub struct ConversationSnapshot implements IClone {
pub:
	id                     u64
	thread_id              u64
	session_id             string
	title                  ?string
	has_root_thread        bool = true
	waiting_for_input      bool
	had_error              bool
	status                 ThreadStatus
	icon                   string = 'ZedAgent'
	icon_from_external_svg ?string
	is_title_generating    bool
	is_background          bool
	entry_count            int
	diff_stats             DiffStats
	message_editor         ?u64
}

pub struct PanelTerminal {
pub:
	id               u64
	has_notification bool
}

pub struct PanelSnapshot implements IClone {
pub:
	id                     u64
	workspace_db_id        ?i64
	active_thread_id       ?u64
	active_conversation_id ?u64
	active_session_id      ?string
	active_terminal_id     ?u64
	conversations          []ConversationSnapshot
	terminals              []PanelTerminal
	should_create_terminal bool
	regeneration           map[u64]RegenerationResult
	connection_store       u64
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	id                    u64
	project_id            u64
	database_id           ?i64
	group_key             ProjectGroupKey
	git_worktree_paths    WorktreePaths
	worktree_paths        WorktreePaths
	root_paths            []string
	remote_connection     ?RemoteConnection
	is_via_collab         bool
	is_disconnected       bool
	repositories          []RepositorySnapshot
	active_repository     ?u64
	worktrees             []WorktreeSnapshot
	panes                 []PaneSnapshot
	panel                 ?PanelSnapshot
	docks                 []u64
	focused_dock          ?string
	active_worktree_modal bool
	menu_worktree_labels  []string
	focus_handle          u64
	agent_server_store    u64
	has_external_agents   bool
}

pub struct GroupSnapshot implements IClone {
pub mut:
	key         ProjectGroupKey
	workspaces  []u64
	expanded    bool = true
	last_active ?u64
}

pub struct WindowSnapshot implements IClone {
pub:
	id          u64
	workspaces  []u64
	has_sidebar bool
}

pub struct DraftSnapshot implements IClone {
pub:
	thread_id        u64
	workspace        ?u64
	label            ?string
	placeholder      string
	has_user_content bool
}

pub struct RootPlan implements IClone {
pub:
	root_path         string
	remote_connection ?RemoteConnection
	project           u64
	repository        u64
	// Opaque sibling archive plan; this file owns traversal/rollback ordering.
	native_plan u64
}

pub struct ArchivedWorktree implements IClone {
pub:
	id            i64
	worktree_path string
	native_record u64
}

pub struct NativeSettings implements IClone {
pub:
	default_width                      f64 = 300
	min_width                          f64 = 200
	max_width                          f64 = 800
	side                               SidebarSide
	git_enabled                        bool = true
	worktree_label_mode                WorktreeLabelMode
	thread_summary_model               ?u64
	temperature                        ?f64
	acp_onboarding_dismissed           bool
	cross_channel_onboarding_dismissed bool
	agent_registry_store               ?u64
}

pub struct NativeWindow implements IClone {
pub:
	id                     u64
	focused                FocusTarget
	opaque                 bool = true
	panel_alpha            f64  = 1
	client_decorations     bool
	tiled_top              bool
	tiled_bottom           bool
	tiled_left             bool
	tiled_right            bool
	titlebar_visible       bool = true
	titlebar_height        f64  = 32
	tab_height             f64  = 32
	tab_content_height     f64  = 28
	traffic_lights         bool
	left_controls          bool
	right_controls         bool
	traffic_light_padding  f64    = 80
	corner_radius          f64    = 10
	os                     string = 'linux'
	ui_font                string
	archive_has_selection  bool
	archive_filter_focused bool
	deployed_menus         map[u64]bool
}

pub struct ListBounds {
pub:
	y      f64
	height f64
}

pub struct ListState implements IClone {
pub mut:
	item_count    int
	scroll_item   int
	scroll_offset f64
	viewport_y    f64
	bounds        map[int]ListBounds
	splices       []ListSplice
}

pub struct ListSplice {
pub:
	start    int
	end      int
	inserted int
}

pub struct World implements IClone {
pub mut:
	multi_workspace          u64
	multi_workspace_alive    bool = true
	multi_workspace_enabled  bool = true
	workspace_order          []u64
	workspaces               map[u64]WorkspaceSnapshot
	groups                   []GroupSnapshot
	active_workspace         ?u64
	windows                  []WindowSnapshot
	threads                  []ThreadMetadata
	terminals                []TerminalThreadMetadata
	thread_store_loaded      bool = true
	terminal_store_loaded    bool = true
	terminal_store_available bool = true
	drafts                   []DraftSnapshot
	root_plans               []RootPlan
	agent_icons              map[string]string
	custom_agents            map[string]bool
	archive_plan_available   bool
	archive_workspace_ids    []u64
	settings                 NativeSettings
	window                   NativeWindow
	now                      i64
}

pub struct LiveStatus {
pub:
	status    ThreadStatus
	thread_id u64
}

pub struct DefaultBranchCache implements IClone {
pub:
	pending bool
	branch  ?string
}

pub struct SwitcherEntry implements IClone {
pub mut:
	kind                   EntryKind = .thread_row
	metadata               ThreadMetadata
	terminal_metadata      TerminalThreadMetadata
	workspace              ThreadEntryWorkspace
	title                  string
	icon                   string
	icon_from_external_svg ?string
	status                 ThreadStatus
	project_name           ?string
	worktrees              []WorktreeInfo
	diff_stats             DiffStats
	is_draft               bool
	is_title_generating    bool
	notified               bool
	timestamp              string
}

pub struct ThreadSwitcherState implements IClone {
pub mut:
	id                    u64
	entries               []SwitcherEntry
	selected              int
	original_active_entry ?ActiveEntry
	original_metadata     ?ThreadMetadata
	original_workspace    ?u64
}

pub struct SidebarState implements IClone {
pub mut:
	multi_workspace                        u64
	width                                  f64 = 300
	width_set_by_user                      bool
	focus_handle                           u64
	filter_editor                          u64
	rename_editor                          u64
	filter_text                            string
	rename_text                            string
	list_state                             ListState
	contents                               SidebarContents
	selection                              ?int
	active_entry                           ?ActiveEntry
	hovered_thread_index                   ?int
	rename_target                          ?RenameTarget
	regenerating_titles                    map[u64]bool
	suppress_next_rename_edit              bool
	thread_last_accessed                   map[u64]i64
	terminal_last_accessed                 map[u64]i64
	thread_switcher                        ?ThreadSwitcherState
	thread_switcher_subscriptions          []u64
	pending_thread_activation              ?u64
	live_thread_statuses                   map[string]LiveStatus
	draft_kinds                            map[u64]DraftKind
	view                                   SidebarView
	archive_view                           ?u64
	restoring_tasks                        map[u64]u64
	recent_projects_popover_handle         u64
	project_header_menu_handles            map[int]u64
	project_header_new_thread_menu_handles map[int]u64
	worktree_default_branches              map[string]DefaultBranchCache
	subscriptions                          []u64
	draft_editor_observations              []u64
	update_task                            ?u64
	import_banners_use_verbose_labels      ?bool
	cross_channel_import_channels          []string
	previous_default_width                 f64
}

pub const default_thread_title = 'New Agent Thread'
