module workspace

// Translated from crates/workspace/src/workspace.rs, upstream 1ee5d079.
// Entity references are stable IDs; the host owns GPUI/project entities. Arrays,
// strings and registry state are owned by this module and checked by -ownership.
pub const serialization_throttle_time_ms = i64(200)
pub const max_recent_selections = 20

// Which optional window-title variables are actually referenced by the active
// template. Used to skip expensive lookups when the template doesn't need them.
pub struct WindowTitleNeeds implements IClone {
pub:
	file_path     bool
	relative_path bool
	file_stem     bool
	remote        bool
	app_name      bool
	branch        bool
}

pub struct WindowTitleContext implements IClone {
pub mut:
	project_name  string
	file_name     ?string
	file_path     ?string
	relative_path ?string
	file_stem     ?string
	remote_name   ?string
	remote_host   ?string
	app_name      string
	branch        ?string
}

pub enum WindowTitlePartKind {
	literal
	variable
	separator
}

pub struct WindowTitleTemplatePart implements IClone {
pub:
	kind WindowTitlePartKind
	text string
}

pub struct TitleSettings implements IClone {
pub:
	format    string
	separator string
}

// Opens a file or directory. Omitted create_new_window uses the configured
// default; false adds a workspace to the current OS window.
pub struct Open implements IClone {
pub:
	create_new_window ?bool
}

pub struct ActivatePane implements IClone {
pub:
	index int
}

pub struct MoveItemToPane implements IClone {
pub:
	destination int  = 1
	focus       bool = true
	clone       bool
}

pub struct MoveItemToPaneInDirection implements IClone {
pub:
	direction SplitDirection = .right
	focus     bool           = true
	clone     bool
}

pub struct NewFileSplit implements IClone {
pub:
	direction SplitDirection = .right
}

pub struct SaveAll implements IClone {
pub:
	save_intent ?SaveIntent
}

pub struct Save implements IClone {
pub:
	save_intent ?SaveIntent
}

pub struct CloseAllItemsAndPanes implements IClone {
pub:
	save_intent ?SaveIntent
}

pub struct CloseInactiveTabsAndPanes implements IClone {
pub:
	save_intent ?SaveIntent
}

pub struct CloseItemInAllPanes implements IClone {
pub:
	save_intent  ?SaveIntent
	close_pinned bool
}

pub struct SendKeystrokes implements IClone {
pub:
	keys string
}

pub struct ToggleFileFinder implements IClone {
pub:
	separate_history bool
	include_ignored  ?bool
}

// If local is true, a terminal is created locally even for a remote project.
pub struct NewCenterTerminal implements IClone {
pub:
	local bool
}

pub struct NewTerminal implements IClone {
pub:
	local bool
}

pub struct OpenTerminal implements IClone {
pub:
	working_directory string
	local             bool
}

// A zero pixel adjustment uses the current UI font size.
pub struct IncreaseActiveDockSize implements IClone {
pub:
	px u32
}

pub struct DecreaseActiveDockSize implements IClone {
pub:
	px u32
}

pub struct IncreaseOpenDocksSize implements IClone {
pub:
	px u32
}

pub struct DecreaseOpenDocksSize implements IClone {
pub:
	px u32
}

pub enum OpenVisible {
	all
	none
	only_files
	only_directories
}

pub enum OpenPathPromptMode {
	select_path
	current_window
	new_window
}

pub enum OpenMode {
	new_window
	add
	activate
}

pub struct OpenPathPromptResult implements IClone {
pub:
	paths              []string
	open_in_new_window bool
}

pub struct WorkspaceId implements IClone {
pub:
	value i64
}

// A statement is an adapter for the external SQLite Bind/Column interfaces.
pub struct WorkspaceStatement implements IClone {
pub mut:
	columns map[int]i64
	error   string
}

pub struct Toast implements IClone {
pub mut:
	id            string
	message       string
	auto_hide     bool
	click_message ?string
	click_action  ?string
}

pub struct AppState implements IClone {
pub mut:
	languages_id       u64
	client_id          u64
	user_store_id      u64
	workspace_store_id u64
	fs_id              u64
	node_runtime       string
	session_id         string
}

// Tracks worktree creation progress for the title-bar loading indicator.
pub struct ActiveWorktreeCreation implements IClone {
pub mut:
	label     ?string
	is_switch bool
}

// Captured layout and open files restored after switching worktrees.
pub struct PreviousWorkspaceState implements IClone {
pub:
	dock_structure   DockStructure
	open_file_paths  []string
	active_file_path ?string
	focused_dock     ?DockPosition
}

pub enum WorkspaceEventKind {
	pane_added
	pane_removed
	item_added
	active_item_changed
	item_removed
	user_saved_item
	contact_requested_join
	workspace_created
	open_bundled_file
	zoom_changed
	modal_opened
	activate
	panel_added
	worktree_creation_changed
}

pub struct WorkspaceEvent implements IClone {
pub:
	kind        WorkspaceEventKind
	pane_id     u64
	item_id     u64
	user_id     u64
	save_intent ?SaveIntent
	text        string
	title       string
	language    string
}

pub struct DelayedDebouncedEditAction implements IClone {
pub mut:
	task_id          ?u64
	cancel_id        ?u64
	previous_task_id ?u64
	deadline_ms      i64
	action           string
	pending          bool
}

