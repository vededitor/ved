// SPDX-License-Identifier: GPL-3.0-or-later
// crates/language_tools/src/lsp_button.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module lspbutton

import sync.arc

pub const process_memory_cache_duration_ms = i64(5000)
pub const menu_refresh_delay_ms = u64(30)

// Toggles the language server tool menu.
pub struct ToggleMenu {}

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

fn ignore_release(_ u64) {}

fn (mut resource Resource) drop() { resource.release(resource.id) }

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub enum PathStyle {
	posix
	windows
}

pub enum BinaryStatusKind {
	idle
	checking_for_update
	downloading
	starting
	stopping
	stopped
	failed
}

pub enum ServerHealth {
	ok
	warning
	error
}

pub enum Color {
	success
	warning
	error
	modified
	disabled
	muted
}

pub enum SelectorKind {
	id
	name
}

pub struct LanguageServerSelector implements IClone {
pub:
	kind SelectorKind
	id   u64
	name string
}

pub struct BinaryStatus implements IClone {
pub:
	kind  BinaryStatusKind
	error OptionalText
}

pub struct LanguageServerBinaryStatus implements IClone {
pub:
	status  BinaryStatus
	message OptionalText
}

pub struct LanguageServerHealthStatus implements IClone {
pub mut:
	name            string
	has_health      bool
	current_health  ServerHealth
	current_message OptionalText
}

pub struct ServerInfo implements IClone {
pub:
	name          string
	id            u64
	has_health    bool
	health        ServerHealth
	binary_status []LanguageServerBinaryStatus
	message       OptionalText
}

pub struct ServerMetadata implements IClone {
pub:
	server_version      OptionalText
	binary_display_path OptionalText
	process_id          ?u32
}

pub struct LanguageServerBinary implements IClone {
pub:
	path      string
	arguments []string
}

pub struct NativeServerStatus implements IClone {
pub:
	id                      u64
	name                    string
	server_readable_version OptionalText
	binary                  []LanguageServerBinary
	process_id              ?u32
	worktree_id             ?u64
}

pub struct WorkspaceSnapshot implements Copy {
pub:
	restricted        bool
	path_style        PathStyle
	via_remote_server bool
}

