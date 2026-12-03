// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

pub fn least_common_multiple(left u64, right u64) u64 {
	mut first := left
	mut second := right
	for second != 0 {
		remainder := first % second
		first = second
		second = remainder
	}
	return left / first * right
}

fn min(left u64, right u64) u64 { return if left < right { left } else { right } }

fn max(left u64, right u64) u64 { return if left > right { left } else { right } }

fn next_multiple(value u64, alignment u64) u64 {
	assert alignment > 0
	remainder := value % alignment
	return if remainder == 0 { value } else { value + alignment - remainder }
}

fn ceil_div(value u64, divisor u64) u64 { return value / divisor + u64(value % divisor != 0) }

// BEGIN WGPU SOURCE COMMENTS shader_source
// Source L23: Shader variant for backends with storage buffer support.
// Source L29: Shader variant for adapters without storage buffers (WebGL2 and some OpenGL ES drivers).
// Source L35: Subpixel text rendering requires dual-source blending, so it gets its own variants.
// END WGPU SOURCE COMMENTS
pub fn shader_source(texture bool, subpixel bool) string {
	common := $embed_file('shaders/shaders.wgsl').to_string()
	transport := if texture {
		$embed_file('shaders/shaders_webgl.wgsl').to_string()
	} else {
		$embed_file('shaders/shaders_storage.wgsl').to_string()
	}
	if subpixel {
		return 'enable dual_source_blending;\n' + common + transport + $embed_file('shaders/shaders_subpixel.wgsl').to_string()
	}
	return common + transport
}

// BEGIN WGPU SOURCE COMMENTS create_bind_group_layouts
// Source L589: Path tiles read their curves and paints too. The texture transport
// Source L590: reads all three from the one instance texture.
// END WGPU SOURCE COMMENTS
pub fn create_bind_group_layouts(device &Resource, texture bool) WgpuBindGroupLayouts {
	globals := make_resource(device, BindGroupLayoutDescriptor{
		label:   'globals_layout'
		entries: [
			LayoutEntry{ binding: 0, visibility: .vertex_fragment, kind: .uniform_buffer, min_binding_size: 32 },
			LayoutEntry{ binding: 1, visibility: .fragment, kind: .uniform_buffer, min_binding_size: 32 },
		]
	}, [])
	instance_kind := if texture { BindingKind.uint_texture } else { BindingKind.storage_buffer }
	instances := make_resource(device, BindGroupLayoutDescriptor{
		label:   'instances_layout'
		entries: [
			LayoutEntry{ binding: 0, visibility: .vertex_fragment, kind: instance_kind },
		]
	}, [])
	mut path_entries := [LayoutEntry{ binding: 0, visibility: .vertex_fragment, kind: instance_kind }]
	if !texture {
		path_entries << LayoutEntry{ binding: 1, visibility: .vertex_fragment, kind: instance_kind }
		path_entries << LayoutEntry{ binding: 2, visibility: .vertex_fragment, kind: instance_kind }
	}
	paths := make_resource(device, BindGroupLayoutDescriptor{ label: 'path_tiles_layout', entries: path_entries }, [])
	atlas := make_resource(device, BindGroupLayoutDescriptor{
		label:   'texture_layout'
		entries: [
			LayoutEntry{ binding: 0, visibility: .vertex_fragment, kind: .float_texture },
			LayoutEntry{ binding: 1, visibility: .vertex_fragment, kind: .filtering_sampler },
		]
	}, [])
	surfaces := make_resource(device, BindGroupLayoutDescriptor{
		label:   'surfaces_layout'
		entries: [
			LayoutEntry{ binding: 0, visibility: .vertex_fragment, kind: .uniform_buffer, min_binding_size: 32 },
			LayoutEntry{ binding: 1, visibility: .fragment, kind: .float_texture },
			LayoutEntry{ binding: 2, visibility: .fragment, kind: .float_texture },
			LayoutEntry{ binding: 3, visibility: .fragment, kind: .filtering_sampler },
		]
	}, [])
	return WgpuBindGroupLayouts{ globals: globals, instances: instances, path_tiles: paths, texture: atlas, surfaces: surfaces }
}

// BEGIN WGPU SOURCE COMMENTS create_instance_texture
// Source L186: Used when storage buffers are unavailable. A uint texture keeps the records available to
// Source L187: both shader stages while preserving integer and floating-point bit patterns exactly.
// END WGPU SOURCE COMMENTS
pub fn create_instance_texture(device &Resource, requested_capacity u64, maximum u32) (InstanceData, u64) {
	texels := ceil_div(requested_capacity, instance_texture_texel_size)
	width := u32(max(u64(1), min(texels, u64(maximum))))
	height := u32(max(u64(1), min(ceil_div(texels, u64(width)), u64(maximum))))
	texture := make_resource(device, TextureDescriptor{
		label:           'instance_texture'
		width:           width
		height:          height
		format:          rgba32_uint
		texture_binding: true
		copy_dst:        true
	}, [])
	view := texture_view(device, &texture)
	capacity := u64(width) * u64(height) * instance_texture_texel_size
	return InstanceData{ transport: .texture, resource: texture, view: [view], width: width, height: height }, capacity
}

