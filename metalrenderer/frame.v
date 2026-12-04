module metalrenderer

import math
import sync.arc

pub fn (mut renderer MetalRenderer) draw(scene &Scene) {
	if renderer.layer_owner.len == 0 {
		renderer.log(.error, 'draw() called on headless renderer - use render_scene_to_image() instead')
		return
	}
	renderer.draw_layer(scene) or { renderer.log(.error, 'failed to render: ${err}') }
}

fn (mut renderer MetalRenderer) draw_layer(scene &Scene) ! {
	layer := renderer.layer_owner[0].clone()
	defer { drop_owned(layer) }
	shows_native_views := scene.native_views.len > 0
	if shows_native_views != renderer.shows_native_views {
		renderer.shows_native_views = shows_native_views
		_ := renderer.call(NativeCall{ op: .layer_opaque, target: layer.get().id(), boolean: renderer.opaque && !shows_native_views })!
	}
	reply := renderer.call(NativeCall{ op: .next_drawable, target: layer.get().id() })!
	defer { drop_owned(reply) }
	drawable := reply.handle() or {
		size := renderer.call(NativeCall{ op: .layer_size, target: layer.get().id() })!.float_size
		renderer.log(.error, 'failed to retrieve next drawable, drawable size: ${size}')
		return
	}
	defer { drop_owned(drawable) }
	texture := renderer.handle(NativeCall{ op: .drawable_texture, target: drawable.get().id() })!
	defer { drop_owned(texture) }
	size := renderer.call(NativeCall{ op: .texture_size, target: texture.get().id() })!.size
	command := renderer.render_frame(scene, texture.get().id(), size)!
	defer { drop_owned(command) }
	if renderer.transaction {
		_ := renderer.call(NativeCall{ op: .commit, target: command.get().id() })!
		_ := renderer.call(NativeCall{ op: .wait_scheduled, target: command.get().id() })!
		_ := renderer.call(NativeCall{ op: .present, target: drawable.get().id() })!
	} else {
		_ := renderer.call(NativeCall{ op: .present_drawable, target: command.get().id(), other: drawable.get().id() })!
		_ := renderer.call(NativeCall{ op: .commit, target: command.get().id() })!
	}
}

fn (mut renderer MetalRenderer) render_frame(scene &Scene, texture u64, size Size) !arc.Arc[metalrenderer.NativeHandle] {
	mut writer := new_instance_writer(&renderer.backend, &renderer.device, &renderer.instance_pool, renderer.is_unified_memory)!
	defer { drop_owned(writer) }
	bindings := write_instances(scene, mut writer) or { return error('writing instance data: ${scene.paths.len} paths, ${scene.shadows.len()} shadows, ${scene.quads.len()} quads, ${scene.underlines.len()} underlines, ${scene.monochrome_sprites.len()} mono, ${scene.polychrome_sprites.len()} poly, ${scene.surfaces.len} surfaces: ${err}') }
	defer { drop_owned(bindings) }
	mut textures := []arc.Arc[metalrenderer.NativeHandle]{}
	command := renderer.draw_primitives_to_texture(scene, &bindings, texture, size, mut textures)!
	buffer := writer.finish()!
	completion := new_completion(renderer.instance_pool.clone(), FrameResources{ buffers: [buffer], textures: textures })
	renderer.backend.get().completed(&renderer.backend.get().resource, command.get().id(), completion)!
	return command
}

fn (mut renderer MetalRenderer) depth_texture_matching(target u64) !arc.Arc[metalrenderer.NativeHandle] {
	size := renderer.call(NativeCall{ op: .texture_size, target: target })!.size
	if renderer.depth_texture.len > 0 && renderer.call(NativeCall{ op: .texture_size, target: renderer.depth_texture[0].get().id() })!.size == size {
		return renderer.depth_texture[0].clone()
	}
	descriptor := TextureDescriptor{ size: size, format: .depth32_float, render_target: true, storage: if renderer.is_apple_gpu {
		.memoryless
	} else {
		.private_storage
	} }
	texture := renderer.handle(NativeCall{ op: .new_texture, target: renderer.device.get().id(), texture: descriptor }) or { return error('allocating depth texture: ${err}') }
	for renderer.depth_texture.len > 0 {
		old := renderer.depth_texture.pop()
		drop_owned(old)
	}
	renderer.depth_texture << texture.clone()
	return texture
}

