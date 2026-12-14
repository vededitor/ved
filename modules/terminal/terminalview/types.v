// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. See docs/terminal_view_upstream.json for provenance.
module terminalview

import sync.arc

pub const cursor_blink_interval_ms = 500
pub const max_embedded_lines = u64(1000)

pub enum NativeKind {
	terminal
	workspace
	project
	focus
	blink
	scroll
	editor
	subscription
	context_menu
	pane
	panel
	task
	search
	database
	callback
	view
}

pub enum TerminalModeKind {
	standalone
	embedded
}

pub enum ContentModeKind {
	scrollable
	inline_content
}

pub enum MouseInputMode {
	local_selection
	report_to_terminal
}

pub enum CursorShape {
	block
	bar
	underline
	hollow
	hidden
}

pub enum TerminalBlink {
	off
	on
	terminal_controlled
}

pub enum TerminalBell {
	off
	system
}

pub enum ScrollbarVisibility {
	auto
	always
	never
}

pub enum WorkingDirectoryKind {
	current_file
	current_project
	first_project
	always_home
	always
}

pub enum TaskStatus {
	running
	unknown
	completed
}

pub enum Direction {
	prev
	next
}

pub enum ToolbarLocation {
	primary_left
	hidden
}

pub enum ItemBufferKind {
	singleton
}

pub enum ItemEvent {
	update_tab
	update_breadcrumbs
	close_item
}

pub enum SearchEvent {
	matches_invalidated
	active_match_changed
}

pub enum TerminalEventKind {
	wakeup
	output_replaced
	bell
	blink_changed
	title_changed
	new_navigation_target
	open
	breadcrumbs_changed
	close_terminal
	selections_changed
}

pub enum NavigationKind {
	url
	path_like
}

pub enum ClipboardKind {
	text
	image
	external_paths
}

pub enum DropKind {
	other
	external_paths
	dragged_tab
	dragged_selection
	project_entry
}

pub enum SplitDirection {
	left
	right
	up
	down
}

pub enum DeltaKind {
	pixels
	lines
}

pub enum Platform {
	macos
	linux
	windows
}

pub enum ActionKind {
	send_text
	send_keystroke
	copy
	editor_copy
	paste
	editor_paste
	paste_text
	clear
	scroll_line_up
	scroll_line_down
	scroll_page_up
	scroll_page_down
	scroll_to_top
	scroll_to_bottom
	toggle_vi_mode
	show_character_palette
	select_all
	rerun_task
	rename_terminal
	confirm_rename
	cancel_rename
}

pub enum TerminalOpKind {
	input
	paste
	set_cursor_shape
	focus_in
	focus_out
	select_all
	clear
	scroll_wheel
	scroll_line_up
	scroll_line_down
	scroll_page_up
	scroll_page_down
	scroll_to_top
	scroll_to_bottom
	scroll_up_by
	scroll_down_by
	toggle_vi_mode
	copy
	try_keystroke
	mouse_mode
	select_word
	clear_matches
	update_matches
	activate_match
	select_matches
}

pub enum HostOpKind {
	init_terminal_panel
	register_serializable_item
	observe_new_workspaces
	register_deploy
	create_focus
	create_blink
	create_scroll
	observe_terminal
	subscribe_terminal
	subscribe_focus_in
	subscribe_focus_out
	observe_blink
	observe_settings
	notify
	dispatch_action
	emit_item
	emit_search
	emit_terminal
	invalidate_character_coordinates
	focus
	stop_propagation
	propagate
	show_character_palette
	play_system_bell
	blink_enable
	blink_disable
	blink_pause
	blink_visible
	scroll_handle_update
	adjust_buffer_font_size
	parse_keystroke
	create_editor
	editor_set_text
	editor_select_all
	editor_snapshot
	subscribe_editor_blur
	workspace_project
	workspace_panel
	workspace_pane
	workspace_database_id
	project_snapshot
	panel_snapshot
	pane_snapshot
	item_project_path
	project_entry_path
	project_absolute_path
	create_context_menu
	subscribe_context_menu_dismiss
	open_url
	hover_path_like
	open_path_like
	begin_clone_terminal
	begin_create_shell
	begin_create_local
	add_center_terminal
	new_terminal_pane
	apply_tab_bar_buttons
	split_pane
	move_item
	db_get_cwd
	db_get_title
	begin_save_cwd
	begin_save_title
	begin_update_workspace_id
	begin_cleanup
	compile_search
	begin_find_matches
	poll_native_task
	quote_path
	expand_shell_path
	path_is_directory
	home_directory
	path_parent
	log_error
	log_debug
}

pub enum WorkKind {
	ready
	clone_split
	deserialize
	serialize
	cleanup
	update_workspace
	split_drop
	native_search
	hover_path
	rename_blur
	deploy
}

