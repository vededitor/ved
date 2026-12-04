module metalrenderer

import sync.arc

pub const instance_buffer_alignment = u64(256)
pub const max_instance_buffer_size = u64(256 * 1024 * 1024)
pub const default_instance_buffer_size = u64(2 * 1024 * 1024)

pub enum Platform {
	macos
	ios
}

pub enum StorageMode {
	shared
	managed
	private_storage
	memoryless
}

pub enum PixelFormat {
	bgra8_unorm
	depth32_float
	r8_unorm
	rg8_unorm
}

pub enum LoadAction {
	clear
}

pub enum StoreAction {
	store
	dont_care
}

pub enum BlendFactor {
	source_alpha
	one
	one_minus_source_alpha
}

pub enum PipelineKind {
	path_tiles
	shadows
	quads
	opaque_quads
	underlines
	monochrome_sprites
	polychrome_sprites
	surfaces
	native_views
}

pub enum BatchKind {
	shadows
	quads
	paths
	underlines
	monochrome_sprites
	polychrome_sprites
	surfaces
	native_views
	subpixel_sprites
}

pub struct Size {
pub:
	width  int
	height int
}

pub struct FloatSize {
pub:
	width  f64
	height f64
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct ScaledSize {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   ScaledSize
}

pub struct ContentMask {
pub:
	bounds Bounds
}

pub struct SurfaceBounds {
pub:
	bounds       Bounds
	content_mask ContentMask
}

pub struct Range {
pub:
	start int
	end   int
}

pub fn (range Range) len() int { return range.end - range.start }

pub struct Viewport {
pub:
	x      f64
	y      f64
	width  f64
	height f64
	near   f64
	far    f64 = 1
}

pub struct ClearColor {
pub:
	red   f64
	green f64
	blue  f64
	alpha f64
}

pub struct TextureDescriptor {
pub:
	size          Size
	format        PixelFormat
	storage       StorageMode
	render_target bool
	shader_read   bool
}

pub struct PipelineDescriptor implements IClone {
pub:
	label             string
	vertex            u64
	fragment          u64
	format            PixelFormat
	blending          bool
	rgb_add           bool        = true
	alpha_add         bool        = true
	source_rgb        BlendFactor = .source_alpha
	source_alpha      BlendFactor = .one
	destination_rgb   BlendFactor = .one_minus_source_alpha
	destination_alpha BlendFactor = .one_minus_source_alpha
	depth_format      PixelFormat = .depth32_float
}

pub struct RenderPass {
pub:
	color_texture u64
	depth_texture u64
	color_store   StoreAction = .store
	color_load    LoadAction  = .clear
	clear_color   ClearColor
	depth_load    LoadAction  = .clear
	depth_clear   f64
	depth_store   StoreAction = .dont_care
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing metalrenderer native resource release dependency') }
}

@[markused]
fn (mut owner NativeResource) drop() {
	if owner.released { return }
	owner.released = true
	owner.release(owner.id)
}

pub struct NativeHandle {
pub:
	resource NativeResource
	raw      u64
}

pub fn (handle &NativeHandle) id() u64 {
	return if handle.raw != 0 { handle.raw } else { handle.resource.id }
}

pub struct DeviceInfo implements IClone {
pub:
	device    arc.Arc[metalrenderer.NativeHandle]
	removable bool
	low_power bool
}

pub struct InstanceArray implements IClone {
pub mut:
	stride u64 = 1
	bytes  []u8
}

pub fn (array &InstanceArray) len() int {
	return if array.stride == 0 { 0 } else { array.bytes.len / int(array.stride) }
}

pub struct PaintedPath implements IClone {
pub:
	id         u64
	tile_count int
}

pub struct PathArrays {
pub mut:
	paints InstanceArray = InstanceArray{ stride: 112 }
	curves InstanceArray = InstanceArray{ stride: 40 }
	tiles  InstanceArray = InstanceArray{ stride: 56 }
}

pub struct PaintSurface implements IClone {
pub:
	bounds       Bounds
	content_mask ContentMask
	image_buffer arc.Arc[metalrenderer.NativeHandle]
}

pub struct NativeView {
pub:
	bounds       Bounds
	content_mask ContentMask
}

pub struct PrimitiveBatch {
pub:
	kind       BatchKind
	range      Range
	texture_id u64
}

pub struct Scene implements IClone {
pub:
	quads              InstanceArray = InstanceArray{ stride: 160 }
	paths              []PaintedPath
	shadows            InstanceArray = InstanceArray{ stride: 112 }
	underlines         InstanceArray = InstanceArray{ stride: 64 }
	monochrome_sprites InstanceArray = InstanceArray{ stride: 112 }
	polychrome_sprites InstanceArray = InstanceArray{ stride: 96 }
	surfaces           []PaintSurface
	native_views       []NativeView
	batches            []PrimitiveBatch
}

pub struct Image {
pub:
	size   Size
	pixels []u8
}

pub struct ShaderAssets {
pub:
	scene_header string
	metallib     []u8
}

pub enum NativeOp {
	all_devices
	system_default_device
	device_properties
	new_layer
	layer_device
	layer_format
	display_p3_space
	layer_colorspace
	layer_opaque
	layer_maximum_drawables
	layer_framebuffer_only
	layer_needs_display
	layer_autoresizing
	layer_transaction
	layer_drawable_size
	layer_size
	next_drawable
	drawable_texture
	texture_size
	new_library_source
	new_library_data
	library_function
	new_pipeline
	new_depth_state
	new_command_queue
	new_atlas
	new_cv_cache
	new_buffer
	write_buffer
	did_modify_range
	new_texture
	new_command_buffer
	new_render_encoder
	set_viewport
	set_vertex_bytes
	set_vertex_buffer
	set_fragment_buffer
	set_fragment_texture
	set_pipeline
	set_depth_state
	draw_instances
	end_encoding
	atlas_texture
	pixel_buffer_size
	pixel_buffer_format
	pixel_plane_size
	new_plane_texture
	cv_metal_texture
	commit
	wait_scheduled
	wait_completed
	present_drawable
	present
	new_blit_encoder
	synchronize_resource
	read_texture
	autorelease_pool_begin
	autorelease_pool_end
}

pub struct NativeCall implements IClone {
pub:
	op             NativeOp
	target         u64
	other          u64
	third          u64
	text           string
	bytes          []u8
	count          u64
	offset         u64
	index          u64
	boolean        bool
	write_combined bool
	storage        StorageMode
	format         PixelFormat
	size           Size
	float_size     FloatSize
	viewport       Viewport
	texture        TextureDescriptor
	pipeline       PipelineDescriptor
	pass           RenderPass
	vertex_count   u64 = 4
	vertex_start   u64
	base_instance  u64
	greater_depth  bool = true
	plane          u64
	bytes_per_row  u64
}

pub struct NativeReply {
pub:
	handles        []arc.Arc[metalrenderer.NativeHandle]
	devices        []DeviceInfo
	boolean        bool
	unified_memory bool
	apple_gpu      bool
	size           Size
	float_size     FloatSize
	integer        int
	count          u64
	bytes          []u8
}

fn (reply &NativeReply) handle() ?arc.Arc[metalrenderer.NativeHandle] {
	if reply.handles.len == 0 { return none }
	return reply.handles[0].clone()
}

pub enum LogLevel {
	error
	info
}

pub struct Backend {
pub:
	resource           NativeResource
	platform           Platform
	runtime_shaders    bool
	debug_test_support bool
	call               fn (&NativeResource, &NativeCall) !NativeReply       = missing_call
	shader_assets      fn (&NativeResource) !ShaderAssets                   = missing_shader_assets
	append_path        fn (&NativeResource, &PaintedPath, mut PathArrays) ! = missing_append_path
	quad_depth_scale   fn (&NativeResource, int) !f32                       = missing_depth_scale
	quad_depth         fn (&NativeResource, u32, f32) !f32                  = missing_quad_depth
	completed          fn (&NativeResource, u64, FrameCompletion) !         = missing_completed
	log                fn (&NativeResource, LogLevel, &string)              = default_log
}

fn missing_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing metalrenderer native dependency: ${call.op}')
}

