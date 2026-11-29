// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Typed host boundary for GPUI, project, database, platform and transport modules.
// An effect is a request, never evidence that the host operation succeeded.
pub struct HostEffect implements IClone {
pub mut:
	kind   string
	target u64
	values map[string]string
}

pub struct HostTask implements IClone {
pub mut:
	id        u64
	kind      string
	complete  bool
	cancelled bool
	error     string
}

pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Size {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	x      f32
	y      f32
	width  f32
	height f32
}

pub fn (b Bounds) contains(p Point) bool {
	return p.x >= b.x && p.y >= b.y && p.x < b.x + b.width && p.y < b.y + b.height
}

pub struct Tiling {
pub mut:
	top    bool
	right  bool
	bottom bool
	left   bool
}

pub struct Corners {
pub mut:
	top_left     bool = true
	top_right    bool = true
	bottom_left  bool = true
	bottom_right bool = true
}

pub struct CornerRadii {
pub mut:
	top_left     f32
	top_right    f32
	bottom_left  f32
	bottom_right f32
}

pub enum ResizeEdge {
	top
	right
	bottom
	left
	top_left
	top_right
	bottom_left
	bottom_right
}

pub struct Window implements IClone {
pub mut:
	id                  u64
	workspace_id        u64
	active              bool
	focus_id            u64
	focus_ancestors     map[u64]u64
	focus_order         []u64
	title               string
	document_path       ?string
	edited              bool
	bounds              Bounds
	fullscreen          bool
	maximized           bool
	display_uuid        ?string
	native_state        ?string
	removed             bool
	a11y_active         bool
	resizable           bool = true
	client_decorations  bool
	tiling              Tiling
	client_inset        f32
	client_corner_radii CornerRadii
	mouse_position      Point
	resize_edge         ?ResizeEdge
	cursor_style        string = 'arrow'
	multi_workspace     bool   = true
}

pub fn (w &Window) contains_focus(ancestor u64) bool {
	if ancestor == 0 { return false }
	mut current := w.focus_id
	mut seen := map[u64]bool{}
	for current != 0 && current !in seen {
		if current == ancestor { return true }
		seen[current] = true
		current = w.focus_ancestors[current]
	}
	return false
}

pub fn (mut w Window) focus(id u64) { w.focus_id = id }

pub fn (mut w Window) advance_focus(forward bool) {
	if w.focus_order.len == 0 { return }
	index := w.focus_order.index(w.focus_id)
	mut next := 0
	if index >= 0 {
		next = if forward {
			(index + 1) % w.focus_order.len
		} else {
			(index + w.focus_order.len - 1) % w.focus_order.len
		}
	}
	w.focus_id = w.focus_order[next]
}

pub struct Element implements IClone {
pub mut:
	kind       string
	id         string
	text       string
	children   []Element
	properties map[string]string
}

pub fn element(kind string, id string) Element { return Element{ kind: kind, id: id } }

pub fn (mut e Element) prop(key string, value string) { e.properties[key] = value }

pub fn (mut e Element) child(value Element) { e.children << value }

pub struct WorkspaceNotification implements IClone {
pub mut:
	id       string
	view_id  u64
	message  string
	severity string
}

pub struct ModalState implements IClone {
pub mut:
	id              u64
	kind            string
	dismiss_allowed bool = true
	dismiss_pending bool
}

pub struct WorkspaceUiState implements IClone {
pub mut:
	active_modal           ?ModalState
	stashed_modal          ?ModalState
	status_toast           ?u64
	action_callbacks       map[string]string
	action_renderers       []string
	restricted_paths       []string
	connection_identity    ?string
	trust_check_generation u64
	trust_check_task       ?u64
	inherited_restrictions map[u64]RestrictedWorktrees
	deferred_picker        bool
	clone_requests         map[u64]CloneItemRequest
	open_items_request     ?PendingOpenItems
}

pub struct CloneItemRequest implements IClone {
pub mut:
	source_item_id      u64
	destination_pane_id u64
	focus_destination   bool
}

pub enum BottomDockLayout {
	full
	left_aligned
	right_aligned
	contained
}

pub struct WorkspaceContext {
pub mut:
	effects                         []HostEffect
	events                          []string
	logs                            []string
	notifications                   int
	now_ms                          i64
	next_id                         u64
	app_state                       ?AppState
	active_call                     ?ActiveCall
	workspaces                      []Workspace
	windows                         []Window
	project_item_registry           ProjectItemRegistry
	followable_view_registry        FollowableViewRegistry
	serializable_item_registry      SerializableItemRegistry
	workspace_store                 WorkspaceStore
	panel_size_states               map[string]PanelSizeState
	local_open_inputs               NewLocalInputs
	persistence                     PersistenceState
	status_bar_visible              bool = true
	trust_all_worktrees             bool
	default_open_new_window         bool
	can_select_mixed_files_and_dirs bool   = true
	window_title_format             string = r'${fileName}${separator}${projectName}${separator}${appName}'
	window_title_separator          string = ' — '
	default_window_title_format     string = r'${projectName}'
	app_name                        string = 'Zed'
	platform_os                     string = 'linux'
	keyboard_layout                 string
	display_ids                     []string
	bounds_env_override             bool
	window_size_env                 string
	window_position_env             string
	active_window_id                ?u64
	tab_group_next                  map[u64]u64
	tab_group_previous              map[u64]u64
	ui_font_size                    f32 = 14
	centered_left_padding           ?f32
	centered_right_padding          ?f32
	bottom_dock_layout              BottomDockLayout
	zoomed_padding                  bool   = true
	show_edit_predictions           bool   = true
	theme_mode                      string = 'system'
	theme_appearance                string = 'dark'
	agent_cursor_color              string = '#a38bff'
	participant_colors              []string
	all_file_databases_failed       bool
	active_drag                     bool
	propagation_stopped             bool
	first_paint                     bool = true
	home_dir                        ?string
	legacy_kvp                      map[string]string
	resize_edge                     ?ResizeEdge
	released_view_ids               map[u64]bool
	database_errors                 map[string]string
	deferred_workspace_callbacks    map[u64]DeferredWorkspaceCallback
}

pub fn (mut cx WorkspaceContext) emit(kind string, target u64, values map[string]string) {
	cx.effects << HostEffect{ kind: kind, target: target, values: values.clone() }
}

pub fn (mut cx WorkspaceContext) notify() { cx.notifications++ }

pub fn (mut cx WorkspaceContext) allocate_id() u64 {
	cx.next_id++
	return cx.next_id
}

pub fn (mut cx WorkspaceContext) log_error(message string) { cx.logs << message }

pub fn (cx &WorkspaceContext) workspace_index(id u64) int {
	for i, w in cx.workspaces { if w.id == id { return i } }
	return -1
}

pub fn (cx &WorkspaceContext) window_index(id u64) int {
	for i, w in cx.windows { if w.id == id { return i } }
	return -1
}
