// SPDX-License-Identifier: Apache-2.0
// Translated from Zed crates/gpui_linux/src/linux/wayland/client.rs.
module waylandclient

import sync.arc

pub const min_keycode = u32(8)
pub const frame_retry_interval_us = u64(16_667)
pub const wl_data_device_manager_version = u32(3)
pub const file_list_mime_type = 'text/uri-list'
pub const text_mime_types = ['text/plain;charset=utf-8', 'UTF8_STRING', 'text/plain']

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

pub struct ImeCursorRectangle {
pub:
	x      int
	y      int
	width  int
	height int
}

pub struct Modifiers {
pub:
	shift    bool
	control  bool
	alt      bool
	function bool
	platform bool
}

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum TouchPhase {
	started
	moved
	ended
}

pub enum AxisSource {
	wheel
	finger
	continuous
	wheel_tilt
}

pub enum Axis {
	vertical
	horizontal
}

pub enum CursorStyle {
	arrow
	ibeam
	pointing_hand
	crosshair
	closed_hand
	open_hand
	resize_left_right
	resize_up_down
	other
}

pub enum SerialKind {
	mouse_enter
	mouse_press
	key_press
	input_method
	data_device
}

pub struct ActivationContext implements Owned {
pub:
	serial   u32
	surfaces []Native
}

pub struct ActivationContexts implements Owned {
pub:
	values []ActivationContext
}

pub struct SerialTracker implements Owned {
pub mut:
	values         [5]u32
	selection      ?u32
	latest_surface []Native
}

pub struct Keystroke implements IClone {
pub mut:
	key       string
	key_char  []string
	modifiers Modifiers
}

pub enum InputKind {
	mouse_move
	mouse_exit
	mouse_down
	mouse_up
	scroll_pixels
	scroll_lines
	key_down
	key_up
	modifiers_changed
	pinch
	file_entered
	file_pending
	file_exited
	file_submit
	file_ended
}

pub struct Input implements IClone {
pub mut:
	kind                   InputKind
	position               Point
	delta                  Point
	zoom_delta             f32
	button                 ?MouseButton
	modifiers              Modifiers
	capslock               bool
	click_count            u64
	first_mouse            bool
	phase                  TouchPhase = .moved
	keystroke              Keystroke
	held                   bool
	prefer_character_input bool
	paths                  []string
}

pub enum ImeKind {
	delete_text
	set_marked_text
	insert_text
	unmark_text
}

pub struct ImeInput implements IClone {
pub:
	kind ImeKind
	text string
}

pub enum NativeKind {
	connection
	queue
	registry
	seat
	compositor
	shm
	wm_base
	activation
	cursor_shape_manager
	data_device_manager
	primary_manager
	viewporter
	fractional_manager
	decoration_manager
	layer_shell
	blur_manager
	background_effects_manager
	text_input_manager
	gesture_manager
	dialog
	system_bell
	pointer
	keyboard
	cursor_shape_device
	data_device
	primary_device
	text_input
	pinch
	output
	surface
	window
	cursor
	clipboard
	common
	executor
	loop_handle
	registration
	frame_ping
	token
	data_offer
	primary_offer
	data_source
	primary_source
	pipe_read
	pipe_write
	read_task
	keymap
	compose
	context
	dmabuf
	feedback
	identifier_task
	gpu_context
	gpu_hint
	callback
	other
}

pub struct Native implements Owned, IClone, Drop {
pub:
	id      u64
	kind    NativeKind
	version u32
mut:
	resource arc.Arc[NativeResource]
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) = missing_native_release
}

pub struct NativeList implements Owned {
pub mut:
	values []Native
}

pub struct GlobalAdvert implements IClone {
pub:
	name           u32
	interface_name string
	version        u32
}

pub struct GraphicalEnvironment implements IClone {
pub:
	wayland_display  []string
	xdg_runtime_dir  []string
	activation_token []string
	variables        map[string]string
}

pub struct Output implements IClone {
pub mut:
	id                  u64
	name                []string
	scale               int = 1
	bounds              Bounds
	subpixel            ?u32
	refresh_interval_ns ?u64
}

pub struct InProgressOutput implements IClone {
pub mut:
	name                []string
	scale               ?int
	position            ?Point
	dimensions          []Point
	subpixel            ?u32
	refresh_interval_ns ?u64
}

