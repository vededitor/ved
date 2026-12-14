// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// Production translation of git_ui/src/git_graph.rs. Owned snapshots replace
// Arc/Rc data captures. StrongLease is an explicit native retain obligation;
// a numeric object identity by itself never keeps a native entity alive.
pub const commit_circle_radius = f32(4.5)
pub const commit_circle_stroke_width = f32(1.5)
pub const commit_circle_halo_width = f32(2)
pub const lane_width = f32(18)
pub const left_padding = f32(12)
pub const line_width = f32(2)
pub const resize_handle_width = f32(8)
pub const copied_state_duration_ms = i64(2000)
pub const commit_tag_list_width_in_rems = f32(10)
pub const tree_indent = f32(20)
pub const table_column_count = 4
pub const refs_column_index = 0
pub const graph_column_index = 1
pub const graph_layout_table_offset = 2
pub const row_vertical_padding = f32(4)
pub const unfinished_segment = int(2147483647)

pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Bounds {
pub mut:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}

pub enum DateStyle {
	relative
	absolute
}

pub struct GitGraphSettings {
pub:
	date_style DateStyle
}

pub struct GitGraphSettingsContent {
pub:
	git_graph ?GitGraphSettingsEntry
}

pub struct GitGraphSettingsEntry {
pub:
	date_style ?DateStyle
}

pub enum CurveKind {
	merge
	checkout
}

pub enum SegmentKind {
	straight
	curve
}

pub struct CommitLineSegment implements IClone {
pub mut:
	kind       SegmentKind
	to_row     int
	to_column  int
	on_row     int
	curve_kind CurveKind
}

pub struct LaneState implements IClone {
pub mut:
	active             bool
	child              string
	parent             string
	color              ?u8
	starting_row       int
	starting_col       int
	destination_column ?int
	segments           []CommitLineSegment
}

pub struct CommitLine implements IClone {
pub mut:
	child_column   int
	interval_start int
	interval_end   int
	color_idx      int
	segments       []CommitLineSegment
}

pub struct CommitEntry implements IClone {
pub mut:
	data      gitstore.InitialGraphCommitData
	lane      int
	color_idx int
}

pub enum CommitCountState {
	not_loaded
	loading
	fully_loaded
}

pub struct AllCommitCount {
pub mut:
	state CommitCountState
	count int
}

pub struct GraphData implements IClone {
pub mut:
	lane_states                   []LaneState
	lane_colors                   map[int]u8
	parent_to_lanes               map[string][]int
	next_color                    u8
	accent_colors_count           int
	commits                       []CommitEntry
	max_commit_count              AllCommitCount
	max_lanes                     int
	lines                         []CommitLine
	active_commit_lines           map[string]int
	active_commit_lines_by_parent map[string][]int
}

pub enum ChangedFilesViewMode {
	flat
	tree
}

pub enum FileChangeStatus {
	added
	deleted
	modified
}

pub struct ChangedFileEntry implements IClone {
pub mut:
	status              FileChangeStatus
	index_status        FileChangeStatus
	worktree_unmodified bool = true
	file_name           string
	dir_path            string
	repo_path           string
}

pub struct ChangedFileDirectoryEntry implements IClone {
pub mut:
	path     string
	name     string
	depth    int
	expanded bool
}

pub struct ChangedFileTreeEntry implements IClone {
pub mut:
	is_directory bool
	directory    ChangedFileDirectoryEntry
	entry        ChangedFileEntry
	depth        int
}

// A stable arena represents the recursive BTreeMap without borrowed references
// into growable V arrays; children are flattened in lexical order.
pub struct ChangedFileTreeNode implements IClone {
pub mut:
	name     string
	path     ?string
	children map[string]int
	files    []ChangedFileEntry
}

pub struct CopiedState {
pub mut:
	copied_at ?i64
}

pub struct CommitTagPicker implements IClone {
pub mut:
	id       u64
	picker   u64
	focus_id u64
	delegate CommitTagPickerDelegate
}

pub struct CommitTagPickerDelegate implements IClone {
pub mut:
	picker         WeakEntity
	tag_names      []string
	selected_index int
}

pub enum QueryKind {
	pending
	confirmed
	empty
}

pub struct QueryState implements IClone {
pub mut:
	kind    QueryKind = .empty
	query   string
	task_id u64
	ready   bool
}

pub struct SearchState implements IClone {
pub mut:
	case_sensitive bool
	editor         u64
	focus_id       u64
	text           string
	error_style    bool
	state          QueryState
	matches        []string
	selected_index ?int
}

pub struct SplitState {
pub mut:
	visible_left_ratio f32 = 1
}

pub enum ScrollStrategy {
	nearest
	center
	top
}

pub struct TableInteractionState {
pub mut:
	id               u64
	focus_id         u64
	scroll_offset    Point
	last_item_height ?f32
	viewport         Bounds
}

pub struct DetailPanelCommitMessage implements IClone {
pub mut:
	leases        []StrongLease
	sha           string
	message       string
	markdown      u64
	scroll_handle u64
}

pub struct GitGraphContextMenu implements IClone {
pub mut:
	menu               UiElement
	id                 u64
	focus_id           u64
	position           Point
	target_entry_index ?int
	subscription       u64
	leases             []StrongLease
}

