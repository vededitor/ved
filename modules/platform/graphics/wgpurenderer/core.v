// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

import modules.gpui.geometry
import math
import os

pub fn rendering_parameters(host &Host) RenderingParameters {
	return rendering_parameters_from_values(host, os.getenv('ZED_FONTS_GAMMA'),
		os.getenv('ZED_FONTS_GRAYSCALE_ENHANCED_CONTRAST'), os.getenv('ZED_FONTS_SUBPIXEL_ENHANCED_CONTRAST'))
}

fn parse_f32(value &string) !f32 {
	// The existing geometry port implements Rust f32::from_str with direct
	// single-precision rounding, including NaN/infinity and strict whole input.
	with_unit := *value + 'px'
	return geometry.parse_pixels(&with_unit)!.value
}

pub fn rendering_parameters_from_values(host &Host, gamma_value string, grayscale string, subpixel string) RenderingParameters {
	parsed := parse_f32(&gamma_value) or { f32(1.8) }
	// Rust clamp preserves NaN; f32::max(0) instead chooses zero for NaN.
	gamma := if parsed < 1 {
		f32(1)
	} else if parsed > 2.2 {
		f32(2.2)
	} else {
		parsed
	}
	gray := parse_f32(&grayscale) or { f32(1) }
	sub := parse_f32(&subpixel) or { f32(0.5) }
	return RenderingParameters{
		gamma_ratios:                host.core.get().api().gamma_correction_ratios(gamma)
		grayscale_enhanced_contrast: if gray > 0 { gray } else { f32(0) }
		subpixel_enhanced_contrast:  if sub > 0 { sub } else { f32(0) }
	}
}

// BEGIN WGPU SOURCE COMMENTS new_renderer_core
// Source L196: GPU resources that must be dropped together during device recovery.
// Source L228: Read by the headless renderer to create its render target.
// END WGPU SOURCE COMMENTS
pub fn new_renderer_core(context &WgpuContext, atlas Resource, target_format TextureFormat, alpha AlphaMode) WgpuRendererCore {
	device := context.device.clone()
	queue := context.queue.clone()
	host := device.host()
	parameters := rendering_parameters(&host)
	texture := context.uses_texture_instance_data
	layouts := create_bind_group_layouts(&device, texture)
	pipelines := create_pipelines(&device, &layouts, target_format, alpha,
		context.dual_source_blending, context.device_dual_source_blending, texture)
	sampler := make_resource(&device, SamplerDescriptor{ label: 'atlas_sampler' }, [])
	gamma_offset := next_multiple(32, context.limits.min_uniform_buffer_offset_alignment)
	globals := make_resource(&device, BufferDescriptor{ label: 'globals_buffer', size: gamma_offset + 32, uniform: true, copy_dst: true }, [])
	instance_data, capacity, maximum, alignment := initial_instance_data(&device, context.limits, texture)
	globals_binding := make_resource(&device, BindGroupDescriptor{
		label:   'globals_bind_group'
		layout:  layouts.globals.id()
		entries: [
			BindingResource{ binding: 0, kind: .uniform_buffer, id: globals.id(), size: 32 },
			BindingResource{ binding: 1, kind: .uniform_buffer, id: globals.id(), offset: gamma_offset, size: 32 },
		]
	}, [globals.clone(), layouts.globals.clone()])
	return WgpuRendererCore{
		res:                         WgpuResources{
			device:             device
			queue:              queue
			pipelines:          pipelines
			bind_group_layouts: layouts
			atlas_sampler:      sampler
			globals_buffer:     globals
			globals_bind_group: globals_binding
			instance_data:      instance_data
		}
		atlas:                       atlas
		gamma_offset:                gamma_offset
		instance_data_capacity:      capacity
		max_instance_data_size:      maximum
		instance_data_alignment:     alignment
		uses_texture_instance_data:  texture
		rendering_params:            parameters
		dual_source_blending:        context.dual_source_blending
		device_dual_source_blending: context.device_dual_source_blending
		transient_attachments:       context.transient_attachments
		adapter_info:                context.adapter_info.clone()
		target_format:               target_format
		max_texture_dimension:       context.limits.max_texture_dimension_2d
	}
}

