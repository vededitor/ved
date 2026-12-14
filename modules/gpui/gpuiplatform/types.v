// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

// Geometry is a typed contract for gpui::geometry; logical and device pixels stay distinct.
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

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct DevicePoint {
pub:
	x i32
	y i32
}

pub struct DeviceSize {
pub:
	width  u32
	height u32
}

pub struct DeviceBounds {
pub:
	origin DevicePoint
	size   DeviceSize
}

pub struct Edges {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct Corners {
pub:
	top_left     f32
	top_right    f32
	bottom_left  f32
	bottom_right f32
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct Utf16Selection {
pub:
	range    Range
	reversed bool
}

pub struct Duration {
pub:
	seconds     u64
	nanoseconds u32
}

pub struct Instant {
pub:
	nanoseconds u64
}

pub struct Unit {}

pub struct DisplayId {
pub:
	value u64
}

pub struct TileId {
pub:
	value u32
}

pub struct AllocId {
pub:
	serialized u32
}

pub struct WindowHandle {
pub:
	id u64
}

pub struct NativeViewId {
pub:
	value u64
}

pub struct FontId {
pub:
	value u32
}

pub struct GlyphId {
pub:
	value u32
}

pub struct WindowControls {
pub:
	fullscreen  bool = true
	maximize    bool = true
	minimize    bool = true
	window_menu bool = true
}

pub struct Tiling {
pub:
	top    bool
	left   bool
	right  bool
	bottom bool
}

pub struct Decorations {
pub:
	client bool
	tiling Tiling
}

pub struct WindowInsets {
pub:
	safe_area    Edges
	ime          Edges
	corner_radii Corners
}

pub struct TextInputConfiguration {
pub:
	autocorrect    bool
	autocapitalize Autocapitalize
	suggestions    bool
	input_action   TextInputAction
}

pub struct DisplayEvent {
pub:
	kind    DisplayEventKind
	id      DisplayId
	changes DisplayChanges
}

pub enum DisplayEventKind {
	added
	removed
	changed
}

@[flag]
pub enum DisplayChanges {
	bounds
	refresh_interval
}

@[flag]
pub enum WindowingModes {
	wayland
	x11
	headless
}

pub struct FrameSignal {
pub:
	at     Instant
	source FrameRequestSource
}

pub struct RequestFrameOptions {
pub:
	require_presentation bool
	force_render         bool
	signal_at            ?Instant
	signal_source        FrameRequestSource
}

pub const max_buttons_per_side = 3

pub struct OptionalWindowButton {
pub:
	present bool
	button  WindowButton
}

pub struct WindowButtonLayout {
pub:
	left  [3]OptionalWindowButton
	right [3]OptionalWindowButton
}

pub struct WindowBounds {
pub:
	kind   WindowBoundsKind
	bounds Bounds
}

pub enum WindowBoundsKind {
	windowed
	maximized
	fullscreen
}

pub struct TitlebarOptions {
pub:
	title                  ?string
	appears_transparent    bool
	traffic_light_position ?Point
}

pub struct PopupOptions {
pub:
	parent      WindowHandle
	anchor      Bounds
	gravity     int
	constraints u32
}

pub struct LayerShellOptions implements IClone {
pub:
	layer          int
	anchor         u32
	namespace      string
	exclusive_zone i32
}

pub struct WindowKind implements IClone {
pub:
	kind        WindowKindTag
	popup       ?PopupOptions
	layer_shell ?LayerShellOptions
}

pub enum WindowKindTag {
	normal
	pop_up
	anchored_popup
	floating
	layer_shell
	dialog
}

pub struct WindowOptions {
pub:
	window_bounds            ?WindowBounds
	titlebar                 ?TitlebarOptions = TitlebarOptions{}
	focus                    bool             = true
	show                     bool             = true
	kind                     WindowKind
	is_movable               bool = true
	app_owns_titlebar_drag   bool
	inactive_frame_interval  ?Duration = Duration{ nanoseconds: 33333000 }
	low_power_frame_interval ?Duration = Duration{ nanoseconds: 33333000 }
	thermal_frame_interval   ?Duration = Duration{ nanoseconds: 16667000 }
	is_resizable             bool      = true
	is_minimizable           bool      = true
	display_id               ?DisplayId
	window_background        WindowBackgroundAppearance
	app_id                   ?string
	window_min_size          ?Size
	window_decorations       ?WindowDecorations
	icon                     []SharedRgbaImage
	tabbing_identifier       ?string
	use_display_p3           bool
}

pub struct WindowParams {
pub:
	bounds                 Bounds
	titlebar               ?TitlebarOptions
	kind                   WindowKind
	is_movable             bool
	app_owns_titlebar_drag bool
	is_resizable           bool
	is_minimizable         bool
	focus                  bool
	show                   bool
	icon                   []SharedRgbaImage
	display_id             ?DisplayId
	app_id                 ?string
	window_min_size        ?Size
	tabbing_identifier     ?string
	use_display_p3         bool
}

pub struct PathPromptOptions implements IClone {
pub:
	files       bool
	directories bool
	multiple    bool
	prompt      ?string
}

pub struct PromptButton implements IClone {
pub:
	kind       PromptButtonKind
	label_text string
}

pub enum PromptButtonKind {
	ok
	cancel
	other
}

pub struct SystemNotificationAction implements IClone {
pub:
	id    string
	label string
}

pub struct SystemNotification implements IClone {
pub:
	tag     string
	title   string
	body    string
	actions []SystemNotificationAction
}

pub struct SystemNotificationResponse implements IClone {
pub:
	tag       string
	action_id ?string
}

pub struct SourceMetadata implements IClone {
pub:
	id         u64
	label      ?string
	is_main    ?bool
	resolution DeviceSize
}

pub struct ClipboardReadError implements IClone {
pub:
	kind   ClipboardReadErrorKind
	detail string
}

pub enum ClipboardReadErrorKind {
	unavailable
	denied
	unsupported_content
}

pub struct ExternalPaths {
pub:
	paths []string
}

pub type ClipboardEntry = ClipboardString | ExternalPaths | Image

@[heap]
pub struct ClipboardItem {
pub:
	entries []ClipboardEntry
}

pub struct ClipboardString {
pub:
	text     string
	metadata []string
}

pub struct Image {
pub:
	format ImageFormat
	bytes  []u8
	id     u64
}

pub struct AtlasTextureId {
pub:
	index u32
	kind  AtlasTextureKind
}

pub struct AtlasTile {
pub:
	texture_id AtlasTextureId
	tile_id    TileId
	padding    u32
	bounds     DeviceBounds
}

pub struct RenderGlyphParams {
pub:
	font_id            FontId
	glyph_id           GlyphId
	font_size          f32
	scale_factor       f32
	subpixel_variant_x u8
	subpixel_variant_y u8
	is_emoji           bool
	subpixel_rendering bool
	dilation           u8
}

pub struct RenderSvgParams {
pub:
	path   string
	width  u32
	height u32
}

pub struct RenderImageParams {
pub:
	image_id    u64
	frame_index int
}

pub type AtlasKey = RenderGlyphParams | RenderImageParams | RenderSvgParams

pub struct Font {
pub:
	family   string
	weight   f32
	style    int
	features []string
}

pub struct FontMetrics {
pub:
	units_per_em        u32
	ascent              f32
	descent             f32
	line_gap            f32
	underline_position  f32
	underline_thickness f32
	cap_height          f32
	x_height            f32
	bounding_box        Bounds
}

pub struct FontRun {
pub:
	len     int
	font_id FontId
}

pub struct ShapedGlyph {
pub:
	id       GlyphId
	position Point
	index    int
	is_emoji bool
}

pub struct ShapedRun {
pub:
	font_id FontId
	glyphs  []ShapedGlyph
}

pub struct LineLayout {
pub:
	font_size f32
	width     f32
	ascent    f32
	descent   f32
	runs      []ShapedRun
	len       int
}

pub struct RasterizedGlyph {
pub:
	size  DeviceSize
	bytes []u8
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Frame {
pub:
	delay_numerator   u32
	delay_denominator u32 = 1
	left              u32
	top               u32
pub mut:
	width  u32
	height u32
	bytes  []u8
}

pub struct RenderImage {
pub:
	frames []Frame
}