fn missing_shader_assets(_ &NativeResource) !ShaderAssets {
	return error('missing metalrenderer generated scene.h / compiled shaders.metallib dependency')
}

fn missing_append_path(_ &NativeResource, _ &PaintedPath, mut _ PathArrays) ! {
	return error('missing metalrenderer PaintedPath.append_to dependency')
}

fn missing_depth_scale(_ &NativeResource, _ int) !f32 {
	return error('missing metalrenderer gpui.quad_depth_scale dependency')
}

fn missing_quad_depth(_ &NativeResource, _ u32, _ f32) !f32 {
	return error('missing metalrenderer gpui.quad_depth dependency')
}

fn missing_completed(_ &NativeResource, _ u64, _ FrameCompletion) ! {
	return error('missing metalrenderer Metal completion-block dependency')
}

fn default_log(_ &NativeResource, _ LogLevel, message &string) { eprintln(*message) }

pub struct Context implements IClone {
	owner arc.Arc[metalrenderer.PoolCell]
}

pub fn (context &Context) clone() Context { return Context{ owner: context.owner.clone() } }

struct InstanceBuffer implements Owned {
	metal_buffer arc.Arc[metalrenderer.NativeHandle]
	size         u64
}

struct InstanceBufferPool {
mut:
	buffer_size u64 = default_instance_buffer_size
	buffers     []InstanceBuffer
}

