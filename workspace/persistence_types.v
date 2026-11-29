module workspace

// External database, session, remote-connection and filesystem records are
// explicit adapters. Their completed values enter through PersistenceState;
// the workspace control flow below is translated from workspace.rs.
pub struct RemoteConnectionOptions implements IClone {
pub mut:
	kind         string
	host         string
	user         string
	port         int
	args         []string
	distro_name  string
	container_id string
	remote_user  string
}

pub struct SerializedWorkspaceLocation implements IClone {
pub mut:
	remote ?RemoteConnectionOptions
}

pub struct ProjectHost implements IClone {
pub mut:
	remote ?RemoteConnectionOptions
}

pub struct WorkspaceLocation implements IClone {
pub mut:
	valid    bool
	location SerializedWorkspaceLocation
	paths    []string
}

pub struct Toolchain implements IClone {
pub mut:
	id   string
	name string
	path string
}

pub struct SavedToolchain implements IClone {
pub mut:
	toolchain     Toolchain
	worktree_path string
	path          string
}

pub struct SavedRow implements IClone {
pub mut:
	path string
	row  u64
	data string
}

pub struct SerializedItem implements IClone {
pub mut:
	kind    string
	item_id u64
	active  bool
	preview bool
}

pub struct SerializedPane implements IClone {
pub mut:
	items        []SerializedItem
	active       bool
	pinned_count int
}

pub struct SerializedPaneGroup implements IClone {
pub mut:
	pane_id  u64
	is_group bool
	axis     string
	children []SerializedPaneGroup
	flexes   []f64
	pane     SerializedPane
}

pub struct SerializedPanel implements IClone {
pub mut:
	key    string
	size   ?f64
	zoomed bool
	data   string
}

pub struct DockData implements IClone {
pub mut:
	open         bool
	active_panel ?string
	zoom         bool
	size         ?f64
	panels       []SerializedPanel
}

pub struct DockStructure implements IClone {
pub mut:
	left   DockData
	right  DockData
	bottom DockData
}

pub struct SerializedWorkspace implements IClone {
pub mut:
	id                        WorkspaceId
	location                  SerializedWorkspaceLocation
	paths                     []string
	identity_paths            []string
	center_group              SerializedPaneGroup
	window_bounds             ?Bounds
	display                   ?string
	docks                     DockStructure
	centered_layout           bool
	session_id                ?string
	bookmarks                 []SavedRow
	breakpoints               []SavedRow
	window_id                 ?u64
	user_toolchains           map[string][]Toolchain
	recent_navigation_history []string
	path_style                string
}

pub struct SessionWorkspace implements IClone {
pub mut:
	workspace_id WorkspaceId
	location     SerializedWorkspaceLocation
	paths        []string
}

pub struct ProjectGroupKey implements IClone {
pub mut:
	host  ?RemoteConnectionOptions
	paths []string
}

pub struct SerializedProjectGroupState implements IClone {
pub mut:
	key      ProjectGroupKey
	expanded bool
}

pub struct MultiWorkspaceState implements IClone {
pub mut:
	sidebar_open   bool
	project_groups []SerializedProjectGroupState
	sidebar_state  ?string
}

pub struct SerializedMultiWorkspace implements IClone {
pub mut:
	active_workspace SessionWorkspace
	state            MultiWorkspaceState
}

// Controls whether to reuse an existing workspace whose worktrees contain the
// given paths, and how broadly to match.
pub enum WorkspaceMatching {
	none           // Always open a new workspace. No matching against existing worktrees.
	match_exact    // Match paths against existing worktree roots and files within them.
	match_subpaths // Match files/directories inside worktrees, excluding their roots.
	// Include subdirectories and fall back to a workspace on the requested host,
	// preferring the focused window and its active workspace.
	match_subdirectory
}