fn new_command_encoder_for_texture(backend &arc.Arc[metalrenderer.Backend], command u64, texture u64, depth_texture u64, size Size, clear ClearColor) !arc.Arc[metalrenderer.NativeHandle] {
	pass := RenderPass{ color_texture: texture, depth_texture: depth_texture, clear_color: clear }
	encoder := native_handle(backend, NativeCall{ op: .new_render_encoder, target: command, pass: pass }) or { return error('creating render command encoder: ${err}') }
	_ := native_call(backend, NativeCall{ op: .set_viewport, target: encoder.get().id(), viewport: Viewport{ width: size.width, height: size.height } })!
	return encoder
}

fn (mut renderer MetalRenderer) draw_primitives_to_texture(scene &Scene, bindings &InstanceBindings, texture u64, size Size, mut textures []arc.Arc[metalrenderer.NativeHandle]) !arc.Arc[metalrenderer.NativeHandle] {
	queue := renderer.command_queue.clone()
	defer { drop_owned(queue) }
	command := renderer.handle(NativeCall{ op: .new_command_buffer, target: queue.get().id() }) or { return error('creating command buffer: ${err}') }
	defer { drop_owned(command) }
	depth := renderer.depth_texture_matching(texture)!
	defer { drop_owned(depth) }
	encoder := new_command_encoder_for_texture(&renderer.backend, command.get().id(), texture, depth.get().id(), size, ClearColor{ alpha: if renderer.opaque {
		1.0
	} else {
		0.0
	} })!
	defer { drop_owned(encoder) }
	renderer.encode_primitives(scene, bindings, encoder.get().id(), size, mut textures) or {
		_ := renderer.call(NativeCall{ op: .end_encoding, target: encoder.get().id() }) or { NativeReply{} }
		return err
	}
	_ := renderer.call(NativeCall{ op: .end_encoding, target: encoder.get().id() })!
	return command.clone()
}

fn (renderer &MetalRenderer) encode_primitives(scene &Scene, bindings &InstanceBindings, encoder u64, size Size, mut textures []arc.Arc[metalrenderer.NativeHandle]) ! {
	scale := renderer.backend.get().quad_depth_scale(&renderer.backend.get().resource, scene.quads.len())!
	_ := renderer.call(NativeCall{ op: .set_vertex_bytes, target: encoder, index: 0, bytes: size_bytes(size) })!
	mut scale_bytes := []u8{cap: 4}
	append_u32(mut scale_bytes, math.f32_bits(scale))
	_ := renderer.call(NativeCall{ op: .set_vertex_bytes, target: encoder, index: 1, bytes: scale_bytes })!
	renderer.draw_opaque_quads(scene.quads.len(), bindings, encoder)!
	_ := renderer.call(NativeCall{ op: .set_depth_state, target: encoder, other: renderer.depth_test.get().id() })!
	mut quad_cursor := u32(0)
	mut path_tile_cursor := 0
	for batch in scene.batches {
		depth := if batch.kind == .quads {
			f32(0)
		} else {
			renderer.backend.get().quad_depth(&renderer.backend.get().resource, quad_cursor, scale)!
		}
		_ := renderer.call(NativeCall{ op: .set_viewport, target: encoder, viewport: Viewport{ width: size.width, height: size.height, near: f64(depth), far: if batch.kind == .quads {
			1.0
		} else {
			f64(depth)
		} } })!
		match batch.kind {
			.shadows { renderer.draw_shadows(batch.range, bindings, encoder)! }
			.quads {
				quad_cursor += u32(batch.range.len())
				renderer.draw_quads(batch.range, bindings, encoder)!
			}
			.paths {
				start := path_tile_cursor
				for index in batch.range.start .. batch.range.end {
					path_tile_cursor += scene.paths[index].tile_count
				}
				renderer.draw_path_tiles(Range{ start: start, end: path_tile_cursor }, bindings, encoder)!
			}
			.underlines { renderer.draw_underlines(batch.range, bindings, encoder)! }
			.monochrome_sprites {
				renderer.draw_monochrome_sprites(batch.texture_id, batch.range, bindings, encoder)!
			}
			.polychrome_sprites {
				renderer.draw_polychrome_sprites(batch.texture_id, batch.range, bindings, encoder)!
			}
			.surfaces {
				renderer.draw_surfaces(&scene.surfaces, batch.range, bindings, encoder, mut textures)!
			}
			.native_views { renderer.draw_native_views(batch.range, bindings, encoder)! }
			.subpixel_sprites { panic('unreachable Metal subpixel sprite batch') }
		}
	}
}