// Collects the project state for an OS window: center panes, three docks and
// status bar. It owns the local state and is the default context for actions.
pub struct Workspace implements IClone {
pub mut:
	id                             u64
	workspace_actions              []string
	zoomed                         ?u64
	previous_dock_drag_coordinates ?Point
	zoomed_position                ?DockPosition
	maximized_pane                 ?u64
	center                         PaneGroup
	docks                          []Dock
	panes                          []Pane
	panes_by_item                  map[u64]u64
	active_pane_id                 u64
	last_active_center_pane        ?u64
	last_active_view_id            ?ViewId
	status_bar_id                  u64
	modal_layer_id                 u64
	toast_layer_id                 u64
	titlebar_item                  ?u64
	window_tabs_item               ?u64
	titlebar_focus_handle          u64
	region_focus_handles           RegionFocusHandles
	notifications                  []WorkspaceNotification
	suppressed_notifications       map[string]bool
	project                        Project
	follower_states                map[string]FollowerState
	last_leaders_by_pane           map[u64]CollaboratorId
	auto_watch                     AutoWatch
	window_edited                  bool
	last_window_title              ?string
	// Last applied title format/separator: unrelated settings skip recomputation.
	last_window_title_settings  ?TitleSettings
	dirty_items                 map[u64]bool
	active_call                 ?ActiveCall
	leader_updates              []LeaderUpdate
	pending_follow_views        map[string]PendingFollowView
	database_id                 ?WorkspaceId
	app_state                   AppState
	panels_task                 ?u64
	dev_container_task          ?u64
	worktree_trust_prompt_check ?u64
	pane_history_timestamp      u64
	bounds                      Bounds
	centered_layout             bool
	on_prompt_for_new_path      ?string
	on_prompt_for_open_path     ?string
	terminal_provider           ?u64
	debugger_provider           ?u64
	session_id                  ?string
	scheduled_tasks             []u64
	last_open_dock_positions    []DockPosition
	removing                    bool
	open_in_dev_container       bool
	sidebar_focus_handle        ?u64
	sidebar_on_right            bool
	multi_workspace             ?u64
	// Shared active workspace identity is written by MultiWorkspace. The host
	// refreshes this snapshot before title/edited writes, avoiding double leases.
	active_workspace_id                 ?u64
	active_worktree_creation            ActiveWorktreeCreation
	deferred_save_items                 []u64
	persisted_recent_navigation_history []string
	last_active_project_path            ?ProjectPath
	restoring_workspace                 bool
	restoring_from                      ?SerializedWorkspace
	keeps_saved_state_while_restoring   bool
	item_ops                            ItemOperationState
	serialization                       PersistenceWorkspaceState
	ui                                  WorkspaceUiState
	core                                CoreWorkspaceState
}

pub struct CoreWorkspaceState implements IClone {
pub mut:
	pending_dock_states             map[DockPosition]DockData
	pending_follow_updates          map[u64]PendingFollowUpdate
	permalink_requests              map[u64]bool
	pending_open_prompt             ?PendingOpenPrompt
	initial_notifications_pending   bool
	initial_title_pending           bool
	current_user_seen               bool
	connection_status_seen          bool
	queued_user_connection_updates  int
	bounds_save_deadline            ?i64
	trusted_worktrees_save_deadline ?i64
	trusted_worktrees               []string
	released                        bool
}

pub struct PendingOpenPrompt implements IClone {
pub:
	request_id u64
	options    PathPromptOptions
	mode       OpenPathPromptMode
	app_state  AppState
}

pub struct ResolvedOpenPath implements IClone {
pub:
	abs_path     string
	project_path ?ProjectPath
	pending      bool
}

// Prepared results from external filesystem/database operations. Missing path
// results preserve the Rust failure/fallback branches instead of fabricating files.
pub struct NewLocalInputs implements IClone {
pub mut:
	project                Project
	canonical_paths        map[string]string
	serialized             ?SerializedWorkspace
	default_bounds         ?Bounds
	default_display        ?string
	default_docks          ?DockStructure
	toolchains             []SavedToolchain
	existing_files         map[string]bool
	resolved_paths         map[string]ProjectPath
	next_database_id       i64
	init_action            ?string
	window_bounds_override ?Bounds
	toolchain_error        ?string
}

pub enum ProjectEventKind {
	remote_id_changed
	collaborator_left
	worktree_removed
	worktree_added
	worktree_updated_entries
	entry_renamed
	disconnected_from_host
	disconnected_from_remote
	closed
	deleted_entry
	toast
	hide_toast
	language_server_prompt
	agent_location_changed
	other
}

pub struct ProjectEvent implements IClone {
pub:
	kind            ProjectEventKind
	peer_id         u64
	worktree_id     u64
	entry_id        u64
	old_abs_path    string
	new_abs_path    string
	deleted_paths   []string
	notification_id string
	message         string
	link_label      string
	link_url        string
}

pub struct SpawnInTerminal implements IClone {
pub:
	command string
	cwd     string
}

pub struct DebugScenario implements IClone {
pub:
	name          string
	configuration string
}

pub struct SharedTaskContext implements IClone {
pub:
	values map[string]string
}

pub struct TerminalProviderAdapter implements IClone {
pub:
	id u64
}

pub struct DebuggerProviderAdapter implements IClone {
pub mut:
	id                   u64
	debug_scheduled_last bool
	active_state         ?string
}
