// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Source: crates/workspace/src/pane.rs.
module workspacepane

import modules.workspace.workspace

// Reuse the already translated project's path DTO. Runtime-specific leases and
// richer item observations are deliberately separate from workspace's snapshot.
pub type ProjectPath = workspace.ProjectPath

pub fn (path &ProjectPath) clone() ProjectPath {
	return ProjectPath{ worktree_id: path.worktree_id, path: path.path.clone() }
}

pub const max_navigation_history_len = 1024

// Implemented by the native GPUI/entity bridge. A lease owns a real native
// reference, not merely its numeric identity. clone returns another owning
// reference. The bridge must release the native reference when its lease dies.
pub interface NativeLease {
	native_id() u64
	clone() NativeLease
	downgrade() NativeWeakLease
}

pub interface NativeWeakLease {
	clone() NativeWeakLease
	upgrade() ?NativeLease
}

pub struct StrongHandle {
pub:
	id    u64
	lease ?NativeLease
	weak  ?NativeWeakLease
}

pub fn (handle &StrongHandle) clone() StrongHandle {
	if lease := handle.lease {
		return StrongHandle{ id: handle.id, lease: lease.clone() }
	}
	if weak := handle.weak {
		if lease := weak.upgrade() { return StrongHandle{ id: handle.id, lease: lease } }
	}
	return StrongHandle{ id: handle.id }
}

pub fn (handle &StrongHandle) downgrade() StrongHandle {
	if lease := handle.lease { return StrongHandle{ id: handle.id, weak: lease.downgrade() } }
	if weak := handle.weak { return StrongHandle{ id: handle.id, weak: weak.clone() } }
	return StrongHandle{ id: handle.id }
}

pub fn (handle &StrongHandle) require_native() ! {
	if lease := handle.lease {
		if handle.id == 0 || lease.native_id() != handle.id {
			return error('Invalid native entity lease')
		}
		return
	}
	return error('Native entity ${handle.id} has no owning lease')
}

pub struct WeakHandle {
pub:
	id u64
}

pub enum SaveIntent {
	save
	format_and_save
	save_without_format
	save_all
	save_as
	close
	overwrite
	skip
}

pub enum SplitMode {
	clone_pane
	empty_pane
	move_pane
}

pub enum Side {
	left
	right
}

pub enum PinOperation {
	pin
	unpin
}

pub enum NavigationMode {
	normal
	going_back
	going_forward
	closing_item
	reopening_closed_item
	disabled
}

pub enum TagNavigationMode {
	older
	newer
}

pub enum BufferKind {
	singleton
	multibuffer
	other
}

pub enum Capability {
	read_write
	read
	read_only
}

pub enum ActivateOnClose {
	history
	neighbour
	left_neighbour
}

pub enum ShowDiagnostics {
	off
	errors
	all
}

pub enum DiagnosticSeverity {
	error
	warning
}

pub enum ShowCloseButton {
	always
	hover
	hidden
}

pub enum ClosePosition {
	left
	right
}

pub enum AutosaveSetting {
	off
	after_delay
	on_focus_change
	on_window_change
}

pub struct FocusFollowsMouse {
pub:
	enabled     bool
	debounce_ns u64
}

pub enum PathStyle {
	posix
	windows
}

pub enum SplitDirection {
	left
	right
	up
	down
}

pub fn (direction SplitDirection) opposite() SplitDirection {
	return match direction {
		.left { .right }
		.right { .left }
		.up { .down }
		.down { .up }
	}
}

pub struct SelectedEntry {
pub:
	worktree_id u64
	entry_id    u64
}

pub struct DraggedSelection implements IClone {
pub:
	active_selection  SelectedEntry
	marked_selections []SelectedEntry
}

pub fn (selection &DraggedSelection) items() []SelectedEntry {
	if selection.active_selection in selection.marked_selections {
		return selection.marked_selections.clone()
	}
	return [selection.active_selection]
}

pub struct ActivateItem {
pub:
	index int
}

pub struct ActivatePreviousItem {
pub:
	wrap_around bool = true
}

pub struct ActivateNextItem {
pub:
	wrap_around bool = true
}

pub fn default_activate_previous_item() ActivatePreviousItem {
	return ActivatePreviousItem{ wrap_around: true }
}

pub fn default_activate_next_item() ActivateNextItem {
	return ActivateNextItem{ wrap_around: true }
}

pub struct CloseActiveItem {
pub:
	save_intent  ?SaveIntent
	close_pinned bool
}

