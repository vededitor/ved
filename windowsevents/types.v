module windowsevents

import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct DevicePoint {
pub:
	x int
	y int
}

struct OptionalPoint {
	value ?DevicePoint
}

struct KeyEvent {
	present bool
	input   Input
}

struct ParsedKey {
	present                bool
	keystroke              Keystroke
	prefer_character_input bool
}

struct ProcessedKey {
	key_char               ?string
	prefer_character_input bool
}

struct WideString {
	present bool
	wide    []u16
}

pub struct DeviceSize {
pub:
	width  int
	height int
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Rect {
pub:
	left   int
	top    int
	right  int
	bottom int
}

pub struct Display {
pub:
	id     u64
	handle u64
	bounds Bounds
}

pub struct TextRange {
pub:
	start u64
	end   u64
}

pub struct Modifiers {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Capslock {
pub:
	on bool
}

pub struct Keystroke implements IClone {
pub:
	modifiers Modifiers
	key       string
	key_char  ?string
}

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum InputKind {
	mouse_move
	mouse_down
	mouse_up
	scroll
	key_down
	key_up
	modifiers_changed
}

pub struct Input implements IClone {
pub:
	kind                   InputKind
	position               Point
	pressed_button         ?MouseButton
	button                 MouseButton
	modifiers              Modifiers
	capslock               Capslock
	click_count            u32
	first_mouse            bool
	delta                  Point
	keystroke              Keystroke
	is_held                bool
	prefer_character_input bool
	touch_moved            bool = true
	source_pointer         bool = true
}

pub enum Visibility {
	visible
	hidden
}

pub enum Appearance {
	light
	dark
	vibrant_light
	vibrant_dark
}

pub enum WindowControlArea {
	drag
	close
	max
	min
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
}

pub struct FrameSignal {
pub:
	at     i64
	source FrameRequestSource
}

pub struct RequestFrameOptions {
pub:
	require_presentation bool
	force_render         bool
	signal_at            ?i64
	signal_source        FrameRequestSource
}

pub struct Handled {
pub:
	is_handled bool
	value      i64
}

fn done(value i64) Handled { return Handled{ is_handled: true, value: value } }

fn unhandled() Handled { return Handled{} }

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing windowsevents native resource release dependency') }
}

@[markused]
fn (mut resource NativeResource) drop() {
	if resource.released { return }
	resource.released = true
	resource.release(resource.id)
}

pub struct NativeHandle {
pub:
	resource NativeResource
	raw      u64
}

pub fn (handle &NativeHandle) id() u64 {
	return if handle.raw == 0 { handle.resource.id } else { handle.raw }
}

pub enum CallbackKind {
	input
	moved
	resize
	should_close
	close
	hovered
	active
	display_changed
	appearance_changed
	visibility
	hit_test
	request_frame
}

pub struct CallbackEvent implements IClone {
pub:
	input        Input
	boolean      bool
	size         Size
	scale_factor f32
	visibility   Visibility
	frame        RequestFrameOptions
}

pub struct CallbackReply {
pub:
	present   bool
	propagate bool = true
	boolean   bool
	area      ?WindowControlArea
}

pub struct Callback {
pub:
	resource NativeResource
	invoke   fn (&NativeResource, &Window, &CallbackEvent) !CallbackReply = missing_callback
}

fn missing_callback(_ &NativeResource, _ &Window, _ &CallbackEvent) !CallbackReply {
	return error('missing windowsevents window callback dependency')
}

pub enum InputRequestKind {
	selected_text_range
	bounds_for_range
	query_accepts_text_input
	replace_text
	replace_and_mark_text
}

pub struct InputRequest implements IClone {
pub:
	kind           InputRequestKind
	range          ?TextRange
	selected_range ?TextRange
	text           string
	reversed       bool
}

pub struct InputReply {
pub:
	present  bool
	range    ?TextRange
	bounds   ?Bounds
	accepted bool
}

pub struct InputHandler {
pub:
	resource NativeResource
	call     fn (&NativeResource, &Window, &InputRequest) !InputReply = missing_input_handler
}

fn missing_input_handler(_ &NativeResource, _ &Window, _ &InputRequest) !InputReply {
	return error('missing windowsevents PlatformInputHandler dependency')
}

pub struct Config {
pub:
	hwnd              u64
	platform_window   u64
	validation_number u64
	parent_hwnd       ?u64
	hide_title_bar    bool
	is_movable        bool = true
	is_resizable      bool = true
	is_minimizable    bool = true
}

pub struct Snapshot {
pub mut:
	origin                  Point
	logical_size            Size
	scale_factor            f32 = 1
	display                 Display
	min_size                ?Size
	border_offset           DeviceSize
	mouse_position          Point
	hovered                 bool
	current_cursor          ?u64
	click_count             u32
	nc_button_pressed       ?u32
	ime_enabled             bool = true
	pending_surrogate       ?u16
	last_reported_modifiers ?Modifiers
	last_reported_capslock  ?Capslock
	last_visibility         ?Visibility
	frame_signal            ?FrameSignal
	force_render_pending    bool
	fullscreen              bool
	appearance              Appearance
	wheel_scroll_lines      u32 = 3
	wheel_scroll_chars      u32 = 3
}

struct CallbackSlot {
mut:
	owners []arc.Arc[windowsevents.Callback]
}

struct State {
mut:
	value          Snapshot
	callbacks      []CallbackSlot
	restore_frame  []arc.Arc[windowsevents.Callback]
	input_handlers []arc.Arc[windowsevents.InputHandler]
	a11y           []arc.Arc[windowsevents.NativeHandle]
	a11y_borrowed  bool
}

pub struct Window implements IClone, Drop {
	owner arc.Arc[windowsevents.WindowCell]
}

pub fn (window &Window) clone() Window { return Window{ owner: window.owner.clone() } }

pub struct SharedState implements IClone, Drop {
	coordinator        arc.Arc[windowsevents.DrawCoordinator]
	cursor_visible     arc.Arc[windowsevents.AtomicFlag]
	invalidate_devices arc.Arc[windowsevents.AtomicFlag]
}

pub fn (state &SharedState) clone() SharedState {
	return SharedState{ coordinator: state.coordinator.clone(), cursor_visible: state.cursor_visible.clone(), invalidate_devices: state.invalidate_devices.clone() }
}

pub enum DeferredKind {
	active
	display
	visibility
}

pub struct DeferredTask implements Owned {
	window    Window
	kind      DeferredKind
	activated bool
mut:
	done bool
}

pub enum NativeOp {
	def_window_proc
	monitor_from_window
	monitor_info
	new_display
	get_dpi
	get_window_rect
	is_zoomed
	is_window_enabled
	is_window_presentable
	get_focus
	show_window_async
	set_window_pos
	set_timer
	kill_timer
	validate_rect
	enable_window
	set_foreground_window
	set_capture
	release_capture
	screen_to_client
	track_mouse
	set_cursor
	get_key_state
	get_keyboard_state
	to_unicode
	get_keystroke_key
	get_system_metrics_for_dpi
	system_appearance
	read_wide_parameter
	write_minmax
	read_calc_rect
	write_calc_top
	read_rect
	post_message
	renderer_resize
	renderer_device_lost
	renderer_mark_drawable
	border_update
	click_update
	click_system_update
	system_settings_update
	configure_dwm_dark_mode
	direct_manipulation_scale
	direct_manipulation_update
	direct_manipulation_drain
	direct_manipulation_pointer
	receiver_next
	execute_runnable
	ime_get_context
	ime_release_context
	ime_composition_window
	ime_candidate_window
	ime_associate_context
	ime_notify
	ime_composition_query
	a11y_focus_events
	a11y_raise_events
	a11y_getobject
	a11y_into_result
}

pub struct NativeCall implements IClone {
pub:
	op                 NativeOp
	target             u64
	other              u64
	message            u32
	wparam             u64
	lparam             i64
	point              DevicePoint
	size               DeviceSize
	rect               Rect
	flags              u32
	count              u64
	index              u64
	integer            i64
	boolean            bool
	scale_factor       f32
	modifiers          Modifiers
	button             MouseButton
	key                u16
	scan_code          u16
	bytes              []u8
	text               string
	appearance         Appearance
	wheel_scroll_lines u32
	wheel_scroll_chars u32
}

pub struct NativeReply {
pub:
	handles            []arc.Arc[windowsevents.NativeHandle]
	integer            i64
	count              u64
	boolean            bool
	found              bool
	failed             bool
	point              DevicePoint
	size               DeviceSize
	rect               Rect
	display            Display
	text               string
	bytes              []u8
	wide               []u16
	inputs             []Input
	modifiers          Modifiers
	appearance         Appearance
	wheel_scroll_lines u32
	wheel_scroll_chars u32
}

fn (reply &NativeReply) handle() ?arc.Arc[windowsevents.NativeHandle] {
	if reply.handles.len == 0 { return none }
	return reply.handles[0].clone()
}

pub enum LogLevel {
	debug
	info
	warning
	error
}

pub struct Backend {
pub:
	resource   NativeResource
	call       fn (&NativeResource, &NativeCall) !NativeReply = missing_call
	defer_task fn (&NativeResource, DeferredTask) !           = missing_defer_task
	log        fn (&NativeResource, LogLevel, &string)        = default_log
}

fn missing_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing windowsevents native dependency: ${call.op}')
}

fn missing_defer_task(_ &NativeResource, _ DeferredTask) ! {
	return error('missing windowsevents foreground executor dependency')
}

fn default_log(_ &NativeResource, _ LogLevel, message &string) { eprintln(*message) }

struct ImeContext implements Owned, Drop {
	hwnd    u64
	himc    u64
	backend arc.Arc[windowsevents.Backend]
mut:
	released bool
}