pub struct Outputs implements Owned {
pub:
	values []Output
}

pub struct Displays implements Owned {
pub:
	values []Display
}

pub struct Display implements IClone {
pub:
	id                  u64
	name                []string
	bounds              Bounds
	refresh_interval_ns ?u64
}

pub struct Globals implements IClone {
pub mut:
	handles    map[int]Native
	executor   []Native
	queue      []Native
	frame_ping []Native
}

pub enum WindowKind {
	normal
	anchored_popup
	other
}

pub struct WindowParams implements IClone {
pub:
	kind          WindowKind
	parent_handle u64
	grab          bool
	display_id    ?u64
	opaque        []string
}

pub struct WindowSnapshot implements IClone {
pub:
	handle   u64
	blocked  bool
	scale    int = 1
	ime_area ?Bounds
	toplevel bool
}

pub enum ComposeStatus {
	nothing
	composing
	composed
	cancelled
}

pub struct KeyInfo implements IClone {
pub:
	keysym   u64
	modifier bool
	key      string
	key_char []string
	dead_key []string
}

pub struct ComposeInfo implements IClone {
pub:
	status      ComposeStatus
	text        []string
	keysym_name []string
}

pub enum NativeOp {
	connect_socket
	connection_from_socket
	registry_init
	bind_global
	frame_ping
	cursor_new
	clipboard_new
	roundtrip
	register_frame
	register_portal
	register_connection
	unregister_source
	fd_get_flags
	fd_set_flags
	inherit_socket
	environment_get
	environment_remove
	set_cursor_rectangle
	commit_ime
	enable_ime
	disable_ime
	content_type
	activate
	set_shape
	set_cursor_icon
	hide_cursor
	release
	destroy
	finish
	offer
	set_actions
	start_drag
	set_selection
	receive
	accept
	set_serial
	pong
	set_surface
	commit_token
	get_data_device
	get_primary_device
	get_keyboard
	get_pointer
	get_cursor_shape
	get_pinch
	get_text_input
	create_data_source
	create_primary_source
	create_token
	window_new
	window_snapshot
	window_surface
	native_alive
	path_to_uri
	uri_to_path
	window_input
	window_ime
	set_focused
	set_hovered
	frame_fired
	scheduled_frame
	retry_frame
	surface_event
	xdg_surface_event
	toplevel_event
	layer_surface_event
	popup_event
	fractional_event
	decoration_event
	output_changed
	close_window
	common_take_callback
	common_has_callback
	common_set_text_scale
	dispatch_pending
	common_restore_callback
	common_callback
	common_set_appearance
	common_set_button_layout
	common_text_scale
	cursor_theme
	cursor_size
	set_appearance
	set_button_layout
	parse_button_layout
	keymap_context
	keymap_from_fd
	keymap_state
	compose_state
	keymap_layout
	keymap_key
	keymap_modifiers
	compose_feed
	compose_reset
	compose_info
	clipboard_set
	clipboard_set_primary
	clipboard_read
	clipboard_read_primary
	clipboard_set_offer
	clipboard_set_primary_offer
	clipboard_self_mime
	clipboard_send
	clipboard_send_primary
	clipboard_send_bytes
	pipe_new
	begin_read
	poll_read
	open_uri
	reveal_path
	begin_identifier
	poll_identifier
	gpu_connect
	gpu_registry
	gpu_bind
	gpu_feedback
	gpu_roundtrip
	gpu_hint
	gpu_context_new
	foreground_executor
	background_executor
}

pub enum CallbackKind {
	displays_changed
	keyboard_layout_change
	text_scale_factor_change
}

pub struct Request implements Owned {
pub:
	op            NativeOp
	native_kind   NativeKind
	handles       []Native
	ids           []u64
	ints          []i64
	texts         []string
	bytes         []u8
	globals       []GlobalAdvert
	environment   GraphicalEnvironment
	input         Input
	modifiers     Modifiers
	ime           ImeInput
	bounds        Bounds
	output        Output
	outputs       []Output
	params        WindowParams
	window_parent []Native
	target_output []Native
	popup_seat    []Native
	popup_serial  ?u32
	bound_globals Globals
	common        []Native
	gpu_context   []Native
	gpu_hint      []Native
	callback_kind CallbackKind
	keep_existing bool
	bool_value    bool
	position      Point
	float_value   f32
	clients       []WeakClient
	payload       ProtocolEvent
}

