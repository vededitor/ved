// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub struct Point implements Copy {
pub mut:
	x f32
	y f32
}

pub struct Size implements Copy {
pub mut:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub mut:
	origin Point
	size   Size
}

pub struct IntPoint implements Copy {
pub:
	x int
	y int
}

pub struct IntSize implements Copy {
pub:
	width  int
	height int
}

pub struct IntBounds implements Copy {
pub:
	origin IntPoint
	size   IntSize
}

pub struct Corners implements Copy {
pub:
	top_left     f32
	top_right    f32
	bottom_left  f32
	bottom_right f32
}

pub struct Tiling implements Copy {
pub mut:
	top    bool
	bottom bool
	left   bool
	right  bool
}

pub fn tiled() Tiling { return Tiling{ top: true, bottom: true, left: true, right: true } }

pub enum WindowDecorations {
	client
	server
}

pub enum XdgDecorationMode {
	client_side = 1
	server_side = 2
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
	mica_backdrop
	mica_alt_backdrop
}

pub enum Appearance {
	light
	vibrant_light
	dark
	vibrant_dark
}

pub enum Visibility {
	visible
	hidden
}

pub enum WindowKind {
	normal
	pop_up
	floating
	dialog
	layer_shell
	anchored_popup
}

pub enum Layer {
	background
	bottom
	top
	overlay
}

pub enum KeyboardInteractivity {
	none
	exclusive
	on_demand
}

pub struct Anchor implements Copy {
pub:
	bits u32
}

pub fn (value Anchor) contains(other Anchor) bool { return value.bits & other.bits == other.bits }

pub enum PopupAnchor {
	none
	top
	bottom
	left
	right
	top_left
	bottom_left
	top_right
	bottom_right
}

pub struct PopupOptions implements Copy {
pub:
	anchor_rect           Bounds
	anchor                PopupAnchor
	gravity               PopupAnchor
	constraint_adjustment u32
	offset                Point
}

