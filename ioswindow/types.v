// SPDX-License-Identifier: Apache-2.0
module ioswindow

import sync.arc

pub const keyboard_dismiss_distance = f32(24)

pub struct NativePoint implements Copy {
pub:
	x f64
	y f64
}

pub struct NativeSize implements Copy {
pub:
	width  f64
	height f64
}

pub struct NativeBounds implements Copy {
pub:
	origin NativePoint
	size   NativeSize
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct PixelSize implements Copy {
pub:
	width  i32
	height i32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub struct Edges implements Copy {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct Corners implements Copy {
pub:
	top_left     f32
	top_right    f32
	bottom_right f32
	bottom_left  f32
}

pub struct WindowInsets implements Copy {
pub:
	safe_area    Edges
	ime          Edges
	corner_radii Corners
}

pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Capslock implements Copy {
pub:
	on bool
}

pub enum Visibility {
	visible
	hidden
	occluded
}

pub enum Appearance {
	light
	dark
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
}

pub enum StatusBarContentStyle {
	dark
	light
}

pub enum NativeStatusBarStyle {
	dark_content
	light_content
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub enum BackGesturePhase {
	started
	progressed
	committed
	cancelled
}

pub struct TouchEvent implements Copy {
pub:
	id                 u64
	phase              TouchPhase
	position           Point
	predicted_position ?Point
	force              ?f32
}

pub enum ScrollSource {
	pointer
	touch
}

pub enum ScrollDeltaKind {
	lines
	pixels
}

pub struct ScrollDelta implements Copy {
pub:
	kind   ScrollDeltaKind
	amount Point
}

pub struct ScrollEvent implements Copy {
pub:
	position    Point
	modifiers   Modifiers
	delta       ScrollDelta
	touch_phase TouchPhase
	source      ScrollSource
}

pub struct BackGestureEvent implements Copy {
pub:
	phase          BackGesturePhase
	start_position Point
	progress       f32
}

pub enum InputKind {
	touch
	scroll
	back_gesture
}

pub struct PlatformInput implements Copy {
pub:
	kind   InputKind
	touch  TouchEvent
	scroll ScrollEvent
	back   BackGestureEvent
}

pub struct DispatchEventResult implements Copy {
pub:
	default_prevented   bool
	propagation_stopped bool
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
}

pub struct RequestFrameOptions implements Copy {
pub:
	require_presentation bool
	force_render         bool
	signal_at            ?u64
	signal_source        FrameRequestSource
}

pub enum WindowControlArea {
	close
	minimize
	zoom
	drag
}

pub struct WindowBounds implements Copy {
pub:
	fullscreen bool = true
	bounds     Bounds
}

pub struct GpuSpecs implements Copy {
pub:
	unified_memory bool
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub struct PromptButton implements Owned {
pub:
	label string
}

pub enum TextInputStateChange {
	focus_gained
	focus_lost
	selection_changed
	content_changed
}

pub enum Autocapitalize {
	none
	words
	sentences
	characters
}

pub enum InputAction {
	unspecified
	enter
	previous
	done
	go
	next
	search
	send
}

pub struct TextInputConfiguration implements Copy {
pub:
	autocorrect    bool
	suggestions    bool
	autocapitalize Autocapitalize
	input_action   InputAction
}

pub struct WindowParams implements Owned {
pub:
	title  string
	bounds Bounds
}

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.release(lease.id)
}

pub struct NativeHandle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }

pub fn (handle &'a NativeHandle) lease['a]() &'a NativeLease { return handle.owner.get() }

pub fn (mut handle NativeHandle) drop() { handle.owner.drop() }

pub struct NativeWeak implements Owned, IClone, Drop {
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (handle &NativeHandle) downgrade() NativeWeak {
	return NativeWeak{ owner: handle.owner.downgrade() }
}

pub fn (weak &NativeWeak) clone() NativeWeak { return NativeWeak{ owner: weak.owner.clone() } }

pub fn (weak &NativeWeak) upgrade() ?NativeHandle {
	return NativeHandle{ owner: weak.owner.upgrade() or { return none } }
}

pub fn (mut weak NativeWeak) drop() { weak.owner.drop() }

pub struct NativeObjects implements Owned, Drop {
pub mut:
	values []NativeHandle
}

pub fn (mut objects NativeObjects) drop() {
	for objects.values.len > 0 {
		mut value := objects.values.pop()
		value.drop()
	}
	objects.values = []NativeHandle{}
}

pub fn (objects &NativeObjects) len() int { return objects.values.len }

pub fn (mut objects NativeObjects) pop() NativeHandle { return objects.values.pop() }

pub struct Display implements Owned, Drop {
pub:
	id     u64
	bounds Bounds
	scale  f32
mut:
	native NativeHandle @[required]
}

pub fn native_display(native NativeHandle, id u64, bounds Bounds, scale f32) Display {
	return Display{ native: native, id: id, bounds: bounds, scale: scale }
}

pub fn (mut display Display) drop() { display.native.drop() }

pub struct NativeScreen implements Owned, Drop {
pub:
	bounds NativeBounds
	scale  f64
mut:
	native NativeHandle @[required]
}

pub fn native_screen(native NativeHandle, bounds NativeBounds, scale f64) NativeScreen {
	return NativeScreen{ native: native, bounds: bounds, scale: scale }
}

pub fn (mut screen NativeScreen) drop() { screen.native.drop() }

pub struct Scene implements Owned, Drop {
mut:
	native NativeHandle @[required]
}

pub fn native_scene(handle NativeHandle) Scene { return Scene{ native: handle } }

pub fn (mut scene Scene) drop() { scene.native.drop() }

pub struct InputHandler implements Owned, Drop {
pub:
	focus_id u64
mut:
	native NativeHandle @[required]
}

pub fn input_handler(owner NativeHandle, focus_id u64) InputHandler {
	return InputHandler{ native: owner, focus_id: focus_id }
}

pub fn (handler &'a InputHandler) lease['a]() &'a NativeLease { return handler.native.lease() }

pub fn (mut handler InputHandler) drop() { handler.native.drop() }

pub struct InputHandlers implements Owned, Drop {
pub mut:
	values []InputHandler
}

pub fn (mut handlers InputHandlers) drop() {
	for handlers.values.len > 0 {
		mut handler := handlers.values.pop()
		handler.drop()
	}
	handlers.values = []InputHandler{}
}

pub fn (handlers &InputHandlers) len() int { return handlers.values.len }

pub fn (mut handlers InputHandlers) pop() InputHandler { return handlers.values.pop() }

pub enum NativeObjectKind {
	window_with_scene
	window_with_frame
	metal_view
	view_controller
	text_input_view
	scroll_recognizer
	back_recognizer
}

pub enum NativeRelation {
	layer
}

pub enum NativeCommandKind {
	set_frame
	set_contents_scale
	set_autoresizing
	set_user_interaction
	set_multiple_touch
	set_corner_configuration
	set_scroll_types
	set_allowed_touch_types
	set_cancels_touches
	add_gesture
	set_back_edge
	set_delegate
	set_controller_view
	set_root_controller
	make_key_visible
	set_alpha
	add_subview
	set_window_scene
	set_keyboard_visible
	set_input_field
	refresh_keyboard
	remove_from_superview
	request_status_bar_update
	super_layout
	super_trait_change
	state_changed
	text_configuration
}

pub enum BackEdge {
	left
	right
}

pub struct NativeCommand implements Copy {
pub:
	kind             NativeCommandKind
	bounds           NativeBounds
	scalar           f64
	enabled          bool
	flexible_width   bool
	flexible_height  bool
	all_scroll_types bool
	no_touch_types   bool
	edge             BackEdge
	focus_id         u64
	change           TextInputStateChange
	configuration    TextInputConfiguration
}

pub struct NativeSnapshot implements Copy {
pub:
	bounds                NativeBounds
	safe_area             Edges
	radii                 Corners
	responds_corner_radii bool
	right_to_left         bool
	dark_appearance       bool
	key_window            bool
	metal_layer           bool = true
	raw_view_pointer      u64
}

pub struct NativeTouch implements Copy {
pub:
	id       u64
	position Point
	phase    TouchPhase
	force    ?f32
}

pub struct KeyboardNotification implements Copy {
pub:
	has_user_info  bool
	has_frame      bool
	frame_is_value bool
	height         f32
}

pub enum KeyboardObserverKind {
	frame_change
	hide
}

pub enum LayerClass {
	ca_metal_layer
}

// Required adapters for imported UIKit, GPUI display/events/text-input, Metal,
// and application services. Decisions and window state transitions stay local.
pub interface NativeApi {
	is_main_thread(runtime &NativeHandle) bool
	main_display(runtime &NativeHandle) Display
	main_screen_display(runtime &NativeHandle) NativeScreen
	scene_display(runtime &NativeHandle, scene &NativeHandle) NativeScreen
	window_display(runtime &NativeHandle, window &NativeHandle) Display
	window_scene(runtime &NativeHandle, platform &NativeHandle) NativeObjects
	create(runtime &NativeHandle, kind NativeObjectKind, frame NativeBounds, related &[]NativeHandle) NativeHandle
	related(runtime &NativeHandle, object &NativeHandle, relation NativeRelation) NativeHandle
	snapshot(runtime &NativeHandle, object &NativeHandle) NativeSnapshot
	apply(runtime &NativeHandle, object &NativeHandle, command NativeCommand, related &[]NativeHandle)
	renderer(runtime &NativeHandle, layer &NativeHandle, transparent bool) !NativeHandle
	drawable_size(runtime &NativeHandle, renderer &NativeHandle, size PixelSize)
	draw(runtime &NativeHandle, renderer &NativeHandle, scene &Scene)
	sprite_atlas(runtime &NativeHandle, renderer &NativeHandle) NativeHandle
	set_window_reference(runtime &NativeHandle, object &NativeHandle, reference WindowReference)
	clear_window_reference(runtime &NativeHandle, object &NativeHandle)
	add_keyboard_observer(runtime &NativeHandle, kind KeyboardObserverKind, observer KeyboardObserver) NativeHandle
	remove_keyboard_observer(runtime &NativeHandle, observer &NativeHandle)
	register_window(runtime &NativeHandle, platform &NativeHandle, window WindowReference)
	unregister_window(runtime &NativeHandle, platform &NativeHandle, window &WindowReference)
	touch_id(runtime &NativeHandle, touch &NativeHandle) u64
	touch(runtime &NativeHandle, touch &NativeHandle, view &NativeHandle) NativeTouch
	scroll_event(runtime &NativeHandle, recognizer &NativeHandle, view &NativeHandle) ?ScrollEvent
	gesture_location(runtime &NativeHandle, recognizer &NativeHandle, view &NativeHandle) Point
	back_event(runtime &NativeHandle, recognizer &NativeHandle, view &NativeHandle, start Point) ?BackGestureEvent
	color_appearance_changed(runtime &NativeHandle, view &NativeHandle, previous &[]NativeHandle) bool
	log(runtime &NativeHandle, message &string)
}

pub enum CallbackKind {
	request_frame
	input
	active
	visibility
	hover
	resize
	display_changed
	moved
	should_close
	hit_test
	close
	appearance
	insets
}

pub struct CallbackEvent implements Copy {
pub:
	kind       CallbackKind
	frame      RequestFrameOptions
	input      PlatformInput
	active     bool
	visibility Visibility
	size       Size
	scale      f32
	insets     WindowInsets
}

pub struct CallbackResult implements Copy {
pub:
	dispatch     DispatchEventResult
	should_close bool
	area         ?WindowControlArea
}

pub struct Callback implements Owned, Drop {
pub:
	invoke fn (&NativeHandle, &WindowPin, &CallbackEvent) CallbackResult @[required]
mut:
	owner NativeHandle @[required]
}

pub fn callback(owner NativeHandle, invoke fn (&NativeHandle, &WindowPin, &CallbackEvent) CallbackResult) Callback {
	return Callback{ owner: owner, invoke: invoke }
}

pub fn (mut callback Callback) drop() { callback.owner.drop() }
