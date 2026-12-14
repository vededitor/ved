// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

// Native wgpu and missing sibling-module contracts. Every call borrows its
// descriptor synchronously. A host must retain native references before return
// if it stores a resource ID; it must never retain pointers into a descriptor.
pub interface NativeApi {
	close()
	create_resource(device u64, descriptor &ResourceDescriptor) u64
	release_resource(kind ResourceKind, id u64)
	window_handle(window u64) !u64
	new_instance(window ?u64) u64
	create_surface(instance u64, window u64, canvas bool) !u64
	context_snapshot(slot u64) ?ContextSnapshot
	store_context(slot u64, context ContextIds)
	clear_context(slot u64)
	new_context(instance u64, surface u64, config &SurfaceOptions, compositor_gpu ?u64, reject_software bool) !ContextSnapshot
	new_headless_context() !ContextSnapshot
	check_surface_compatible(context ContextIds, surface u64) !
	surface_capabilities(surface u64, adapter u64) SurfaceCapabilities
	configure_surface(surface u64, device u64, configuration &SurfaceConfiguration)
	acquire_frame(surface u64) FrameSnapshot
	present(queue u64, frame u64)
	device_lost(errors u64) bool
	error_generation(errors u64) u64
	observe_error(errors u64, generation u64) ErrorObservation
	new_atlas(context ContextIds) u64
	atlas_before_frame(atlas u64)
	atlas_clear(atlas u64)
	atlas_device_lost(atlas u64, context ContextIds)
	atlas_texture_info(atlas u64, texture_id u64) ?TextureInfoSnapshot
	append_path(path u64, mut arrays PathArrays)
	quad_depth_scale(quad_count int) f32
	quad_depth(cursor u32, scale f32) f32
	gamma_correction_ratios(gamma f32) [4]f32
	write_buffer(queue u64, buffer u64, offset u64, data &[]u8)
	write_texture(queue u64, texture u64, x u32, y u32, width u32, data &[]u8, bytes_per_row u32)
	begin_pass(encoder u64, color_view u64, depth_view u64, color [4]f64)
	end_pass(encoder u64)
	set_pipeline(encoder u64, pipeline u64)
	set_bind_group(encoder u64, index u32, bind_group u64)
	set_viewport(encoder u64, width f32, height f32, min_depth f32, max_depth f32)
	draw(encoder u64, vertices Range, instances Range)
	submit(queue u64, encoder ?u64) u64
	copy_texture_to_buffer(encoder u64, texture u64, buffer u64, width u32, height u32, bytes_per_row u32)
	start_mapping(buffer u64) u64
	poll(device u64, submission u64, timeout_seconds u64) !
	await_mapping(ticket u64, timeout_seconds u64) !MappingResult
	mapped_bytes(buffer u64) ![]u8
	unmap(buffer u64)
	sleep_millis(milliseconds u64)
	log(level string, message &string)
}

// Descriptors preserve the renderer's choices. Native defaults omitted here are
// wgpu defaults: D2 textures, one mip/layer/sample, empty view formats, buffer
// mapped_at_creation=false, no dynamic offsets or binding arrays, and pipelines
// with CCW front face, fill mode, no culling, default multisampling/stencil/bias.
pub struct BufferDescriptor implements IClone {
pub:
	label    string
	size     u64
	uniform  bool
	storage  bool
	copy_dst bool
	map_read bool
}

pub struct TextureDescriptor implements IClone {
pub:
	label                string
	width                u32
	height               u32
	format               TextureFormat
	texture_binding      bool
	copy_dst             bool
	copy_src             bool
	render_attachment    bool
	transient_attachment bool
}

pub struct TextureViewDescriptor {
pub:
	texture u64
}

pub struct LayoutEntry {
pub:
	binding          u32
	visibility       ShaderVisibility
	kind             BindingKind
	min_binding_size u64
}

pub struct BindGroupLayoutDescriptor implements IClone {
pub:
	label   string
	entries []LayoutEntry
}