pub struct Reply implements Owned {
pub:
	handles       []Native
	ids           []u64
	ints          []i64
	texts         []string
	bytes         []u8
	globals       []GlobalAdvert
	pending       bool
	bool_value    bool
	optional_u64  ?u64
	optional_bool ?bool
	window        WindowSnapshot
	key           KeyInfo
	compose       ComposeInfo
	modifiers     Modifiers
	capslock      bool
	group         u32
	old_group     u32
	float_value   f32
}

pub struct Host implements IClone {
pub:
	call                     fn (&Request) !Reply   = missing_call
	schedule                 fn (Timer) !Native     = missing_schedule
	detach_drag              fn (DragRead) !        = missing_detach_drag
	log                      fn (string)            = default_log
	now_ns                   fn () u64              = default_now
	within_click_distance    fn (Point, Point) bool = missing_click_distance
	double_click_interval_ns u64                    = 400_000_000
	scroll_lines             f32                    = 3
	pipe_read_timeout_ms     u64                    = 4000
	keepers                  []Native
}

pub struct DataOffer implements IClone {
pub mut:
	inner      []Native
	mime_types []string
}

pub struct DragState implements Owned {
pub mut:
	offers              []Native
	windows             []Native
	position            Point
	uri_read_generation u64
}

pub struct DragResult implements Owned {
pub:
	windows []Native
	input   Input
}

pub enum DataSourceKind {
	clipboard
	drag
}

pub struct ExternalDrag implements Owned {
pub:
	source Native
	bytes  []u8
	window Native
}

pub struct ClickState {
pub mut:
	last_button   ?MouseButton
	last_ns       u64
	last_location Point
	count         u64
}

pub struct KeyRepeat {
pub mut:
	rate       u32 = 16
	delay_ms   u64 = 500
	current_id u64
	keycode    ?u32
}

pub enum ActivationKind {
	uri
	path
	window
}

pub struct PendingActivation implements IClone {
pub:
	kind   ActivationKind
	text   string
	window u64
}

pub struct State implements Owned {
pub mut:
	serial                    SerialTracker
	globals                   Globals
	resources                 map[int]Native
	gpu_context               []Native
	compositor_gpu            []Native
	common                    []Native
	environment               GraphicalEnvironment
	registrations             []Native
	windows                   map[u64]Native
	outputs                   map[u64]Output
	in_progress_outputs       map[u64]InProgressOutput
	wl_outputs                map[u64]Native
	output_globals            map[u32]u64
	layout                    string = 'unknown'
	keymap                    []Native
	compose                   []Native
	drag                      DragState
	external_drag             []ExternalDrag
	click                     ClickState
	repeat                    KeyRepeat
	modifiers                 Modifiers
	capslock                  bool
	axis_source               AxisSource = .wheel
	mouse_location            ?Point
	continuous_scroll_delta   ?Point
	discrete_scroll_delta     ?Point
	vertical_modifier         f32 = -1
	horizontal_modifier       f32 = -1
	scroll_event_received     bool
	enter_token               bool
	button_pressed            ?MouseButton
	mouse_focus               []Native
	keyboard_focus            []Native
	cursor_style              ?CursorStyle
	cursor_hidden             []Native
	clipboard                 []Native
	data_offers               []DataOffer
	primary_data_offer        []DataOffer
	startup_token             []string
	pre_edit_text             []string
	ime_pre_edit              []string
	composing                 bool
	last_ime_cursor_rectangle ImeCache
	ime_enabled               ?bool
	pinch_scale               f32 = 1
}

pub struct Client implements Owned, IClone, Drop {
mut:
	core arc.Arc[ClientCore]
}

pub struct WeakClient implements Owned, IClone, Drop {
mut:
	core arc.Weak[ClientCore]
}

struct ClientCore implements Owned, Drop {
mut:
	host     Host
	borrowed arc.Atomic[int]
	storage  shared ClientStorage
}

struct ClientStorage {
mut:
	states []State
}

pub struct Connection implements Owned, Drop {
pub:
	client Client
}

pub struct Clients implements Owned {
pub mut:
	values []Client
}

