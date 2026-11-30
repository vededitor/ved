// SPDX-License-Identifier: Apache-2.0
// Modified V translation of the pinned GPUI macOS window implementation.
module macoswindow

import sync.arc

pub struct Point {
pub mut:
	x f64
	y f64
}

pub struct Size {
pub mut:
	width  f64
	height f64
}

pub struct Rect {
pub mut:
	origin Point
	size   Size
}

pub struct Version {
pub:
	major int
	minor int
	patch int
}

pub enum UserTabbingPreference {
	never
	always
	in_full_screen
}

pub enum WindowKind {
	normal
	floating
	popup
	anchored_popup
	dialog
}

pub enum WindowAppearance {
	light
	dark
	vibrant_light
	vibrant_dark
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
}

pub enum WindowVisibility {
	visible
	hidden
}

pub enum FrameKind {
	view
	display_link
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
	display_link
}

pub enum CursorStyle {
	arrow
	i_beam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left_right
	resize_up_down
	resize_left
	resize_right
	resize_column
	resize_row
	resize_up
	resize_down
	resize_up_left_down_right
	resize_up_right_down_left
	i_beam_vertical
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub enum MouseButton {
	left
	right
	middle
	navigate_back
	navigate_forward
}

pub enum InputKind {
	key_down
	key_up
	mouse_down
	mouse_up
	mouse_move
	mouse_pressure
	mouse_exited
	scroll
	pinch
	modifiers_changed
	file_drop
	other
}

pub enum FileDropKind {
	entered
	pending
	submit
	exited
	ended
}

pub enum PromptLevel {
	critical
	warning
	info
}

pub enum DragContext {
	outside_application
	within_application
	other
}

@[flag]
pub enum DragOperation {
	copy
	move
}

@[flag]
pub enum WindowStyle {
	titled
	closable
	miniaturizable
	resizable
	full_size_content_view
	nonactivating_panel
	full_screen
}

pub struct Modifiers {
pub mut:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct KeyStroke implements IClone {
pub:
	key       string
	key_char  []string
	modifiers Modifiers
}

pub struct InputEvent implements Owned, IClone {
pub mut:
	kind                   InputKind = .other
	keystroke              KeyStroke
	is_held                bool
	prefer_character_input bool
	position               Point
	button                 ?MouseButton
	pressed_button         ?MouseButton
	modifiers              Modifiers
	capslock               bool
	click_count            int
	first_mouse            bool
	file_drop              FileDropKind
	paths                  []string
	native_payload         []u8
}

pub struct TextRange {
pub:
	location u64
	length   u64
	valid    bool = true
}

pub fn invalid_range() TextRange { return TextRange{ valid: false } }

pub struct TrafficLightFrames {
pub mut:
	titlebar Rect
	close    Rect
	minimize Rect
	zoom     Rect
}

pub struct TrafficLightButtons implements Owned, IClone {
pub:
	close    NativeHandle
	minimize NativeHandle
	zoom     NativeHandle
}

pub struct SimpleFullscreenState {
pub:
	frame  Rect
	bounds Rect
	style  WindowStyle
}

pub struct SimpleFullscreenPlan {
pub:
	entering     bool
	screen_frame Rect
	saved        SimpleFullscreenState
}

pub struct WindowBounds {
pub:
	fullscreen bool
	bounds     Rect
}

pub struct Titlebar implements IClone {
pub:
	title                  []string
	appears_transparent    bool
	traffic_light_position ?Point
}

pub struct WindowParams implements IClone {
pub:
	bounds                 Rect
	titlebar               []Titlebar
	kind                   WindowKind
	is_movable             bool = true
	app_owns_titlebar_drag bool
	is_resizable           bool = true
	is_minimizable         bool = true
	focus                  bool = true
	show                   bool = true
	display_id             ?u32
	window_min_size        ?Size
	tabbing_identifier     []string
	use_display_p3         bool
}

pub struct Screen implements IClone {
pub:
	object         []NativeHandle
	display_id     ?u32
	frame          Rect
	display_bounds Rect
	is_primary     bool
	is_main        bool
}

pub struct SystemWindowTab implements IClone {
pub:
	handle u64
	title  string
}

pub struct NativeWindowRecord implements IClone {
pub:
	object      NativeHandle
	handle      u64
	gpui_window bool
	gpui_panel  bool
	title       string
}

pub struct FrameOptions {
pub:
	signal_at ?i64
	source    FrameRequestSource = .native_callback
}

pub struct Scene implements IClone {
pub:
	payload []u8
}

pub struct ExternalPath implements IClone {
pub:
	bytes        []u8
	is_directory bool
	extension    []string
}

pub struct DragImageProvider implements IClone {
pub:
	directory bool
	extension []string
}

pub struct PromptButton implements IClone {
pub:
	label  string
	cancel bool
}

pub struct AttributedSubstring implements Owned, IClone {
pub:
	object       NativeHandle
	actual_range ?TextRange
}

pub enum CallbackKind {
	request_frame
	input
	active
	visibility
	resize
	moved
	display_changed
	should_close
	close
	appearance_changed
	move_tab
	merge_all
	select_next_tab
	select_previous_tab
	toggle_tab_bar
	hit_test_native_view
	native_view_focused
	key_down_before_native_view
	a11y_activation
	a11y_action
}

pub struct CallbackEvent implements IClone {
pub:
	kind       CallbackKind
	input      InputEvent
	boolean    bool
	visibility WindowVisibility
	size       Size
	scale      f32
	frame      FrameOptions
	point      Point
	id         u64
	payload    []u8
}

pub struct CallbackReply implements IClone {
pub:
	propagate bool = true
	boolean   bool
	present   bool
	id        u64
	payload   []u8
}

pub struct Callback implements Owned, IClone {
pub:
	owner NativeHandle
	call  fn (u64, &CallbackEvent) !CallbackReply @[required]
}

pub struct CallbackSlot implements IClone {
mut:
	values []Callback
}

pub enum InputOperation {
	marked_range
	selected_range
	bounds_for_range
	replace_text
	replace_and_mark
	unmark
	text_for_range
	character_index
	prefers_ime
	apple_press_and_hold
}

pub struct InputRequest implements IClone {
pub:
	operation      InputOperation
	range          TextRange = TextRange{ valid: false }
	selected_range TextRange = TextRange{ valid: false }
	text           string
	point          Point
}

pub struct InputReply implements IClone {
pub:
	present        bool
	range          TextRange = TextRange{ valid: false }
	adjusted_range TextRange = TextRange{ valid: false }
	text           string
	bounds         Rect
	boolean        bool
	index          u64
}

pub struct InputHandler implements Owned, IClone {
pub:
	owner NativeHandle
	call  fn (u64, &InputRequest) !InputReply @[required]
}

// Native reads and mutations have a typed payload. Names are the exact external
// selector/function contracts, never an interpreter for source-local decisions.
pub enum NativeDomain {
	cocoa
	renderer
	display_link
	native_views
	platform
	a11y
	clock
}

pub struct NativeCall implements Owned, IClone {
pub:
	domain  NativeDomain
	name    string
	target  u64
	objects []NativeHandle
pub mut:
	state []WindowRef
pub:
	callbacks      []Callback
	weak_states    []WeakWindow
	style          WindowStyle
	prompt_senders []PromptSender
	strings        []string
	integers       []i64
	numbers        []f64
	booleans       []bool
	bytes          []u8
	rect           Rect
	point          Point
	size           Size
	range          TextRange
	input          InputEvent
	scene          Scene
	drag_images    []DragImageProvider
}

pub struct NativeReply implements Owned, IClone {
pub:
	present       bool
	boolean       bool
	integer       i64
	number        f64
	text          string
	bytes         []u8
	rect          Rect
	point         Point
	size          Size
	range         TextRange
	input         []InputEvent
	objects       []NativeHandle
	screens       []Screen
	windows       []NativeWindowRecord
	states        []WindowRef
	strings       []string
	signal_at     ?i64
	signal_source FrameRequestSource = .native_callback
	appearance    WindowAppearance
	flags         []bool
	style         WindowStyle
}

pub struct Host implements IClone {
pub:
	call     fn (&NativeCall) !NativeReply = missing_native_call
	schedule fn (Task) !                   = missing_schedule
	log      fn (string, string)           = default_log
}

pub struct AppState {
mut:
	fullscreen_window_count               u64
	saved_presentation_options            u64
	restores_workspace_default_registered bool
}

pub struct RuntimeCore implements Owned {
	host Host
	app  shared AppState
}

pub struct Runtime implements Owned, IClone, Drop {
	core arc.Arc[RuntimeCore]
}

pub struct WindowState implements Owned {
mut:
	handle                              u64
	native_window_id                    u64
	native_view_id                      u64
	native_window                       []NativeHandle
	native_view                         []NativeHandle
	renderer                            []NativeHandle
	blurred_view                        []NativeHandle
	background                          BackgroundAppearance = .opaque
	cursor                              CursorStyle          = .arrow
	cursor_visible                      []arc.Atomic[bool]
	frame_kind                          FrameKind
	frame_source                        []NativeHandle
	callbacks                           []CallbackSlot
	last_visibility                     ?WindowVisibility
	input_handler                       []InputHandler
	last_key_equivalent                 []InputEvent
	last_left_mouse_down_event          []NativeHandle
	synthetic_drag_counter              u64
	traffic_light_position              ?Point
	native_titlebar_visible             bool = true
	traffic_light_frames                ?TrafficLightFrames
	pre_fullscreen_traffic_light_frames ?TrafficLightFrames
	transparent_titlebar                bool
	previous_modifiers_changed_event    []InputEvent
	keystroke_for_do_command            []KeyStroke
	do_command_handled                  ?bool
	external_files_dragged              bool
	first_mouse                         bool
	app_owns_titlebar_drag              bool
	fullscreen_restore_bounds           Rect
	is_exiting_fullscreen               bool
	simple_fullscreen_state             ?SimpleFullscreenState
	activated_least_once                bool
	accesskit_adapter                   []NativeHandle
	sheet_parent                        []NativeHandle
	destroyed                           bool
}

pub struct WindowCore implements Owned, Drop {
	runtime Runtime
	closed  arc.Atomic[bool]
	state   shared WindowState
}

pub struct WindowRef implements Owned, IClone, Drop {
	core arc.Arc[WindowCore]
}

pub struct WeakWindow implements Owned, IClone, Drop {
	core arc.Weak[WindowCore]
}

pub struct MacWindow implements Owned, Drop {
pub:
	state WindowRef
}

pub struct StateIvar implements Owned {
mut:
	state []WindowRef
}

pub enum TaskKind {
	resize
	merge_windows
	move_tab
	prompt
	activate
	attention
	palette
	zoom
	fullscreen
	simple_fullscreen
	update_ime
	titlebar_double_click
	report_visibility
	report_display_changed
	report_activation
	synthetic_drag
	teardown
}

pub struct Task implements Owned, IClone {
pub:
	kind           TaskKind
	runtime        Runtime
	state          []WindowRef
	weak           []WeakWindow
	targets        []NativeHandle
	closed         []arc.Atomic[bool]
	prompt_senders []PromptSender
	strings        []string
	integers       []i64
	booleans       []bool
	size           Size
	input          InputEvent
	delay_ms       int
}

pub struct FrameWaker implements Owned, IClone {
pub:
	runtime Runtime
	link    WeakNativeHandle
}