struct InstanceBinding implements IClone {
	buffer arc.Arc[metalrenderer.NativeHandle]
	offset u64
}

struct InstanceBindings {
	quads              InstanceBinding
	path_tiles         InstanceBinding
	path_curves        InstanceBinding
	path_paints        InstanceBinding
	shadows            InstanceBinding
	underlines         InstanceBinding
	monochrome_sprites InstanceBinding
	polychrome_sprites InstanceBinding
	surfaces           InstanceBinding
	native_views       InstanceBinding
}

struct FilledBuffer implements Owned {
	buffer  InstanceBuffer
	written u64
}

struct InstanceBufferWriter implements Owned {
	device         arc.Arc[metalrenderer.NativeHandle]
	pool           Context
	backend        arc.Arc[metalrenderer.Backend]
	unified_memory bool
mut:
	filled  []FilledBuffer
	current []InstanceBuffer
	offset  u64
}

struct FrameResources implements Owned {
mut:
	buffers  []InstanceBuffer
	textures []arc.Arc[metalrenderer.NativeHandle]
}

pub struct FrameCompletion implements IClone {
	owner arc.Arc[metalrenderer.CompletionCell]
}

pub fn (completion &FrameCompletion) clone() FrameCompletion {
	return FrameCompletion{ owner: completion.owner.clone() }
}

pub struct MetalRenderer {
	backend           arc.Arc[metalrenderer.Backend]
	device            arc.Arc[metalrenderer.NativeHandle]
	layer_owner       []arc.Arc[metalrenderer.NativeHandle]
	is_apple_gpu      bool
	is_unified_memory bool
	command_queue     arc.Arc[metalrenderer.NativeHandle]
	pipelines         []arc.Arc[metalrenderer.NativeHandle]
	depth_write       arc.Arc[metalrenderer.NativeHandle]
	depth_test        arc.Arc[metalrenderer.NativeHandle]
	instance_pool     Context
	atlas             arc.Arc[metalrenderer.NativeHandle]
	video_cache       arc.Arc[metalrenderer.NativeHandle]
mut:
	transaction        bool
	opaque             bool
	shows_native_views bool
	depth_texture      []arc.Arc[metalrenderer.NativeHandle]
	headless_target    []arc.Arc[metalrenderer.NativeHandle]
}

pub struct MetalHeadlessRenderer {
mut:
	renderer MetalRenderer
}
