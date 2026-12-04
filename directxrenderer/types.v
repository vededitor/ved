// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync
import sync.arc

pub const disable_direct_composition = 'GPUI_DISABLE_DIRECT_COMPOSITION'
pub const max_instance_buffer_size = u64(256 * 1024 * 1024)
pub const buffer_count = u32(3)

pub enum Format {
	bgra8_unorm
	depth32_float
}

pub enum Usage {
	default_usage
	dynamic
	staging
}

pub enum Scaling {
	none
	stretch
}

pub enum AlphaMode {
	ignore
	premultiplied
}

pub enum BlendFactor {
	zero
	one
	source_alpha
	inverse_source_alpha
	source1_color
	inverse_source1_color
}

pub enum DepthWrite {
	zero
	all
}

pub enum ShaderModule {
	quad
	opaque_quad
	shadow
	underline
	path_tile
	monochrome_sprite
	subpixel_sprite
	polychrome_sprite
}

pub enum ShaderTarget {
	vertex
	fragment
}

pub enum BackgroundAppearance {
	opaque
	transparent
	blurred
}

pub enum BatchKind {
	shadows
	quads
	paths
	underlines
	monochrome_sprites
	subpixel_sprites
	polychrome_sprites
	surfaces
	native_views
}

pub enum LogLevel {
	debug_level
	info
	error
}

pub struct FontInfo {
pub:
	gamma_ratios                [4]f32
	grayscale_enhanced_contrast f32
	subpixel_enhanced_contrast  f32
	is_bgr                      bool
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing directxrenderer native release dependency') }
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
	return if handle.raw != 0 { handle.raw } else { handle.resource.id }
}

pub struct Size {
pub:
	width  int
	height int
}

pub struct Viewport {
pub:
	x         f32
	y         f32
	width     f32
	height    f32
	min_depth f32
	max_depth f32 = 1
}

pub struct SwapChainDescriptor {
pub:
	width                u32
	height               u32
	format               Format = .bgra8_unorm
	stereo               bool
	sample_count         u32 = 1
	sample_quality       u32
	render_target_output bool = true
	buffer_count         u32  = buffer_count
	scaling              Scaling
	flip_sequential      bool = true
	alpha                AlphaMode
	flags                u32
}

pub struct TextureDescriptor {
pub:
	width              u32
	height             u32
	mip_levels         u32    = 1
	array_size         u32    = 1
	format             Format = .depth32_float
	sample_count       u32    = 1
	sample_quality     u32
	usage              Usage
	bind_depth_stencil bool
	bind_render_target bool
	cpu_read           bool
	cpu_write          bool
	misc_flags         u32
}

pub struct BufferDescriptor {
pub:
	byte_width      u32
	usage           Usage = .dynamic
	constant_buffer bool
	shader_resource bool
	cpu_write       bool = true
	structured      bool
	stride          u32
}

pub struct RasterizerDescriptor {
pub:
	solid                   bool = true
	cull_none               bool = true
	front_counter_clockwise bool
	depth_bias              int
	depth_bias_clamp        f32
	slope_scaled_depth_bias f32
	depth_clip              bool = true
	scissor                 bool
	multisample             bool = true
	antialiased_line        bool
}

pub struct BlendDescriptor {
pub:
	alpha_to_coverage bool
	independent_blend bool
	enabled           bool
	add_rgb           bool = true
	add_alpha         bool = true
	source_rgb        BlendFactor
	source_alpha      BlendFactor
	destination_rgb   BlendFactor
	destination_alpha BlendFactor
	write_mask        u8 = 15
}

pub struct DepthDescriptor {
pub:
	enabled            bool = true
	write              DepthWrite
	greater            bool = true
	stencil_enabled    bool
	stencil_read_mask  u8   = 255
	stencil_write_mask u8   = 255
	front_keep         bool = true
	back_keep          bool = true
	front_always       bool = true
	back_always        bool = true
}

pub struct SamplerDescriptor {
pub:
	linear_min_mag_mip bool = true
	wrap_u             bool = true
	wrap_v             bool = true
	wrap_w             bool = true
	mip_bias           f32
	max_anisotropy     u32  = 1
	comparison_always  bool = true
	border             [4]f32
	min_lod            f32
	max_lod            f32 = 3.402823466e+38
}

pub struct InstanceArray implements IClone {
pub mut:
	stride u64 = 1
	bytes  []u8
}

