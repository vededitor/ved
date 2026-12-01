// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/editor/src/git.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. See docs/editor_git_provenance.md.
module editorgit

import sync.arc

pub enum Bias {
	left
	right
}

pub enum AnchorKind {
	min
	excerpt
	max
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct PixelPoint implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	origin PixelPoint
	width  f32
	height f32
}

// The complete timestamp, offset, bias and buffer identity of text::Anchor.
pub struct TextAnchor implements Copy {
pub:
	replica_id u16
	timestamp  u32
	offset     u32
	bias       Bias
	buffer_id  u64
}

// PathKeyIndex and optional diff-base anchor are part of excerpt identity.
pub struct Anchor implements Copy {
pub:
	kind          AnchorKind
	text          TextAnchor
	path_index    u32
	has_diff_base bool
	diff_base     TextAnchor
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct TextRange implements Copy {
pub:
	start TextAnchor
	end   TextAnchor
}

pub enum HunkKind {
	added
	modified
	deleted
}

pub enum SecondaryStatus {
	has_secondary
	overlaps
	no_secondary
	addition_pending
	removal_pending
}

pub struct HunkStatus implements Copy {
pub:
	kind      HunkKind
	secondary SecondaryStatus
}

pub struct DiffHunk implements IClone {
pub:
	rows            RowRange
	buffer_id       u64
	buffer_range    TextRange
	base_range      OffsetRange
	status          HunkStatus
	word_diffs      []OffsetRange
	excerpt_context TextRange
	multi_range     AnchorRange
}

pub struct Hunks implements Owned {
pub mut:
	values []DiffHunk
}

pub struct AnchorRanges implements Owned {
pub mut:
	values []AnchorRange
}

pub struct PointRanges implements Owned {
pub mut:
	values []PointRange
}

pub struct TextRanges implements Owned {
pub mut:
	values []TextRange
}

pub struct BufferSpan implements IClone {
pub:
	buffer    Native
	remote_id u64
	offsets   OffsetRange
	points    PointRange
}

pub struct BufferInfo implements IClone {
pub:
	owner         Native
	id            u64
	has_file      bool
	file_exists   bool
	file_historic bool
	project_file  bool
	dirty         bool
}

pub struct Native implements IClone, Drop {
pub:
	id    u64
	valid bool
	core  []arc.Arc[NativeCore]
}

struct NativeCore implements Drop {
	id      u64
	release fn (u64) = missing_release
	state   shared NativeParents
}

struct NativeParents {
mut:
	keepers []Native
}

pub struct WeakNative implements IClone, Drop {
pub:
	id    u64
	valid bool
	core  []arc.Weak[NativeCore]
}

pub struct Natives implements Owned {
pub mut:
	values []Native
}

pub struct EditorHandle implements IClone, Drop {
	core []arc.Arc[EditorCore]
}

pub struct WeakEditor implements IClone, Drop {
	core []arc.Weak[EditorCore]
}

pub struct Editors implements Owned {
pub mut:
	values []EditorHandle
}

struct EditorCore implements Drop {
	state shared EditorStorage
}

struct EditorStorage {
mut:
	values []Editor
}

pub struct Settings implements Copy {
pub:
	show_stage_restore_buttons bool = true
	inline_blame_location      bool = true
	has_inline_delay           bool
	inline_delay_ms            u64
	hover_delay_ms             u64
}

pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Theme implements Copy {
pub:
	text               Color
	icon_accent        Color
	editor_background  Color
	surface_background Color
	border             Color
	border_variant     Color
	ghost_hover        Color
}

pub struct Selection implements Copy {
pub:
	anchors  AnchorRange
	points   PointRange
	offsets  OffsetRange
	reversed bool
}

pub struct Snapshot implements IClone {
pub:
	owner                Native
	buffer               Native
	display              Native
	selections           []Selection
	newest_selection     Selection
	has_newest_selection bool
	disjoint             []AnchorRange
	max_point            Point
	newest_head          Anchor
	newest_cursor        Point
	all_expanded         bool
	has_expanded         bool
	singleton            bool
	focused              bool
	minimap              bool
	folded_buffer_ids    []u64
	settings             Settings
	theme                Theme
	buffers              []BufferInfo
}

pub struct Operations implements Copy {
pub:
	present bool
	stage   bool
	unstage bool
	restore bool
}

pub struct ResolvedDiffHunk implements IClone {
pub:
	buffer_range TextRange
	base_range   OffsetRange
	status       HunkStatus
}

pub struct ResolvedDiffHunks implements IClone {
pub:
	diff   Native
	buffer []Native
	hunks  []ResolvedDiffHunk
}

pub struct ResolvedGroups implements Owned {
pub mut:
	values []ResolvedDiffHunks
}

pub struct RestoreEdit implements IClone {
pub:
	range TextRange
	text  string
}

pub struct RestoreGroup implements IClone {
pub:
	buffer Native
	edits  []RestoreEdit
}

pub struct MergeGroup implements IClone {
pub:
	buffer Native
pub mut:
	ranges []OffsetRange
}

pub enum DisplayHunkKind {
	folded
	unfolded
}

pub struct DisplayDiffHunk implements IClone {
pub:
	kind         DisplayHunkKind
	display_row  u32
	created_file bool
	base_range   OffsetRange
	display_rows RowRange
	multi_range  AnchorRange
	status       HunkStatus
	word_diffs   []OffsetRange
}

pub struct DisplayHunks implements Owned {
pub mut:
	values []DisplayDiffHunk
}

pub struct PhantomDiffReviewIndicator implements Copy {
pub:
	start_anchor Anchor
	end_anchor   Anchor
	active       bool
}

pub struct DiffReviewDragState implements Copy {
pub:
	start_anchor   Anchor
	current_anchor Anchor
}

pub struct DiffHunkKey implements IClone {
pub:
	file_path         string
	hunk_start_anchor Anchor
}

pub struct StoredReviewComment implements IClone {
pub mut:
	id         u64
	comment    string
	range      AnchorRange
	is_editing bool
}

pub struct CommentGroup implements IClone {
pub:
	key DiffHunkKey
pub mut:
	comments []StoredReviewComment
}

pub struct Comments implements Owned {
pub mut:
	values []StoredReviewComment
}

pub struct Texts implements Owned {
pub mut:
	values []string
}

pub struct DebugField implements IClone {
pub:
	name  string
	value string
}

pub struct DebugFields implements Owned {
pub mut:
	values []DebugField
}

pub struct Keys implements Owned {
pub mut:
	values []DiffHunkKey
}

pub struct InlineEdit implements IClone {
pub:
	id           u64
	editor       Native
	subscription Native
}

pub struct DiffReviewOverlay implements IClone {
pub:
	range         AnchorRange
	block_id      u64
	prompt_editor Native
	key           DiffHunkKey
	avatar_uri    []string
	subscription  Native
pub mut:
	comments_expanded bool = true
	inline_edits      []InlineEdit
}

// BlameEntry and ParsedCommitMessage are complete sibling-owned values. Their
// native owners preserve fields unused here, including URLs, authors and paths.
pub struct BlameEntry implements IClone {
pub:
	owner Native
}

pub struct ParsedCommitMessage implements IClone {
pub:
	owner   Native
	message string
}

pub struct InlineBlamePopoverState implements IClone {
pub:
	scroll_handle  Native
	commit_details []ParsedCommitMessage
	markdown       Native
}

pub struct InlineBlamePopover implements IClone {
pub:
	position       PixelPoint
	state          InlineBlamePopoverState
	keyboard_grace bool
pub mut:
	hide_task []Native
	bounds    ?Bounds
}

pub enum RendererKind {
	default_renderer
	hidden
	hidden_unstaged
	custom
}

pub struct Renderer implements IClone {
pub:
	kind  RendererKind
	owner []Native
}

// The source's single required trait method remains a real interface contract.
pub interface DiffHunkRenderer {
	render_hunk_controls(request RenderHunkRequest, host &Host) Node
}

pub struct DefaultDiffHunkRenderer {}

pub struct HiddenDiffHunkRenderer {}

pub struct HiddenUnstagedDiffHunkRenderer {}

pub struct RenderHunkRequest implements IClone {
pub:
	display_row  u32
	status       HunkStatus
	range        AnchorRange
	created_file bool
	line_height  f32
	editor       EditorHandle
}

pub enum QueryKind {
	snapshot
	anchor_point
	anchor_display_point
	display_to_point
	point_to_display
	anchor_before
	anchor_after
	anchor_valid
	anchor_compare
	line_len
	excerpt_containing
	excerpt_anchor
	hunks_range
	diff_for
	diff_main_buffer
	diff_hunks_base_range
	buffer_for_id
	operations
	base_text_slice
	has_expanded
	buffer_ids_for_range
	range_for_buffer
	range_to_buffers
	buffer_offsets
	diff_for_buffer
	base_point
	diff_hunk_before
	editor_addons
	git_status_override
	project_git_status
	text
	contains_focused
	is_focused
	avatar_uri
	blame_generated
	blame_static
	blame_for_row
	underlying_point
	blame_repository
	highlighted_sha
	revision_target
	previous_revision_target
	blame_details
	pixel_for_position
	debug_value
	hash_order
	global_blame_renderer
	theme
	renderer_as_staged
}

pub struct Query implements IClone {
pub:
	kind         QueryKind
	target       u64
	auxiliary    u64
	natives      []Native
	anchor       Anchor
	other_anchor Anchor
	anchor_range AnchorRange
	text_anchor  TextAnchor
	text_range   TextRange
	point        Point
	other_point  Point
	points       PointRange
	rows         RowRange
	offsets      OffsetRange
	ids          []u64
	text         string
	debug_text   string
	debug_ranges []OffsetRange
	bias         Bias
	flag         bool
}

pub struct Reply implements IClone {
pub:
	present        bool
	flag           bool
	number         u64
	signed         int
	text           string
	secondary_text string
	point          Point
	pixel          PixelPoint
	anchor         Anchor
	anchor_range   AnchorRange
	text_range     TextRange
	offsets        OffsetRange
	operations     Operations
	theme          Theme
	natives        []Native
	snapshots      []Snapshot
	hunks          []DiffHunk
	buffers        []BufferInfo
	spans          []BufferSpan
	ids            []u64
	blames         []BlameEntry
	details        []ParsedCommitMessage
	nodes          []Node
}

pub enum CommandKind {
	notify
	review_comments_changed
	expand
	collapse
	set_all_expanded
	set_all_collapsed
	unfold
	select_point
	reselect_offsets
	focus
	set_text
	clear_editor
	select_all
	remove_blocks
	resize_block
	replace_block
	stage
	unstage
	buffer_edit
	merge_into_base
	log_error
	clipboard
	open_url
	toast
	set_blame_renderer
	open_blame_commit
	open_blame_revision
	add_diff
	transaction_begin
	transaction_end
	dispatch_action
	detach_task
	toggle_single_hunk
}

pub struct Command implements IClone {
pub:
	kind                CommandKind
	target              u64
	auxiliary           u64
	natives             []Native
	ranges              []AnchorRange
	text_ranges         []TextRange
	point_ranges        []PointRange
	offset_ranges       []OffsetRange
	selections_snapshot []Native
	weak_natives        []WeakNative
	edits               []RestoreEdit
	ids                 []u64
	point               Point
	anchor              Anchor
	text                string
	secondary_text      string
	number              u64
	flag                bool
	other_flag          bool
	action              Action
	callbacks           []Callback
}

pub enum CreateKind {
	prompt_editor
	inline_editor
	markdown
	scroll_handle
	blame
	insert_block
	timer
	save_buffers
	save_editor
	get_permalink
	open_display_diff
	custom_render
}

pub struct CreateRequest implements IClone {
pub:
	kind          CreateKind
	natives       []Native
	target        u64
	text          string
	number        u64
	anchor        Anchor
	rows          RowRange
	flag          bool
	other_flag    bool
	third_flag    bool
	sticky        bool
	below         bool
	priority      u32
	height        ?u32
	callbacks     []Callback
	nodes         []Node
	hunk_requests []RenderHunkRequest
}

pub enum EventKind {
	submit_review
	confirm_edit
	blame_notify
	blame_ready
	render_overlay
	stage
	unstage
	restore
	next_hunk
	previous_hunk
	start_drag
	dispatch_action
}

pub enum ActionKind {
	cancel
	submit_review
	toggle_comments
	confirm_edit
	cancel_edit
}

pub struct Action implements Copy {
pub:
	kind ActionKind
	id   u64
}

pub struct Callback implements IClone, Drop {
pub:
	kind          EventKind
	weak_editor   []WeakEditor
	strong_editor []EditorHandle
	natives       []Native
	key           []DiffHunkKey
	range         AnchorRange
	row           u32
	id            u64
	action        Action
	host          Host
}

pub enum TaskKind {
	ready
	hide_popover
	show_popover
	inline_delay
	toggle_stage
	stage
	permalink_copy
	permalink_open
	uncommitted_diff
	save_only
}

pub enum PollKind {
	pending
	ready
	failed
}

pub struct PollReply implements IClone {
pub:
	kind    PollKind
	message string
	text    string
	natives []Native
}

pub struct Task implements IClone, Drop {
pub:
	kind           TaskKind
	weak_editor    []WeakEditor
	strong_editor  []EditorHandle
	ranges         []AnchorRange
	captures       []Native
	blames         []BlameEntry
	host           Host
	stage          bool
	ignore_timeout bool
	position       PixelPoint
	delay_ms       u64
	buffer_id      u64
pub mut:
	phase     u32
	receivers []Native
	results   []Native
	joined    []PollReply
	message   string
}

pub enum NodeKind {
	empty
	h_flex
	v_flex
	div
	label
	raw_text
	icon
	avatar
	native
	button
	icon_button
}

pub enum AttributeKind {
	id
	text
	tooltip
	tooltip_action
	icon
	color
	background
	border_color
	hover_background
	hover_border
	width
	height
	width_full
	flex_1
	shrink_0
	relative_height
	justify_center
	items_center
	cursor_pointer
	rounded_sm
	rounded_md
	rounded_full
	rounded_bottom_lg
	overflow_hidden
	border
	border_bottom
	border_x
	padding_x
	padding_y
	padding_bottom
	margin_right
	gap
	text_small
	label_small
	icon_small
	icon_xsmall
	square
	alpha
	disabled
	mouse_except_scroll
	shadow_md
	avatar_size
}

pub struct Attribute implements IClone {
pub:
	kind   AttributeKind
	text   string
	number f32
	flag   bool
	color  Color
	id     u64
	action string
}

pub struct Node implements IClone {
pub:
	kind NodeKind
pub mut:
	attributes []Attribute
	children   []Node
	natives    []Native
	callbacks  []Callback
}

// Synchronous leaves borrow requests. Callback, task and render registrations
// consume their owning payloads; the native host must drop them on cancellation.
pub struct Host implements IClone {
pub:
	owner     Native
	query     fn (u64, &Query) !Reply         = missing_query
	command   fn (u64, &Command) !            = missing_command
	create    fn (u64, &CreateRequest) !Reply = missing_create
	subscribe fn (u64, Callback) !Native      = missing_subscribe
	spawn     fn (u64, Task) !Native          = missing_spawn
	poll      fn (u64, &Native) !PollReply    = missing_poll
	render    fn (u64, Node) !Native          = missing_render
}

pub struct EditorInit implements Owned {
pub:
	host               Host
	entity             Native
	buffer             Native
	focus              Native
	project            []Native
	workspace          []Native
	read_only          bool
	show_review_button bool
}

pub struct Editor implements Owned {
pub:
	host      Host
	entity    Native
	buffer    Native
	focus     Native
	project   []Native
	workspace []Native
pub mut:
	identity                  []WeakEditor
	renderer                  []Renderer
	diff_action_target        []WeakEditor
	load_diff_task            []Native
	read_only                 bool
	show_review_button        bool
	review_drag               []DiffReviewDragState
	overlays                  []DiffReviewOverlay
	comments                  []CommentGroup
	next_comment_id           u64
	blame                     []Native
	blame_subscription        []Native
	pending_blame_observation []Native
	show_gutter_blame         bool
	inline_blame_enabled      bool
	show_inline_blame         bool
	inline_delay_task         []Native
	show_popover_task         []Native
	popover                   []InlineBlamePopover
	last_bounds               ?Bounds
}
