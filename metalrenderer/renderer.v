module metalrenderer

import sync.arc

pub fn shader_source() string { return $embed_file('assets/shaders.metal').to_string() }

fn system_default_device(backend &arc.Arc[metalrenderer.Backend]) !arc.Arc[metalrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .system_default_device }) or { return error('accessing a compatible Metal device: ${err}') }
}

fn create_device_ios(backend &arc.Arc[metalrenderer.Backend]) !arc.Arc[metalrenderer.NativeHandle] {
	return system_default_device(backend)
}

fn create_device(backend &arc.Arc[metalrenderer.Backend]) !arc.Arc[metalrenderer.NativeHandle] {
	if backend.get().platform == .ios { return create_device_ios(backend) }
	reply := native_call(backend, NativeCall{ op: .all_devices })!
	defer { drop_owned(reply) }
	if reply.devices.len == 0 {
		native_log(backend, .error, 'Unable to enumerate Metal devices; attempting to use system default device')
		return system_default_device(backend)
	}
	mut best := 0
	for index in 1 .. reply.devices.len {
		candidate := &reply.devices[index]
		current := &reply.devices[best]
		if (!candidate.removable && current.removable) || (candidate.removable == current.removable && candidate.low_power && !current.low_power) {
			best = index
		}
	}
	return reply.devices[best].device.clone()
}

fn configure_layer(backend &arc.Arc[metalrenderer.Backend], layer &NativeHandle, device &NativeHandle, transparent bool, display_p3 bool) ! {
	_ := native_call(backend, NativeCall{ op: .layer_device, target: layer.id(), other: device.id() })!
	_ := native_call(backend, NativeCall{ op: .layer_format, target: layer.id(), format: .bgra8_unorm })!
	if display_p3 { configure_display_p3(backend, layer)! }
	_ := native_call(backend, NativeCall{ op: .layer_opaque, target: layer.id(), boolean: !transparent })!
	_ := native_call(backend, NativeCall{ op: .layer_maximum_drawables, target: layer.id(), count: 3 })!
	if backend.get().debug_test_support {
		_ := native_call(backend, NativeCall{ op: .layer_framebuffer_only, target: layer.id(), boolean: false })!
	}
	_ := native_call(backend, NativeCall{ op: .layer_needs_display, target: layer.id(), boolean: true })!
	if backend.get().platform == .macos {
		_ := native_call(backend, NativeCall{ op: .layer_autoresizing, target: layer.id(), boolean: true })!
	}
}

fn configure_display_p3(backend &arc.Arc[metalrenderer.Backend], layer &NativeHandle) ! {
	reply := native_call(backend, NativeCall{ op: .display_p3_space })!
	defer { drop_owned(reply) }
	space := reply.handle() or {
		native_log(backend, .error, 'unable to create the Display P3 color space')
		return
	}
	defer { drop_owned(space) }
	_ := native_call(backend, NativeCall{ op: .layer_colorspace, target: layer.id(), other: space.get().id() })!
}

pub fn new_renderer(backend Backend, context Context, transparent bool, display_p3 bool) !MetalRenderer {
	return new_metal_renderer(backend, context, transparent, display_p3)
}

pub fn new_metal_renderer(backend Backend, context Context, transparent bool, display_p3 bool) !MetalRenderer {
	owner := arc.new(backend)
	device := create_device(&owner)!
	layer := native_handle(&owner, NativeCall{ op: .new_layer })!
	configure_layer(&owner, layer.get(), device.get(), transparent, display_p3)!
	return new_internal(owner, device, [layer], !transparent, context)
}

pub fn from_layer(backend Backend, context Context, layer &arc.Arc[metalrenderer.NativeHandle], transparent bool) !MetalRenderer {
	owner := arc.new(backend)
	device := create_device(&owner)!
	configure_layer(&owner, layer.get(), device.get(), transparent, false)!
	return new_internal(owner, device, [layer.clone()], !transparent, context)
}