pub struct CloseOtherItems {
pub:
	save_intent  ?SaveIntent
	close_pinned bool
}

pub struct CloseMultibufferItems {
pub:
	save_intent  ?SaveIntent
	close_pinned bool
}

pub struct CloseAllItems {
pub:
	save_intent  ?SaveIntent
	close_pinned bool
}

pub struct CloseCleanItems {
pub:
	close_pinned bool
}

pub struct CloseItemsToTheRight {
pub:
	close_pinned bool
}

pub struct CloseItemsToTheLeft {
pub:
	close_pinned bool
}

pub struct RevealInProjectPanel {
pub:
	entry_id ?u64
}

pub struct DeploySearch implements IClone {
pub:
	replace_enabled bool
	included_files  ?string
	excluded_files  ?string
	query           ?string
	regex           ?bool
	case_sensitive  ?bool
	whole_word      ?bool
	include_ignored ?bool
}

pub struct SplitLeft {
pub:
	mode SplitMode
}

pub struct SplitRight {
pub:
	mode SplitMode
}

pub struct SplitUp {
pub:
	mode SplitMode
}

pub struct SplitDown {
pub:
	mode SplitMode
}

pub struct SplitHorizontal {
pub:
	mode SplitMode
}

pub struct SplitVertical {
pub:
	mode SplitMode
}

pub struct ActionDefinition implements IClone {
pub:
	namespace string
	name      string
	doc       string
	alias     ?string
}

pub struct Action implements IClone {
pub:
	name         string
	index        int
	mode         SplitMode
	wrap_around  bool = true
	save_intent  ?SaveIntent
	close_pinned bool
	entry_id     ?u64
	path         string
	local        bool
	search       DeploySearch
}

pub enum EventKind {
	add_item
	activate_item
	remove
	removed_item
	split
	item_pinned
	item_unpinned
	join_all
	join_into_next
	change_item_title
	focus
	zoom_in
	zoom_out
	user_saved_item
}

pub struct Event implements IClone {
pub:
	kind          EventKind
	item          ?Item
	weak_item     WeakHandle
	local         bool
	focus_changed bool
	focus_on_pane ?StrongHandle
	direction     SplitDirection
	mode          SplitMode
	save_intent   SaveIntent
}

pub fn (event &Event) debug_string() string {
	return match event.kind {
		.add_item { 'AddItem { item: ${(event.item or { Item{} }).id} }' }
		.removed_item { 'RemovedItem { item: ${(event.item or { Item{} }).id} }' }
		.activate_item { 'ActivateItem { local: ${event.local} }' }
		.split { 'Split { direction: ${event.direction}, mode: ${event.mode} }' }
		.user_saved_item {
			'UserSavedItem { item: ${event.weak_item.id}, save_intent: ${event.save_intent} }'
		}
		.remove { 'Remove' }
		.item_pinned { 'ItemPinned' }
		.item_unpinned { 'ItemUnpinned' }
		.join_all { 'JoinAll' }
		.join_into_next { 'JoinIntoNext' }
		.change_item_title { 'ChangeItemTitle' }
		.focus { 'Focus' }
		.zoom_in { 'ZoomIn' }
		.zoom_out { 'ZoomOut' }
	}
}

pub struct OpaqueData implements IClone {
pub:
	type_name string
	bytes     []u8
	native    ?StrongHandle
}

pub struct Point {
pub:
	x f64
	y f64
}

pub struct Bounds {
pub:
	origin Point
	width  f64
	height f64
}

pub struct ProjectItem implements IClone {
pub:
	id    u64
	dirty bool
	path  ?ProjectPath
}

pub struct ExtraAction implements IClone {
pub:
	label  string
	action Action
}

pub struct Item implements IClone {
pub mut:
	id                          u64
	handle                      StrongHandle
	focus                       StrongHandle
	kind                        string
	buffer_kind                 BufferKind
	project_path                ?ProjectPath
	single_file_project_path    ?ProjectPath
	project_entry_ids           []u64
	project_items               []ProjectItem
	project_item_model_ids      []u64
	dirty                       bool
	conflict                    bool
	can_save                    bool
	can_save_as                 bool
	can_autosave                bool
	has_deleted_file            bool
	can_split                   bool
	capability                  Capability
	preserve_preview            bool
	include_in_nav_history      bool = true
	autosave                    AutosaveSetting
	suggested_filename          string
	telemetry_text              ?string
	cursor                      ?Point
	tab_icon                    ?string
	tab_texts                   []string
	tab_tooltip                 ?string
	custom_tooltip              ?StrongHandle
	read_only_toggle_buffer     bool
	extra_actions               []ExtraAction
	invalid_abs_path            ?string
	invalid_error               string
	invalid_active_project_path ?ProjectPath
}

