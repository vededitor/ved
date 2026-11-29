// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub const default_window_size = Size{ width: 1536, height: 1095 }
pub const default_additional_window_size = Size{ width: 900, height: 750 }

pub enum WindowBoundsKind {
	windowed
	maximized
	fullscreen
}

pub struct WindowBounds {
pub mut:
	kind   WindowBoundsKind
	bounds Bounds
}

pub enum WindowVisibility {
	visible
	hidden
}

pub enum WindowAppearance {
	light
	vibrant_light
	dark
	vibrant_dark
}

pub enum WindowBackgroundAppearance {
	opaque
	transparent
	blurred
	mica_backdrop
	mica_alt_backdrop
}

pub enum WindowDecorations {
	server
	client
}

pub struct Decorations implements IClone {
pub mut:
	// Tagged native Decorations, including tiling fields when client-drawn.
	payload string
}

pub struct WindowControls {
pub mut:
	fullscreen  bool
	maximize    bool
	minimize    bool
	window_menu bool
}

pub struct WindowInsets {
pub mut:
	safe_area    Edges
	ime          Edges
	corner_radii Corners
}

pub fn (insets WindowInsets) effective() Edges {
	return Edges{
		top:    f32_max(insets.safe_area.top, insets.ime.top)
		right:  f32_max(insets.safe_area.right, insets.ime.right)
		bottom: f32_max(insets.safe_area.bottom, insets.ime.bottom)
		left:   f32_max(insets.safe_area.left, insets.ime.left)
	}
}

pub struct TitlebarOptions implements IClone {
pub mut:
	title                  ?string
	appears_transparent    bool
	traffic_light_position ?Point
}

pub struct WindowKind implements IClone {
pub mut:
	kind string
	// Payloads for anchored popup, modal and layer-shell variants stay native.
	payload string
}

pub struct WindowOptions implements IClone {
pub mut:
	window_bounds            ?WindowBounds
	titlebar                 ?TitlebarOptions
	focus                    bool
	show                     bool
	kind                     WindowKind
	is_movable               bool
	app_owns_titlebar_drag   bool
	inactive_frame_interval  ?i64
	low_power_frame_interval ?i64
	thermal_frame_interval   ?i64
	is_resizable             bool
	is_minimizable           bool
	display_id               ?u64
	window_background        WindowBackgroundAppearance
	app_id                   ?string
	window_min_size          ?Size
	window_decorations       ?WindowDecorations
	icon                     ?u64
	tabbing_identifier       ?string
	use_display_p3           bool
}

pub struct WindowParams implements IClone {
pub mut:
	bounds                 Bounds
	titlebar               ?TitlebarOptions
	kind                   WindowKind
	is_movable             bool
	app_owns_titlebar_drag bool
	is_resizable           bool
	is_minimizable         bool
	focus                  bool
	show                   bool
	display_id             ?u64
	window_min_size        ?Size
	app_id                 ?string
	icon                   ?u64
	tabbing_identifier     ?string
	use_display_p3         bool
}

pub struct DisplaySnapshot implements IClone {
pub mut:
	id                  u64
	name                string
	bounds              Bounds
	visible_bounds      Bounds
	default_bounds      Bounds
	refresh_interval_ns ?i64
}

pub struct ActiveWindowPlacement {
pub mut:
	display_id ?u64
	bounds     WindowBounds
}

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub struct NativePowerState {
pub mut:
	thermal ThermalState
	power   PowerMode
}

// A complete, current native platform sample. The explicit available flag
// distinguishes an actual all-zero sample from an absent platform adapter.
pub struct PlatformWindowSnapshot implements IClone {
pub mut:
	available              bool
	id                     u64
	title                  string
	bounds                 Bounds
	window_bounds          WindowBounds
	inner_window_bounds    WindowBounds
	insets                 WindowInsets
	visual_viewport_bounds Bounds
	content_size           Size
	scale_factor           f32
	display_id             ?u64
	appearance             WindowAppearance
	visibility             WindowVisibility
	active                 bool
	hovered                bool
	maximized              bool
	fullscreen             bool
	simple_fullscreen      bool
	mouse_position         Point
	modifiers              Modifiers
	capslock               bool
	sprite_atlas_id        u64
	frame_waker            ?u64
	tab_bar_visible        bool
	tabbed_windows         ?[]SystemWindowTab
	controls               WindowControls
	decorations            Decorations
	native_state           ?[]u8
	gpu                    GpuSpecs
	debug_payload          string
}