pub struct RefMenuEntry implements IClone {
pub mut:
	ref_name  ?string
	git_tasks []ResolvedGitTask
}

pub struct ResolvedGitTask implements IClone {
pub:
	source_kind string
	label       string
	id          string
	payload     string
}

pub struct GitGraph implements IClone {
pub mut:
	id                      u64
	focus_id                u64
	search_state            SearchState
	graph_data              GraphData
	git_store               StrongLease
	workspace               WeakEntity
	context_menu            ?GitGraphContextMenu
	table_interaction_state TableInteractionState
	column_widths           []f32
	column_widths_id        u64
	// Visibility belongs to the view; true means a hidden display column.
	column_visibility                 []bool
	selected_entry_idx                ?int
	selected_commit_sha               ?string
	hovered_entry_idx                 ?int
	graph_canvas_bounds               ?Bounds
	ref_labels_bounds                 ?Bounds
	log_source                        gitstore.LogSource
	log_order                         gitstore.LogOrder = .date_order
	selected_commit_diff              ?gitstore.CommitDiff
	selected_commit_diff_stats        ?DiffStats
	commit_diff_task                  ?PendingOperation
	selected_commit_message           ?DetailPanelCommitMessage
	selected_commit_message_task      ?PendingOperation
	commit_details_split_state        SplitState
	repo_id                           u64
	changed_files_scroll_handle       u64
	changed_files_view_mode           ChangedFilesViewMode = .tree
	commit_details_metadata_collapsed bool
	commit_details_message_collapsed  bool
	changed_files_expanded_dirs       map[string]bool
	pending_select_sha                ?string
	nav_history                       ?u64
	was_date_style                    DateStyle
	was_date_format                   string
	was_row_height                    f32
	copied_states                     map[string]CopiedState
	strong_dependencies               []StrongLease
}

pub struct DiffStats {
pub mut:
	added   int
	removed int
}

pub enum ItemEvent {
	edit
	update_tab
	close
	activate
}

pub enum RepositoryEventKind {
	graph_fully_loaded
	graph_loading_error
	graph_count_updated
	tags_changed
	head_changed
	branch_list_changed
	stash_entries_changed
	other
}

pub struct RepositoryEvent implements IClone {
pub:
	kind   RepositoryEventKind
	source gitstore.LogSource
	order  gitstore.LogOrder
	count  int
}

pub struct ActionDefinition implements IClone {
pub:
	name        string
	description string
}

pub struct OpenAtCommit implements IClone {
pub:
	sha string
}

pub struct ClickEvent {
pub:
	position    Point
	right       bool
	click_count int = 1
}

pub struct ScrollEvent {
pub:
	delta    Point
	in_lines bool
}

pub struct UiBinding implements IClone {
pub mut:
	repo_id      u64
	source       gitstore.LogSource
	git_store_id u64
	event        string
	action       string
	index        int
	text         string
	strings      []string
	path         string
	flag         bool
	weak         WeakEntity
	focus_id     u64
	task         ResolvedGitTask
}

pub struct UiElement implements IClone {
pub mut:
	table_snapshot      ?TableSnapshot
	strong_dependencies []StrongLease
	kind                string
	id                  string
	text                string
	icon                string
	tooltip             string
	tooltip_meta        string
	styles              map[string]string
	children            []UiElement
	bindings            []UiBinding
	selected            bool
	disabled            bool
	index               int
	depth               int
	color               Color
	background          Color
	border              Color
	bounds              Bounds
	entity_id           u64
	ranges              []TextRange
	paint               []PaintCommand
	list_snapshot       ?ChangedFilesListSnapshot
	canvas_snapshot     ?CanvasSnapshot
}

pub struct UiEvent {
pub:
	click    ClickEvent
	position Point
	hovered  bool
	scroll   ScrollEvent
	bounds   Bounds
	text     string
}

pub struct TextRange {
pub:
	start int
	end   int
}

pub enum PaintKind {
	quad
	path
}

pub enum PathOperationKind {
	move_to
	line_to
	curve_to
	arc_to
	close
}

pub struct PathOperation {
pub:
	kind      PathOperationKind
	point     Point
	control   Point
	radii     Point
	rotation  f32
	large_arc bool
	sweep     bool
}

pub struct PaintCommand implements IClone {
pub mut:
	kind         PaintKind
	bounds       Bounds
	color        Color
	stroke_width f32
	filled       bool
	operations   []PathOperation
}

pub struct ChangedFilesListSnapshot implements IClone {
pub mut:
	is_tree    bool
	flat       []ChangedFileEntry
	tree       []ChangedFileTreeEntry
	commit_sha string
	repository WeakEntity
	workspace  WeakEntity
	graph      WeakEntity
}

pub struct CanvasSnapshot implements IClone {
pub mut:
	rows                      []CommitEntry
	commit_lines              []CommitLine
	first_visible_row         int
	vertical_scroll_offset    f32
	row_height                f32
	hovered_entry_idx         ?int
	selected_entry_idx        ?int
	context_menu_target_index ?int
	is_focused                bool
	paint_ref_connectors      bool
	graph                     WeakEntity
}