pub fn new_headless(backend Backend, context Context) !MetalRenderer {
	owner := arc.new(backend)
	device := create_device(&owner)!
	return new_internal(owner, device, []arc.Arc[metalrenderer.NativeHandle]{}, true, context)
}

struct PipelineDefinition {
	label    string
	vertex   string
	fragment string
	blending bool
}

fn pipeline_definitions() []PipelineDefinition {
	return [
		PipelineDefinition{ label: 'path_tiles', vertex: 'path_tile_vertex', fragment: 'path_tile_fragment', blending: true },
		PipelineDefinition{ label: 'shadows', vertex: 'shadow_vertex', fragment: 'shadow_fragment', blending: true },
		PipelineDefinition{ label: 'quads', vertex: 'quad_vertex', fragment: 'quad_fragment', blending: true },
		PipelineDefinition{ label: 'opaque_quads', vertex: 'opaque_quad_vertex', fragment: 'opaque_quad_fragment' },
		PipelineDefinition{ label: 'underlines', vertex: 'underline_vertex', fragment: 'underline_fragment', blending: true },
		PipelineDefinition{ label: 'monochrome_sprites', vertex: 'monochrome_sprite_vertex', fragment: 'monochrome_sprite_fragment', blending: true },
		PipelineDefinition{ label: 'polychrome_sprites', vertex: 'polychrome_sprite_vertex', fragment: 'polychrome_sprite_fragment', blending: true },
		PipelineDefinition{ label: 'surfaces', vertex: 'surface_vertex', fragment: 'surface_fragment', blending: true },
		PipelineDefinition{ label: 'native_views', vertex: 'native_view_vertex', fragment: 'native_view_fragment' },
	]
}

fn load_library(backend &arc.Arc[metalrenderer.Backend], device &NativeHandle) !arc.Arc[metalrenderer.NativeHandle] {
	assets := backend.get().shader_assets(&backend.get().resource)!
	if backend.get().runtime_shaders {
		if assets.scene_header.len == 0 {
			return error('missing metalrenderer generated scene.h dependency')
		}
		return native_handle(backend, NativeCall{ op: .new_library_source, target: device.id(), text: assets.scene_header + '\n' + shader_source() }) or { return error('building Metal library: ${err}') }
	}
	if assets.metallib.len == 0 {
		return error('missing metalrenderer compiled shaders.metallib dependency')
	}
	return native_handle(backend, NativeCall{ op: .new_library_data, target: device.id(), bytes: assets.metallib.clone() }) or { return error('loading Metal library: ${err}') }
}

fn new_internal(backend arc.Arc[metalrenderer.Backend], device arc.Arc[metalrenderer.NativeHandle], layer []arc.Arc[metalrenderer.NativeHandle], opaque bool, context Context) !MetalRenderer {
	library := load_library(&backend, device.get())!
	defer { drop_owned(library) }
	properties := native_call(&backend, NativeCall{ op: .device_properties, target: device.get().id() })!
	unified := backend.get().platform == .ios || properties.unified_memory
	apple := properties.apple_gpu
	mut pipelines := []arc.Arc[metalrenderer.NativeHandle]{}
	definitions := pipeline_definitions()
	for index in 0 .. definitions.len {
		definition := &definitions[index]
		pipelines << build_pipeline_state(&backend, device.get(), library.get(), &definition.label, &definition.vertex, &definition.fragment, .bgra8_unorm, definition.blending)!
	}
	depth_write := build_depth_stencil_state(&backend, device.get(), true)!
	depth_test := build_depth_stencil_state(&backend, device.get(), false)!
	queue := native_handle(&backend, NativeCall{ op: .new_command_queue, target: device.get().id() }) or { return error('creating command queue: ${err}') }
	atlas := native_handle(&backend, NativeCall{ op: .new_atlas, target: device.get().id(), boolean: backend.get().platform == .ios || apple })!
	cache := new_video_cache(&backend, device.get())!
	return MetalRenderer{ backend: backend, device: device, layer_owner: layer, is_apple_gpu: apple, is_unified_memory: unified, opaque: opaque, command_queue: queue, pipelines: pipelines, depth_write: depth_write, depth_test: depth_test, instance_pool: context, atlas: atlas, video_cache: cache }
}