pub struct BindingResource {
pub:
	binding u32
	kind    BindingKind
	id      u64
	offset  u64
	size    u64
}

pub struct BindGroupDescriptor implements IClone {
pub:
	label   string
	layout  u64
	entries []BindingResource
}

pub struct SamplerDescriptor implements IClone {
pub:
	label      string
	linear_mag bool = true
	linear_min bool = true
}

pub struct ShaderDescriptor implements IClone {
pub:
	label  string
	source string
}

pub struct PipelineLayoutDescriptor implements IClone {
pub:
	label   string
	layouts []u64
}

pub struct PipelineDescriptor implements IClone {
pub:
	label                 string
	layout                u64
	shader                u64
	vertex_entry          string
	fragment_entry        string
	format                TextureFormat
	blend                 BlendMode
	color_only            bool
	depth_write           bool
	depth_format          TextureFormat = depth32_float
	depth_compare_greater bool          = true
	triangle_strip        bool          = true
}

pub struct EncoderDescriptor implements IClone {
pub:
	label string
}

pub type ResourceDescriptor = BufferDescriptor
	| TextureDescriptor
	| TextureViewDescriptor
	| BindGroupLayoutDescriptor
	| BindGroupDescriptor
	| SamplerDescriptor
	| ShaderDescriptor
	| PipelineLayoutDescriptor
	| PipelineDescriptor
	| EncoderDescriptor

// This placeholder can be embedded into a host while its native APIs are ported.
// Unimplemented services stop visibly instead of reporting fictitious success.
pub struct MissingNativeApi {}

fn missing_native(operation string) { panic('wgpurenderer: missing native adapter: ${operation}') }

pub fn (_ &MissingNativeApi) close() {}

pub fn (_ &MissingNativeApi) create_resource(_ u64, _ &ResourceDescriptor) u64 {
	missing_native('create_resource')
	return 0
}

pub fn (_ &MissingNativeApi) release_resource(_ ResourceKind, _ u64) {
	missing_native('release_resource')
}

pub fn (_ &MissingNativeApi) window_handle(_ u64) !u64 {
	return error('missing window_handle adapter')
}

pub fn (_ &MissingNativeApi) new_instance(_ ?u64) u64 {
	missing_native('new_instance')
	return 0
}

pub fn (_ &MissingNativeApi) create_surface(_ u64, _ u64, _ bool) !u64 {
	return error('missing create_surface adapter')
}

pub fn (_ &MissingNativeApi) context_snapshot(_ u64) ?ContextSnapshot {
	missing_native('context_snapshot')
	return none
}

pub fn (_ &MissingNativeApi) store_context(_ u64, _ ContextIds) { missing_native('store_context') }

pub fn (_ &MissingNativeApi) clear_context(_ u64) { missing_native('clear_context') }

pub fn (_ &MissingNativeApi) new_context(_ u64, _ u64, _ &SurfaceOptions, _ ?u64, _ bool) !ContextSnapshot {
	return error('missing new_context adapter')
}

pub fn (_ &MissingNativeApi) new_headless_context() !ContextSnapshot {
	return error('missing new_headless_context adapter')
}

pub fn (_ &MissingNativeApi) check_surface_compatible(_ ContextIds, _ u64) ! {
	return error('missing check_surface_compatible adapter')
}

pub fn (_ &MissingNativeApi) surface_capabilities(_ u64, _ u64) SurfaceCapabilities {
	missing_native('surface_capabilities')
	return SurfaceCapabilities{}
}

pub fn (_ &MissingNativeApi) configure_surface(_ u64, _ u64, _ &SurfaceConfiguration) {
	missing_native('configure_surface')
}

pub fn (_ &MissingNativeApi) acquire_frame(_ u64) FrameSnapshot {
	missing_native('acquire_frame')
	return FrameSnapshot{}
}

pub fn (_ &MissingNativeApi) present(_ u64, _ u64) { missing_native('present') }

pub fn (_ &MissingNativeApi) device_lost(_ u64) bool {
	missing_native('device_lost')
	return false
}

