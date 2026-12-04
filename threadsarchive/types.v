// SPDX-License-Identifier: GPL-3.0-or-later
// crates/agent_ui/src/threads_archive_view.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module threadsarchive

import sync.arc

pub const sibling_row_limit = 100

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource Resource) drop() { resource.release(resource.id) }

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub struct Text {
pub:
	value string
}

pub struct Timestamp implements Copy {
pub:
	seconds     i64
	nanoseconds i32
}

// Local civil day ordinal, supplied by the native timezone adapter. ISO-week
// identity is the Monday-based week containing that ordinal, including year boundaries.
pub struct LocalDate implements Copy {
pub:
	epoch_day i64
}

pub enum TimeBucket {
	today
	yesterday
	this_week
	past_week
	older
}

pub enum ThreadFilter {
	all
	archived_only
}

pub enum ItemKind {
	separator
	entry
}

pub enum EventKind {
	close
	activate
	cancel_restore
	import_threads
	new_thread
}

pub enum FocusObserver {
	filter_in
	archive_out
}

pub enum WindowDecorations {
	client
	server
}

pub enum Side {
	left
	right
}

pub struct Window implements Copy {
pub:
	id u64
}

pub struct ScrollTop implements Copy {
pub:
	item_index int
	offset_px  f32
}

pub struct ThreadMetadata implements IClone {
pub:
	// The adapter encodes the imported opaque ThreadId losslessly as a canonical string.
	thread_id     string
	agent_id      string
	session_id    OptionalText
	display_title string
	created_at    ?Timestamp
	updated_at    Timestamp
	archived      bool
pub mut:
	worktree_paths []string
	folder_paths   []string
}

pub struct ArchiveListItem implements IClone {
pub:
	kind                ItemKind
	bucket              TimeBucket
	thread              ThreadMetadata
	highlight_positions []int
}

pub struct ArchiveEvent implements IClone {
pub:
	kind      EventKind
	thread    []ThreadMetadata
	thread_id string
}

pub struct WorktreeInfo implements IClone {
pub:
	path   string
	branch OptionalText
}

pub struct WorkspaceContext {
pub:
	fs                    arc.Arc[threadsarchive.Resource]
	database_id           ?i64
	sibling_workspace_ids map[i64]bool
}

pub struct ThreadsArchiveView {
pub:
	owner                  arc.Arc[threadsarchive.Resource]
	history_subscription   Resource
	focus                  arc.Arc[threadsarchive.Resource]
	list_state             arc.Arc[threadsarchive.Resource]
	filter_editor          arc.Arc[threadsarchive.Resource]
	subscriptions          []Resource
	workspace              arc.Weak[threadsarchive.Resource]
	agent_connection_store arc.Weak[threadsarchive.Resource]
	agent_server_store     arc.Weak[threadsarchive.Resource]
pub mut:
	items                             []ArchiveListItem
	selection                         ?int
	hovered_index                     ?int
	preserve_selection_on_next_update bool
	refresh_history_task              []Resource
	restoring                         map[string]bool
	archived_thread_ids               map[string]bool
	archived_branch_names             map[string]map[string]string
	load_branch_names_task            []Resource
	thread_filter                     ThreadFilter
}

pub struct BranchNamesJob {
pub:
	view arc.Weak[threadsarchive.Resource]
	task Resource
}

pub struct DeleteThreadJob {
pub:
	thread_id       string
	session_id      OptionalText
	connection_task Resource
}

pub struct PickerRequest {
pub:
	thread                ThreadMetadata
	fs                    arc.Arc[threadsarchive.Resource]
	archive_view          arc.Weak[threadsarchive.Resource]
	current_workspace_id  ?i64
	sibling_workspace_ids map[i64]bool
}

pub struct GroupKey implements IClone {
pub:
	identity string
}

pub enum WorkspaceLocation {
	local
	remote
	other
}

pub struct RecentWorkspace implements IClone {
pub:
	workspace_id        i64
	paths               []string
	identity_paths      []string
	location            WorkspaceLocation
	remote_display_name string
	group_key           GroupKey
}

pub struct StringMatchCandidate implements IClone {
pub:
	id     int
	string string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	string       string
pub mut:
	positions []int
}

pub enum PickerEntryKind {
	header
	workspace
}

pub struct ProjectPickerEntry implements IClone {
pub:
	kind   PickerEntryKind
	header string
	hit    StringMatch
}

pub struct ProjectPickerDelegate {
pub:
	archive_view arc.Weak[threadsarchive.Resource]
pub mut:
	thread                    ThreadMetadata
	workspaces                []RecentWorkspace
	this_window_workspace_ids map[i64]bool
	recent_workspace_ids      map[i64]bool
	sibling_folder_positions  map[int][]int
	filtered_entries          []ProjectPickerEntry
	selected_index            int
	focus                     arc.Arc[threadsarchive.Resource]
}