pub struct Margins implements Copy {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct LayerOptions implements Owned, IClone {
pub:
	layer                  Layer
	namespace              string
	anchor                 Anchor
	keyboard_interactivity KeyboardInteractivity
	margin                 ?Margins
	exclusive_zone         ?f32
	exclusive_edge         ?Anchor
}

pub struct WindowParams implements Owned, IClone {
pub:
	kind            WindowKind
	layer           LayerOptions
	popup           PopupOptions
	bounds          Bounds
	window_min_size ?Size
	title           ?string
	app_id          ?string
}

pub struct WindowControls implements Copy {
pub mut:
	maximize    bool = true
	minimize    bool = true
	fullscreen  bool = true
	window_menu bool = true
}

pub enum WindowBoundsKind {
	windowed
	fullscreen
	maximized
}

pub struct WindowBounds implements Copy {
pub:
	kind   WindowBoundsKind
	bounds Bounds
}

pub struct Decorations implements Copy {
pub:
	kind   WindowDecorations
	tiling Tiling
}

pub enum ResizeEdge {
	top
	top_right
	right
	bottom_right
	bottom
	bottom_left
	left
	top_left
}

pub enum XdgResizeEdge {
	none         = 0
	top          = 1
	bottom       = 2
	left         = 4
	top_left     = 5
	bottom_left  = 6
	right        = 8
	top_right    = 9
	bottom_right = 10
}

pub struct Modifiers implements Copy {
pub:
	shift        bool
	control      bool
	alt          bool
	platform     bool
	function_key bool
}

pub fn (value Modifiers) shift_only() bool {
	return !value.control && !value.alt && !value.platform && !value.function_key
}

pub struct Capslock implements Copy {
pub:
	on bool
}

pub enum InputKind {
	key_down
	key_up
	mouse
	other
}

pub struct PlatformInput implements Owned, IClone {
pub:
	kind      InputKind
	modifiers Modifiers
	key_char  ?string
	payload   string
}

pub struct DispatchResult implements Copy {
pub:
	propagate bool = true
}

pub struct TextRange implements Copy {
pub:
	start u64
	end   u64
}

pub enum ImeKind {
	insert_text
	set_marked_text
	unmark_text
	delete_text
}

pub struct ImeInput implements Owned {
pub:
	kind ImeKind
	text string
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
}

pub struct RequestFrameOptions implements Copy {
pub:
	force_render         bool
	require_presentation bool
	signal_at            ?i64
	signal_source        FrameRequestSource
}

pub enum PresentationState {
	unpresented
	presented
	retry_before_first_present
	retry_after_present
}

pub enum FrameLoop {
	unconfigured
	ticking
	reschedule_requested
	presentation_failed
	awaiting_callback
	scheduled
	retry_scheduled
	parked
}

pub struct InProgressConfigure implements Copy {
pub mut:
	size       ?Size
	fullscreen bool
	maximized  bool
	resizing   bool
	visibility Visibility
	tiling     Tiling
}

pub enum Subpixel {
	unknown
	none
	horizontal_rgb
	horizontal_bgr
	vertical_rgb
	vertical_bgr
}

pub struct Output implements Owned, IClone {
pub:
	name             string
	bounds           IntBounds
	refresh_interval ?i64
	scale            int = 1
	subpixel         ?Subpixel
}

pub struct OutputEntry implements Owned, IClone {
pub:
	id     u64
	output Output
}

pub struct Display implements Owned, IClone {
pub:
	id               u64
	name             string
	bounds           Bounds
	refresh_interval ?i64
}

pub struct GpuSpecs implements Owned, IClone {
pub:
	payload string
}

pub struct Scene implements Owned, IClone {
pub:
	payload string
}

pub struct ExternalDragPayload implements Owned, IClone {
pub:
	payload string
}

pub struct TreeUpdate implements Owned, IClone {
pub:
	payload string
}

pub struct ActionRequest implements Owned {
pub:
	payload string
}

pub struct PromptButton implements Owned, IClone {
pub:
	label string
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub struct PromptReceiver implements Owned {
pub:
	native NativeResource
}

pub enum WindowControlArea {
	close
	minimize
	maximize
	drag
}

pub struct RendererConfig implements Copy {
pub:
	size           IntSize
	transparent    bool
	prefer_mailbox bool
}

pub struct GpuContext implements Owned {
pub:
	native NativeResource
}

pub struct CompositorGpuHint implements Owned, IClone {
pub:
	payload string
}

pub struct PlatformAtlas implements Owned {
pub:
	native NativeResource
}

pub struct PopupGrab implements Owned {
pub:
	serial u32
	seat   Seat
}

pub struct ActivationContext implements Owned {
pub:
	serial             u32
	requesting_surface Surface
}

pub enum ToplevelEventKind {
	configure
	close
	wm_capabilities
	other
}

pub struct ToplevelEvent implements Owned {
pub:
	kind         ToplevelEventKind
	width        int
	height       int
	states       []u8
	capabilities []u8
}

pub enum LayerEventKind {
	configure
	closed
	other
}

pub struct LayerEvent implements Copy {
pub:
	kind   LayerEventKind
	width  u32
	height u32
	serial u32
}

pub enum PopupEventKind {
	configure
	popup_done
	repositioned
	other
}

pub struct PopupEvent implements Copy {
pub:
	kind   PopupEventKind
	width  int
	height int
	x      int
	y      int
	token  u32
}

pub enum SurfaceEventKind {
	enter
	leave
	preferred_buffer_scale
	other
}

pub struct SurfaceEvent implements Copy {
pub:
	kind   SurfaceEventKind
	output u64
	factor int
}

pub struct XdgSurfaceEvent implements Copy {
pub:
	configure bool
	serial    u32
}

pub struct DecorationEvent implements Copy {
pub:
	configure bool
	known     bool = true
	mode      u32
}

pub struct FractionalScaleEvent implements Copy {
pub:
	preferred_scale bool
	scale           u32
}

pub enum ToplevelState {
	maximized    = 1
	fullscreen   = 2
	resizing     = 3
	activated    = 4
	tiled_left   = 5
	tiled_right  = 6
	tiled_top    = 7
	tiled_bottom = 8
	suspended    = 9
}

pub enum WmCapability {
	window_menu = 1
	maximize    = 2
	fullscreen  = 3
	minimize    = 4
}

// A concrete unit payload preserves native Result<()> errors through interface calls.
pub struct RecoveryCompleted implements Copy {}
