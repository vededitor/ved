// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

// External style and asset values preserve their complete native payloads.
pub struct TextStyle implements IClone {
pub mut:
	payload string
}

pub struct TextStyleRefinement implements IClone {
pub mut:
	payload string
}

pub struct NativeLineLayoutIndex implements IClone {
pub mut:
	payload string
}

pub struct NativeStyle implements IClone {
pub mut:
	payload string
}

pub struct NativePath implements IClone {
pub mut:
	payload string
}

pub struct NativeElement implements IClone {
pub mut:
	id        u64
	type_name string
}

pub struct NativeTooltip {
pub mut:
	view_id             u64
	mouse_position      Point
	visibility_callback u64
}

pub struct TooltipRequest {
pub mut:
	id      u64
	tooltip NativeTooltip
}

pub struct TooltipBounds {
pub mut:
	id     u64
	bounds Bounds
}

pub struct ElementStateBox implements IClone {
pub mut:
	type_name string
	payload   string
	entity_id ?u64
	native_id ?u64
	// None while a state callback owns the value. This preserves the source's
	// distinction between an uninitialized box and a reentrant access.
	available bool = true
}

pub struct PrepaintStateIndex implements IClone {
pub mut:
	hitboxes_index                int
	tooltips_index                int
	deferred_draws_index          int
	dispatch_tree_index           int
	accessed_element_states_index int
	line_layout_index             NativeLineLayoutIndex
}

pub struct PrepaintRange implements IClone {
pub mut:
	start PrepaintStateIndex
	end   PrepaintStateIndex
}

pub struct PaintIndex implements IClone {
pub mut:
	scene_index                   int
	mouse_listeners_index         int
	input_handlers_index          int
	cursor_styles_index           int
	accessed_element_states_index int
	tab_handle_index              int
	line_layout_index             NativeLineLayoutIndex
}

pub struct PaintRange implements IClone {
pub mut:
	start PaintIndex
	end   PaintIndex
}

pub struct DeferredDraw implements IClone {
pub mut:
	current_view      u64
	priority          int
	parent_node       u64
	element_id_stack  ElementIdStack
	text_style_stack  []TextStyleRefinement
	content_mask      ?ContentMask
	rem_size          f32
	element           ?NativeElement
	absolute_offset   Point
	prepaint_range    PrepaintRange
	paint_range       PaintRange
	accessed_entities map[u64]bool
}

pub enum AvailableSpaceKind {
	definite
	min_content
	max_content
}

pub struct AvailableSpace {
pub mut:
	kind  AvailableSpaceKind
	value f32
}

pub struct AvailableSize {
pub mut:
	width  AvailableSpace
	height AvailableSpace
}

pub fn AvailableSize.definite(size Size) AvailableSize {
	return AvailableSize{ width: AvailableSpace{ value: size.width }, height: AvailableSpace{ value: size.height } }
}

pub fn AvailableSize.minimum() AvailableSize {
	return AvailableSize{ width: AvailableSpace{ kind: .min_content }, height: AvailableSpace{ kind: .min_content } }
}

pub struct KnownSize {
pub mut:
	width  ?f32
	height ?f32
}

pub struct MeasureKey implements IClone {
pub mut:
	type_name string
	payload   string
	native_id ?u64
}

pub type MeasureCallback = fn (MeasureKey, KnownSize, AvailableSize, bool, mut Window, mut App) !Size
pub type SimpleMeasureCallback = fn (KnownSize, AvailableSize, mut Window, mut App) !Size
pub type MeasureReuse = fn (mut MeasureKey, mut MeasureKey) bool

pub struct LayoutMeasure implements IClone {
pub mut:
	key            MeasureKey
	reuse          MeasureReuse    = measure_never_reuse
	measure        MeasureCallback = missing_measure
	simple_measure ?SimpleMeasureCallback
}

fn measure_never_reuse(mut _key MeasureKey, mut _previous MeasureKey) bool { return false }

fn measure_equal(mut key MeasureKey, mut previous MeasureKey) bool {
	return key.type_name == previous.type_name && key.payload == previous.payload && key.native_id == previous.native_id
}

fn missing_measure(_key MeasureKey, _known KnownSize, _available AvailableSize, _final bool, mut _window Window, mut _cx App) !Size {
	return error('native layout measure callback is unavailable')
}

pub type ElementRequestLayout = fn (u64, mut Window, mut App) !u64
pub type ElementPrepaintRoot = fn (u64, Point, AvailableSize, mut Window, mut App) !
pub type ElementLayoutRoot = fn (u64, AvailableSize, mut Window, mut App) !Size
pub type ElementPhaseCallback = fn (u64, mut Window, mut App) !
pub type TooltipVisibilityCallback = fn (u64, Bounds, mut Window, mut App) !bool
pub type LayoutComputeCallback = fn (u64, AvailableSize, mut Window, mut App) !
pub type InputHandlerAccepts = fn (PlatformInputHandler, mut Window, mut App) !bool

