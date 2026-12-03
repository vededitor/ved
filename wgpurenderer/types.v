// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. Port of gpui_wgpu/src/wgpu_renderer.rs.
module wgpurenderer

import sync.arc

pub const max_instance_buffer_size = u64(256 * 1024 * 1024)
pub const instance_texture_texel_size = u64(16)

pub struct Size {
pub:
	width  int
	height int
}

pub struct PodBounds {
pub:
	origin [2]f32
	size   [2]f32
}

pub fn pod_bounds(x f32, y f32, width f32, height f32) PodBounds {
	return PodBounds{ origin: [x, y]!, size: [width, height]! }
}

pub struct GlobalParams {
pub:
	viewport_size       [2]f32
	path_paint_base     u32
	path_curve_base     u32
	depth_scale         f32
	quad_count          u32
	premultiplied_alpha u32
	pad                 u32
}

pub struct SurfaceParams {
pub:
	bounds       PodBounds
	content_mask PodBounds
}

pub struct GammaParams {
pub:
	gamma_ratios                [4]f32
	grayscale_enhanced_contrast f32
	subpixel_enhanced_contrast  f32
	is_bgr                      u32
	pad                         u32
}

// Known format semantics are local; an unrecognized native format retains its
// full adapter identity and sRGB classification throughout fallback selection.
pub enum TextureFormatKind {
	bgra8_unorm
	rgba8_unorm
	bgra8_unorm_srgb
	rgba8_unorm_srgb
	rgba32_uint
	depth32_float
	native
}

pub struct TextureFormat {
pub:
	kind      TextureFormatKind
	native_id u64
	srgb      bool
}

pub const bgra8_unorm = TextureFormat{ kind: .bgra8_unorm }
pub const rgba8_unorm = TextureFormat{ kind: .rgba8_unorm }
pub const bgra8_unorm_srgb = TextureFormat{ kind: .bgra8_unorm_srgb, srgb: true }
pub const rgba8_unorm_srgb = TextureFormat{ kind: .rgba8_unorm_srgb, srgb: true }
pub const rgba32_uint = TextureFormat{ kind: .rgba32_uint }
pub const depth32_float = TextureFormat{ kind: .depth32_float }

pub fn native_texture_format(native_id u64, srgb bool) TextureFormat {
	return TextureFormat{ kind: .native, native_id: native_id, srgb: srgb }
}

pub enum AlphaMode {
	opaque
	pre_multiplied
	inherit
	post_multiplied
	auto
}

pub enum PresentMode {
	fifo
	mailbox
	immediate
	fifo_relaxed
	auto_vsync
	auto_no_vsync
}

pub enum ResourceKind {
	instance
	adapter
	device
	queue
	errors
	atlas
	context_slot
	surface
	frame
	texture
	texture_view
	buffer
	bind_group_layout
	bind_group
	sampler
	shader
	pipeline_layout
	pipeline
	encoder
	mapping_ticket
}

pub enum Transport {
	storage
	texture
}

pub enum StateKind {
	ready
	unconfigured
	released
}

pub enum BatchKind {
	quads
	shadows
	paths
	underlines
	monochrome_sprites
	subpixel_sprites
	polychrome_sprites
	surfaces
	native_views
}

pub enum FrameStatus {
	success
	suboptimal
	lost
	outdated
	timeout
	occluded
	validation
}

pub enum BlendMode {
	none
	alpha
	premultiplied
	subpixel
}

pub enum ShaderVisibility {
	vertex_fragment
	fragment
}

pub enum BindingKind {
	uniform_buffer
	storage_buffer
	uint_texture
	float_texture
	filtering_sampler
}

pub struct SurfaceOptions implements Owned {
pub:
	size                   Size
	transparent            bool
	preferred_present_mode ?PresentMode
}

pub struct SurfaceConfiguration implements Owned {
pub mut:
	format                        TextureFormat
	width                         u32
	height                        u32
	present_mode                  PresentMode = .fifo
	desired_maximum_frame_latency u32         = 2
	alpha_mode                    AlphaMode
}