pub struct CoreObserver implements IClone {
pub mut:
	id                   u64
	window_id            u64
	kind                 string
	callback_id          u64
	entity_id            ?u64
	type_key             string
	active               bool = true
	once                 bool
	retain_from_callback bool
}

pub enum FrameCallbackKind {
	registered
	notify_entity
}

pub struct FrameCallbackRecord {
pub mut:
	kind        FrameCallbackKind
	callback_id u64
	entity_id   u64
}

pub struct CoreOperation implements IClone {
pub mut:
	id          u64
	kind        string
	waiting     u64
	callback_id u64
	focus_id    ?u64
	action      ?Action
	priority    string
	payload     string
}

pub struct AsyncWindowContext implements IClone {
pub mut:
	app_id u64
	handle AnyWindowHandle
}

pub struct WindowState implements IClone {
pub mut:
	handle             AnyWindowHandle
	platform           PlatformKind
	platform_window_id u64
	removed            bool
	released           bool
	display_id         ?u64
	is_resizable       bool
	is_minimizable     bool
	last_window_bounds WindowBounds
	sprite_atlas_id    u64
	text_system_id     u64

	rem_size                 f32 = 16
	viewport_size            Size
	root_view                ?u64
	root_type_key            string
	root_type_name           string
	active                   bool
	visibility               WindowVisibility
	hovered                  bool
	needs_present            bool
	appearance               WindowAppearance
	scale_factor             f32 = 1
	focus                    ?u64
	focus_enabled            bool = true
	focus_generation         u64
	focus_lost_path          []u64
	client_inset             ?f32
	next_frame_callbacks     []FrameCallbackRecord
	input_rate_tracker       InputRateTracker
	frame_pacer              FramePacer
	deferred_force_render    bool
	inactive_frame_interval  ?i64
	low_power_frame_interval ?i64
	thermal_frame_interval   ?i64
	observer_ids             []u64
	operations               map[u64]CoreOperation
	initial_window_title     ?string
	a11y_active_flag         bool
	native_views             []u64
	next_native_view_id      u64
}

pub type NativeWindowCall = fn (request &HostRequest, mut window Window, mut cx App) !HostReply

pub struct CoreHost implements IClone {
pub mut:
	app_id                       u64
	native_window_handler        ?NativeWindowCall
	profiler_enabled             bool
	inspector_enabled            bool
	debug_assertions             bool
	platform                     PlatformKind
	skip_drawing                 bool
	accessibility_force_disabled bool
	displays                     map[u64]DisplaySnapshot
	primary_display_id           ?u64
	active_window_placement      ?ActiveWindowPlacement
	entities                     map[u64]NativeEntitySnapshot
	window_roots                 map[u64]NativeEntitySnapshot
	windows_alive                map[u64]bool
	observers                    map[u64]CoreObserver
	pending_observer_activations map[u64]u64
	default_text_style           ?TextStyle
	keymap_id                    u64
	actions_id                   u64
	text_system_id               u64
	text_rendering_mode          TextRenderingMode
	synced_animation_epoch_ns    i64
	window_profiler_ids          map[u64]u64
	deferred_operations          []CoreOperation
}

pub fn (core &CoreHost) display_snapshot(id u64) ?DisplaySnapshot {
	if display := core.displays[id] { return display.clone() }
	return none
}

pub fn (core &CoreHost) entity(id u64) ?NativeEntitySnapshot {
	if entity := core.entities[id] {
		if entity.alive { return entity.clone() }
	}
	return none
}

pub fn (core &CoreHost) observer(id u64) ?CoreObserver {
	if observer := core.observers[id] { return observer.clone() }
	return none
}

pub fn (state &WindowState) operation(id u64) ?CoreOperation {
	if operation := state.operations[id] { return operation.clone() }
	return none
}

pub fn (mut window Window) native_snapshot(mut cx App) !PlatformWindowSnapshot {
	result := cx.native_value[PlatformWindowSnapshot](HostRequest{ kind: 'platform_window.snapshot', window_id: window.window_id_value(), entity_id: window.state.platform_window_id })!
	if !result.available { return error('native platform window snapshot is unavailable') }
	return result
}

pub fn (window &Window) platform_effect(kind string, payload string, mut cx App) {
	cx.emit(HostEffect{ kind: kind, window_id: window.window_id_value(), entity_id: window.state.platform_window_id, payload: payload })
}