pub struct StateInitContext implements IClone {
pub mut:
	entity_id      u64
	type_name      string
	native_payload string
}

pub type StateInitializer = fn (StateInitContext, mut Window, mut App) !ElementStateBox
pub type StateEntityCreate = fn (string, StateInitializer, mut Window, mut App) !EntityValue
pub type StateCallback = fn (?ElementStateBox, mut Window, mut App) !(string, ElementStateBox)

pub struct OptionalStateInput implements IClone {
pub mut:
	has_id bool
	state  ?ElementStateBox
}

pub type OptionalStateCallback = fn (OptionalStateInput, mut Window, mut App) !(string, ?ElementStateBox)

pub struct ElementCallbacks implements IClone {
pub mut:
	request_layout ?ElementRequestLayout
	prepaint_root  ?ElementPrepaintRoot
	layout_root    ?ElementLayoutRoot
	prepaint       ?ElementPhaseCallback
	paint          ?ElementPhaseCallback
}

pub enum DebugFrameOverlayMode {
	hidden
	frame_times
	detailed
}

pub fn (mode DebugFrameOverlayMode) next() DebugFrameOverlayMode {
	return match mode {
		.hidden { .frame_times }
		.frame_times { .detailed }
		.detailed { .hidden }
	}
}

pub enum TextRenderingMode {
	platform_default
	grayscale
	subpixel
}

pub struct RenderState implements IClone {
pub mut:
	element_id_stack         ElementIdStack
	text_style_stack         []TextStyleRefinement
	rendered_entity_stack    []u64
	element_offset_stack     []Point
	element_opacity          f32 = 1
	content_mask_stack       []ContentMask
	rem_size_override_stack  []f32
	requested_autoscroll     ?Bounds
	image_cache_stack        []u64
	tooltip_bounds           ?TooltipBounds
	next_tooltip_id          u64
	next_hitbox_id           u64
	dirty_views              map[u64]bool
	refreshing               bool
	scene_animation_interval ?i64
	layout_engine_taken      bool
	layout_measures          map[u64]LayoutMeasure
	overlay_mode             DebugFrameOverlayMode
}

pub struct RenderHost implements IClone {
pub mut:
	create_state_entity   ?StateEntityCreate
	input_handler_accepts ?InputHandlerAccepts
	layout_id_buffer      []u64
	keyed_state_observers []KeyedStateObserver
	elements              map[u64]ElementCallbacks
	tooltip_callbacks     map[u64]TooltipVisibilityCallback
	layout_compute        ?LayoutComputeCallback
	accessed_entities     map[u64]bool
	// These constants come from the selected native text/SVG backend.
	subpixel_variants_x     int
	subpixel_variants_y     int
	smooth_svg_scale_factor f32
}

pub fn (host &RenderHost) element_callbacks(id u64) ?ElementCallbacks {
	if value := host.elements[id] { return value.clone() }
	return none
}

pub fn (state &RenderState) layout_measure(id u64) ?LayoutMeasure {
	if value := state.layout_measures[id] { return value.clone() }
	return none
}

pub struct RenderBoolResult {
pub mut:
	value bool
}

pub struct RenderFloatResult {
pub mut:
	value f32
}

pub struct RenderIntegerResult {
pub mut:
	value int
}

pub struct RenderIdResult {
pub mut:
	value u64
}

pub struct RenderOptionalIdResult {
pub mut:
	value ?u64
}

pub struct RenderBoundsResult {
pub mut:
	bounds Bounds
}

pub struct RenderNativePayload implements IClone {
pub mut:
	payload string
}

pub struct RenderInputHandlerResult {
pub mut:
	handler_id ?u64
}

pub struct TransformationMatrix {
pub mut:
	m00 f32 = 1
	m01 f32
	m10 f32
	m11 f32 = 1
	tx  f32
	ty  f32
}

pub fn (m TransformationMatrix) transform(point Point) Point {
	return Point{ x: m.m00 * point.x + m.m01 * point.y + m.tx, y: m.m10 * point.x + m.m11 * point.y + m.ty }
}

pub fn (m TransformationMatrix) transform_bounds(bounds Bounds) Bounds {
	points := [m.transform(bounds.origin), m.transform(bounds.top_right()),
		m.transform(bounds.bottom_left()), m.transform(bounds.bottom_right())]
	mut left := points[0].x
	mut top := points[0].y
	mut right := left
	mut bottom := top
	for point in points {
		left = f32_min(left, point.x)
		top = f32_min(top, point.y)
		right = f32_max(right, point.x)
		bottom = f32_max(bottom, point.y)
	}
	return Bounds.from_corners(Point{ x: left, y: top }, Point{ x: right, y: bottom })
}

pub struct AtlasTile implements IClone {
pub mut:
	id             u64
	texture_id     u64
	texture_index  u32
	bounds         DeviceBounds
	native_payload string
}

pub struct SpriteAnimation implements IClone {
pub mut:
	native_payload      string
	minimum_interval_ns ?i64
}

