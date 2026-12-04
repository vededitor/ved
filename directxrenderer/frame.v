// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

fn (renderer &DirectXRenderer) pre_draw(clear [4]f32, depth_scale f32) ! {
	resources := renderer.resources_ref()!
	devices := renderer.devices_ref()!
	context := devices.device_context.get()
	global_id := required_id(&renderer.globals.global_params, 'global params buffer')!
	bytes := global_params_bytes(renderer.font_info, resources.viewport, depth_scale)
	update_buffer(&renderer.backend, context, global_id, &bytes)!
	target := required_id(&resources.render_target_view, 'render target view')!
	_ := native_call(&renderer.backend, NativeCall{ op: .clear_render_target, target: context.id(), other: target, color: clear })!
	depth := required_id(&resources.depth_view, 'depth stencil view')!
	_ := native_call(&renderer.backend, NativeCall{ op: .clear_depth, target: context.id(), other: depth, flags: 1, depth_value: 0, index: 0 })!
	_ := native_call(&renderer.backend, NativeCall{ op: .set_render_targets, target: context.id(), ids: optional_binding_ids(&resources.render_target_view), other: depth })!
	_ := native_call(&renderer.backend, NativeCall{ op: .set_viewport, target: context.id(), viewport: resources.viewport })!
	_ := native_call(&renderer.backend, NativeCall{ op: .vs_constant_buffers, target: context.id(), index: 0, ids: optional_binding_ids(&renderer.globals.global_params) })!
	_ := native_call(&renderer.backend, NativeCall{ op: .vs_constant_buffers, target: context.id(), index: 1, ids: optional_binding_ids(&renderer.globals.batch_params) })!
	_ := native_call(&renderer.backend, NativeCall{ op: .ps_constant_buffers, target: context.id(), index: 0, ids: optional_binding_ids(&renderer.globals.global_params) })!
}

fn (renderer &DirectXRenderer) discard_depth_buffer() !bool {
	if renderer.devices.len == 0 || renderer.resources.len == 0 { return false }
	if renderer.devices[0].context1.len == 0 || renderer.resources[0].depth_view.len == 0 {
		return false
	}
	_ := native_call(&renderer.backend, NativeCall{ op: .discard_view, target: renderer.devices[0].context1[0].get().id(), other: renderer.resources[0].depth_view[0].get().id() })!
	return true
}

fn (renderer &DirectXRenderer) present() ! {
	resources := renderer.resources_ref()!
	_ := native_call(&renderer.backend, NativeCall{ op: .present, target: resources.swap_chain.get().id(), index: 0, flags: 0 }) or {
		return error('Presenting swap chain failed: ' + err.msg())
	}
}

pub fn (mut renderer DirectXRenderer) draw(scene &Scene, background BackgroundAppearance) ! {
	if renderer.skip_draws { return }
	renderer.render(scene, background)!
	renderer.present()!
}

fn (renderer &DirectXRenderer) set_viewport_depth_range(minimum f32, maximum f32) ! {
	devices := renderer.devices_ref()!
	resources := renderer.resources_ref()!
	viewport := Viewport{ ...resources.viewport, min_depth: minimum, max_depth: maximum }
	_ := native_call(&renderer.backend, NativeCall{ op: .set_viewport, target: devices.device_context.get().id(), viewport: viewport })!
}

fn (mut renderer DirectXRenderer) upload_scene_buffers(scene &Scene) ! {
	if renderer.devices.len == 0 { return error('devices missing') }
	devices := renderer.devices[0].clone()
	defer { drop_owned(devices) }
	device := devices.device.get()
	context := devices.device_context.get()
	if scene.shadows.len() > 0 {
		renderer.pipelines.shadow.update_buffer(&renderer.backend, device, context, &scene.shadows)!
	}
	if scene.quads.len() > 0 {
		renderer.pipelines.quad.update_buffer(&renderer.backend, device, context, &scene.quads)!
	}
	if scene.paths.len > 0 {
		mut paths := PathArrays{}
		for index in 0 .. scene.paths.len {
			renderer.backend.get().append_path(&renderer.backend.get().resource, &scene.paths[index], mut paths)!
		}
		renderer.pipelines.path_tiles.update_buffer(&renderer.backend, device, context, &paths.tiles)!
		renderer.pipelines.path_curves.write(&renderer.backend, device, context, &paths.curves)!
		renderer.pipelines.path_paints.write(&renderer.backend, device, context, &paths.paints)!
		mut resources := ids(&renderer.pipelines.path_curves.view)
		if resources.len == 0 { resources << u64(0) }
		paint_ids := ids(&renderer.pipelines.path_paints.view)
		resources << if paint_ids.len > 0 { paint_ids[0] } else { u64(0) }
		_ := native_call(&renderer.backend, NativeCall{ op: .vs_shader_resources, target: context.id(), index: 2, ids: resources.clone() })!
		_ := native_call(&renderer.backend, NativeCall{ op: .ps_shader_resources, target: context.id(), index: 2, ids: resources })!
	}
	if scene.underlines.len() > 0 {
		renderer.pipelines.underline.update_buffer(&renderer.backend, device, context, &scene.underlines)!
	}
	if scene.monochrome_sprites.len() > 0 {
		renderer.pipelines.monochrome.update_buffer(&renderer.backend, device, context, &scene.monochrome_sprites)!
	}
	if scene.subpixel_sprites.len() > 0 {
		renderer.pipelines.subpixel.update_buffer(&renderer.backend, device, context, &scene.subpixel_sprites)!
	}
	if scene.polychrome_sprites.len() > 0 {
		renderer.pipelines.polychrome.update_buffer(&renderer.backend, device, context, &scene.polychrome_sprites)!
	}
}