pub enum WorkStatus {
	pending
	done
	failed
}

pub enum NodeKind {
	div
	h_flex
	v_flex
	terminal_element
	context_menu
	label
	icon
	icon_button
	divider
	editor
	tooltip
	anchored
	deferred
}

pub enum Color {
	default_color
	muted
	disabled
	warning
	success
	error
}

pub enum UiEventKind {
	action
	key_down
	right_mouse_down
	click
	context_menu_dismiss
	future_scroll
	focus_in
	focus_out
	settings_changed
}

@[flag]
pub enum Modes {
	alt_screen
	app_cursor
	app_keypad
	show_cursor
	line_wrap
	origin
	insert
	line_feed_new_line
	focus_in_out
	alternate_scroll
	bracketed_paste
	mouse_report_click
	mouse_drag
	mouse_motion
	sgr_mouse
	utf8_mouse
}

pub struct Point implements Copy {
pub:
	line   i32
	column u64
}

pub struct TerminalRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct PixelPoint implements Copy {
pub:
	x f32
	y f32
}

pub struct Corners implements Copy {
pub mut:
	top_left     f32
	top_right    f32
	bottom_left  f32
	bottom_right f32
}

pub struct TerminalBounds implements Copy {
pub:
	line_height f32
	cell_width  f32
	width       f32
	height      f32
}

pub struct IndexRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct TerminalMode implements Copy {
pub:
	kind                     TerminalModeKind
	max_lines_when_unfocused ?u64
}

pub struct ContentMode implements Copy {
pub:
	kind            ContentModeKind
	displayed_lines u64
	total_lines     u64
}

pub struct ScrollEvent implements Copy {
pub:
	kind      DeltaKind
	delta     PixelPoint
	secondary bool
	shift     bool
}

