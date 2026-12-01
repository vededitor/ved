// SPDX-License-Identifier: Apache-2.0
// Translated from Zed crates/gpui_linux/src/linux/x11/client.rs.
module x11client

import sync.arc

pub const xinput_all_devices = u16(0)
pub const xinput_all_device_groups = u16(1)
pub const gpui_x11_scale_factor_env = 'GPUI_X11_SCALE_FACTOR'
pub const scroll_lines = f32(3)

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	width  f32
	height f32
}

pub struct Modifiers implements Copy {
pub:
	shift    bool
	control  bool
	alt      bool
	platform bool
	function bool
}

pub enum MouseButton {
	left
	middle
	right
	back
	forward
}

pub enum TouchPhase {
	started
	moved
	ended
}

pub enum CursorStyle {
	arrow
	ibeam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left
	resize_right
	resize_left_right
	resize_up
	resize_down
	resize_up_down
	resize_up_left_down_right
	resize_up_right_down_left
	resize_column
	resize_row
	ibeam_cursor_for_vertical_layout
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub enum Visibility {
	unobscured
	partially_obscured
	fully_obscured
}

pub enum WindowVisibility {
	hidden
	visible
}

pub struct Keystroke implements IClone {
pub mut:
	key       string
	key_char  []string
	modifiers Modifiers
}

pub enum InputKind {
	key_down
	key_up
	modifiers_changed
	mouse_down
	mouse_up
	mouse_move
	mouse_exit
	scroll
	pinch
	file_pending
	file_entered
	file_exited
	file_submit
}

pub struct Input implements IClone {
pub mut:
	kind                   InputKind
	position               Point
	delta                  Point
	zoom_delta             f32
	modifiers              Modifiers
	capslock               bool
	button                 ?MouseButton
	click_count            u64
	first_mouse            bool
	phase                  TouchPhase = .moved
	keystroke              Keystroke
	held                   bool
	prefer_character_input bool
	paths                  []string
}

pub enum NativeKind {
	service
	connection
	common
	loop_handle
	executor
	gpu_context
	gpu_hint
	xkb_context
	xkb_keymap
	xkb_state
	compose
	resource_database
	cursor_handle
	clipboard
	xim_client
	xim_handler
	window
	cursor
	pixmap
	registration
	callback
	display
	screen_capture_receiver
	descriptor
}

pub struct Native implements Owned, IClone, Drop {
pub:
	id   u64
	kind NativeKind
mut:
	resource arc.Arc[NativeResource]
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) = missing_release
mut:
	parents []Native
}

pub struct NativeList implements Owned {
pub mut:
	values []Native
}

pub struct GraphicalEnvironment implements IClone {
pub:
	x11_display      []string
	activation_token []string
	wayland_display  []string
	variables        map[string]string
	opaque           []Native
}

pub struct ClipboardItem implements IClone {
pub:
	text     []string
	metadata string
	opaque   []Native
}

pub struct ClipboardItems implements Owned {
pub mut:
	values []ClipboardItem
}

pub struct Atoms implements Copy {
pub:
	wm_delete_window         u32 = 1
	net_wm_sync_request      u32 = 2
	xdnd_enter               u32 = 3
	xdnd_leave               u32 = 4
	xdnd_position            u32 = 5
	xdnd_drop                u32 = 6
	xdnd_selection           u32 = 7
	xdnd_data                u32 = 8
	xdnd_type_list           u32 = 9
	xdnd_finished            u32 = 10
	xdnd_status              u32 = 11
	xdnd_action_copy         u32 = 12
	xdnd_aware               u32 = 13
	xa_atom                  u32 = 14
	net_supported            u32 = 15
	gtk_frame_extents        u32 = 16
	net_client_list_stacking u32 = 17
	text                     u32 = 18
	string_atom              u32 = 19
	utf8_string              u32 = 20
	text_plain               u32 = 21
	text_plain_utf8          u32 = 22
	text_uri_list            u32 = 23
}

pub struct Screen implements Copy {
pub:
	root u32
}

pub struct Fp3232 implements Copy {
pub:
	integral i32
	frac     u32
}

pub struct ScrollData implements Copy {
pub:
	number     u16
	horizontal bool
	increment  Fp3232
}

pub enum DeviceType {
	slave_pointer
	master_pointer
	keyboard
	other
}

pub struct DeviceInfo implements IClone {
pub:
	device_id   u16
	device_type DeviceType
	scroll      []ScrollData
}

pub struct PointerDeviceState implements Copy, IClone {
pub mut:
	horizontal ScrollAxisState
	vertical   ScrollAxisState
}

pub struct ScrollAxisState implements Copy, IClone {
pub mut:
	valuator_number ?u16
	multiplier      f32
	scroll_value    ?f32
}

pub struct Pointers implements Owned {
pub mut:
	values map[u16]PointerDeviceState
	valid  bool
}

pub struct ModeInfo implements Copy {
pub:
	id        u32
	dot_clock u32
	htotal    u16
	vtotal    u16
}

pub struct Monitor implements Copy {
pub:
	width     u32
	height    u32
	width_mm  u64
	height_mm u64
	primary   bool
}

