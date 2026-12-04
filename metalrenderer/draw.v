module metalrenderer

import sync.arc

fn (renderer &MetalRenderer) pipeline(encoder u64, kind PipelineKind) ! {
	_ := renderer.call(NativeCall{ op: .set_pipeline, target: encoder, other: renderer.pipelines[int(kind)].get().id() })!
}

fn (renderer &MetalRenderer) vertex_buffer(encoder u64, binding &InstanceBinding, index u64) ! {
	_ := renderer.call(NativeCall{ op: .set_vertex_buffer, target: encoder, other: binding.buffer.get().id(), offset: binding.offset, index: index })!
}

fn (renderer &MetalRenderer) fragment_buffer(encoder u64, binding &InstanceBinding, index u64) ! {
	_ := renderer.call(NativeCall{ op: .set_fragment_buffer, target: encoder, other: binding.buffer.get().id(), offset: binding.offset, index: index })!
}

fn (renderer &MetalRenderer) draw_instances(encoder u64, range Range) ! {
	_ := renderer.call(NativeCall{ op: .draw_instances, target: encoder, count: u64(range.len()), base_instance: u64(range.start) })!
}

fn size_bytes(size Size) []u8 {
	mut bytes := []u8{cap: 8}
	append_u32(mut bytes, u32(size.width))
	append_u32(mut bytes, u32(size.height))
	return bytes
}

fn (renderer &MetalRenderer) draw_opaque_quads(count int, bindings &InstanceBindings, encoder u64) ! {
	if count == 0 { return }
	renderer.pipeline(encoder, .opaque_quads)!
	_ := renderer.call(NativeCall{ op: .set_depth_state, target: encoder, other: renderer.depth_write.get().id() })!
	renderer.vertex_buffer(encoder, &bindings.quads, 2)!
	mut bytes := []u8{cap: 4}
	append_u32(mut bytes, u32(count))
	_ := renderer.call(NativeCall{ op: .set_vertex_bytes, target: encoder, index: 3, bytes: bytes })!
	renderer.draw_instances(encoder, Range{ end: count })!
}

fn (renderer &MetalRenderer) draw_native_views(range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .native_views)!
	renderer.vertex_buffer(encoder, &bindings.native_views, 2)!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) draw_path_tiles(range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .path_tiles)!
	renderer.vertex_buffer(encoder, &bindings.path_tiles, 2)!
	renderer.vertex_buffer(encoder, &bindings.path_paints, 4)!
	renderer.fragment_buffer(encoder, &bindings.path_tiles, 2)!
	renderer.fragment_buffer(encoder, &bindings.path_curves, 3)!
	renderer.fragment_buffer(encoder, &bindings.path_paints, 4)!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) draw_shadows(range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .shadows)!
	renderer.vertex_buffer(encoder, &bindings.shadows, 2)!
	renderer.fragment_buffer(encoder, &bindings.shadows, 2)!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) draw_quads(range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .quads)!
	renderer.vertex_buffer(encoder, &bindings.quads, 2)!
	renderer.fragment_buffer(encoder, &bindings.quads, 2)!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) draw_underlines(range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .underlines)!
	renderer.vertex_buffer(encoder, &bindings.underlines, 2)!
	renderer.fragment_buffer(encoder, &bindings.underlines, 2)!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) draw_monochrome_sprites(texture_id u64, range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.draw_sprites(texture_id, range, &bindings.monochrome_sprites, encoder, .monochrome_sprites)!
}

fn (renderer &MetalRenderer) draw_polychrome_sprites(texture_id u64, range Range, bindings &InstanceBindings, encoder u64) ! {
	if range.len() == 0 { return }
	renderer.draw_sprites(texture_id, range, &bindings.polychrome_sprites, encoder, .polychrome_sprites)!
}

fn (renderer &MetalRenderer) draw_sprites(texture_id u64, range Range, binding &InstanceBinding, encoder u64, kind PipelineKind) ! {
	reply := renderer.call(NativeCall{ op: .atlas_texture, target: renderer.atlas.get().id(), other: texture_id })!
	defer { drop_owned(reply) }
	texture := reply.handle() or { return }
	defer { drop_owned(texture) }
	size := renderer.call(NativeCall{ op: .texture_size, target: texture.get().id() })!.size
	renderer.pipeline(encoder, kind)!
	renderer.vertex_buffer(encoder, binding, 2)!
	_ := renderer.call(NativeCall{ op: .set_vertex_bytes, target: encoder, index: 3, bytes: size_bytes(size) })!
	renderer.fragment_buffer(encoder, binding, 2)!
	_ := renderer.call(NativeCall{ op: .set_fragment_texture, target: encoder, index: 4, other: texture.get().id() })!
	renderer.draw_instances(encoder, range)!
}

fn (renderer &MetalRenderer) plane_texture(image_buffer u64, plane u64, format PixelFormat) !arc.Arc[metalrenderer.NativeHandle] {
	size := renderer.call(NativeCall{ op: .pixel_plane_size, target: image_buffer, plane: plane })!.size
	reply := renderer.call(NativeCall{ op: .new_plane_texture, target: renderer.video_cache.get().id(), other: image_buffer, plane: plane, format: format, size: size })!
	defer { drop_owned(reply) }
	if reply.integer != 0 {
		return error('creating CoreVideo Metal texture for plane ${plane}: status ${reply.integer}')
	}
	return reply.handle() or { return error('retrieving CoreVideo Metal texture') }
}

fn (renderer &MetalRenderer) draw_surfaces(surfaces &[]PaintSurface, range Range, bindings &InstanceBindings, encoder u64, mut textures []arc.Arc[metalrenderer.NativeHandle]) ! {
	if range.len() == 0 { return }
	renderer.pipeline(encoder, .surfaces)!
	renderer.vertex_buffer(encoder, &bindings.surfaces, 2)!
	for index in range.start .. range.end {
		image_buffer := (*surfaces)[index].image_buffer.get().id()
		size := renderer.call(NativeCall{ op: .pixel_buffer_size, target: image_buffer })!.size
		pixel_format := renderer.call(NativeCall{ op: .pixel_buffer_format, target: image_buffer })!.count
		if pixel_format != u64(0x34323066) {
			return error('unsupported surface pixel format: 0x${pixel_format:x}')
		}
		y_texture := renderer.plane_texture(image_buffer, 0, .r8_unorm)!
		defer { drop_owned(y_texture) }
		cb_cr_texture := renderer.plane_texture(image_buffer, 1, .rg8_unorm)!
		defer { drop_owned(cb_cr_texture) }
		y_metal := renderer.handle(NativeCall{ op: .cv_metal_texture, target: y_texture.get().id() }) or { return error('retrieving luma Metal texture: ${err}') }
		defer { drop_owned(y_metal) }
		cb_cr_metal := renderer.handle(NativeCall{ op: .cv_metal_texture, target: cb_cr_texture.get().id() }) or { return error('retrieving chroma Metal texture: ${err}') }
		defer { drop_owned(cb_cr_metal) }
		_ := renderer.call(NativeCall{ op: .set_vertex_bytes, target: encoder, index: 3, bytes: size_bytes(size) })!
		_ := renderer.call(NativeCall{ op: .set_fragment_texture, target: encoder, other: y_metal.get().id(), index: 4 })!
		_ := renderer.call(NativeCall{ op: .set_fragment_texture, target: encoder, other: cb_cr_metal.get().id(), index: 5 })!
		textures << y_texture.clone()
		textures << cb_cr_texture.clone()
		renderer.draw_instances(encoder, Range{ start: index, end: index + 1 })!
	}
}