pub fn (_ &MissingNativeApi) error_generation(_ u64) u64 {
	missing_native('error_generation')
	return 0
}

pub fn (_ &MissingNativeApi) observe_error(_ u64, _ u64) ErrorObservation {
	missing_native('observe_error')
	return ErrorObservation{}
}

pub fn (_ &MissingNativeApi) new_atlas(_ ContextIds) u64 {
	missing_native('new_atlas')
	return 0
}

pub fn (_ &MissingNativeApi) atlas_before_frame(_ u64) { missing_native('atlas_before_frame') }

pub fn (_ &MissingNativeApi) atlas_clear(_ u64) { missing_native('atlas_clear') }

pub fn (_ &MissingNativeApi) atlas_device_lost(_ u64, _ ContextIds) {
	missing_native('atlas_device_lost')
}

pub fn (_ &MissingNativeApi) atlas_texture_info(_ u64, _ u64) ?TextureInfoSnapshot {
	missing_native('atlas_texture_info')
	return none
}

pub fn (_ &MissingNativeApi) append_path(_ u64, mut arrays PathArrays) {
	missing_native('append_path')
}

pub fn (_ &MissingNativeApi) quad_depth_scale(_ int) f32 {
	missing_native('quad_depth_scale')
	return 0
}

pub fn (_ &MissingNativeApi) quad_depth(_ u32, _ f32) f32 {
	missing_native('quad_depth')
	return 0
}

pub fn (_ &MissingNativeApi) gamma_correction_ratios(_ f32) [4]f32 {
	missing_native('gamma_correction_ratios')
	return [f32(0), 0, 0, 0]!
}

pub fn (_ &MissingNativeApi) write_buffer(_ u64, _ u64, _ u64, _ &[]u8) {
	missing_native('write_buffer')
}

pub fn (_ &MissingNativeApi) write_texture(_ u64, _ u64, _ u32, _ u32, _ u32, _ &[]u8, _ u32) {
	missing_native('write_texture')
}

pub fn (_ &MissingNativeApi) begin_pass(_ u64, _ u64, _ u64, _ [4]f64) {
	missing_native('begin_pass')
}

pub fn (_ &MissingNativeApi) end_pass(_ u64) { missing_native('end_pass') }

pub fn (_ &MissingNativeApi) set_pipeline(_ u64, _ u64) { missing_native('set_pipeline') }

pub fn (_ &MissingNativeApi) set_bind_group(_ u64, _ u32, _ u64) {
	missing_native('set_bind_group')
}

pub fn (_ &MissingNativeApi) set_viewport(_ u64, _ f32, _ f32, _ f32, _ f32) {
	missing_native('set_viewport')
}

pub fn (_ &MissingNativeApi) draw(_ u64, _ Range, _ Range) { missing_native('draw') }

pub fn (_ &MissingNativeApi) submit(_ u64, _ ?u64) u64 {
	missing_native('submit')
	return 0
}

pub fn (_ &MissingNativeApi) copy_texture_to_buffer(_ u64, _ u64, _ u64, _ u32, _ u32, _ u32) {
	missing_native('copy_texture_to_buffer')
}

pub fn (_ &MissingNativeApi) start_mapping(_ u64) u64 {
	missing_native('start_mapping')
	return 0
}

pub fn (_ &MissingNativeApi) poll(_ u64, _ u64, _ u64) ! { return error('missing poll adapter') }

pub fn (_ &MissingNativeApi) await_mapping(_ u64, _ u64) !MappingResult {
	return error('missing await_mapping adapter')
}

pub fn (_ &MissingNativeApi) mapped_bytes(_ u64) ![]u8 {
	return error('missing mapped_bytes adapter')
}

pub fn (_ &MissingNativeApi) unmap(_ u64) { missing_native('unmap') }

pub fn (_ &MissingNativeApi) sleep_millis(_ u64) { missing_native('sleep_millis') }

pub fn (_ &MissingNativeApi) log(_ string, _ &string) {}