pub fn (values &InstanceArray) len() int {
	return if values.stride == 0 { 0 } else { values.bytes.len / int(values.stride) }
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

pub struct PrimitiveBatch {
pub:
	kind       BatchKind
	start      int
	end        int
	texture_id u64
}

pub fn (batch PrimitiveBatch) len() int { return batch.end - batch.start }

pub struct PaintSurface {
pub:
	id u64
}

pub struct Scene implements IClone {
pub:
	shadows            InstanceArray = InstanceArray{ stride: 112 }
	quads              InstanceArray = InstanceArray{ stride: 160 }
	paths              []PaintedPath
	underlines         InstanceArray = InstanceArray{ stride: 64 }
	monochrome_sprites InstanceArray = InstanceArray{ stride: 112 }
	subpixel_sprites   InstanceArray = InstanceArray{ stride: 112 }
	polychrome_sprites InstanceArray = InstanceArray{ stride: 96 }
	surfaces           []PaintSurface
	native_views       []u64
	batches            []PrimitiveBatch
}

pub struct Image {
pub:
	width  u32
	height u32
	pixels []u8
}

pub struct GpuSpecs {
pub:
	is_software_emulated bool
	device_name          string
	driver_name          string
	driver_info          string
}

pub enum NativeOp {
	cast_dxgi_device
	cast_annotation
	cast_context1
	create_atlas
	atlas_device_lost
	atlas_texture
	create_swap_chain_composition
	create_swap_chain_window
	make_window_association
	get_swap_chain_buffer
	create_render_target_view
	create_depth_texture
	create_depth_view
	create_rasterizer
	set_rasterizer
	create_blend
	create_depth_state
	create_buffer
	create_buffer_view
	create_vertex_shader
	create_fragment_shader
	create_sampler
	create_composition_device
	create_composition_target
	create_composition_visual
	composition_content
	composition_root
	composition_commit
	clear_render_target
	clear_depth
	set_render_targets
	set_viewport
	vs_constant_buffers
	ps_constant_buffers
	vs_shader_resources
	ps_shader_resources
	ps_samplers
	set_topology
	set_vertex_shader
	set_fragment_shader
	set_blend_state
	set_depth_state
	draw_instanced
	map_write
	write_mapped
	unmap
	present
	resize_buffers
	clear_state
	flush
	discard_view
	annotation_status
	begin_event
	end_event
	adapter_description
	adapter_driver_version
	dwrite_factory
	dwrite_rendering_params
	dwrite_font_parameters
	cast_debug_device
	report_live_objects
	canonicalize_shader_path
	compile_shader
	shader_blob_bytes
	texture_description
	create_staging_texture
	copy_resource
	map_read
}

pub struct NativeCall implements IClone {
pub:
	op                 NativeOp
	target             u64
	other              u64
	third              u64
	hwnd               u64
	ids                []u64
	text               string
	entry              string
	profile            string
	bytes              []u8
	count              u64
	first              u64
	index              u32
	boolean            bool
	flags              u32
	swap_chain         SwapChainDescriptor
	texture            TextureDescriptor
	buffer             BufferDescriptor
	rasterizer         RasterizerDescriptor
	blend              BlendDescriptor
	depth              DepthDescriptor
	sampler            SamplerDescriptor
	viewport           Viewport
	color              [4]f32
	depth_value        f32
	write_mode_discard bool
}

pub struct NativeReply {
pub:
	handles            []arc.Arc[directxrenderer.NativeHandle]
	error_blob         []arc.Arc[directxrenderer.NativeHandle]
	compile_failed     bool
	boolean            bool
	integer            u64
	vendor_id          u32
	adapter_flags      u32
	description        []u16
	text               string
	bytes              []u8
	row_pitch          u64
	texture            TextureDescriptor
	gamma              f32
	grayscale_contrast f32
	subpixel_contrast  f32
	pixel_geometry_bgr bool
}

fn (reply &NativeReply) handle() ?arc.Arc[directxrenderer.NativeHandle] {
	if reply.handles.len == 0 { return none }
	return reply.handles[0].clone()
}

pub struct ShaderBytes {
pub:
	bytes []u8
}

pub struct Backend {
pub:
	resource          NativeResource
	debug             bool
	shader_directory  string = 'directxrenderer/assets'
	call              fn (&NativeResource, &NativeCall) !NativeReply                = missing_call
	shader_bytes      fn (&NativeResource, ShaderModule, ShaderTarget) !ShaderBytes = missing_shader_bytes
	append_path       fn (&NativeResource, &PaintedPath, mut PathArrays) !          = missing_append_path
	quad_depth_scale  fn (&NativeResource, int) !f32           = missing_depth_scale
	quad_depth        fn (&NativeResource, u32, f32) !f32      = missing_depth
	gamma_ratios      fn (&NativeResource, f32) ![4]f32        = missing_gamma
	recovery_decision fn (&NativeResource, int, &string) !bool = missing_recovery
	log               fn (&NativeResource, LogLevel, &string)  = default_log
}

fn missing_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing directxrenderer native dependency: ' + call.op.str())
}

fn missing_shader_bytes(_ &NativeResource, _ ShaderModule, _ ShaderTarget) !ShaderBytes {
	return error('missing directxrenderer generated release shader bytecode')
}

fn missing_append_path(_ &NativeResource, _ &PaintedPath, mut _ PathArrays) ! {
	return error('missing directxrenderer PaintedPath.append_to dependency')
}

fn missing_depth_scale(_ &NativeResource, _ int) !f32 {
	return error('missing directxrenderer gpui.quad_depth_scale dependency')
}

fn missing_depth(_ &NativeResource, _ u32, _ f32) !f32 {
	return error('missing directxrenderer gpui.quad_depth dependency')
}