pub struct Worktree implements IClone {
pub:
	id          u64
	handle      StrongHandle
	abs_path    string
	visible     bool
	root_is_dir bool
}

pub struct ProjectEntry implements IClone {
pub:
	id             u64
	path           ProjectPath
	canonical_path ?string
}

pub struct DiagnosticSummary implements IClone {
pub:
	path          ProjectPath
	error_count   int
	warning_count int
}

pub struct Project implements IClone {
pub mut:
	absolute_paths               map[string]string
	id                           u64
	handle                       StrongHandle
	fs                           StrongHandle
	path_style                   PathStyle
	is_local                     bool = true
	is_remote                    bool
	is_via_collab                bool
	is_via_remote_server         bool
	is_via_wsl                   bool
	is_via_wsl_with_host_interop bool
	worktrees                    []Worktree
	entries                      []ProjectEntry
	diagnostic_summaries         []DiagnosticSummary
	git_paths                    []ProjectPath
}

pub fn (project &Project) path_for_entry(id u64) ?ProjectPath {
	for entry in project.entries { if entry.id == id { return entry.path.clone() } }
	return none
}

pub fn (project &Project) entry_for_path(path &ProjectPath) ?ProjectEntry {
	for entry in project.entries { if entry.path == path { return entry.clone() } }
	return none
}

pub fn (project &Project) worktree(id u64) ?Worktree {
	for tree in project.worktrees { if tree.id == id { return tree.clone() } }
	return none
}

pub fn (project &Project) absolute_path(path &ProjectPath) ?string {
	if absolute := project.absolute_paths[path_key(path)] { return absolute.clone() }
	tree := project.worktree(path.worktree_id) or { return none }
	return join_path(tree.abs_path, path.path)
}

pub struct Workspace implements IClone {
pub mut:
	id          u64
	handle      StrongHandle
	project_id  u64
	panes       []u64
	database_id ?u64
	status_bar  StrongHandle
}

pub struct Settings {
pub mut:
	max_tabs                         ?int
	show_tab_bar                     bool = true
	show_tab_bar_buttons             bool = true
	show_nav_history_buttons         bool = true
	preview_tabs_enabled             bool = true
	show_pinned_tabs_in_separate_row bool
	show_diagnostics                 ShowDiagnostics
	focus_follows_mouse              FocusFollowsMouse
	close_empty_window               bool
	activate_on_close                ActivateOnClose
	close_position                   ClosePosition
	show_close_button                ShowCloseButton
	drop_target_size                 f64            = 0.3
	horizontal_direction             SplitDirection = .right
	vertical_direction               SplitDirection = .down
}

pub struct Window implements IClone {
pub mut:
	id                 u64
	alive              bool = true
	focused            ?u64
	focus_ancestors    []u64
	live_focus_handles []u64
	alt                bool
	control            bool
	platform           string = 'linux'
	active_drag        bool
	new_menu_focused   bool
	split_menu_focused bool
	ui_font            OpaqueData
	toolbar_context    []string
}

pub fn (window &Window) contains_focus(id u64) bool {
	return window.focused == ?u64(id) || id in window.focus_ancestors
}

pub struct ActivationHistoryEntry {
pub:
	entity_id u64
	timestamp u64
}

pub struct NavigationPath implements IClone {
pub:
	project_path  ProjectPath
	absolute_path ?string
}

pub struct NavigationEntry implements IClone {
pub:
	item       WeakHandle
	data       ?OpaqueData
	timestamp  u64
	is_preview bool
	row        ?u32
}

pub struct TagStackEntry implements IClone {
pub:
	origin NavigationEntry
	target NavigationEntry
}

// Shared histories are addressed through Context.histories. A clone retains the
// same store entry, matching Arc<Mutex<_>>; fork explicitly clones its state.
pub struct NavHistory {
pub:
	id u64
}

pub struct ItemNavHistory {
pub:
	history NavHistory
	item    WeakHandle
}