pub struct RenderImageFrame implements IClone {
pub mut:
	size  DeviceSize
	bytes []u8
}

pub struct RenderImage implements IClone {
pub mut:
	id     u64
	frames []RenderImageFrame
}

pub struct Quad {
pub mut:
	bounds        Bounds
	content_mask  ContentMask
	background    Background
	border_color  Hsla
	corner_radii  Corners
	border_widths Edges
	border_style  BorderStyle
}

pub struct Underline {
pub mut:
	bounds       Bounds
	content_mask ContentMask
	color        Hsla
	thickness    f32
	wavy         bool
}

pub struct Shadow {
pub mut:
	bounds             Bounds
	content_mask       ContentMask
	corner_radii       Corners
	color              Hsla
	blur_radius        f32
	shape_bounds       Bounds
	shape_corner_radii Corners
	inset              bool
}

pub struct Sprite implements IClone {
pub mut:
	bounds         Bounds
	content_mask   ContentMask
	color          Hsla
	corner_radii   Corners
	tile           AtlasTile
	opacity        f32
	grayscale      bool
	transformation TransformationMatrix
	animation      ?SpriteAnimation
}

pub struct PaintedPath implements IClone {
pub mut:
	bounds         Bounds
	content_mask   ContentMask
	native_payload string
}

pub struct Surface {
pub mut:
	bounds          Bounds
	content_mask    ContentMask
	image_buffer_id u64
}

pub enum PrimitiveKind {
	quad
	shadow
	underline
	monochrome_sprite
	subpixel_sprite
	polychrome_sprite
	path
	surface
}

pub struct ScenePrimitive implements IClone {
pub mut:
	kind      PrimitiveKind
	quad      Quad
	shadow    Shadow
	underline Underline
	sprite    Sprite
	path      PaintedPath
	surface   Surface
}

pub fn (primitive &ScenePrimitive) clipped_bounds() Bounds {
	return match primitive.kind {
		.quad { primitive.quad.bounds.intersect(primitive.quad.content_mask.bounds) }
		.shadow { primitive.shadow.bounds.intersect(primitive.shadow.content_mask.bounds) }
		.underline { primitive.underline.bounds.intersect(primitive.underline.content_mask.bounds) }
		.monochrome_sprite, .subpixel_sprite {
			primitive.sprite.transformation.transform_bounds(primitive.sprite.bounds).intersect(primitive.sprite.content_mask.bounds)
		}
		.polychrome_sprite {
			primitive.sprite.bounds.intersect(primitive.sprite.content_mask.bounds)
		}
		.path { primitive.path.bounds.intersect(primitive.path.content_mask.bounds) }
		.surface { primitive.surface.bounds.intersect(primitive.surface.content_mask.bounds) }
	}
}

pub enum SceneOperationKind {
	primitive
	start_layer
	end_layer
}

pub struct SceneOperation implements IClone {
pub mut:
	kind      SceneOperationKind
	primitive ScenePrimitive
}

// This is an owning command stream for the external Scene/GPU module. Native
// batching/draw-order assignment runs when the host realizes this descriptor.
pub struct Scene implements IClone {
pub mut:
	operations  []SceneOperation
	layer_depth int
	finalized   bool
}

pub fn (mut scene Scene) clear() {
	scene.operations.clear()
	scene.layer_depth = 0
	scene.finalized = false
}

pub fn (scene &Scene) len() int { return scene.operations.len }

pub fn (mut scene Scene) push_layer() {
	scene.layer_depth++
	scene.finalized = false
	scene.operations << SceneOperation{ kind: .start_layer }
}

pub fn (mut scene Scene) pop_layer() {
	assert scene.layer_depth > 0
	scene.layer_depth--
	scene.operations << SceneOperation{ kind: .end_layer }
}

pub fn (mut scene Scene) insert_primitive(primitive ScenePrimitive) {
	if primitive.clipped_bounds().is_empty() { return }
	scene.finalized = false
	scene.operations << SceneOperation{ primitive: primitive }
}

pub fn (mut scene Scene) finish() {
	assert scene.layer_depth == 0, 'unbalanced scene layers'
	scene.finalized = true
}

pub fn (mut scene Scene) replay(start int, end int, previous &Scene) {
	assert start >= 0 && end >= start && end <= previous.operations.len
	for operation in previous.operations[start..end] {
		match operation.kind {
			.start_layer { scene.push_layer() }
			.end_layer { scene.pop_layer() }
			.primitive { scene.insert_primitive(operation.primitive.clone()) }
		}
	}
}

pub fn (scene &Scene) animation_frame_interval() ?i64 {
	mut interval := ?i64(none)
	for operation in scene.operations {
		if operation.kind != .primitive || operation.primitive.kind != .monochrome_sprite {
			continue
		}
		if animation := operation.primitive.sprite.animation {
			value := animation.minimum_interval_ns or { i64(0) }
			if current := interval {
				if value < current { interval = value }
			} else {
				interval = value
			}
		}
	}
	return interval
}