fn create_pipeline(device &Resource, name string, vertex string, fragment string,
	globals &Resource, data &Resource, texture_layout ?&Resource, format TextureFormat,
	blend BlendMode, depth_write bool, color_only bool, shader &Resource) Resource {
	mut layouts := [globals.clone(), data.clone()]
	if texture := texture_layout { layouts << texture.clone() }
	mut ids := []u64{}
	for layout in layouts { ids << layout.id() }
	layout := make_resource(device, PipelineLayoutDescriptor{ label: '${name}_layout', layouts: ids }, layouts)
	return make_resource(device, PipelineDescriptor{
		label:          name
		layout:         layout.id()
		shader:         shader.id()
		vertex_entry:   vertex
		fragment_entry: fragment
		format:         format
		blend:          blend
		depth_write:    depth_write
		color_only:     color_only
	}, [layout, shader.clone()])
}

// BEGIN WGPU SOURCE COMMENTS create_pipelines
// Source L734: Diagnostic guard: verify the device actually has
// Source L735: DUAL_SOURCE_BLENDING. We have a crash report (ZED-5G1) where a
// Source L736: feature mismatch caused a wgpu-hal abort, but we haven't
// Source L737: identified the code path that produces the mismatch. This
// Source L738: guard prevents the crash and logs more evidence.
// Source L739: Remove this check once:
// Source L740: a) We find and fix the root cause, or
// Source L741: b) There are no reports of this warning appearing for some time.
// END WGPU SOURCE COMMENTS
pub fn create_pipelines(device &Resource, layouts &WgpuBindGroupLayouts, format TextureFormat,
	alpha AlphaMode, requested_dual_source bool, device_dual_source bool, texture bool) WgpuPipelines {
	if requested_dual_source && !device_dual_source {
		device.log('error', 'BUG: dual_source_blending flag is true but device does not have DUAL_SOURCE_BLENDING enabled. Falling back to mono text rendering. Please report this at https://github.com/zed-industries/zed/issues')
	}
	dual_source := requested_dual_source && device_dual_source
	shader := make_resource(device, ShaderDescriptor{ label: 'gpui_shaders', source: shader_source(texture, false) }, [])
	premultiplied := alpha == .pre_multiplied
	blend := if premultiplied { BlendMode.premultiplied } else { BlendMode.alpha }
	quads := create_pipeline(device, 'quads', 'vs_quad', 'fs_quad', &layouts.globals, &layouts.instances, none, format, blend, false, false, &shader)
	opaque := create_pipeline(device, 'opaque_quads', 'vs_opaque_quad', 'fs_opaque_quad', &layouts.globals, &layouts.instances, none, format, .none, true, false, &shader)
	shadows := create_pipeline(device, 'shadows', 'vs_shadow', 'fs_shadow', &layouts.globals, &layouts.instances, none, format, blend, false, false, &shader)
	paths := create_pipeline(device, 'path_tiles', 'vs_path_tile', 'fs_path_tile', &layouts.globals, &layouts.path_tiles, none, format, blend, false, false, &shader)
	underlines := create_pipeline(device, 'underlines', 'vs_underline', 'fs_underline', &layouts.globals, &layouts.instances, none, format, blend, false, false, &shader)
	mono := create_pipeline(device, 'mono_sprites', 'vs_mono_sprite', 'fs_mono_sprite', &layouts.globals, &layouts.instances, &layouts.texture, format, blend, false, false, &shader)
	mut subpixel := []Resource{}
	if dual_source {
		subpixel_shader := make_resource(device, ShaderDescriptor{ label: 'gpui_subpixel_shaders', source: shader_source(texture, true) }, [])
		subpixel << create_pipeline(device, 'subpixel_sprites', 'vs_mono_sprite', 'fs_subpixel_sprite', &layouts.globals, &layouts.instances, &layouts.texture, format, .subpixel, false, true, &subpixel_shader)
	}
	poly := create_pipeline(device, 'poly_sprites', 'vs_poly_sprite', 'fs_poly_sprite', &layouts.globals, &layouts.instances, &layouts.texture, format, blend, false, false, &shader)
	surfaces := create_pipeline(device, 'surfaces', 'vs_surface', 'fs_surface', &layouts.globals, &layouts.surfaces, none, format, blend, false, false, &shader)
	return WgpuPipelines{
		quads:               quads
		opaque_quads:        opaque
		shadows:             shadows
		path_tiles:          paths
		underlines:          underlines
		mono_sprites:        mono
		subpixel_sprites:    subpixel
		poly_sprites:        poly
		surfaces:            surfaces
		premultiplied_alpha: premultiplied
	}
}
