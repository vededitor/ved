// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui_web/src/window.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module webwindow

import sync.arc

// A native JS, DOM, WGPU or GPUI object has a real shared lease. A browser
// capture's V captures are owned by that lease, rather than a raw V capture.
pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = missing_native_release
mut:
	closures  []WindowClosure
	resources []NativeHandle
	released  bool
}

@[markused]
fn (mut lease NativeLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.release(lease.id)
	lease.closures.clear()
	lease.closures = []WindowClosure{}
	lease.resources.clear()
	lease.resources = []NativeHandle{}
}

pub struct NativeHandle implements Owned, Drop {
mut:
	owners []arc.Arc[NativeLease]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owners: [arc.new(NativeLease{ id: id, release: release })] }
}

pub fn native_callback(id u64, release fn (u64), capture WindowClosure) NativeHandle {
	return NativeHandle{ owners: [arc.new(NativeLease{ id: id, release: release, closures: [capture] })] }
}

pub fn native_handle_with_owners(id u64, release fn (u64), owners []NativeHandle) NativeHandle {
	return NativeHandle{ owners: [arc.new(NativeLease{ id: id, release: release, resources: owners })] }
}

pub fn (handle &NativeHandle) is_empty() bool { return handle.owners.len == 0 }

pub fn (handle &NativeHandle) id() u64 {
	assert handle.owners.len == 1, 'native object is absent'
	return handle.owners[0].get().id
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	if handle.is_empty() { return NativeHandle{} }
	return NativeHandle{ owners: [handle.owners[0].clone()] }
}

pub fn (handle &NativeHandle) downgrade() arc.Weak[NativeLease] {
	assert handle.owners.len == 1
	return handle.owners[0].downgrade()
}

pub fn (handle &NativeHandle) owner_count() u64 {
	if handle.is_empty() { return 0 }
	return handle.owners[0].strong_count()
}

pub fn (handle &'a NativeHandle) borrow['a]() &'a NativeLease {
	assert handle.owners.len == 1
	return handle.owners[0].get()
}

pub fn (mut handle NativeHandle) release() { handle.drop() }

@[markused]
fn (mut handle NativeHandle) drop() {
	for handle.owners.len > 0 { release_native_owner(handle.owners.pop()) }
	handle.owners = []arc.Arc[NativeLease]{}
}

fn release_native_owner(owner arc.Arc[NativeLease]) {
	mut retained := owner
	retained.drop()
}

fn missing_native_release(_ u64) { panic('native object release is not connected') }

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

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub struct PhysicalSize implements Copy {
pub:
	width  u32
	height u32
}