pub struct MouseEvent implements Copy {
pub:
	position PixelPoint
	shift    bool
}

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakNative implements Owned, IClone, Drop {
	resource arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

pub struct ViewRef implements Owned, IClone, Drop {
	core arc.Arc[ViewCore]
pub:
	id u64
}

pub struct WeakView implements Owned, IClone, Drop {
	core arc.Weak[ViewCore]
pub:
	id u64
}

struct ViewCore implements Owned, Drop {
mut:
	state shared ViewStorage
}

struct ViewStorage {
mut:
	values []TerminalView
}

pub struct NativePath implements Owned, IClone {
pub:
	bytes []u8
}

pub struct Paths implements Owned {
pub:
	values []NativePath
}

pub struct OptionalIndex implements Copy {
pub:
	value ?u64
}

pub struct Tasks implements Owned {
pub:
	values []AsyncTask
}

pub struct TaskResult implements Owned {
pub:
	status     WorkStatus
	error_text string
	views      []ViewRef
	matches    []TerminalRange
}

pub struct DeploymentFactory implements Owned {
pub:
	local bool
	paths []NativePath
}

pub struct Keystroke implements Owned, IClone {
pub:
	key      string
	key_char []string
	ctrl     bool
	alt      bool
	cmd      bool
	shift    bool
}

pub struct KeyDownEvent implements Owned {
pub:
	keystroke              Keystroke
	prefer_character_input bool
}

pub struct SpawnedTask implements Owned, IClone {
pub:
	id         string
	show_rerun bool
}

pub struct TerminalTaskState implements Owned, IClone {
pub:
	spawned_task SpawnedTask
	status       TaskStatus
	success      bool
}

pub struct HoveredWord implements Owned, IClone {
pub:
	text  string
	range TerminalRange
	id    u64
}

pub struct NavigationTarget implements Owned, IClone {
pub:
	kind              NavigationKind
	text              string
	working_directory []NativePath
}

pub struct HoverTarget implements Owned, IClone {
pub:
	tooltip string
	word    HoveredWord
}

pub struct TerminalSnapshot implements Owned {
pub:
	mode              Modes
	total_lines       u64
	used_lines        u64
	viewport_lines    u64
	display_offset    u64
	cursor            Point
	bounds            TerminalBounds
	vi_mode_enabled   bool
	selection         ?TerminalRange
	selection_head    ?Point
	selection_text    []string
	last_hovered_word []HoveredWord
	working_directory []NativePath
	task              []TerminalTaskState
	title             string
	full_title        string
	breadcrumb_text   string
	pid               ?u64
}

pub struct Settings implements Owned {
pub:
	cursor_shape          CursorShape
	blinking              TerminalBlink
	bell                  TerminalBell
	show_breadcrumbs      bool
	option_as_meta        bool
	scroll_multiplier     f32 = 1
	mouse_wheel_zoom      bool
	scrollbar_show        ?ScrollbarVisibility
	editor_scrollbar_show ScrollbarVisibility
	working_directory     WorkingDirectoryKind
	directory             string
}

pub struct TerminalCall implements Owned {
pub:
	kind           TerminalOpKind
	bytes          []u8
	text           string
	cursor_shape   CursorShape
	scroll         ScrollEvent
	mouse          MouseEvent
	mouse_mode     MouseInputMode
	multiplier     f32
	count          u64
	index          u64
	keystrokes     []Keystroke
	option_as_meta bool
	matches        []TerminalRange
}

pub struct TerminalReply implements Copy {
pub:
	handled         bool
	vi_mode_enabled bool
}

pub struct ClipboardEntry implements Owned {
pub:
	kind  ClipboardKind
	bytes []u8
	paths []NativePath
}

pub struct Clipboard implements Owned {
pub:
	entries []ClipboardEntry
	text    []string
}

pub struct SearchQuery implements Owned {
pub:
	text  string
	regex bool
}

pub struct SearchOptions implements Copy {
pub:
	case_sensitive  bool
	word            bool
	regex           bool
	replacement     bool
	selection       bool
	select_all      bool
	find_in_results bool
}

pub struct Rerun implements Owned {
pub:
	task_id               []string
	allow_concurrent_runs ?bool
	use_new_terminal      ?bool
	reevaluate_context    bool
}

pub struct MenuAction implements Owned {
pub:
	label     string
	action    string
	payload   string
	separator bool
}

pub struct MenuSpec implements Owned {
pub:
	focus   NativeHandle
	actions []MenuAction
}

pub struct ContextMenuState implements Owned {
pub:
	menu         NativeHandle
	focus        NativeHandle
	position     PixelPoint
	subscription NativeHandle
}

pub struct EditorSnapshot implements Owned {
pub:
	text  string
	focus u64
}

pub struct Worktree implements Owned {
pub:
	path              NativePath
	root_exists       bool
	root_is_directory bool
}

pub struct ProjectSnapshot implements Owned {
pub:
	is_remote                bool
	is_local                 bool
	active_entry_directory   []NativePath
	active_project_directory []NativePath
	worktrees                []Worktree
}

pub struct ItemSnapshot implements Owned {
pub:
	handle       NativeHandle
	is_terminal  bool
	project_path []string
}

pub struct PaneSnapshot implements Owned {
pub:
	handle               NativeHandle
	items                []ItemSnapshot
	drag_split_direction ?SplitDirection
	is_zoomed            bool
	active_item_index    u64
}

pub struct PanelSnapshot implements Owned {
pub:
	assistant_enabled bool
	panes             []u64
	active_pane       NativeHandle
}

pub struct DropPayload implements Owned {
pub:
	kind        DropKind
	paths       []NativePath
	source_pane []NativeHandle
	tab_index   u64
	entry_ids   []u64
}

pub struct TerminalEvent implements Owned {
pub:
	kind     TerminalEventKind
	blinking bool
	targets  []NavigationTarget
}

pub struct BlockProperties implements Owned {
pub:
	height   u8
	render   fn (&BlockContext, mut Host) !Element = missing_block_render
	captures []NativeHandle
}

pub struct BlockContext implements Owned {
pub:
	dimensions TerminalBounds
	captures   []NativeHandle
}

pub struct BlockRef implements Owned, IClone, Drop {
	core arc.Arc[BlockProperties]
}

pub struct ScrollHandle implements Owned, IClone {
pub:
	native NativeHandle
	cell   arc.Arc[ScrollCell]
}

struct ScrollCell {
mut:
	state shared ScrollData
}

struct ScrollData {
mut:
	future_display_offset ?u64
}

pub struct TerminalView implements Owned {
pub mut:
	terminal                   NativeHandle
	workspace                  WeakNative
	project                    WeakNative
	focus_handle               NativeHandle
	has_bell                   bool
	context_menu               []ContextMenuState
	cursor_shape               CursorShape
	blink_manager              NativeHandle
	mode                       TerminalMode
	background_corner_radii    ?Corners
	content_top_padding        f32
	read_only                  bool
	show_workspace_actions     ?bool
	blinking_terminal_enabled  bool
	needs_serialize            bool
	custom_title               []string
	hover                      []HoverTarget
	hover_tooltip_update       []AsyncTask
	workspace_id               ?u64
	show_breadcrumbs           bool
	block_below_cursor         []BlockRef
	scroll_top                 f32
	scroll_handle              []ScrollHandle
	ime_state                  []string
	self_handle                []WeakView
	rename_editor              []NativeHandle
	rename_editor_subscription []NativeHandle
	subscriptions              []NativeHandle
	terminal_subscriptions     []NativeHandle
	previous_cwd               []NativePath
}

pub struct AsyncTask implements Owned, IClone, Drop {
	core arc.Arc[TaskCore]
}

struct TaskCore implements Owned, Drop {
mut:
	state shared TaskStorage
}

struct TaskStorage {
mut:
	values []Work
}

pub struct Work implements Owned {
pub mut:
	kind             WorkKind
	status           WorkStatus
	phase            int
	error_text       string
	receiver         []NativeHandle
	view             []WeakView
	workspace        []WeakNative
	project          []NativeHandle
	panel            []WeakNative
	source_pane      []NativeHandle
	this_pane        []NativeHandle
	new_pane         []NativeHandle
	editor           []NativeHandle
	paths            []NativePath
	title            []string
	workspace_id     ?u64
	old_workspace_id ?u64
	item_id          u64
	split_direction  SplitDirection
	zoomed           bool
	result_views     []ViewRef
	result_matches   []TerminalRange
}

pub struct HostCall implements Owned {
pub:
	kind            HostOpKind
	handles         []NativeHandle
	weak_handles    []WeakNative
	view            []WeakView
	texts           []string
	paths           []NativePath
	ids             []u64
	flag            bool
	count           u64
	item_event      ItemEvent
	search_event    SearchEvent
	terminal_event  TerminalEventKind
	scroll          ScrollEvent
	split_direction SplitDirection
	menu            []MenuSpec
	rerun           []Rerun
	navigation      []NavigationTarget
	words           []HoveredWord
	query           []SearchQuery
	factory         []DeploymentFactory
	blink_predicate fn (&Host) bool = blink_allowed
}

pub struct HostReply implements Owned {
pub:
	pending     bool
	handles     []NativeHandle
	texts       []string
	paths       []NativePath
	flag        bool
	count       u64
	optional_id ?u64
	keystrokes  []Keystroke
	editors     []EditorSnapshot
	projects    []ProjectSnapshot
	panes       []PaneSnapshot
	panels      []PanelSnapshot
	matches     []TerminalRange
}

pub struct Host implements Owned {
pub:
	call           fn (HostCall) !HostReply                        = missing_host_call
	read_terminal  fn (&NativeHandle) !TerminalSnapshot            = missing_terminal_snapshot
	terminal_call  fn (&NativeHandle, TerminalCall) !TerminalReply = missing_terminal_call
	clipboard      fn () !Clipboard = missing_clipboard
	contains_focus fn (u64, u64) bool @[required]
pub mut:
	settings               Settings
	platform               Platform
	focused                u64
	ui_available           bool = true
	next_view_id           u64  = 1
	detached               []AsyncTask
	detached_subscriptions []NativeHandle
}

pub struct KeyContext implements Owned {
pub mut:
	defaults Platform
	tags     []string
	values   map[string]string
}

pub struct TabParams implements Copy {
pub:
	selected   bool
	text_color Color
}

pub struct Breadcrumbs implements Owned {
pub:
	texts []string
}

pub struct Style implements Owned {
pub mut:
	full_size                    bool
	relative                     bool
	absolute                     bool
	top_zero                     bool
	left_zero                    bool
	full_width                   bool
	grow                         bool
	background                   string
	corner_radii                 Corners
	top_padding                  f32
	gap                          f32
	color                        Color
	alpha                        f32 = 1
	single_line                  bool
	small_label                  bool
	icon_small                   bool
	button_compact               bool
	button_square                bool
	group                        string
	visible_on_hover             string
	hide_and_zero_width_on_hover bool
	scrollable                   bool
	vertical_scrollbar           bool
	stable_track                 bool
	scrollbar_visibility         ScrollbarVisibility
	position                     PixelPoint
	anchor_top_left              bool
	priority                     int
}

pub struct UiBinding implements Owned, IClone {
pub:
	event   UiEventKind
	action  ActionKind
	views   []WeakView
	task_id []string
}

pub struct Element implements Owned, IClone {
pub mut:
	kind           NodeKind
	id             string
	text           string
	icon           string
	style          Style
	children       []Element
	bindings       []UiBinding
	focus          []NativeHandle
	terminal       []NativeHandle
	views          []ViewRef
	weak_workspace []WeakNative
	editors        []NativeHandle
	menus          []NativeHandle
	blocks         []BlockRef
	scroll_handle  []ScrollHandle
	content_mode   ContentMode
	terminal_mode  TerminalMode
	focused        bool
	show_cursor    bool
	key_context    KeyContext
	tooltip_title  string
	tooltip_action ActionKind
}

pub struct Elements implements Owned {
pub:
	values []Element
}

pub struct UiEvent implements Owned {
pub:
	kind   UiEventKind
	action ActionKind
	text   string
	keys   []KeyDownEvent
	mouse  MouseEvent
	offset ?u64
}
