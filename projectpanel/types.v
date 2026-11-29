// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed project_panel.rs; see docs/project_panel_upstream.json.
module projectpanel

import sync.arc

pub const project_panel_key = 'ProjectPanel'
pub const new_entry_id = ~u64(0)

pub enum EntryKind {
	file
	dir
	pending_dir
	unloaded_dir
}

pub enum PathStyle {
	posix
	windows
}

pub enum SortMode {
	directories_first
	mixed
}

pub enum SortOrder {
	ascending
	descending
}

pub enum DiagnosticSeverity {
	error
	warning
	information
	hint
}

pub enum ShowDiagnostics {
	off
	errors
	all
}

pub enum FolderIndicator {
	none
	chevron
	icon
	both
}

pub enum DockPosition {
	left
	right
	bottom
}

pub enum Anchor {
	top_left
	top_right
	bottom_left
	bottom_right
}

pub enum SplitDirection {
	vertical
	horizontal
}

pub enum ValidationKind {
	none
	warning
	error
}

pub enum EntryTransferOperation {
	copy
	move
}

pub enum RemovalKind {
	trash
	delete
}

pub enum DeleteEntryOutcomeKind {
	trashed
	deleted
	failed
}

pub enum DiagnosticMarkKind {
	on_icon
	on_chevron
	standalone
}

pub enum NativeRequestKind {
	next_frame
	defer
	open_workspace
	open_path
	split_path
	open_abs_path
	create_entry
	rename_entry
	copy_entry
	trash_entry
	delete_entry
	expand_entry
	expand_all
	prompt
	checkout_files
	add_gitignore
	add_git_info_exclude
	copy_external
	move_external
	download_file
	download_directory
	prompt_paths
	prompt_new_path
	metadata
	create_directory
	check_private_file
	undo
	redo
	record_changes
	compare_files
	open_markdown_preview
	open_svg_preview
	file_permalink
	remove_worktree
	move_worktree
	move_entry
	refresh_buffer
	refresh_entry
	file_history
	create_menu
	preload_icons
}

pub enum NativeEffectKind {
	prompt_error
	preload_icons
	notify
	focus
	emit_event
	subscribe
	unsubscribe
	retain
	release
	cancel_request
	clipboard_write
	open_url
	reveal_path
	open_system
	open_terminal
	search_directory
	settings_update
	scroll_to
	stop_propagation
	propagate
	set_cursor
	toast
	log
	telemetry
	stop_drag
	dispatch_action
	workspace_toggle_panel
	workspace_close_panel
	workspace_open_panel
	workspace_new_panel
	open_workspace
	set_scroll_offset
	reload_buffer
	menu_dismiss
	next_frame
}

pub enum EventKind {
	opened_entry
	split_entry
	focus
	activate
}

pub struct Point implements IClone {
pub mut:
	x f32
	y f32
}

pub struct Bounds implements IClone {
pub mut:
	origin Point
	width  f32
	height f32
}

pub struct IndexRange implements IClone {
pub:
	start int
	end   int
}