fn (renderer &DirectXRenderer) draw_opaque_quads(count int) ! {
	devices := renderer.devices_ref()!
	batch := required_id(&renderer.globals.batch_params, 'batch params buffer')!
	renderer.pipelines.opaque.draw(&renderer.backend, devices.device_context.get(), &renderer.pipelines.quad, batch, u32(count))!
}

fn (renderer &DirectXRenderer) draw_pipeline(pipeline &PipelineState, first int, count int) ! {
	if count == 0 { return }
	devices := renderer.devices_ref()!
	batch := required_id(&renderer.globals.batch_params, 'batch params buffer')!
	pipeline.draw_range(&renderer.backend, devices.device_context.get(), batch, u32(first), u32(count))!
}

fn (renderer &DirectXRenderer) draw_shadows(first int, count int) ! {
	renderer.draw_pipeline(&renderer.pipelines.shadow, first, count)!
}

fn (renderer &DirectXRenderer) draw_quads(first int, count int) ! {
	renderer.draw_pipeline(&renderer.pipelines.quad, first, count)!
}

fn (renderer &DirectXRenderer) draw_paths(first int, end int) ! {
	if first >= end { return }
	renderer.draw_pipeline(&renderer.pipelines.path_tiles, first, end - first)!
}

fn (renderer &DirectXRenderer) draw_underlines(first int, count int) ! {
	renderer.draw_pipeline(&renderer.pipelines.underline, first, count)!
}

fn (renderer &DirectXRenderer) draw_sprite(pipeline &PipelineState, texture_id u64, first int, count int) ! {
	if count == 0 { return }
	devices := renderer.devices_ref()!
	textures := native_optional(&renderer.backend, NativeCall{ op: .atlas_texture, target: renderer.atlas.get().id(), index: u32(texture_id), count: texture_id })!
	defer { drop_owned(textures) }
	if textures.len == 0 { return }
	batch := required_id(&renderer.globals.batch_params, 'batch params buffer')!
	pipeline.draw_range_with_texture(&renderer.backend, devices.device_context.get(), &textures, batch, &renderer.globals.sampler, u32(first), u32(count))!
}

fn (renderer &DirectXRenderer) draw_monochrome_sprites(texture u64, first int, count int) ! {
	renderer.draw_sprite(&renderer.pipelines.monochrome, texture, first, count)!
}

fn (renderer &DirectXRenderer) draw_subpixel_sprites(texture u64, first int, count int) ! {
	renderer.draw_sprite(&renderer.pipelines.subpixel, texture, first, count)!
}

fn (renderer &DirectXRenderer) draw_polychrome_sprites(texture u64, first int, count int) ! {
	renderer.draw_sprite(&renderer.pipelines.polychrome, texture, first, count)!
}

fn (renderer &DirectXRenderer) draw_surfaces(surfaces &[]PaintSurface) ! {
	_ = renderer
	if surfaces.len == 0 { return }
	// The pinned Windows source deliberately has no surface drawing body.
}

fn (renderer &DirectXRenderer) render_opaque_annotated(count int, annotation &[]arc.Arc[directxrenderer.NativeHandle]) ! {
	if annotation.len > 0 {
		label := 'opaque quads (' + count.str() + ')'
		scope := new_annotation(&renderer.backend, (*annotation)[0].get(), &label)!
		defer { drop_owned(scope) }
		renderer.draw_opaque_quads(count)!
	} else {
		renderer.draw_opaque_quads(count)!
	}
}