fn missing_gamma(_ &NativeResource, _ f32) ![4]f32 {
	return error('missing directxrenderer gpui.get_gamma_correction_ratios dependency')
}

fn missing_recovery(_ &NativeResource, _ int, _ &string) !bool {
	return error('missing directxrenderer try_to_recover_from_device_lost dependency')
}

fn default_log(_ &NativeResource, _ LogLevel, text &string) { eprintln(*text) }

pub struct DirectXDevices implements IClone {
pub:
	adapter        arc.Arc[directxrenderer.NativeHandle]
	dxgi_factory   arc.Arc[directxrenderer.NativeHandle]
	device         arc.Arc[directxrenderer.NativeHandle]
	device_context arc.Arc[directxrenderer.NativeHandle]
}

struct RendererDevices implements IClone {
	adapter        arc.Arc[directxrenderer.NativeHandle]
	dxgi_factory   arc.Arc[directxrenderer.NativeHandle]
	device         arc.Arc[directxrenderer.NativeHandle]
	device_context arc.Arc[directxrenderer.NativeHandle]
	context1       []arc.Arc[directxrenderer.NativeHandle]
	dxgi_device    []arc.Arc[directxrenderer.NativeHandle]
	annotation     []arc.Arc[directxrenderer.NativeHandle]
}

struct TargetResources {
mut:
	render_target      arc.Arc[directxrenderer.NativeHandle]
	render_target_view []arc.Arc[directxrenderer.NativeHandle]
	depth_texture      arc.Arc[directxrenderer.NativeHandle]
	depth_view         []arc.Arc[directxrenderer.NativeHandle]
	viewport           Viewport
}

struct NativeViewPair {
	object arc.Arc[directxrenderer.NativeHandle]
	views  []arc.Arc[directxrenderer.NativeHandle]
}

struct Resources {
	swap_chain arc.Arc[directxrenderer.NativeHandle]
mut:
	render_target      []arc.Arc[directxrenderer.NativeHandle]
	render_target_view []arc.Arc[directxrenderer.NativeHandle]
	depth_texture      arc.Arc[directxrenderer.NativeHandle]
	depth_view         []arc.Arc[directxrenderer.NativeHandle]
	viewport           Viewport
}

struct GlobalElements {
	global_params []arc.Arc[directxrenderer.NativeHandle]
	batch_params  []arc.Arc[directxrenderer.NativeHandle]
	sampler       []arc.Arc[directxrenderer.NativeHandle]
}

pub struct StructuredBuffer implements Owned {
	label  string
	stride u64
mut:
	buffer   arc.Arc[directxrenderer.NativeHandle]
	capacity u64
	view     []arc.Arc[directxrenderer.NativeHandle]
}

struct PipelineState {
	vertex   arc.Arc[directxrenderer.NativeHandle]
	fragment arc.Arc[directxrenderer.NativeHandle]
	blend    arc.Arc[directxrenderer.NativeHandle]
	depth    arc.Arc[directxrenderer.NativeHandle]
mut:
	instances StructuredBuffer
}

struct OpaqueQuadPipeline {
	vertex   arc.Arc[directxrenderer.NativeHandle]
	fragment arc.Arc[directxrenderer.NativeHandle]
	blend    arc.Arc[directxrenderer.NativeHandle]
	depth    arc.Arc[directxrenderer.NativeHandle]
}

struct RenderPipelines {
mut:
	shadow      PipelineState
	quad        PipelineState
	path_tiles  PipelineState
	path_curves StructuredBuffer
	path_paints StructuredBuffer
	underline   PipelineState
	monochrome  PipelineState
	subpixel    PipelineState
	polychrome  PipelineState
	opaque      OpaqueQuadPipeline
}

struct DirectComposition {
	device arc.Arc[directxrenderer.NativeHandle]
	target arc.Arc[directxrenderer.NativeHandle]
	visual arc.Arc[directxrenderer.NativeHandle]
}

// Every completed recovery step enters this owner immediately. An error drops
// all completed steps; successful installation moves the fields out with pop.
struct DeviceReplacement implements Owned, Drop {
mut:
	devices     []RendererDevices
	resources   []Resources
	globals     []GlobalElements
	pipelines   []RenderPipelines
	composition []DirectComposition
	released    bool
}

pub struct DirectXRenderer implements Owned, Drop {
	hwnd      u64
	font_info FontInfo
mut:
	backend     arc.Arc[directxrenderer.Backend]
	atlas       arc.Arc[directxrenderer.NativeHandle]
	devices     []RendererDevices
	resources   []Resources
	globals     GlobalElements
	pipelines   RenderPipelines
	composition []DirectComposition
	width       u32 = 1
	height      u32 = 1
	skip_draws  bool
	released    bool
}

struct Annotation['a] implements Owned, Drop {
	backend &'a arc.Arc[directxrenderer.Backend]
	handle  &'a NativeHandle
mut:
	ended bool
}

struct FontCache {
mut:
	mutex       sync.Mutex
	value       FontInfo
	initialized bool
}

__global (
	font_cache = FontCache{}
)

fn init() { font_cache.mutex.init() }