pub struct CrtcInfo implements IClone {
pub:
	id      u32
	mode    u32
	width   u32
	height  u32
	outputs []u32
}

pub struct OutputInfo implements Copy {
pub:
	id        u32
	connected bool
	mm_width  u32
	mm_height u32
	crtc      u32
}

pub struct WindowSnapshot implements IClone {
pub:
	handle       u64
	blocked      bool
	should_close bool
	ime_area     []Bounds
}

pub struct WindowRef implements IClone {
pub mut:
	window          Native
	refresh_state   RefreshState
	last_visibility Visibility
	is_mapped       bool
}

pub enum RefreshKind {
	absent
	hidden
	periodic
}

pub struct RefreshState implements IClone {
pub mut:
	kind    RefreshKind
	rate_us u64
	token   []Native
}

pub struct Xdnd implements Copy {
pub mut:
	other_window u32
	drag_type    u32
	retrieved    bool
	position     Point
}

pub enum EventKind {
	other
	expose
	key_release
	key_press
	xkb_new_keyboard
	xkb_map
	xkb_state
	unmap
	map
	visibility
	client_message
	selection
	configure
	property
	focus_in
	focus_out
	button_press
	button_release
	motion
	enter
	leave
	hierarchy
	device_changed
	pinch_begin
	pinch_update
	pinch_end
}

pub struct Event implements IClone {
pub:
	kind             EventKind
	window           u32
	detail           u32
	time             u32
	state            u16
	data             [5]u32
	message_type     u32
	visibility       Visibility
	position         Point
	width            u32
	height           u32
	event_x          i32
	event_y          i32
	modifiers        Modifiers
	pointer_emulated bool
	button_mask      []u32
	valuator_mask    []u32
	axis_values      []Fp3232
	source_id        u16
	normal_mode      bool = true
	devices          []DeviceInfo
	scale            i32
	base_mods        u32
	latched_mods     u32
	locked_mods      u32
	base_group       i16
	latched_group    i16
	locked_group     u8
	group            u8
}

pub struct EventBatch implements Owned {
pub mut:
	values  []Event
	refresh []u32
}

pub enum PollKind {
	empty
	event
	io_error
	other_error
}

pub enum ComposeStatus {
	nothing
	composed
	composing
	cancelled
}

pub enum XimCallbackKind {
	x_event
	commit
	preedit
}

pub struct XimCallback implements IClone {
pub:
	kind   XimCallbackKind
	event  Event
	window u32
	text   string
}

pub struct XimPair implements Owned {
pub mut:
	client         []Native
	handler        []Native
	handler_window u32
	im_id          u16
	ic_id          u16
	connected      bool
}

pub struct XkbMasks implements Copy {
pub:
	depressed_mods   u32
	latched_mods     u32
	locked_mods      u32
	depressed_layout u32
	latched_layout   u32
	locked_layout    u32
	effective_layout u32
}

pub enum PortalKind {
	appearance
	button_layout
	cursor_theme
	cursor_size
	text_scale
}

pub struct PortalEvent implements IClone {
pub:
	kind  PortalKind
	text  string
	value f32
}

pub enum CallbackKind {
	x11_readable
	after_runnable
	portal
	refresh
}

pub struct Callback implements Owned, IClone, Drop {
pub:
	kind        CallbackKind
	client      WeakClient
	connection  Native
	loop_handle Native
	window      u32
	rate_us     u64
	keepers     []Native
}

pub struct TimerResult implements Copy {
pub:
	repeat  bool
	next_ns u64
}

pub struct WindowParams implements IClone {
pub:
	title  string
	bounds Bounds
	opaque []Native
}

pub struct ReadyIdentifier implements Owned {
pub:
	xid ?u64
}

pub enum NativeOp {
	connect
	prefetch_extension
	query_xinput
	query_devices
	atoms
	setup
	xkb_extension
	xkb_select_events
	new_xkb_context
	xkb_device_id
	keymap_from_device
	xkb_from_device
	compose_new
	xkb_snapshot
	xkb_new_state
	xkb_update_mask
	xkb_layout_name
	keystroke
	keysym
	is_modifier
	keysym_name
	dead_key
	compose_feed
	compose_status
	compose_utf8
	compose_keysym
	compose_reset
	resource_database
	resource_string
	resource_float
	cursor_handle_new
	clipboard_new
	xim_new
	xim_handler_new
	gpu_context_new
	extension_present
	dri3_open
	fd_metadata
	compositor_gpu_hint
	register_source
	remove_source
	common_snapshot
	common_after_runnable
	common_clear_after_runnable
	common_set_appearance
	common_set_button_layout
	parse_button_layout
	common_take_layout_callback
	common_restore_layout_callback
	invoke_callback
	flush
	poll_event
	handle_connection_error
	generate_id
	new_window
	window_snapshot
	window_input
	window_ime_delete
	window_ime_unmark
	window_ime_commit
	window_ime_preedit
	window_set_active
	window_set_hovered
	window_set_visibility
	window_set_bounds
	window_property
	window_close
	window_sync_counter
	window_refresh
	window_set_appearance
	window_set_button_layout
	intern_atom
	selection_owner
	get_property
	property32
	convert_selection
	send_event
	query_pointer
	xim_snapshot
	xim_filter
	xim_forward
	xim_create_ic
	xim_set_ic
	xim_reset_ic
	xim_set_window
	load_cursor
	cursor_names
	change_cursor
	create_pixmap
	create_cursor
	free_pixmap
	randr_version
	randr_monitors
	randr_resources
	randr_crtc_request
	randr_crtc_reply
	randr_output_primary
	randr_output_request
	randr_output_reply
	display_new
	screen_capture_sources
	open_uri
	reveal_path
	clipboard_set
	clipboard_get
	clipboard_is_owner
	env_var
	file_uri_to_path
	rust_debug_f32
	rust_display_f32
	gpui_point_debug
	parse_rust_f32
	rust_debug_string
	rust_collection_order
	log_cursor_warning
}