pub struct SurfaceCapabilities implements IClone {
pub:
	formats       []TextureFormat
	alpha_modes   []AlphaMode
	present_modes []PresentMode
}

pub struct Limits {
pub:
	max_texture_dimension_2d            u32 = 8192
	max_buffer_size                     u64 = max_instance_buffer_size
	max_storage_buffer_binding_size     u64 = max_instance_buffer_size
	min_uniform_buffer_offset_alignment u64 = 256
	min_storage_buffer_offset_alignment u64 = 256
}

pub struct AdapterInfo implements IClone {
pub:
	name        string
	driver      string
	driver_info string
	is_cpu      bool
}

pub struct GpuSpecs implements IClone {
pub:
	is_software_emulated bool
	device_name          string
	driver_name          string
	driver_info          string
}

// Each snapshot ID transfers a separately retained native reference. A shared
// context slot owns its own references and may outlive every window renderer.
pub struct ContextSnapshot implements Owned {
pub:
	instance                    u64
	adapter                     u64
	device                      u64
	queue                       u64
	errors                      u64
	limits                      Limits
	adapter_info                AdapterInfo
	uses_texture_instance_data  bool
	dual_source_blending        bool
	device_dual_source_blending bool
	transient_attachments       bool
	headless_format             TextureFormat = rgba8_unorm
}

pub struct ContextIds {
pub:
	instance u64
	adapter  u64
	device   u64
	queue    u64
	errors   u64
}

pub struct WgpuContext {
pub:
	instance                    Resource
	adapter                     Resource
	device                      Resource
	queue                       Resource
	errors                      Resource
	limits                      Limits
	adapter_info                AdapterInfo
	uses_texture_instance_data  bool
	dual_source_blending        bool
	device_dual_source_blending bool
	transient_attachments       bool
	headless_format             TextureFormat
}

pub struct Host implements Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	apis []NativeApi
}

// Cloning a Resource clones an Arc owner of the same GPU allocation. Dependents
// retain their inputs: a bind group keeps an old buffer alive after growth.
pub struct Resource implements Drop {
	core arc.Arc[ResourceCore]
}

struct ResourceCore implements Drop {
mut:
	host         Host
	id           u64
	kind         ResourceKind
	dependencies []Resource
	width        u32
	height       u32
	format       TextureFormat
	size         u64
}

pub struct GpuContext {
pub:
	slot Resource
}

pub struct WgpuBindGroupLayouts {
	globals    Resource
	instances  Resource
	path_tiles Resource
	texture    Resource
	surfaces   Resource
}

pub struct WgpuPipelines {
	quads               Resource
	opaque_quads        Resource
	shadows             Resource
	path_tiles          Resource
	underlines          Resource
	mono_sprites        Resource
	subpixel_sprites    []Resource
	poly_sprites        Resource
	surfaces            Resource
	premultiplied_alpha bool
}

pub struct InstanceData {
	transport Transport
	resource  Resource
	view      []Resource
	width     u32
	height    u32
}

pub struct InstanceAllocation implements Owned {
pub:
	offset         u64
	size           u64
	first_instance u32
}

pub struct InstanceBinding {
pub:
	bind_group     Resource
	first_instance u32
}

pub struct PathTileBinding {
	tiles      InstanceBinding
	paint_base u32
	curve_base u32
}

pub struct InstanceBindings {
	quads              InstanceBinding
	shadows            InstanceBinding
	path_tiles         PathTileBinding
	underlines         InstanceBinding
	monochrome_sprites InstanceBinding
	subpixel_sprites   InstanceBinding
	polychrome_sprites InstanceBinding
}

struct CachedTextureBindGroup {
	texture_generation u64
	bind_group         Resource
}