pub struct NavHistoryState implements IClone {
pub mut:
	mode            NavigationMode
	backward_stack  []NavigationEntry
	forward_stack   []NavigationEntry
	closed_stack    []NavigationEntry
	tag_stack       []TagStackEntry
	tag_stack_pos   int
	paths_by_item   map[u64]NavigationPath
	pane            WeakHandle
	timestamp_clock u64
	preview_item_id ?u64
}

pub struct DraggedTab implements IClone {
pub:
	pane      StrongHandle
	item      Item
	ix        int
	detail    int
	is_active bool
}

pub struct ExternalPaths implements IClone {
pub:
	paths []string
}

pub struct EntryDrop {
pub:
	id u64
}

pub type DragPayload = DraggedTab | DraggedSelection | ExternalPaths | EntryDrop

pub fn (payload &DragPayload) clone() DragPayload {
	return match payload {
		DraggedTab { payload.clone() }
		DraggedSelection { payload.clone() }
		ExternalPaths { payload.clone() }
		EntryDrop { payload }
	}
}

pub struct DragMove implements IClone {
pub:
	payload  DragPayload
	bounds   Bounds
	position Point
}

pub type CanDrop = fn (DragPayload, mut Window, mut Context) bool
pub type CanSplit = fn (mut Pane, DragPayload, mut Window, mut Context) bool
pub type ShowTabBar = fn (&Window, mut Context) bool
pub type RenderTabBar = fn (mut Pane, mut Window, mut Context) Element
pub type RenderTabButtons = fn (mut Pane, mut Window, mut Context) (?Element, ?Element)
pub type ItemBuilder = fn (mut Pane, mut Window, mut Context) !Item

pub struct Pane implements IClone {
pub mut:
	window_id                     u64
	id                            u64
	handle                        StrongHandle
	alternate_file_items          [2]?WeakHandle
	focus                         StrongHandle
	item_list                     []Item
	activation_entries            []ActivationHistoryEntry
	timestamp_clock               u64
	zoomed                        bool
	was_focused                   bool
	active_index                  int
	preview_id                    ?u64
	last_focus_handle_by_item     map[u64]WeakHandle
	history                       NavHistory
	toolbar_handle                StrongHandle
	workspace                     WeakHandle
	project                       WeakHandle
	drag_direction                ?SplitDirection
	can_drop_predicate            ?CanDrop
	can_split_predicate           ?CanSplit
	can_toggle_zoom               bool = true
	show_tab_bar                  ?ShowTabBar
	should_display_welcome_page   bool
	render_bar                    ?RenderTabBar
	render_buttons                ?RenderTabButtons
	show_tab_bar_buttons          bool
	max_tabs                      ?int
	use_max_tabs                  bool
	subscriptions                 []StrongHandle
	scroll_handle                 StrongHandle
	scroll_offset                 f64
	max_scroll_offset             f64
	scroll_to                     ?int
	suppress_scroll               bool
	nav_buttons                   ?bool
	double_click_action           Action
	save_modals_spawned           []u64
	new_menu_handle               StrongHandle
	split_menu_handle             StrongHandle
	pinned_tab_count              int
	diagnostics                   map[string]DiagnosticSeverity
	zoom_out_on_close             bool = true
	focus_follows_mouse           FocusFollowsMouse
	diagnostic_request            u64
	project_item_restoration_data map[string]OpaqueData
	welcome_page                  ?StrongHandle
	welcome_page_focus            ?StrongHandle
}

pub struct PaneResources implements IClone {
pub:
	entity        StrongHandle
	focus         StrongHandle
	toolbar       StrongHandle
	scroll        StrongHandle
	new_menu      StrongHandle
	split_menu    StrongHandle
	subscriptions []StrongHandle
}

pub fn join_path(root string, relative string) string {
	if relative.len == 0 { return root.clone() }
	if root.len == 0 { return relative.clone() }
	return root.trim_right('/\\') + '/' + relative
}

pub fn file_name(path string) ?string {
	p := path.trim_right('/\\')
	if p.len == 0 { return none }
	return p.replace('\\', '/').all_after_last('/')
}

pub fn parent_path(path string) ?string {
	p := path.trim_right('/\\').replace('\\', '/')
	if index := p.last_index('/') { return if index == 0 { '/' } else { p[..index].clone() } }
	return none
}

pub fn path_key(path &ProjectPath) string { return '${path.worktree_id}:${path.path}' }

pub fn display_path(path string, style PathStyle) string {
	return if style == .windows { path.replace('/', '\\') } else { path.clone() }
}
