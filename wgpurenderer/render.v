// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

pub fn (core &WgpuRendererCore) create_texture_bind_group(label string, view &Resource) Resource {
	return wgpu_renderer_core_create_texture_bind_group_impl(core, label, view)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_create_texture_bind_group_impl(core &WgpuRendererCore, label string, view &Resource) Resource {
	return make_resource(&core.res.device, BindGroupDescriptor{
		label:   label
		layout:  core.res.bind_group_layouts.texture.id()
		entries: [
			BindingResource{ binding: 0, kind: .float_texture, id: view.id() },
			BindingResource{ binding: 1, kind: .filtering_sampler, id: core.res.atlas_sampler.id() },
		]
	}, [view.clone(), core.res.atlas_sampler.clone(), core.res.bind_group_layouts.texture.clone()])
}

pub fn (mut core WgpuRendererCore) prepare_texture_bind_groups(scene &Scene) {
	wgpu_renderer_core_prepare_texture_bind_groups_impl(mut core, scene)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_prepare_texture_bind_groups_impl(mut core WgpuRendererCore, scene &Scene) {
	mut ids := []u64{}
	for batch in scene.batches {
		if batch.kind !in [.monochrome_sprites, .subpixel_sprites, .polychrome_sprites] { continue }
		if batch.texture_id !in ids { ids << batch.texture_id }
	}
	for id in core.res.atlas_texture_bind_groups.keys() {
		if id !in ids { core.res.atlas_texture_bind_groups.delete(id) }
	}
	host := core.atlas.host()
	for id in ids {
		info := host.core.get().api().atlas_texture_info(core.atlas.id(), id) or {
			core.res.atlas_texture_bind_groups.delete(id)
			continue
		}
		view := adopt_resource(host.clone(), .texture_view, info.view)
		if id in core.res.atlas_texture_bind_groups && core.res.atlas_texture_bind_groups[id].texture_generation == info.generation {
			continue
		}
		binding := core.create_texture_bind_group('atlas_texture_bind_group', &view)
		core.res.atlas_texture_bind_groups[id] = CachedTextureBindGroup{ texture_generation: info.generation, bind_group: binding }
	}
}

pub fn (core &WgpuRendererCore) draw_instances(instances &InstanceBinding, pipeline &Resource, range Range, encoder &Resource) {
	wgpu_renderer_core_draw_instances_impl(core, instances, pipeline, range, encoder)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_draw_instances_impl(core &WgpuRendererCore, instances &InstanceBinding, pipeline &Resource, range Range, encoder &Resource) {
	if range.start >= range.end { return }
	host := core.res.device.host()
	host.core.get().api().set_pipeline(encoder.id(), pipeline.id())
	host.core.get().api().set_bind_group(encoder.id(), 1, instances.bind_group.id())
	host.core.get().api().draw(encoder.id(), Range{ start: 0, end: 4 },
		Range{ start: instances.first_instance + range.start, end: instances.first_instance + range.end })
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.draw_sprites
// Source L1736: The atlas has released this texture; the batch belongs to a stale
// Source L1737: paint that will be replaced once its view re-renders.
// END WGPU SOURCE COMMENTS
pub fn (core &WgpuRendererCore) draw_sprites(instances &InstanceBinding, texture_id u64, pipeline &Resource, range Range, encoder &Resource) ! {
	wgpu_renderer_core_draw_sprites_impl(core, instances, texture_id, pipeline, range, encoder)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_draw_sprites_impl(core &WgpuRendererCore, instances &InstanceBinding, texture_id u64, pipeline &Resource, range Range, encoder &Resource) ! {
	if range.start >= range.end { return }
	if texture_id in core.res.atlas_texture_bind_groups {
		cached_id := core.res.atlas_texture_bind_groups[texture_id].bind_group.id()
		host := core.res.device.host()
		host.core.get().api().set_pipeline(encoder.id(), pipeline.id())
		host.core.get().api().set_bind_group(encoder.id(), 1, instances.bind_group.id())
		host.core.get().api().set_bind_group(encoder.id(), 2, cached_id)
		host.core.get().api().draw(encoder.id(), Range{ start: 0, end: 4 },
			Range{ start: instances.first_instance + range.start, end: instances.first_instance + range.end })
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.render_frame
// Source L1364: Queue writes are staged before encoding; flush them even if the frame fails.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) render_frame(scene &Scene, target &Resource, size Size, clear_color [4]f64) !u64 {
	return wgpu_renderer_core_render_frame_impl(mut core, scene, target, size, clear_color)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_render_frame_impl(mut core WgpuRendererCore, scene &Scene, target &Resource, size Size, clear_color [4]f64) !u64 {
	if size.width <= 0 || size.height <= 0 { return error('invalid render target size: ${size}') }
	if u32(size.width) > core.max_texture_dimension || u32(size.height) > core.max_texture_dimension {
		return error('render target size ${size} exceeds maximum texture dimension ${core.max_texture_dimension}')
	}
	host := core.res.queue.host()
	host.core.get().api().atlas_before_frame(core.atlas.id())
	gamma := gamma_params_bytes(GammaParams{
		gamma_ratios:                core.rendering_params.gamma_ratios
		grayscale_enhanced_contrast: core.rendering_params.grayscale_enhanced_contrast
		subpixel_enhanced_contrast:  core.rendering_params.subpixel_enhanced_contrast
		is_bgr:                      u32(core.is_bgr)
	})
	host.core.get().api().write_buffer(core.res.queue.id(), core.res.globals_buffer.id(), core.gamma_offset, &gamma)
	return core.record_frame(scene, target, size, clear_color) or {
		host.core.get().api().submit(core.res.queue.id(), none)
		return err
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRendererCore.record_frame
// Source L1413: Quads are written first, so their instance indices are their
// Source L1414: indices in `scene.quads` POD records on both transports, which the quad depths
// Source L1415: rely on.
// Source L1461: Quad shaders assign each quad its own depth.
// Source L1462: In every other batch type, the depth is fixed to the position of the quad cursor.
// Source L1545: Surfaces are macOS-only for video playback and are not
// Source L1546: implemented by the WGPU renderer.
// Source L1548: Native views are only composited by the Metal renderer.
// END WGPU SOURCE COMMENTS
pub fn (mut core WgpuRendererCore) record_frame(scene &Scene, target &Resource, size Size, clear_color [4]f64) !u64 {
	return wgpu_renderer_core_record_frame_impl(mut core, scene, target, size, clear_color)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_record_frame_impl(mut core WgpuRendererCore, scene &Scene, target &Resource, size Size, clear_color [4]f64) !u64 {
	mut cursor := InstanceCursor{}
	bindings := core.write_instances(scene, mut cursor) or {
		return error('scene too large: ${scene.paths.len} paths, ${scene.shadows.len()} shadows, ${scene.quads.len()} quads, ${scene.underlines.len()} underlines, ${scene.monochrome_sprites.len()} monochrome sprites, ${scene.subpixel_sprites.len()} subpixel sprites, ${scene.polychrome_sprites.len()} polychrome sprites: ${err}')
	}
	host := core.res.device.host()
	scale := host.core.get().api().quad_depth_scale(scene.quads.len())
	globals := global_params_bytes(GlobalParams{
		viewport_size:       [f32(size.width), f32(size.height)]!
		path_paint_base:     bindings.path_tiles.paint_base
		path_curve_base:     bindings.path_tiles.curve_base
		depth_scale:         scale
		quad_count:          u32(scene.quads.len())
		premultiplied_alpha: u32(core.res.pipelines.premultiplied_alpha)
	})
	host.core.get().api().write_buffer(core.res.queue.id(), core.res.globals_buffer.id(), 0, &globals)
	core.prepare_texture_bind_groups(scene)
	core.ensure_depth_texture(size)
	if core.depth_texture.len == 0 { return error('depth texture missing') }
	$if !prod {
		assert bindings.quads.first_instance == 0
	}
	encoder := make_resource(&core.res.device, EncoderDescriptor{ label: 'main_encoder' }, [])
	host.core.get().api().begin_pass(encoder.id(), target.id(), core.depth_texture[0].view.id(), clear_color)
	core.record_batches(scene, &bindings, &encoder, size, scale) or {
		host.core.get().api().end_pass(encoder.id())
		return err
	}
	host.core.get().api().end_pass(encoder.id())
	return host.core.get().api().submit(core.res.queue.id(), encoder.id())
}

fn (core &WgpuRendererCore) record_batches(scene &Scene, bindings &InstanceBindings, encoder &Resource, size Size, scale f32) ! {
	wgpu_renderer_core_record_batches_impl(core, scene, bindings, encoder, size, scale)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_core_record_batches_impl(core &WgpuRendererCore, scene &Scene, bindings &InstanceBindings, encoder &Resource, size Size, scale f32) ! {
	host := core.res.device.host()
	host.core.get().api().set_bind_group(encoder.id(), 0, core.res.globals_bind_group.id())
	core.draw_instances(&bindings.quads, &core.res.pipelines.opaque_quads, instance_range(0, scene.quads.len()), encoder)
	mut quad_cursor := u32(0)
	mut path_cursor := 0
	for batch in scene.batches {
		depth := if batch.kind == .quads {
			f32(0)
		} else {
			host.core.get().api().quad_depth(quad_cursor, scale)
		}
		maximum := if batch.kind == .quads { f32(1) } else { depth }
		host.core.get().api().set_viewport(encoder.id(), f32(size.width), f32(size.height), depth, maximum)
		range := instance_range(batch.start, batch.end)
		match batch.kind {
			.quads {
				quad_cursor += u32(batch.end - batch.start)
				core.draw_instances(&bindings.quads, &core.res.pipelines.quads, range, encoder)
			}
			.shadows {
				core.draw_instances(&bindings.shadows, &core.res.pipelines.shadows, range, encoder)
			}
			.paths {
				start := path_cursor
				for i in batch.start .. batch.end { path_cursor += scene.paths[i].tile_count }
				core.draw_instances(&bindings.path_tiles.tiles, &core.res.pipelines.path_tiles, instance_range(start, path_cursor), encoder)
			}
			.underlines {
				core.draw_instances(&bindings.underlines, &core.res.pipelines.underlines, range, encoder)
			}
			.monochrome_sprites {
				core.draw_sprites(&bindings.monochrome_sprites, batch.texture_id, &core.res.pipelines.mono_sprites, range, encoder)!
			}
			.subpixel_sprites {
				if core.res.pipelines.subpixel_sprites.len > 0 {
					core.draw_sprites(&bindings.subpixel_sprites, batch.texture_id, &core.res.pipelines.subpixel_sprites[0], range, encoder)!
				} else {
					core.draw_sprites(&bindings.subpixel_sprites, batch.texture_id, &core.res.pipelines.mono_sprites, range, encoder)!
				}
			}
			.polychrome_sprites {
				core.draw_sprites(&bindings.polychrome_sprites, batch.texture_id, &core.res.pipelines.poly_sprites, range, encoder)!
			}
			.surfaces { /* Video surfaces are implemented only by the native macOS renderer. */
			}
			.native_views { /* Native views are composited only by the Metal renderer. */
			}
		}
	}
}