pub fn (core &WgpuRendererCore) resources() &WgpuResources { return &core.res }

pub fn (mut core WgpuRendererCore) resources_mut() &WgpuResources { return &core.res }

pub fn (mut core WgpuRendererCore) rebuild_pipelines(format TextureFormat, alpha AlphaMode) {
	wgpu_renderer_core_rebuild_pipelines_impl(mut core, format, alpha)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_rebuild_pipelines_impl(mut core WgpuRendererCore, format TextureFormat, alpha AlphaMode) {
	core.res.pipelines = create_pipelines(&core.res.device, &core.res.bind_group_layouts,
		format, alpha, core.dual_source_blending, core.device_dual_source_blending, core.uses_texture_instance_data)
}

fn append_word(mut bytes []u8, value u32) {
	bytes << u8(value)
	bytes << u8(value >> 8)
	bytes << u8(value >> 16)
	bytes << u8(value >> 24)
}

pub fn global_params_bytes(value GlobalParams) []u8 {
	mut bytes := []u8{cap: 32}
	for f in value.viewport_size { append_word(mut bytes, math.f32_bits(f)) }
	append_word(mut bytes, value.path_paint_base)
	append_word(mut bytes, value.path_curve_base)
	append_word(mut bytes, math.f32_bits(value.depth_scale))
	append_word(mut bytes, value.quad_count)
	append_word(mut bytes, value.premultiplied_alpha)
	append_word(mut bytes, value.pad)
	return bytes
}

pub fn gamma_params_bytes(value GammaParams) []u8 {
	mut bytes := []u8{cap: 32}
	for f in value.gamma_ratios { append_word(mut bytes, math.f32_bits(f)) }
	append_word(mut bytes, math.f32_bits(value.grayscale_enhanced_contrast))
	append_word(mut bytes, math.f32_bits(value.subpixel_enhanced_contrast))
	append_word(mut bytes, value.is_bgr)
	append_word(mut bytes, value.pad)
	return bytes
}

pub fn (mut core WgpuRendererCore) ensure_depth_texture(size Size) {
	wgpu_renderer_core_ensure_depth_texture_impl(mut core, size)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_ensure_depth_texture_impl(mut core WgpuRendererCore, size Size) {
	width := u32(size.width)
	height := u32(size.height)
	if core.depth_texture.len > 0 && core.depth_texture[0].texture.width() == width && core.depth_texture[0].texture.height() == height {
		return
	}
	texture := make_resource(&core.res.device, TextureDescriptor{
		label:                'depth_texture'
		width:                width
		height:               height
		format:               depth32_float
		render_attachment:    true
		transient_attachment: core.transient_attachments
	}, [])
	view := texture_view(&core.res.device, &texture)
	core.depth_texture = [DepthTexture{ texture: texture, view: view }]
}

pub fn instance_range(start int, end int) Range { return Range{ start: u32(start), end: u32(end) } }

fn initial_instance_data(device &Resource, limits Limits, texture bool) (InstanceData, u64, u64, u64) {
	if texture {
		dimension := u64(limits.max_texture_dimension_2d)
		maximum := min(dimension * dimension * instance_texture_texel_size, max_instance_buffer_size)
		data, actual := create_instance_texture(device, min(u64(2 * 1024 * 1024), maximum), u32(dimension))
		return data, actual, maximum, instance_texture_texel_size
	}
	maximum := min(min(limits.max_buffer_size, limits.max_storage_buffer_binding_size), max_instance_buffer_size)
	capacity := min(u64(2 * 1024 * 1024), maximum)
	buffer := make_resource(device, BufferDescriptor{ label: 'instance_buffer', size: capacity, storage: true, copy_dst: true }, [])
	return InstanceData{ transport: .storage, resource: buffer }, capacity, maximum, limits.min_storage_buffer_offset_alignment
}