pub struct WorktreeSnapshot implements IClone {
pub:
	abs_path  string
	root_name string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct EditorBuffer implements IClone {
pub:
	id              u64
	is_project_file bool
	worktree        []arc.Arc[lspbutton.Resource]
}

pub struct Window implements Copy {
pub:
	id u64
}

pub struct PaneItem implements IClone {
pub:
	editor []arc.Arc[lspbutton.Resource]
}

pub struct ProcessInfo implements Copy {
pub:
	pid    u32
	parent ?u32
	memory u64
}

pub struct ProcessRefreshOptions implements Copy {
pub:
	only_processes bool = true
	include_memory bool = true
	include_tasks  bool
}

pub struct ProcessMemoryCache {
pub mut:
	system           Resource
	processes        []ProcessInfo
	memory_usage     map[u32]u64
	has_last_refresh bool
	last_refresh_ms  i64
}

// The cell and its native System are owned by Arc; private RAII guards
// provide the interior mutability required by Rust Rc<RefCell<...>>.
pub struct ProcessMemoryCell {
mut:
	data  ProcessMemoryCache
	mutex NativeMutex
}

pub struct NamedServer implements IClone {
pub:
	id   u64
	name OptionalText
}

pub struct ServersForPath implements IClone {
pub mut:
	servers  []NamedServer
	worktree []arc.Weak[lspbutton.Resource]
}

pub struct PathServersEntry implements IClone {
pub:
	path string
pub mut:
	value ServersForPath
}

pub struct HealthEntry implements IClone {
pub:
	id u64
pub mut:
	value LanguageServerHealthStatus
}

pub struct BinaryEntry implements IClone {
pub:
	name string
pub mut:
	value LanguageServerBinaryStatus
}

// These keyed arrays preserve HashMap uniqueness and expose lifetime-checked
// element borrows. They do not obtain unchecked addresses of V map entries.
pub struct LanguageServers implements IClone {
pub mut:
	health_statuses             []HealthEntry
	binary_statuses             []BinaryEntry
	servers_per_buffer_abs_path []PathServersEntry
}

pub struct ActiveEditor {
pub:
	editor       arc.Weak[lspbutton.Resource]
	subscription Resource
pub mut:
	editor_buffers map[u64]bool
}

pub struct LanguageServerState {
pub:
	workspace            arc.Weak[lspbutton.Resource]
	lsp_store            arc.Weak[lspbutton.Resource]
	process_memory_cache arc.Arc[ProcessMemoryCell]
pub mut:
	items            []LspMenuItem
	active_editor    []ActiveEditor
	language_servers LanguageServers
}

pub struct StateCell {
mut:
	data  LanguageServerState
	mutex NativeMutex
}

pub enum MenuItemKind {
	with_health_check
	with_binary_status
	toggle_servers_button
	header
}

pub struct LspMenuItem implements IClone {
pub:
	kind          MenuItemKind
	server_id     u64
	health_status LanguageServerHealthStatus
	binary_status []LanguageServerBinaryStatus
	server_name   string
	restart       bool
	header        OptionalText
	separator     bool
}

pub struct ServerData['a] {
pub:
	kind          MenuItemKind
	server_id     u64
	health        ?&'a LanguageServerHealthStatus
	binary_status ?&'a LanguageServerBinaryStatus
	server_name   ?&'a string
}

pub enum MenuEntryKind {
	separator
	header
	restricted
	entry
	server_submenu
	metadata
}

pub enum MenuActionKind {
	none
	toggle_security
	restart_all
	stop_all
	view_message
	view_logs
	restart_server
	stop_server
}

pub struct MenuAction {
pub:
	kind        MenuActionKind
	state       []arc.Arc[StateCell]
	weak_state  []arc.Weak[StateCell]
	workspace   []arc.Weak[lspbutton.Resource]
	lsp_store   []arc.Weak[lspbutton.Resource]
	logs        []arc.Arc[lspbutton.Resource]
	server_id   u64
	server_name string
	message     OptionalText
}

pub struct RestrictedLayout implements Copy {
pub:
	vertical              bool = true
	row_horizontal        bool = true
	row_gap_units         int  = 1
	warning_icon_xsmall   bool = true
	primary_label_small   bool = true
	secondary_label_small bool = true
	secondary_label_muted bool = true
}

pub struct MenuEntry {
pub:
	restricted_layout RestrictedLayout
	kind              MenuEntryKind
	label             string
	secondary_label   string
	icon              string
	color             Color
	action            MenuAction
	submenu           []ServerSubmenu
	metadata          []MetadataRow
}

pub struct Menu {
pub mut:
	entries []MenuEntry
}

pub struct ServerSubmenu {
pub:
	workspace            arc.Weak[lspbutton.Resource]
	lsp_store            arc.Weak[lspbutton.Resource]
	state                arc.Weak[StateCell]
	logs                 arc.Arc[lspbutton.Resource]
	process_memory_cache arc.Arc[ProcessMemoryCell]
	info                 ServerInfo
	metadata             ServerMetadata
	has_logs             bool
	status_color         Color
	status_label         string
	message              OptionalText
}

pub struct MetadataRow {
pub:
	process_memory_cache arc.Arc[ProcessMemoryCell]
	server_metadata      ServerMetadata
	server_message       OptionalText
	status_color         Color
	status_label         string
}

pub struct MetadataRenderPlan implements IClone {
pub:
	id                              string = 'metadata-container'
	vertical                        bool   = true
	gap_units                       int    = 1
	width_px                        ?f32
	row_margin_left_units           int    = -1
	status_icon                     string = 'Circle'
	status_icon_small               bool   = true
	status_color                    Color
	status_label                    string
	label_small                     bool  = true
	label_color                     Color = .muted
	version_label                   OptionalText
	memory_label                    OptionalText
	separator_icon                  string = 'Dash'
	separator_icon_xsmall           bool   = true
	separator_icon_disabled_opacity f32    = 0.8
	server_message                  OptionalText
	tooltip                         OptionalText
}

pub struct MenuFactory {
pub:
	menu arc.Arc[Menu]
}

pub struct RefreshJob {
pub:
	state      arc.Arc[StateCell]
	button     arc.Weak[lspbutton.Resource]
	generation u64
	window     Window
	delay_ms   u64 = menu_refresh_delay_ms
}

pub struct MessageJob {
pub:
	create_buffer_task Resource
	workspace          arc.Weak[lspbutton.Resource]
	window             Window
	server_name        string
	message            string
}

pub struct LspButton {
pub:
	owner               arc.Arc[lspbutton.Resource]
	server_state        arc.Arc[StateCell]
	popover_menu_handle arc.Arc[lspbutton.Resource]
pub mut:
	lsp_menu           []arc.Arc[Menu]
	lsp_menu_refresh   []Resource
	subscriptions      []Resource
	refresh_generation u64
}

pub enum StoreEventKind {
	other
	binary
	health
	registered_for_buffer
	removed
}

pub struct LspStoreEvent implements IClone {
pub:
	kind            StoreEventKind
	server_id       u64
	name            OptionalText
	message         OptionalText
	proto_status    int
	buffer_abs_path string
}

pub enum EditorEventKind {
	other
	buffer_ranges_updated
	buffers_removed
}

pub struct EditorEvent implements IClone {
pub:
	kind               EditorEventKind
	buffer_id          u64
	removed_buffer_ids []u64
}

pub struct ToolbarMenuOpened implements IClone {
pub:
	event           string = 'Toolbar Menu Opened'
	name            string = 'Language Servers'
	copilot_enabled bool
	is_via_ssh      bool
}

pub struct RenderPlan {
pub:
	hidden                                 bool
	button                                 []arc.Weak[lspbutton.Resource]
	popover_handle                         []arc.Arc[lspbutton.Resource]
	popover_id                             string = 'lsp-tool'
	anchor_bottom_left                     bool   = true
	button_id                              string = 'zed-lsp-tool-button'
	icon                                   string = 'BoltOutlined'
	icon_small                             bool   = true
	icon_warning_color                     bool
	indicator_dot                          bool
	indicator_color                        Color
	indicator_border_status_bar_background bool = true
	tab_index                              int
	aria_label                             string = 'Language Servers'
	tooltip_title                          string = 'Language Servers'
	tooltip_action                         string = 'lsp_tool::ToggleMenu'
	description                            string
	is_via_ssh                             bool
}

pub struct UserGlobalLspSettings {
pub mut:
	button ?bool
}

pub struct UserSettings {
pub mut:
	global_lsp_settings []UserGlobalLspSettings
}

pub struct HideStatusItem {
pub:
	apply fn (mut UserSettings) = hide_lsp_setting
}