pub struct DrawableSize implements Copy {
pub:
	width  i32
	height i32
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

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum WindowAppearance {
	light
	dark
}

pub enum WindowVisibility {
	visible
	hidden
}

pub enum WindowBackgroundAppearance {
	opaque
	transparent
	blurred
}

pub enum WindowControlArea {
	drag
	close
	max
	min
}

pub enum FrameRequestSource {
	native_callback
}

pub enum WindowLifecycle {
	available
	open
	closed
	unavailable
}

pub enum TextInputStateChange {
	focus_gained
	focus_lost
	selection_changed
	content_changed
}

pub enum PromptLevel {
	info
	warning
	critical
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

pub enum WindowDecorations {
	server
	client
}

pub enum Decorations {
	server
	client
}

pub struct WindowBounds implements Copy {
pub:
	bounds Bounds
}

pub struct WindowControls implements Copy {
pub:
	fullscreen  bool
	maximize    bool
	minimize    bool
	window_menu bool
}

pub struct RequestFrameOptions implements Copy {
pub:
	require_presentation bool
	force_render         bool
	signal_at            ?i64
	signal_source        FrameRequestSource = .native_callback
}

pub struct DispatchEventResult implements Copy {
pub:
	propagate         bool
	default_prevented bool
}

pub struct SurfaceConfig implements Copy {
pub:
	size                   DrawableSize
	transparent            bool
	preferred_present_mode ?u32
}

pub struct GpuSpecs {
pub:
	is_software_emulated bool
	device_name          string
	driver_name          string
	driver_info          string
}

pub struct PromptButton {
pub:
	label string
}

pub struct WindowParams implements Owned, Drop {
pub mut:
	native NativeHandle
}

pub struct Scene implements Owned, Drop {
pub mut:
	native NativeHandle
}

pub struct TextInputConfiguration implements Owned, Drop {
pub mut:
	native NativeHandle
}

@[markused]
fn (mut params WindowParams) drop() { params.native.release() }

@[markused]
fn (mut scene Scene) drop() { scene.native.release() }

@[markused]
fn (mut configuration TextInputConfiguration) drop() { configuration.native.release() }

pub struct PromptReceiver implements Owned, Drop {
pub mut:
	native NativeHandle
}

@[markused]
fn (mut receiver PromptReceiver) drop() { receiver.native.release() }

pub struct PlatformInput implements Owned, Drop {
pub mut:
	native NativeHandle
}

@[markused]
fn (mut input PlatformInput) drop() { input.native.release() }

pub struct InputHandler implements Owned, Drop {
pub mut:
	native NativeHandle
}

@[markused]
fn (mut handler InputHandler) drop() { handler.native.release() }

pub enum CallbackKind {
	request_frame
	input
	active_status_change
	visibility_change
	hover_status_change
	resize
	visual_viewport_changed
	moved
	should_close
	close
	appearance_changed
	hit_test_window_control
}

pub struct CallbackEvent implements Owned, Drop {
pub:
	kind       CallbackKind
	frame      RequestFrameOptions
	flag       bool
	visibility WindowVisibility
	size       Size
	scale      f32
pub mut:
	input PlatformInput
}

@[markused]
fn (mut event CallbackEvent) drop() { event.input.drop() }

pub struct CallbackResult implements Copy {
pub:
	dispatch     DispatchEventResult
	should_close bool
	control      ?WindowControlArea
}

// Native user callbacks keep their captured owners in `owner`. The stateless
// entry point may re-enter this window; the slot is empty during invocation.
pub struct Callback implements Owned, Drop {
pub:
	invoke fn (&NativeHandle, &WindowRef, CallbackEvent) CallbackResult = missing_callback
pub mut:
	owner NativeHandle
}

@[markused]
fn (mut callback Callback) drop() { callback.owner.release() }

fn missing_callback(_ &NativeHandle, _ &WindowRef, _ CallbackEvent) CallbackResult {
	panic('native window callback is not connected')
}

struct CallbackSlot {
mut:
	values []Callback
}

struct Callbacks {
mut:
	slots [12]CallbackSlot
}

struct CallbackOwner implements Owned, Drop {
mut:
	values []Callback
}

@[markused]
fn (mut owner CallbackOwner) drop() {
	owner.values.clear()
	owner.values = []Callback{}
}

struct InputHandlerOwner implements Owned, Drop {
mut:
	values []InputHandler
}

@[markused]
fn (mut owner InputHandlerOwner) drop() {
	owner.values.clear()
	owner.values = []InputHandler{}
}

pub struct InputHandlerOperation implements Owned, Drop {
pub:
	invoke fn (&NativeHandle, &WindowRef, mut InputHandler) NativeHandle = missing_input_operation
pub mut:
	owner NativeHandle
}

@[markused]
fn (mut operation InputHandlerOperation) drop() { operation.owner.release() }

fn missing_input_operation(_ &NativeHandle, _ &WindowRef, mut _ InputHandler) NativeHandle {
	panic('PlatformInputHandler operation is not connected')
}

pub struct InputHandlerResult implements Owned, Drop {
pub:
	present bool
pub mut:
	value NativeHandle
}

@[markused]
fn (mut result InputHandlerResult) drop() { result.value.release() }

struct MutableState {
mut:
	renderer              NativeHandle
	bounds                Bounds
	scale_factor          f32
	max_texture_dimension u32
	title                 string
	input_handlers        []InputHandler
	is_fullscreen         bool
	is_active             bool
	visibility            WindowVisibility
	is_hovered            bool
	mouse_position        Point
	modifiers             Modifiers
	capslock              Capslock
}

pub struct TouchTapCandidate implements Copy {
pub:
	pointer_id i32
	position   Point
}

pub struct ClickState {
pub mut:
	native NativeHandle
}

pub struct TouchIds {
pub mut:
	native NativeHandle
}

struct ControlState {
mut:
	pressed_button     ?MouseButton
	last_physical_size PhysicalSize
	notify_scale       bool
	is_composing       bool
	// Source comments on these fields are preserved next to the initializer.
	/// Set while the hidden input is refocused to show or hide the keyboard.
	/// That is a keyboard-visibility hint, not a real activity change;
	/// letting the focus/blur listeners report it would re-enter GPUI
	/// synchronously from inside an input dispatch, and a `RefCell`
	/// double-borrow panic on wasm never unwinds, wedging the app.
	suppress_focus_status_events bool
	/// The visual viewport height when the current pointer gesture began.
	/// A mid-gesture change means the software keyboard opened or closed and
	/// reflowed the layout, so the release position no longer refers to what
	/// the user aimed at.
	gesture_start_visual_viewport_height f64
	/// A touch that may still resolve into a tap: its pointer id and starting
	/// position, cleared once it travels beyond touch slop. Virtual keyboard
	/// and IME focus may only change when a touch release completes a tap;
	/// pans must leave them untouched, or scrolling over editable content
	/// flickers the keyboard and drags the caret around.
	touch_tap_candidate   ?TouchTapCandidate
	mql_handles           []MqlHandle
	pending_physical_size ?PhysicalSize
	raf_id                ?i32
	raf_functions         []NativeHandle
}

pub struct WindowInner implements Owned, Drop {
	host                     Host
	has_device_pixel_support bool
	is_mac                   bool
	touch_input              bool
mut:
	browser_window NativeHandle
	canvas         NativeHandle
	ime_mirror     NativeHandle
	viewport       NativeHandle
	click_state    ClickState
	touch_ids      TouchIds
	state          shared MutableState
	callbacks      shared Callbacks
	control        shared ControlState
}

pub struct WindowRef implements Owned, Drop {
mut:
	inner arc.Arc[WindowInner] @[required]
}

pub fn (window &WindowRef) clone() WindowRef { return WindowRef{ inner: window.inner.clone() } }

pub fn (window &WindowRef) downgrade() arc.Weak[WindowInner] { return window.inner.downgrade() }

pub fn (window &WindowRef) owner_count() u64 { return window.inner.strong_count() }

@[markused]
fn (mut window WindowRef) drop() { window.inner.drop() }

struct LifecycleState {
mut:
	value WindowLifecycle
}

struct SharedLifecycle {
mut:
	state shared LifecycleState
}

pub struct Lifecycle implements Owned, Drop {
mut:
	owner arc.Arc[SharedLifecycle] @[required]
}

pub fn new_lifecycle(value WindowLifecycle) Lifecycle {
	return Lifecycle{ owner: arc.new(SharedLifecycle{ state: LifecycleState{ value: value } }) }
}

pub fn (value &Lifecycle) clone() Lifecycle { return Lifecycle{ owner: value.owner.clone() } }

pub fn (value &Lifecycle) get() WindowLifecycle {
	owner := value.owner.get()
	rlock owner.state {
		return owner.state.value
	}
}

fn (value &Lifecycle) set(state WindowLifecycle) {
	owner := value.owner.get()
	lock owner.state {
		owner.state.value = state
	}
}

@[markused]
fn (mut value Lifecycle) drop() { value.owner.drop() }

struct ActiveState {
mut:
	handle ?u64
}

struct SharedActive {
mut:
	state shared ActiveState
}

pub struct ActiveWindow implements Owned, Drop {
mut:
	owner arc.Arc[SharedActive] @[required]
}

pub fn new_active_window(handle ?u64) ActiveWindow {
	return ActiveWindow{ owner: arc.new(SharedActive{ state: ActiveState{ handle: handle } }) }
}

pub fn (value &ActiveWindow) clone() ActiveWindow {
	return ActiveWindow{ owner: value.owner.clone() }
}

pub fn (value &ActiveWindow) get() ?u64 {
	owner := value.owner.get()
	rlock owner.state {
		return owner.state.handle
	}
}

fn (value &ActiveWindow) clear() {
	owner := value.owner.get()
	lock owner.state {
		owner.state.handle = none
	}
}

@[markused]
fn (mut value ActiveWindow) drop() { value.owner.drop() }

pub struct WebWindow implements Owned, Drop {
mut:
	inner                      WindowRef @[required]
	display                    NativeHandle
	lifecycle                  Lifecycle    @[required]
	active_window              ActiveWindow @[required]
	raf_closure                NativeHandle
	resize_observer            NativeHandle
	resize_observer_closure    NativeHandle
	safe_area_observer         NativeHandle
	safe_area_observer_closure NativeHandle
	event_listeners            NativeHandle
	closed                     bool
}

pub fn (window &WebWindow) reference() WindowRef { return window.inner.clone() }

pub struct WindowHandle['a] implements Owned, Drop {
	window &'a WebWindow
pub:
	canvas &'a NativeHandle
}

fn (mut handle WindowHandle['a]) drop['a]() {}

pub struct DisplayHandle implements Copy {}

pub enum ClosureKind {
	raf
	resize
	safe_area
	dpr
	visibility
	fullscreen
	appearance
	restore_keyboard
}

pub struct WindowClosure implements Owned, Drop {
pub:
	kind ClosureKind
mut:
	strong   []WindowRef
	weak     []arc.Weak[WindowInner]
	observer NativeHandle
}

@[markused]
fn (mut capture WindowClosure) drop() {
	capture.strong.clear()
	capture.weak.clear()
	capture.observer.release()
	capture.strong = []WindowRef{}
	capture.weak = []arc.Weak[WindowInner]{}
}

pub struct ResizeEntry implements Copy {
pub:
	valid          bool = true
	device_inline  f64
	device_block   f64
	content_width  f64
	content_height f64
}

pub struct FrameWaker implements Owned, Drop {
mut:
	inner arc.Weak[WindowInner] @[required]
}

pub fn (waker &FrameWaker) clone() FrameWaker { return FrameWaker{ inner: waker.inner.clone() } }

@[markused]
fn (mut waker FrameWaker) drop() { waker.inner.drop() }

struct MqlHandle implements Owned, Drop {
	host Host
mut:
	mql      NativeHandle
	capture  NativeHandle
	released bool
}

@[markused]
fn (mut inner WindowInner) drop() {
	inner.browser_window.release()
	inner.canvas.release()
	inner.ime_mirror.release()
	inner.viewport.release()
	inner.click_state.native.release()
	inner.touch_ids.native.release()
	lock inner.state {
		inner.state.renderer.release()
		inner.state.input_handlers.clear()
		inner.state.input_handlers = []InputHandler{}
	}
	lock inner.callbacks {
		for index in 0 .. 12 {
			inner.callbacks.slots[index].values.clear()
			inner.callbacks.slots[index].values = []Callback{}
		}
	}
	lock inner.control {
		inner.control.raf_functions.clear()
		inner.control.mql_handles.clear()
		inner.control.raf_functions = []NativeHandle{}
		inner.control.mql_handles = []MqlHandle{}
	}
}