fn (renderer &DirectXRenderer) render_batch(scene &Scene, batch PrimitiveBatch, quad_cursor u32, tiles_start int, tiles_end int, scale f32) ! {
	if batch.kind == .quads {
		renderer.set_viewport_depth_range(0, 1)!
	} else {
		depth := renderer.backend.get().quad_depth(&renderer.backend.get().resource, quad_cursor, scale)!
		renderer.set_viewport_depth_range(depth, depth)!
	}
	match batch.kind {
		.shadows { renderer.draw_shadows(batch.start, batch.len())! }
		.quads { renderer.draw_quads(batch.start, batch.len())! }
		.paths { renderer.draw_paths(tiles_start, tiles_end)! }
		.underlines { renderer.draw_underlines(batch.start, batch.len())! }
		.monochrome_sprites {
			renderer.draw_monochrome_sprites(batch.texture_id, batch.start, batch.len())!
		}
		.subpixel_sprites {
			renderer.draw_subpixel_sprites(batch.texture_id, batch.start, batch.len())!
		}
		.polychrome_sprites {
			renderer.draw_polychrome_sprites(batch.texture_id, batch.start, batch.len())!
		}
		.surfaces {
			surfaces := scene.surfaces[batch.start..batch.end]
			renderer.draw_surfaces(&surfaces)!
		}
		.native_views {}
	}
}

fn (renderer &DirectXRenderer) render_batch_annotated(scene &Scene, batch PrimitiveBatch, cursor u32, tiles_start int, tiles_end int, scale f32, annotations &[]arc.Arc[directxrenderer.NativeHandle]) ! {
	if annotations.len > 0 {
		label := batch_label(batch)
		scope := new_annotation(&renderer.backend, (*annotations)[0].get(), &label)!
		defer { drop_owned(scope) }
		renderer.render_batch(scene, batch, cursor, tiles_start, tiles_end, scale)!
	} else {
		renderer.render_batch(scene, batch, cursor, tiles_start, tiles_end, scale)!
	}
}

fn batch_label(batch PrimitiveBatch) string {
	name := match batch.kind {
		.monochrome_sprites { 'monochrome sprites' }
		.subpixel_sprites { 'subpixel sprites' }
		.polychrome_sprites { 'polychrome sprites' }
		.native_views { 'native views' }
		else { batch.kind.str() }
	}
	base := name + ' (' + batch.len().str() + ')'
	return if batch.kind in [.monochrome_sprites, .subpixel_sprites, .polychrome_sprites] {
		base + ' on atlas ' + u32(batch.texture_id).str()
	} else {
		base
	}
}

fn scene_error(scene &Scene, message &string) string {
	return 'scene too large:' + scene.paths.len.str() + ' paths, ' + scene.shadows.len().str() + ' shadows, ' + scene.quads.len().str() + ' quads, ' + scene.underlines.len().str() + ' underlines, ' + scene.monochrome_sprites.len().str() + ' mono, ' + scene.subpixel_sprites.len().str() + ' subpixel, ' + scene.polychrome_sprites.len().str() + ' poly, ' + scene.surfaces.len.str() + ' surfaces: ' + *message
}

fn (mut renderer DirectXRenderer) render(scene &Scene, background BackgroundAppearance) ! {
	scale := renderer.backend.get().quad_depth_scale(&renderer.backend.get().resource, scene.quads.len())!
	clear := if background == .opaque { [f32(1), 1, 1, 1]! } else { [f32(0), 0, 0, 0]! }
	renderer.pre_draw(clear, scale)!
	renderer.upload_scene_buffers(scene)!
	mut annotation := []arc.Arc[directxrenderer.NativeHandle]{}
	defer { drop_owned(annotation) }
	if renderer.devices.len > 0 && renderer.devices[0].annotation.len > 0 {
		handle := renderer.devices[0].annotation[0].clone()
		status := native_call(&renderer.backend, NativeCall{ op: .annotation_status, target: handle.get().id() })!
		if status.boolean { annotation << handle }
	}
	if scene.quads.len() > 0 { renderer.render_opaque_annotated(scene.quads.len(), &annotation)! }
	mut quad_cursor := u32(0)
	mut path_cursor := 0
	for index in 0 .. scene.batches.len {
		batch := scene.batches[index]
		start := path_cursor
		if batch.kind == .paths {
			for path_index in batch.start .. batch.end {
				path_cursor += scene.paths[path_index].tile_count
			}
		}
		renderer.render_batch_annotated(scene, batch, quad_cursor, start, path_cursor, scale, &annotation) or {
			message := err.msg()
			return error(scene_error(scene, &message))
		}
		if batch.kind == .quads { quad_cursor += u32(batch.len()) }
	}
	_ := renderer.discard_depth_buffer()!
}