pub struct WgpuResources {
pub mut:
	device                    Resource
	queue                     Resource
	pipelines                 WgpuPipelines
	bind_group_layouts        WgpuBindGroupLayouts
	atlas_sampler             Resource
	atlas_texture_bind_groups map[u64]CachedTextureBindGroup
	globals_buffer            Resource
	globals_bind_group        Resource
	instance_data             InstanceData
}

pub struct DepthTexture {
	texture Resource
	view    Resource
}

pub struct RenderingParameters implements Owned {
pub:
	gamma_ratios                [4]f32
	grayscale_enhanced_contrast f32
	subpixel_enhanced_contrast  f32
}

pub struct WgpuRendererCore {
pub mut:
	res                         WgpuResources
	atlas                       Resource
	gamma_offset                u64
	instance_data_capacity      u64
	max_instance_data_size      u64
	instance_data_alignment     u64
	uses_texture_instance_data  bool
	rendering_params            RenderingParameters
	is_bgr                      bool
	dual_source_blending        bool
	device_dual_source_blending bool
	transient_attachments       bool
	adapter_info                AdapterInfo
	depth_texture               []DepthTexture
	target_format               TextureFormat
	max_texture_dimension       u32
}

// The single-element owner arrays let pop() move a core or surface during a
// transition. ready owns both; unconfigured owns only a core; released owns neither.
pub struct WgpuRenderer {
pub mut:
	context                   []GpuContext
	compositor_gpu            ?u64
	state                     StateKind
	surfaces                  []Resource
	cores                     []WgpuRendererCore
	surface_config            SurfaceConfiguration
	atlas                     Resource
	transparent_alpha_mode    AlphaMode
	opaque_alpha_mode         AlphaMode
	max_texture_dimension     u32
	is_bgr                    bool
	failed_frame_count        u32
	device_errors             Resource
	observed_error_generation u64
	last_surface_error        ?string
	redraw                    bool
	browser                   bool
}

pub struct InstanceArray implements IClone {
pub mut:
	stride u64 = 1
	bytes  []u8
}

pub fn (a &InstanceArray) len() int { return a.bytes.len / int(a.stride) }

// PaintedPath.append_to is a sibling-module operation. Its adapter returns
// owned POD arrays and rebased curve/paint references; the local reserve, upload
// and bind order remains in write_path_tiles.
pub struct PaintedPath implements IClone {
pub:
	id         u64
	tile_count int
}

pub struct PrimitiveBatch {
pub:
	kind       BatchKind
	start      int
	end        int
	texture_id u64
}

pub struct Scene implements IClone {
pub:
	quads              InstanceArray = InstanceArray{ stride: 160 }
	shadows            InstanceArray = InstanceArray{ stride: 112 }
	paths              []PaintedPath
	underlines         InstanceArray = InstanceArray{ stride: 64 }
	monochrome_sprites InstanceArray = InstanceArray{ stride: 112 }
	subpixel_sprites   InstanceArray = InstanceArray{ stride: 112 }
	polychrome_sprites InstanceArray = InstanceArray{ stride: 96 }
	batches            []PrimitiveBatch
}

pub struct PathArrays {
pub mut:
	paints InstanceArray
	curves InstanceArray
	tiles  InstanceArray
}

pub struct Range {
pub:
	start u32
	end   u32
}

pub struct FrameSnapshot {
pub:
	status FrameStatus
	id     u64
	width  u32
	height u32
}

pub struct TextureInfoSnapshot {
pub:
	view       u64
	generation u64
}

pub struct HeadlessRenderTarget {
	texture Resource
	view    Resource
}

pub struct WgpuHeadlessRenderer {
pub mut:
	context                   WgpuContext
	core                      WgpuRendererCore
	render_target             []HeadlessRenderTarget
	observed_error_generation u64
}

pub struct RgbaImage {
pub:
	width  u32
	height u32
	pixels []u8
}

pub struct ErrorObservation {
pub:
	generation u64
	message    ?string
}

pub struct MappingResult {
pub:
	map_error ?string
}

pub struct InstanceCursor {
pub mut:
	offset u64
}
