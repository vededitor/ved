// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

pub struct DisplayState implements IClone {
pub mut:
	id   u64
	uuid ?string
}

pub struct GpuSpecs implements IClone {
pub mut:
	is_software_emulated bool
	device_name          string
	driver_name          string
	driver_info          string
	details              map[string]string
}

pub struct WindowTitlebarOptions implements IClone {
pub mut:
	title               ?string
	appears_transparent bool
	traffic_light_x     f32
	traffic_light_y     f32
}

// Unspecified native fields retain the external WindowOptions defaults.
pub struct WindowOptions implements IClone {
pub mut:
	titlebar               ?WindowTitlebarOptions
	window_bounds          ?string
	focus                  bool
	show                   bool
	kind                   string = 'normal'
	is_movable             bool
	app_owns_titlebar_drag bool
	display_id             ?u64
	window_background      string
	app_id                 ?string
	icon                   ?u64
	window_decorations     ?string
	minimum_width          f32
	minimum_height         f32
	tabbing_identifier     ?string
	use_display_p3         bool
}

pub struct HostWindowOptions implements IClone {
pub:
	value WindowOptions
}

pub struct MultiWorkspaceState implements IClone {
pub mut:
	id                  u64
	alive               bool = true
	window_id           u64
	active_workspace_id u64
	sidebar_id          ?u64
}

pub enum WorkspaceInitEventKind {
	pane_added
	open_bundled_file
	other
}

pub struct WorkspaceInitEvent implements IClone {
pub mut:
	kind     WorkspaceInitEventKind
	pane_id  u64
	text     string
	title    string
	language string
}

pub enum MultiWorkspaceInitEventKind {
	active_workspace_changed
	other
}

pub struct MultiWorkspaceInitEvent {
pub:
	kind                MultiWorkspaceInitEventKind
	active_workspace_id u64
	source_workspace    ?u64
}

struct WorkspaceWindowObserver {
	workspace_id u64
	window_id    u64
}

struct WindowOptionsPending implements IClone {
pub mut:
	task    Task
	options WindowOptions
}

struct PanelLoadPending implements IClone {
pub mut:
	request_id   u64
	workspace_id u64
	window_id    u64
	panel_kind   string
	join_task    Task
}

struct PanelJoinPending implements IClone {
pub mut:
	task           Task
	workspace_id   u64
	window_id      u64
	remaining      int
	agent_task     Task
	agent_complete bool
}

struct AiPanelPending implements IClone {
pub mut:
	task         Task
	workspace_id u64
	window_id    u64
	panel_kind   string
	request_id   u64
}

struct EnsureAgentPending implements IClone {
pub mut:
	task             Task
	setup_task       Task
	workspace_id     u64
	window_id        u64
	source_workspace ?u64
}

struct InitializeAgentPending implements IClone {
pub mut:
	task         Task
	ensure_task  Task
	workspace_id u64
	window_id    u64
}

struct PromptPending implements IClone {
pub mut:
	request_id u64
	window_id  u64
	answer     int
	open_url   string
}

struct FileWatcherPending implements IClone {
pub mut:
	request_id   u64
	workspace_id u64
	window_id    u64
	platform     string
}

struct TelemetryPending {
pub mut:
	window_id  u64
	request_id u64
}

struct SidebarPending {
pub mut:
	window_id          u64
	multi_workspace_id u64
	request_id         u64
}

struct LeakWatch {
pub mut:
	window_id          u64
	multi_workspace_id u64
	workspace_id       u64
	project_id         u64
}

struct LeakCheckPending {
pub mut:
	request_id u64
	watch      LeakWatch
}

struct GlobalActionPending implements IClone {
pub mut:
	task       Task
	request_id u64
	action     string
	phase      string
}

pub struct WorkspaceRuntime implements IClone {
pub mut:
	global_actions                  []string
	panic_flag_observer             bool
	panic_actions_added             bool
	stdout_is_a_pty                 bool
	on_close_subscription           ?u64
	settings_observer               bool
	workspace_init_app_states       []u64
	multi_workspace_observer        bool
	workspace_observer              bool
	agent_settings_observers        []WorkspaceWindowObserver
	workspace_event_observers       map[u64]bool
	multi_workspace_event_observers map[u64]bool
	multi_workspaces                map[u64]MultiWorkspaceState
	displays                        []DisplayState
	app_icon_initialized            bool
	app_icon                        ?u64
	app_icon_request                ?u64
	window_options_pending          map[u64]WindowOptionsPending
	panel_loads                     map[u64]PanelLoadPending
	panel_joins                     map[u64]PanelJoinPending
	ai_panel_tasks                  map[u64]AiPanelPending
	ensure_agent_tasks              map[u64]EnsureAgentPending
	initialize_agent_tasks          map[u64]InitializeAgentPending
	prompts                         map[u64]PromptPending
	file_watchers                   map[u64]FileWatcherPending
	telemetry_loops                 map[u64]TelemetryPending
	sidebar_tasks                   map[u64]SidebarPending
	leak_watches                    []LeakWatch
	leak_checks                     map[u64]LeakCheckPending
	global_action_tasks             map[u64]GlobalActionPending
	track_project_leak              bool
	crash_handler_id                ?u64
	edit_prediction_menu_handles    map[u64]u64
	lsp_menu_handles                map[u64]u64
	panel_tasks                     map[u64]Task
	dock_restored                   map[u64]bool
}