pub struct OpenOptions implements IClone {
pub mut:
	visible            ?OpenVisible
	focus              ?bool
	workspace_matching WorkspaceMatching = .match_exact
	// Add unmatched directories to the existing window's sidebar by default,
	// matching the default cli_default_open_behavior setting.
	add_dirs_to_sidebar   bool = true
	wait                  bool
	requesting_window     ?u64
	open_mode             OpenMode = .activate
	env                   ?map[string]string
	open_in_dev_container bool
}

pub fn OpenOptions.default() OpenOptions {
	return OpenOptions{}
}

pub fn (self &OpenOptions) should_reuse_existing_window() bool {
	return self.workspace_matching !in [.none, .match_subpaths] && self.open_mode != .new_window
}

// The result of opening a workspace via open_paths, Workspace.new_local, or
// Workspace.open_workspace_for_paths. Individual path errors are retained.
pub struct OpenResult implements IClone {
pub mut:
	window_id    u64
	workspace_id u64
	opened_items []PathOpenResult
}

pub struct WorkspaceOpenTarget implements IClone {
pub mut:
	window_id    u64
	workspace_id u64
	visible      OpenVisible
}

pub struct WorkspaceRegistration implements IClone {
pub mut:
	window_id    u64
	workspace_id u64
}

pub struct WorkspaceStore implements IClone {
pub mut:
	workspaces []WorkspaceRegistration
	client_id  u64
}

pub struct NativeWindowState implements IClone {
pub mut:
	display ?string
	state   ?string
}

pub struct FileMetadata implements IClone {
pub mut:
	exists         bool
	is_dir         bool
	canonical_path string
	error_message  string
}

pub struct RestorePaneResult implements IClone {
pub mut:
	available      bool
	panes          []Pane
	center         PaneGroup
	active_pane_id ?u64
}

pub struct PersistenceWorkspaceState implements IClone {
pub mut:
	scheduled_at               ?i64
	serialize_task             ?u64
	bounds_save_task           ?u64
	serializable_items         []Item
	serialization_channel_open bool = true
	items_resume_at            i64
	bookmarks                  []SavedRow
	breakpoints                []SavedRow
	last_snapshot              ?SerializedWorkspace
}

pub struct PendingPersistenceFlow implements IClone {
pub mut:
	id           u64
	kind         string
	stage        string
	window_id    ?u64
	workspace_id ?u64
	channel_id   u64
	paths        []string
	connection   RemoteConnectionOptions
	app_state    AppState
}

pub struct WindowPreparation implements IClone {
pub mut:
	window_id         u64
	intent            CloseIntent
	originally_active u64
	workspace_ids     []u64
	index             int
	pending_close_id  ?u64
	completed         bool
	allowed           bool = true
	error_message     string
}

pub struct QuitPreparation implements IClone {
pub mut:
	window_ids []u64
	prepared   []u64
	index      int
	flushing   bool
	tasks      []u64
	cancelled  bool
}

pub struct PendingWorkspaceOpen implements IClone {
pub mut:
	workspace_id         u64
	window_id            u64
	kind                 string = 'local'
	all_paths_resolved   bool
	is_empty_workspace   bool
	serialized_has_paths bool
	default_docks        ?DockStructure
	open_mode            OpenMode = .activate
	remote_errors        map[string]string
}

pub struct ChannelJoinState implements IClone {
pub mut:
	phase   string = 'preflight'
	project ?RemoteProjectRef
	task_id u64
}

pub enum LocalFileOpenStage {
	checking_file
	creating
	saving
	selecting_workspace
	waiting_workspace
	converting_path
	canonicalizing
	opening
	waiting_item
	complete
	failed
}

pub struct LocalFileOpenTarget {
pub:
	workspace_id u64
	window_id    u64
}

// Results belong to the request ID emitted for one stage. File existence is a
// boolean (Fs.is_file also maps metadata errors to false); path-producing
// operations return a path or an error. Create/save errors stop the operation.
pub struct LocalFileHostResult implements IClone {
pub mut:
	is_file bool
	path    ?string
	error   string
}