pub struct Request implements Owned {
pub:
	op            NativeOp
	handles       []Native
	callbacks     []Callback
	ids           []u64
	ints          []i64
	texts         []string
	bool_value    bool
	float_value   f32
	bounds        Bounds
	event         Event
	input         Input
	masks         XkbMasks
	environment   GraphicalEnvironment
	params        WindowParams
	clipboard     ClipboardItem
	visibility    WindowVisibility
	callback_kind CallbackKind
	atoms         Atoms
	clients       []WeakClient
}

pub struct Reply implements IClone {
pub mut:
	handles        []Native
	ids            []u64
	texts          []string
	bytes          []u8
	bool_value     bool
	float_value    f32
	int_value      i64
	major          u32
	minor          u32
	atoms          Atoms
	screens        []Screen
	devices        []DeviceInfo
	monitors       []Monitor
	modes          []ModeInfo
	crtc           CrtcInfo
	output         OutputInfo
	window         WindowSnapshot
	event          Event
	poll           PollKind
	xim_callbacks  []XimCallback
	connected      bool
	handled        bool
	handler_window u32
	im_id          u16
	ic_id          u16
	masks          XkbMasks
	modifiers      Modifiers
	capslock       bool
	key            Keystroke
	compose_status ComposeStatus
	point          Point
	clipboard      []ClipboardItem
	format         u8
	failure        string
}

pub enum LogLevel {
	debug
	info
	warn
	error
}

pub struct Host implements IClone {
pub:
	call                     fn (&Request) !Reply   = missing_call
	log                      fn (LogLevel, string)  = default_log
	now_ns                   fn () u64              = default_now
	within_click_distance    fn (Point, Point) bool = missing_click_distance
	double_click_interval_ns u64                    = 400_000_000
	keepers                  []Native
}

pub struct State implements Owned {
pub mut:
	environment              GraphicalEnvironment
	registrations            []Native
	connection               []Native
	loop_handle              []Native
	common                   []Native
	gpu_context              []Native
	compositor_gpu           []Native
	xkb_context              []Native
	xkb                      []Native
	compose                  []Native
	resource_database        []Native
	cursor_handle            []Native
	clipboard                []Native
	xim_client               []Native
	xim_handler              []Native
	xim_handler_window       u32
	xim_im_id                u16
	xim_ic_id                u16
	xim_connected            bool
	root_index               int
	screens                  []Screen
	atoms                    Atoms
	xkb_device_id            i32
	scale_factor             f32 = 1
	decorations_supported    bool
	supports_xinput_gestures bool
	windows                  map[u32]WindowRef
	mouse_focus              ?u32
	keyboard_focus           ?u32
	last_click_ns            u64
	last_button              ?MouseButton
	last_location            Point
	click_count              u64
	pinch_scale              f32 = 1
	modifiers                Modifiers
	capslock                 bool
	last_modifiers           Modifiers
	last_capslock            bool
	keyboard_layout          string
	pre_edit_text            []string
	pre_key_char_down        []Keystroke
	composing                bool
	cursor_styles            map[u32]CursorStyle
	cursor_cache             map[int]CursorEntry
	invisible_cursor         []Native
	cursor_hidden_window     ?u32
	pointers                 map[u16]PointerDeviceState
	clipboard_item           []ClipboardItem
	xdnd                     Xdnd
	window_history           []u64
	window_operations        []i64
}

pub struct CursorEntry implements IClone {
pub:
	values []Native
}

struct ClientStorage {
mut:
	states []State
}

struct ClientCore implements Owned, Drop {
	host Host
mut:
	storage shared ClientStorage
}

pub struct Client implements Owned, IClone, Drop {
mut:
	core arc.Arc[ClientCore]
}

pub struct WeakClient implements Owned, IClone, Drop {
mut:
	core arc.Weak[ClientCore]
}

pub struct Clients implements Owned {
pub mut:
	values []Client
}

pub struct Connection implements Owned, Drop {
pub mut:
	clients []Client
}

pub enum ErrorKind {
	xcb_connection
	xim_client
}

pub struct EventHandlerError implements IClone {
pub:
	kind             ErrorKind
	message          string
	dependency_debug string
}