pub struct SelectedEntry implements IClone {
pub:
	worktree_id u64
	entry_id    u64
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct GitStatusCounts implements IClone {
pub:
	added    int
	modified int
	deleted  int
}

pub struct GitSummary implements IClone {
pub:
	conflict  int
	untracked int
	index     GitStatusCounts
	worktree  GitStatusCounts
}

// Exact immutable input snapshots of sibling Project/Worktree/GitStore entities.
// The native owner must refresh snapshots on the corresponding source events.
pub struct Entry implements IClone {
pub mut:
	id                 u64
	kind               EntryKind
	path               string
	inode              u64
	mtime              i64
	size               u64
	is_ignored         bool
	is_hidden          bool
	is_external        bool
	is_private         bool
	is_always_included bool
	canonical_path     ?string
	char_bag           string
	is_fifo            bool
	git_summary        GitSummary
}

pub struct WorktreeSnapshot implements IClone {
pub:
	abs_path_style PathStyle
	id             u64
	root_id        ?u64
	root_name      string
	abs_path       string
	local          bool = true
	visible        bool = true
	entries        []Entry
}

pub struct DiagnosticSummary implements IClone {
pub:
	path          ProjectPath
	error_count   int
	warning_count int
}

pub struct RepositoryPath implements IClone {
pub:
	project_path  ProjectPath
	repository_id u64
	repo_path     string
	status        GitSummary
	created       bool
}

pub struct ProjectSnapshot implements IClone {
pub:
	short_full_paths map[string]string
	id               u64
	fs_id            u64
	path_style       PathStyle
	worktrees        []WorktreeSnapshot
	diagnostics      []DiagnosticSummary
	repository_paths []RepositoryPath
	dirty_paths      []ProjectPath
	read_only        bool
	remote           bool
	via_collab       bool
	via_ssh          bool
	wsl_host_interop bool
	local            bool = true
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	window_id        u64 = 1
	visible_panel_id u64
	zoomed_item_id   ?u64
	id               u64
	alive            bool = true
	active_diff_view bool
}

pub struct Modifiers implements IClone {
pub:
	shift    bool
	control  bool
	alt      bool
	platform bool
}

pub struct WindowSnapshot implements IClone {
pub mut:
	sticky_candidate     ?int
	scale_factor         f32  = 1
	id                   u64  = 1
	active               bool = true
	focused_id           u64
	panel_contains_focus bool
	viewport             Bounds = Bounds{ width: 1000, height: 800 }
	mouse_position       Point
	modifiers            Modifiers
	platform_windows     bool
	platform_macos       bool
	ui_font_size         f32 = 14
	line_height          f32 = 20
	visible_start        int
	visible_end          int = 30
}

pub struct ProjectPanelSettings implements IClone {
pub:
	git_status_indicator bool = true
	auto_open_on_paste   bool = true
	bold_folder_labels   bool
	title_tooltip_delay  ?i64 = i64(1500)
	focus_follows_mouse  bool
	auto_fold_dirs       bool = true
	auto_reveal_entries  bool = true
	auto_open_on_create  bool = true
	auto_open_on_drop    bool
	hide_gitignore       bool
	hide_hidden          bool
	hide_root            bool
	sort_mode            SortMode
	sort_order           SortOrder
	show_diagnostics     ShowDiagnostics = .all
	diagnostic_badges    bool            = true
	folder_indicator     FolderIndicator = .both
	file_icons           bool            = true
	git_status           bool            = true
	sticky_scroll        bool            = true
	drag_and_drop        bool            = true
	indent_size          f32             = 20
	show_indent_guides   bool            = true
	indent_guide_width   f32             = 1
	entry_spacing        string          = 'comfortable'
	horizontal_scroll    bool            = true
	dock                 DockPosition
	default_width        f32  = 240
	button               bool = true
	starts_open          bool = true
	preview_tabs         bool = true
}

pub struct ValidationState implements IClone {
pub:
	kind    ValidationKind
	message string
}

pub struct EditState implements IClone {
pub mut:
	worktree_id          u64
	entry_id             u64
	leaf_entry_id        ?u64
	is_dir               bool
	depth                int
	processing_filename  ?string
	previously_focused   ?SelectedEntry
	validation_state     ValidationState
	temporarily_unfolded ?u64
}

pub struct TemporaryUnfoldedPendingState implements IClone {
pub:
	previously_focused_leaf_entry        SelectedEntry
	temporarily_unfolded_active_entry_id u64
}

pub struct FoldedAncestors implements IClone {
pub mut:
	current_ancestor_depth int
	ancestors              []u64
}

pub struct VisibleEntriesForWorktree implements IClone {
pub mut:
	worktree_id u64
	entries     []Entry
	index       map[string]bool
}

pub struct State implements IClone {
pub mut:
	last_worktree_root_id              ?u64
	ancestors                          map[u64]FoldedAncestors
	visible_entries                    []VisibleEntriesForWorktree
	empty_dir_ids                      map[u64]bool
	max_width_item_index               ?int
	edit_state                         ?EditState
	temporarily_unfolded_pending_state ?TemporaryUnfoldedPendingState
	unfolded_dir_ids                   map[u64]bool
	expanded_dir_ids                   map[u64][]u64
}

pub struct DiagnosticCount implements IClone {
pub mut:
	error_count   int
	warning_count int
}

pub struct ClipboardEntry implements IClone {
pub:
	cut        bool
	selections []SelectedEntry
}

pub struct FoldedDirectoryDragTarget implements IClone {
pub:
	entry_id            u64
	index               int
	is_delimiter_target bool
}

pub struct DragTarget implements IClone {
pub:
	background         bool
	entry_id           u64
	highlight_entry_id u64
}

pub struct DraggedSelection implements IClone {
pub:
	active_selection  SelectedEntry
	marked_selections []SelectedEntry
}

pub struct ScrollHandle implements IClone {
pub mut:
	id              u64
	viewport        Bounds
	offset          Point
	max_offset      Point
	contents_height ?f32
	requested_index ?int
	strategy        string
	sticky_offset   int
}

pub struct MenuItem implements IClone {
pub:
	label     string
	action    string
	disabled  bool
	separator bool
}

pub struct DeployedContextMenu implements IClone {
pub:
	menu         u64
	position     Point
	anchor       ?Anchor
	subscription u64
	focus_handle u64
	items        []MenuItem
}

pub struct ContextMenuPlacement implements IClone {
pub:
	at_entry       bool
	mouse_position Point
}

pub struct UpdateVisibleEntriesTask implements IClone {
pub mut:
	task_id               u64
	focus_filename_editor bool
	autoscroll            bool
}

pub struct VisibilityTask implements IClone {
pub:
	id         u64
	state      State
	selection  ?SelectedEntry
	started_ms i64
}

pub struct Event implements IClone {
pub:
	kind              EventKind
	entry_id          u64
	focus_opened_item bool
	allow_preview     bool
	split_direction   ?SplitDirection
}

pub struct Change implements IClone {
pub:
	kind     string
	from     ProjectPath
	to       ProjectPath
	trash_id string
}

pub struct RemovalPrompt implements IClone {
pub:
	message            string
	detail             ?string
	confirmation_label string
}

pub struct DeleteEntryOutcome implements IClone {
pub:
	kind   DeleteEntryOutcomeKind
	change ?Change
}

pub struct PastePath implements IClone {
pub:
	path                 string
	disambiguation_range ?IndexRange
}

pub struct EntryIndex implements IClone {
pub:
	worktree_index int
	entry_index    int
	index          int
}

pub struct LocatedEntry implements IClone {
pub:
	worktree WorktreeSnapshot
	entry    Entry
}

pub struct DiagnosticMark implements IClone {
pub:
	kind  DiagnosticMarkKind
	glyph string
	color string
}

pub struct StickyDetails implements IClone {
pub:
	sticky_index int
}

pub struct EntryDetails implements IClone {
pub mut:
	filename              string
	chevron               ?string
	icon                  ?string
	path                  string
	depth                 int
	kind                  EntryKind
	is_ignored            bool
	is_expanded           bool
	is_selected           bool
	is_marked             bool
	is_editing            bool
	is_processing         bool
	is_cut                bool
	sticky                ?StickyDetails
	filename_text_color   string
	diagnostic_severity   ?DiagnosticSeverity
	diagnostic_mark       ?DiagnosticMark
	reserves_chevron_slot bool
	diagnostic_count      ?DiagnosticCount
	git_status            GitSummary
	is_private            bool
	worktree_id           u64
	canonical_path        ?string
}

pub struct EntryDetailsItem implements IClone {
pub:
	id      u64
	details EntryDetails
}

pub struct StickyProjectPanelCandidate implements IClone {
pub:
	index       int
	entry_depth int
}

pub struct IndentGuideLayout implements IClone {
pub:
	offset_x int
	offset_y int
	length   int
}

pub struct ItemColors implements IClone {
pub:
	normal    string
	hover     string
	drag_over string
	marked    string
	focused   string
}

pub struct DraggedProjectEntryView implements IClone {
pub:
	selection    SelectedEntry
	chevron      ?string
	icon         ?string
	filename     string
	click_offset Point
	selections   []SelectedEntry
}

// Native asynchronous results are typed and keyed by the request that owns the
// continuation. A zero/default reply is not an implicit successful operation.
pub struct NativeRequest implements IClone {
pub mut:
	id              u64
	kind            NativeRequestKind
	panel_id        u64
	project_id      u64
	workspace_id    u64
	worktree_id     u64
	entry_id        u64
	repository_id   u64
	path            string
	to_path         string
	paths           []string
	project_paths   []ProjectPath
	selections      []SelectedEntry
	changes         []Change
	message         string
	detail          ?string
	buttons         []string
	is_dir          bool
	flag            bool
	focus           bool
	preview         bool
	split_direction ?SplitDirection
	retained_ids    []u64
}

pub struct NativeReply implements IClone {
pub:
	error_code        string
	already_exists    bool
	entries           []Entry
	entry_ids         []u64
	failure           ?string
	cancelled         bool
	answer            ?int
	boolean           ?bool
	created           ?Entry
	excluded_abs_path ?string
	trash_id          ?string
	paths             ?[]string
	path              ?string
	directories       []ProjectPath
	missing           bool
	bytes             []u8
}

pub struct NativeEffect implements IClone {
pub:
	kind        NativeEffectKind
	id          u64
	other_id    u64
	entry_id    u64
	worktree_id u64
	message     string
	text        string
	flag        bool
	index       int
	number      f32
	point       Point
	paths       []string
	event       ?Event
}

pub struct Operation implements IClone {
pub mut:
	retained_ids      []u64
	move_names        map[u64]MoveNames
	folded_suffixes   map[u64]string
	folded_selections []SelectedEntry
	active_selection  SelectedEntry
	request_entries   []SelectedEntry
	refresh_paths     []ProjectPath
	id                u64
	kind              string
	stage             string
	waiting           []u64
	selections        []SelectedEntry
	target            ?SelectedEntry
	next_selection    ?SelectedEntry
	changes           []Change
	paths             []string
	new_path          ProjectPath
	old_path          ProjectPath
	filename          string
	entry_id          u64
	worktree_id       u64
	repository_id     u64
	is_dir            bool
	flag              bool
	second_flag       bool
	index             int
	failed_count      int
	selection_range   ?IndexRange
	results           []NativeReply
}

pub struct TimerTask implements IClone {
pub mut:
	bounds      Bounds
	id          u64
	due_ms      i64
	kind        string
	entry_id    u64
	worktree_id u64
	point       Point
	number      f32
}

pub struct NativeHost implements Owned {
pub mut:
	lifecycle fn (effect NativeEffect) = ignore_lifecycle
	folder_indicators fn (path string, indicator FolderIndicator, expanded bool) !EntryIcons = missing_folder_indicators
	compare_paths     fn (a &Entry, b &Entry, mode SortMode, order SortOrder) !int           = missing_compare_paths
	file_icon         fn (path string, is_dir bool, expanded bool) !string                   = missing_file_icon
	diagnostic_mark   fn (severity DiagnosticSeverity, standalone bool) !DiagnosticMark      = missing_diagnostic_mark
	git_label_color   fn (summary GitSummary, ignored bool, marked bool) !string             = missing_git_label_color
	markdown_path     fn (path string) !bool   = missing_markdown_path
	svg_path          fn (path string) !bool   = missing_svg_path
	reveal_label      fn (remote bool) !string = missing_reveal_label
}

pub struct PanelContext implements Owned {
mut:
	cleanup_mailbox ?arc.Arc[CleanupMailbox]
	panel_lifetimes map[u64]WeakPanel
	cleanup_delivered bool
pub mut:
	file_hide_gitignore      ?bool
	file_hide_hidden         ?bool
	drag_cursor              ?string
	next_id                  u64 = 1
	now_ms                   i64
	settings                 ProjectPanelSettings
	window                   WindowSnapshot
	host                     NativeHost
	projects                 map[u64]ProjectSnapshot
	workspaces               map[u64]WorkspaceSnapshot
	requests                 []NativeRequest
	live_requests            map[u64]NativeRequest
	replies                  map[u64]NativeReply
	effects                  []NativeEffect
	refs                     map[u64]int
	clipboard_text           string
	clipboard_external_paths [][]string
	can_undo                 bool
	can_redo                 bool
	active_drag              bool
	initialized              bool
}

// One owned object is the only mutable authority for a panel. Render frames,
// pending futures and native listeners retain IDs, never cloned live panels.
pub struct ProjectPanel implements Owned {
mut:
	lifetime ?arc.Arc[PanelLifetime]
	weak_lifetime ?arc.Weak[PanelLifetime]
pub mut:
	owner_released               bool
	id                           u64
	alive                        bool = true
	project                      u64
	fs                           u64
	focus_handle                 u64
	scroll_handle                ScrollHandle
	hover_scroll_task            ?u64
	rendered_entries_len         int
	folded_directory_drag_target ?FoldedDirectoryDragTarget
	drag_target_entry            ?DragTarget
	marked_entries               []SelectedEntry
	selection                    ?SelectedEntry
	context_menu                 ?DeployedContextMenu
	filename_editor              u64
	filename_text                string
	filename_selection           IndexRange
	clipboard                    ?ClipboardEntry
	dragged_entry_destination    ?string
	workspace                    u64
	diagnostics                  map[string]DiagnosticSeverity
	diagnostic_counts            map[string]DiagnosticCount
	diagnostic_summary_update    ?u64
	mouse_down                   bool
	hover_expand_task            ?u64
	previous_drag_position       ?Point
	sticky_items_count           int
	last_reported_update         i64
	update_visible_entries_task  UpdateVisibleEntriesTask
	undo_manager                 u64
	state                        State
	pending_visibility           ?VisibilityTask
	operations                   map[u64]Operation
	timers                       map[u64]TimerTask
	subscriptions                []u64
	observed_settings            ProjectPanelSettings
}

pub struct DiagnosticSeverityFilter implements IClone {
pub:
	only ?DiagnosticSeverity
	min  DiagnosticSeverity = .hint
	max  DiagnosticSeverity = .error
}

pub fn (filter DiagnosticSeverityFilter) matches(severity DiagnosticSeverity) bool {
	if only := filter.only { return severity == only }
	return int(severity) <= int(filter.min) && int(severity) >= int(filter.max)
}

pub struct Delete implements IClone {
pub:
	skip_prompt bool
}

pub struct Trash implements IClone {
pub:
	skip_prompt bool
}

pub struct SelectNextDiagnostic implements IClone {
pub:
	severity DiagnosticSeverityFilter
}

pub struct SelectPrevDiagnostic implements IClone {
pub:
	severity DiagnosticSeverityFilter
}