pub struct LocalFileOpenOperation implements IClone {
pub mut:
	id                  u64
	source_workspace_id u64
	source_window_id    u64
	workspace_id        u64
	window_id           u64
	fs_id               u64
	path                string
	resolved_path       string
	default_content     string
	stage               LocalFileOpenStage
	request_id          u64
	awaiting_host       bool
	open_batch_id       ?u64
	item                ?Item
	error               string
}

pub struct OpenPathsMetadataOperation implements IClone {
pub mut:
	id            u64
	paths         []string
	app_state     AppState
	options       OpenOptions
	results       []FileMetadata
	requests      map[u64]int
	stage         string = 'metadata'
	workspace_id  ?u64
	window_id     ?u64
	open_batch_id ?u64
	result        ?OpenResult
	error         string
}

pub struct PersistenceState implements IClone {
pub mut:
	workspaces                  map[i64]SerializedWorkspace
	last_workspace              ?SessionWorkspace
	session_workspaces          map[string][]SessionWorkspace
	session_window_stack        []u64
	native_windows              map[i64]NativeWindowState
	default_bounds              ?Bounds
	default_display             ?string
	default_docks               ?DockStructure
	metadata                    map[string]FileMetadata
	canonical_paths             map[string]string
	repo_common_dirs            map[string]string
	repo_identity_paths         map[string]string
	submodule_git_dirs          map[string]bool
	window_workspace_ids        map[u64][]u64
	active_workspace_ids        map[u64]u64
	multi_workspace_enabled     map[u64]bool
	window_states               map[u64]MultiWorkspaceState
	toolchains                  map[i64][]SavedToolchain
	restored_panes              map[i64]RestorePaneResult
	next_database_id            i64 = 1
	remote_projects             map[string]Project
	remote_connect_cancelled    map[string]bool
	remote_connect_errors       map[string]string
	remote_path_errors          map[string]string
	room_projects               map[u64]Project
	project_host_peers          map[u64]u64
	sent_follower_updates       []LeaderUpdate
	debugger_thread_states      map[u64]string
	prompt_answers              map[string]int
	client_statuses             []string
	join_channel_result         ?bool
	join_channel_error          string
	room_update_completed       bool
	confirm_quit                bool
	threads_sidebar_auto_open   bool = true
	prepare_results             map[u64]bool
	prepare_errors              map[u64]string
	window_preparations         map[u64]WindowPreparation
	quit_preparation            ?QuitPreparation
	reload_requested            bool
	pending_workspace_opens     map[u64]PendingWorkspaceOpen
	channel_joins               map[u64]ChannelJoinState
	local_file_opens            map[u64]LocalFileOpenOperation
	open_paths_metadata         map[u64]OpenPathsMetadataOperation
	task_errors                 map[u64]string
	pending_flows               []PendingPersistenceFlow
	completed_task_ids          []u64
	trusted_worktrees_available bool
	trusted_paths               []string
	clear_restricted_completed  bool
	clear_trusted_completed     bool
	clear_trusted_started       bool
	clear_trusted_error         string
	clear_restricted_error      string
}

pub struct KeyContext implements IClone {
pub mut:
	flags  []string
	values map[string]string
}

pub struct OpenChannelNotesById implements IClone {
pub:
	channel_id u64
}

// Opens channel notes for the current call. OpenSelectedChannelNotes selects
// the collab-panel channel; use OpenZedUrl for a specific channel-notes URL,
// available through "Copy link to section", such as
// https://zed.dev/channel/channel-name-CHANNEL_ID/notes.
pub const collab_actions = ['OpenChannelNotes', 'Mute', 'Deafen', 'LeaveCall', 'ShareProject',
	'ScreenShare', 'CopyRoomId']
// Mute controls the microphone; Deafen mutes microphone and speakers.
// LeaveCall leaves the call; ShareProject and ScreenShare share their targets.
// CopyRoomId copies the room name and session id for debugging.
// OpenLog opens the Zed log; RevealLogInFileManager reveals it in the system browser.
pub const log_actions = ['OpenLog', 'RevealLogInFileManager']