pub struct ProjectPickerModal {
pub:
	owner        arc.Arc[threadsarchive.Resource]
	picker       arc.Arc[threadsarchive.Resource]
	subscription Resource
pub mut:
	delegate ProjectPickerDelegate
}

pub struct WorkspaceLoadJob {
pub:
	modal                 arc.Weak[threadsarchive.Resource]
	db                    arc.Arc[threadsarchive.Resource]
	fs                    arc.Arc[threadsarchive.Resource]
	current_workspace_id  ?i64
	sibling_workspace_ids map[i64]bool
	window                Window
}

pub struct LoadedWorkspaces implements IClone {
pub:
	workspaces                []RecentWorkspace
	this_window_workspace_ids map[i64]bool
	recent_workspace_ids      map[i64]bool
}

pub struct ActivationJob {
pub:
	archive_view arc.Weak[threadsarchive.Resource]
	thread       ThreadMetadata
	window       Window
}

pub struct FolderPromptOptions implements Copy {
pub:
	files       bool
	directories bool = true
	multiple    bool
}

pub struct FolderPromptResult implements IClone {
pub:
	selected bool
	paths    []string
}

pub struct FolderPromptJob {
pub:
	picker arc.Weak[threadsarchive.Resource]
	task   Resource
	window Window
}

pub struct SidebarChrome implements Copy {
pub:
	traffic_lights            bool
	left_controls             bool
	right_controls            bool
	title_bar_visible         bool
	decorations               WindowDecorations
	platform_title_bar_height f32
	tab_container_height      f32
	tab_content_height        f32
	traffic_light_padding     f32
}

pub enum Color {
	default_color
	muted
	border
	border_variant
	panel_background
	element_background
	icon_muted
}

pub enum ActionKind {
	none
	close
	activate_entry
	cancel_restore
	archive_entry
	delete_entry
	hover_entry
	clear_filter
	new_thread
	import_threads
	toggle_archived
	select_next
	select_previous
	editor_move_down
	editor_move_up
	select_first
	select_last
	confirm
	remove_selected
	archive_selected
	picker_open_folder
	picker_confirm
}

pub struct Action implements IClone {
pub:
	kind           ActionKind
	index          int
	thread_id      string
	session_id     OptionalText
	agent_id       string
	thread         []ThreadMetadata
	focus          []arc.Arc[threadsarchive.Resource]
	telemetry_open bool
}

pub enum ElementKind {
	empty
	vertical
	horizontal
	label
	icon
	icon_button
	button
	divider
	thread_item
	editor
	list
	list_item
	header
	key_binding
	window_controls
	picker
	highlighted_workspace
}

pub struct Style implements Copy {
pub:
	width_full        bool
	height_full       bool
	flex_1            bool
	flex_grow_1       bool
	min_width_zero    bool
	justify_center    bool
	items_center      bool
	justify_between   bool
	justify_end       bool
	overflow_hidden   bool
	inset             bool
	sparse            bool
	gap               f32
	pad_left          f32
	pad_right         f32
	pad_top           f32
	pad_bottom        f32
	margin_top        f32
	margin_left       f32
	margin_top_px     f32
	padding_bottom_px f32
	padding_left_px   f32
	border_bottom     int
	border_top        int
	border_color      Color
	height_px         f32
	elevation         int
	small             bool
	opacity           f32 = 1
}

pub struct HighlightedLabel implements IClone {
pub:
	text      string
	positions []int
	color     Color
}

pub struct Element {
pub:
	owner                   []arc.Weak[threadsarchive.Resource]
	kind                    ElementKind
	id                      string
	debug_selector          string
	text                    string
	icon                    string
	custom_icon             OptionalText
	color                   Color
	style                   Style
	tooltip                 string
	tooltip_action          string
	disabled                bool
	selected                bool
	hovered                 bool
	archived                bool
	running                 bool
	base_background         Color
	button_hover_background Color
	timestamp               string
	highlights              []int
	project_paths           []string
	worktrees               []WorktreeInfo
	icon_opacity            f32 = 1
	title_color             Color
	key_context             string
	key_action              string
	vertical_divider        bool
	vertical_scrollbars     bool
	title_insets            bool
	left_title_inset        bool
	right_title_inset       bool
	prefix                  OptionalText
	highlighted_label       HighlightedLabel
	highlighted_paths       []HighlightedLabel
	active                  bool
	children                []Element
	action                  Action
	hover_action            Action
	secondary_action        Action
	resources               []arc.Arc[threadsarchive.Resource]
	actions                 []ActionKind
}