fn new_video_cache(backend &arc.Arc[metalrenderer.Backend], device &NativeHandle) !arc.Arc[metalrenderer.NativeHandle] {
	reply := native_call(backend, NativeCall{ op: .new_cv_cache, target: device.id() })!
	defer { drop_owned(reply) }
	if reply.integer != 0 {
		return error('creating CoreVideo Metal texture cache: status ${reply.integer}')
	}
	return reply.handle() or { return error('retrieving CoreVideo Metal texture cache') }
}

fn build_pipeline_state(backend &arc.Arc[metalrenderer.Backend], device &NativeHandle, library &NativeHandle, label &string, vertex_name &string, fragment_name &string, format PixelFormat, blending bool) !arc.Arc[metalrenderer.NativeHandle] {
	vertex := native_handle(backend, NativeCall{ op: .library_function, target: library.id(), text: vertex_name.clone() }) or { return error('locating vertex function ${*vertex_name}: ${err}') }
	defer { drop_owned(vertex) }
	fragment := native_handle(backend, NativeCall{ op: .library_function, target: library.id(), text: fragment_name.clone() }) or { return error('locating fragment function ${*fragment_name}: ${err}') }
	defer { drop_owned(fragment) }
	descriptor := PipelineDescriptor{ label: label.clone(), vertex: vertex.get().id(), fragment: fragment.get().id(), format: format, blending: blending }
	return native_handle(backend, NativeCall{ op: .new_pipeline, target: device.id(), pipeline: descriptor }) or { return error('creating ${*label} render pipeline: ${err}') }
}

fn build_depth_stencil_state(backend &arc.Arc[metalrenderer.Backend], device &NativeHandle, write_depth bool) !arc.Arc[metalrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .new_depth_state, target: device.id(), boolean: write_depth, greater_depth: true }) or { return error('creating depth stencil state: ${err}') }
}

pub fn (renderer &'a MetalRenderer) layer['a]() ?&'a NativeHandle {
	if renderer.layer_owner.len == 0 { return none }
	return renderer.layer_owner[0].get()
}

pub fn (renderer &MetalRenderer) layer_ptr() u64 {
	if renderer.layer_owner.len == 0 { return 0 }
	return renderer.layer_owner[0].get().id()
}

pub fn (renderer &'a MetalRenderer) sprite_atlas['a]() &'a arc.Arc[metalrenderer.NativeHandle] {
	return &renderer.atlas
}

pub fn (renderer &MetalRenderer) presents_with_transaction() bool { return renderer.transaction }

pub fn (mut renderer MetalRenderer) set_presents_with_transaction(value bool) ! {
	renderer.transaction = value
	if renderer.layer_owner.len > 0 {
		_ := renderer.call(NativeCall{ op: .layer_transaction, target: renderer.layer_ptr(), boolean: value })!
	}
}

pub fn (mut renderer MetalRenderer) update_drawable_size(size Size) ! {
	if renderer.layer_owner.len > 0 {
		_ := renderer.call(NativeCall{ op: .layer_drawable_size, target: renderer.layer_ptr(), float_size: FloatSize{ width: size.width, height: size.height } })!
	}
}

pub fn (mut renderer MetalRenderer) update_transparency(transparent bool) ! {
	renderer.opaque = !transparent
	if renderer.layer_owner.len > 0 {
		_ := renderer.call(NativeCall{ op: .layer_opaque, target: renderer.layer_ptr(), boolean: renderer.opaque && !renderer.shows_native_views })!
	}
}

pub fn (renderer &MetalRenderer) destroy() {}