pub enum TimerKind {
	frame_retry
	key_repeat
}

pub struct Timer implements Owned {
pub:
	kind        TimerKind
	client      WeakClient
	surface_id  u64
	delay_ns    u64
	interval_ns u64
	repeat_id   u64
	rate        u32
	input       Input
}

pub struct TimerResult {
pub:
	repeat  bool
	next_ns u64
}

pub enum TaskStatus {
	pending
	done
	failed
}

pub struct DragRead implements Owned {
pub:
	client     WeakClient
	host       Host
	offer      Native
	window     Native
	receiver   Native
	generation u64
	position   Point
pub mut:
	status TaskStatus
}

pub struct IdentifierTask implements Owned {
pub:
	host Host
pub mut:
	surface  []Native
	receiver []Native
	result   []string
	started  bool
	status   TaskStatus
}

pub enum RegistryEventKind {
	global
	remove
	other
}

pub struct RegistryEvent implements IClone {
pub:
	kind           RegistryEventKind
	name           u32
	interface_name string
	version        u32
}

pub enum OutputEventKind {
	name
	scale
	geometry
	mode
	done
	other
}

pub struct OutputEvent implements IClone {
pub:
	kind        OutputEventKind
	text        string
	factor      int
	x           int
	y           int
	width       int
	height      int
	subpixel    ?u32
	flags_known bool
	current     bool
	refresh     int
}

pub struct ProtocolEvent implements IClone {
pub:
	kind   string
	serial u32
	values []i64
	texts  []string
}

pub enum KeyboardEventKind {
	repeat_info
	keymap
	enter
	leave
	modifiers
	key
	other
}

pub struct KeyboardEvent implements Owned {
pub:
	kind         KeyboardEventKind
	rate         int
	delay        int
	format_known bool
	format       u32
	handles      []Native
	size         u32
	surface      u64
	depressed    u32
	latched      u32
	locked       u32
	group        u32
	serial       u32
	key          u32
	state_known  bool
	pressed      bool
}

pub enum TextEventKind {
	enter
	leave
	commit_string
	preedit_string
	done
	other
}

pub struct TextEvent implements IClone {
pub:
	kind   TextEventKind
	text   []string
	serial u32
}

pub enum PointerEventKind {
	enter
	leave
	motion
	button
	axis_source
	axis
	axis_discrete
	axis_value120
	frame
	other
}

pub struct PointerEvent {
pub:
	kind     PointerEventKind
	serial   u32
	surface  u64
	x        f64
	y        f64
	button   u32
	known    bool = true
	pressed  bool
	source   AxisSource
	axis     Axis
	value    f64
	discrete int
	value120 int
}

pub enum PinchEventKind {
	begin
	update
	end
	other
}

pub struct PinchEvent {
pub:
	kind  PinchEventKind
	scale f64
}

pub enum DataDeviceEventKind {
	data_offer
	selection
	enter
	motion
	leave
	drop
	other
}

pub struct DataDeviceEvent implements Owned {
pub:
	kind    DataDeviceEventKind
	offers  []Native
	serial  u32
	surface u64
	x       f64
	y       f64
}

pub enum SourceEventKind {
	send
	cancelled
	dnd_finished
	other
}

pub struct SourceEvent implements Owned {
pub:
	kind      SourceEventKind
	mime_type string
	fd        []Native
}

pub enum PrimaryEventKind {
	data_offer
	selection
	other
}

pub struct PrimaryEvent implements Owned {
pub:
	kind   PrimaryEventKind
	offers []Native
}

pub enum PortalEventKind {
	appearance
	button_layout
	cursor_theme
	cursor_size
	text_scale
}

pub struct PortalEvent implements IClone {
pub:
	kind  PortalEventKind
	text  string
	value f32
}

pub struct AttachOptions implements Owned {
pub:
	handle           Native
	common           Native
	environment      GraphicalEnvironment
	inherited        []Native
	activation_token []string
	host             Host
}

pub struct OptionalHandle {
pub:
	value ?u64
}

pub struct WeakNative implements Owned, IClone, Drop {
pub:
	id      u64
	kind    NativeKind
	version u32
mut:
	resource arc.Weak[NativeResource]
}

pub struct ImeCache {
pub mut:
	value ?ImeCursorRectangle
}
