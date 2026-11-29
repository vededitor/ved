// SPDX-License-Identifier: Apache-2.0
module gpuiwindow

import json2

fn render_test_window(mut cx App) Window {
	initialize_models(mut cx)
	cx.core.debug_assertions = true
	return Window{ state: WindowState{ handle: AnyWindowHandle{ id: 50 }, viewport_size: Size{ width: 200, height: 120 }, scale_factor: 1, root_view: u64(10), focus: u64(99), active: true }, invalidator: WindowInvalidator.new(50, mut cx), next_frame: Frame{ dispatch_tree: DispatchTree{ nodes: [DispatchNode{}] } } }
}

fn test_render_pixel_snapping_and_clipped_underline_exclusions() {
	mut cx := App{}
	mut window := render_test_window(mut cx)
	window.state.scale_factor = 2
	window.invalidator.set_phase(.paint, mut cx)
	assert window.pixel_snap(0.25) == 0
	assert window.pixel_snap(0.75) == 0.5
	assert window.pixel_snap(-0.75) == -0.5
	assert window.snap_stroke(0) == 0
	assert window.snap_stroke(-0.1) == 1
	assert window.snap_stroke(0.1) == 1
	empty := window.cover_bounds(Bounds{ origin: Point{ x: 0.4, y: 2.2 }, size: Size{ width: -1, height: 3 } })
	assert empty == Bounds{ origin: Point{ x: 0, y: 4 } }
	assert !Bounds{ size: Size{ width: 5, height: 5 } }.contains(Point{ x: 5, y: 1 })
	window.paint_underline_with_exclusions(Point{ x: 0, y: 5 }, 20, UnderlineStyle{ thickness: 1, color: Hsla{ a: 1 } }, [
		ScalarRange{ start: 10, end: 20 },
		ScalarRange{ start: 15, end: 30 },
		ScalarRange{ start: -10, end: 2 },
	], &cx)
	assert window.next_frame.scene.operations.len == 2
	assert window.next_frame.scene.operations[0].primitive.underline.content_mask.bounds == Bounds{ origin: Point{ x: 2, y: 10 }, size: Size{ width: 8, height: 2 } }
	assert window.next_frame.scene.operations[1].primitive.underline.content_mask.bounds == Bounds{ origin: Point{ x: 30, y: 10 }, size: Size{ width: 10, height: 2 } }
}

fn test_render_border_split_and_image_texture_crop() {
	mut cx := App{}
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.paint, mut cx)
	window.paint_quad(PaintQuad{ bounds: Bounds{ origin: Point{ x: 10, y: 10 }, size: Size{ width: 40, height: 30 } }, background: Background.from_color(Hsla{ l: 1, a: 1 }), border_color: Hsla{ a: 1 }, border_widths: Edges{ top: 2, right: 3, bottom: 4, left: 5 } }, &cx)
	assert window.next_frame.scene.operations.len == 5
	interior := window.next_frame.scene.operations[0].primitive.quad
	assert interior.content_mask.bounds == Bounds{ origin: Point{ x: 15, y: 12 }, size: Size{ width: 32, height: 24 } }
	assert interior.border_widths == Edges{}
	mut area := f32(0)
	for operation in window.next_frame.scene.operations {
		bounds := operation.primitive.clipped_bounds()
		area += bounds.size.width * bounds.size.height
	}
	assert area == 1200
	tile := AtlasTile{ id: 5, bounds: DeviceBounds{ origin: DevicePoint{ x: 20, y: 30 }, size: DeviceSize{ width: 80, height: 80 } } }
	sub := image_sub_tile(tile, Bounds{ origin: Point{ x: 10 }, size: Size{ width: 50, height: 40 } }, Bounds{ size: Size{ width: 100, height: 80 } })
	assert sub.bounds == DeviceBounds{ origin: DevicePoint{ x: 28, y: 30 }, size: DeviceSize{ width: 40, height: 40 } }
	assert sub.id == 5
}

fn render_fixture_native(request &HostRequest, mut cx App) !HostReply {
	cx.now_ns++
	match request.kind {
		'platform_window.prepare_frame', 'a11y.sync_active_flag',
		'platform_window.is_subpixel_rendering_supported' {
			return HostReply{ payload: json2.encode(RenderBoolResult{}) }
		}
		'platform_window.take_input_handler' {
			return HostReply{ payload: json2.encode(NativePlatformInputHandlerResult{ handler: cx.input.input_handler(request.window_id) }) }
		}
		'view.into_any_element' {
			return HostReply{ payload: json2.encode(NativeElement{ id: request.entity_id }) }
		}
		'window_text_system.layout_index' {
			return HostReply{ payload: json2.encode(NativeLineLayoutIndex{ payload: cx.requests.len.str() }) }
		}
		'layout_engine.clear_if_scale_factor_changed', 'layout_engine.stretch_auto_size_to_fill',
		'layout_engine.clear', 'window_text_system.finish_frame',
		'window_text_system.truncate_layouts', 'app.record_entities_accessed',
		'platform_window.set_input_handler', 'platform_window.draw', 'native.execute_effects' {
			return HostReply{}
		}
		'input_handler.text_input_configuration' {
			return HostReply{ payload: json2.encode(NativeInputConfiguration{ configuration: TextInputConfiguration{ payload: 'ime' } }) }
		}
		'text_system.glyph_dilation_for_color' {
			return HostReply{ payload: json2.encode(RenderIntegerResult{ value: 1 }) }
		}
		'layout_engine.request_keyed_measure' {
			input := json2.decode[NativeLayoutRequest](request.payload)!
			callback_id := input.measure_callback_id or { return error('missing measurement registration') }
			return HostReply{ payload: json2.encode(RenderIdResult{ value: callback_id * 10 }) }
		}
		'text_system.raster_bounds' {
			return HostReply{ payload: json2.encode(NativeRasterBounds{ bounds: DeviceBounds{ origin: DevicePoint{ x: -2, y: -3 }, size: DeviceSize{ width: 5, height: 8 } } }) }
		}
		'sprite_atlas.lookup' {
			if cached := cx.reply(9000) { return cached }
			return HostReply{ payload: json2.encode(NativeAtlasLookup{}) }
		}
		'text_system.rasterize_glyph' {
			return HostReply{
				payload: json2.encode(NativeRaster{
					size:  DeviceSize{ width: 5, height: 8 }
					bytes: [
						u8(1),
						2,
						3,
					]
				})
			}
		}
		'sprite_atlas.insert' {
			insert := json2.decode[NativeAtlasInsert](request.payload)!
			tile := AtlasTile{ id: 7, bounds: DeviceBounds{ size: insert.raster.size } }
			cx.complete(9000, HostReply{ payload: json2.encode(NativeAtlasLookup{ tile: tile.clone() }) })
			return HostReply{ payload: json2.encode(tile) }
		}
		else { return error('unhandled render fixture operation: ${request.kind}') }
	}
}

fn test_render_glyph_rasterizes_only_on_actual_atlas_miss() {
	mut cx := App{ native_handler: render_fixture_native, render: RenderHost{ subpixel_variants_x: 4, subpixel_variants_y: 4 } }
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.paint, mut cx)
	window.paint_glyph(Point{ x: 10.13, y: 20.2 }, 1, 2, 16, Hsla{ a: 1 }, mut cx) or { panic(err) }
	window.paint_glyph(Point{ x: 10.13, y: 20.2 }, 1, 2, 16, Hsla{ a: 1 }, mut cx) or { panic(err) }
	assert cx.requests.filter(it.kind == 'text_system.rasterize_glyph').len == 1
	assert cx.requests.filter(it.kind == 'sprite_atlas.lookup').len == 2
	assert cx.requests.filter(it.kind == 'platform_window.background_appearance').len == 0
	assert window.next_frame.scene.operations.len == 2
	sprite := &window.next_frame.scene.operations[0].primitive.sprite
	assert sprite.bounds == Bounds{ origin: Point{ x: 8, y: 17 }, size: Size{ width: 5, height: 8 } }
	params := json2.decode[RenderGlyphParams](cx.requests.filter(it.kind == 'text_system.raster_bounds')[0].payload) or { panic(err) }
	assert params.subpixel_variant == DevicePoint{ x: 1, y: 1 }
	assert rust_u8(-0.75) == 0
}

fn deferred_fixture_prepaint(id u64, mut window Window, mut cx App) ! {
	cx.emit(HostEffect{ kind: 'fixture.prepaint', entity_id: id })
	cx.render.accessed_entities[id] = true
	window.insert_hitbox(Bounds{ size: Size{ width: f32(id + 1), height: 2 } }, .normal, &cx)
	if id == 2 { window.defer_draw(NativeElement{ id: 3 }, Point{}, 0, none, &cx) }
}

fn deferred_fixture_paint(id u64, mut window Window, mut cx App) ! {
	cx.emit(HostEffect{ kind: 'fixture.paint', entity_id: id })
	cx.render.accessed_entities[id + 10] = true
	window.paint_quad(PaintQuad{ bounds: Bounds{ origin: Point{ x: f32(id * 5) }, size: Size{ width: 2, height: 2 } }, background: Background.from_color(Hsla{ a: 1 }) }, &cx)
}

fn test_render_nested_deferred_draws_keep_prepaint_indices_and_sort_each_round() {
	mut cx := App{ native_handler: render_fixture_native }
	mut window := render_test_window(mut cx)
	for id in [u64(1), 2, 3] {
		cx.render.elements[id] = ElementCallbacks{ prepaint: deferred_fixture_prepaint, paint: deferred_fixture_paint }
	}
	window.invalidator.set_phase(.prepaint, mut cx)
	window.render.rendered_entity_stack << u64(10)
	window.defer_draw(NativeElement{ id: 1 }, Point{}, 10, none, &cx)
	window.defer_draw(NativeElement{ id: 2 }, Point{}, 1, none, &cx)
	window.render.rendered_entity_stack.pop()
	window.prepaint_deferred_draws(mut cx) or { panic(err) }
	assert cx.effects.filter(it.kind == 'fixture.prepaint').map(it.entity_id) == [
		u64(2),
		1,
		3,
	]
	assert window.next_frame.deferred_draws.len == 3
	assert window.next_frame.deferred_draws[1].prepaint_range.start.deferred_draws_index == 2
	assert window.next_frame.deferred_draws[1].prepaint_range.end.deferred_draws_index == 3
	assert window.render.element_id_stack.ids.len == 0
	window.invalidator.set_phase(.paint, mut cx)
	window.paint_deferred_draws(mut cx) or { panic(err) }
	assert cx.effects.filter(it.kind == 'fixture.paint').map(it.entity_id) == [u64(3), 2, 1]
	assert window.next_frame.deferred_draws.len == 3
	assert window.next_frame.deferred_draws[0].paint_range.start.scene_index == 2
	assert 1 in window.next_frame.deferred_draws[0].accessed_entities
	assert 11 in window.next_frame.deferred_draws[0].accessed_entities
	assert window.render.rendered_entity_stack.len == 0
	assert window.render.rem_size_override_stack.len == 0
}

fn state_counter(state ?ElementStateBox, mut _window Window, mut _cx App) !(string, ElementStateBox) {
	n := if value := state { value.payload.int() + 1 } else { 1 }
	return n.str(), ElementStateBox{ type_name: 'counter', payload: n.str() }
}

fn scope_failure(mut window Window, mut _cx App) !int {
	assert window.render.element_opacity == 0.25
	return error('retry')
}

fn keyed_state_initializer(context StateInitContext, mut _window Window, mut cx App) !ElementStateBox {
	assert context.entity_id != 0
	assert context.native_payload == 'actual fixture context'
	cx.emit(HostEffect{ kind: 'fixture.state_initialized', entity_id: context.entity_id })
	return ElementStateBox{ type_name: context.type_name.clone(), payload: 'owned state' }
}

fn keyed_state_creator(type_name string, init StateInitializer, mut window Window, mut cx App) !EntityValue {
	id := cx.allocate_id()
	initialized := init(StateInitContext{ entity_id: id, type_name: type_name.clone(), native_payload: 'actual fixture context' }, mut window, mut cx)!
	return EntityValue{ id: id, type_name: type_name, payload: initialized.payload.clone() }
}

fn test_render_keyed_entity_initializes_once_in_native_context_and_notifies_owner() {
	mut cx := App{ render: RenderHost{ create_state_entity: keyed_state_creator } }
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.prepaint, mut cx)
	window.render.rendered_entity_stack << u64(10)
	mut first := window.use_keyed_state(ElementId{ kind: .name, text: 'settings' }, 'settings', keyed_state_initializer, mut cx) or { panic(err) }
	mut second := window.use_keyed_state(ElementId{ kind: .name, text: 'settings' }, 'settings', keyed_state_initializer, mut cx) or { panic(err) }
	assert first.id == second.id
	assert first.payload == 'owned state'
	assert cx.effects.filter(it.kind == 'fixture.state_initialized').len == 1
	cx.keyed_state_changed(first.id)
	assert cx.effects.filter(it.kind == 'entity.notify').map(it.entity_id) == [u64(10)]
	first.release(mut cx)
	second.release(mut cx)
	window.next_frame.clear_with_callbacks(mut cx)
	assert cx.effects.filter(it.kind == 'entity.retain').len == 2
	assert cx.effects.filter(it.kind == 'entity.release').len == 3
}

fn test_render_state_moves_between_frames_and_scope_cleanup_on_error() {
	mut cx := App{}
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.prepaint, mut cx)
	window.render.element_id_stack.push(ElementId{ kind: .name, text: 'counter' })
	id := window.render.element_id_stack.global_id()
	assert window.with_element_state(&id, 'counter', state_counter, mut cx) or { panic(err) } == '1'
	window.rendered_frame = window.next_frame.clone()
	window.next_frame.clear()
	assert window.with_element_state(&id, 'counter', state_counter, mut cx) or { panic(err) } == '2'
	assert window.rendered_frame.element_states.len == 0
	assert window.next_frame.element_states.len == 1
	window.with_element_opacity[int](f32(0.25), scope_failure, mut cx) or { assert err.msg() == 'retry' }
	assert window.render.element_opacity == 1
}

fn root_fixture_request(id u64, mut window Window, mut cx App) !u64 {
	cx.emit(HostEffect{ kind: 'fixture.root_layout', entity_id: id })
	if window.next_frame.dispatch_tree.nodes.len == 0 {
		window.next_frame.dispatch_tree.nodes << DispatchNode{}
	}
	return 42
}

fn root_fixture_prepaint(id u64, _origin Point, _available AvailableSize, mut window Window, mut cx App) ! {
	cx.emit(HostEffect{ kind: 'fixture.root_prepaint', entity_id: id })
	window.next_frame.focus = window.state.focus
	window.next_frame.dispatch_tree.nodes[0].focus_id = window.state.focus
	window.insert_hitbox(Bounds{ size: Size{ width: 20, height: 20 } }, .normal, &cx)
}

fn root_fixture_paint(id u64, mut window Window, mut cx App) ! {
	cx.emit(HostEffect{ kind: 'fixture.root_paint', entity_id: id })
	window.next_frame.input_handlers << ?PlatformInputHandler(PlatformInputHandler{ id: 77 })
	window.next_frame.input_handlers << ?PlatformInputHandler(none)
	window.next_frame.input_handlers << ?PlatformInputHandler(PlatformInputHandler{ id: 88 })
	window.paint_quad(PaintQuad{ bounds: Bounds{ size: Size{ width: 20, height: 20 } }, background: Background.from_color(Hsla{ a: 1 }) }, &cx)
}

fn input_accepts_fixture(handler PlatformInputHandler, mut _window Window, mut _cx App) !bool {
	return handler.id == 88
}

fn reject_present_fixture(request &HostRequest, mut cx App) !HostReply {
	if request.kind == 'platform_window.draw' { return error('display unavailable') }
	return render_fixture_native(request, mut cx)!
}

fn test_render_draw_order_handler_slots_and_present_wait_for_native_success() {
	mut cx := App{ native_handler: render_fixture_native, render: RenderHost{ input_handler_accepts: input_accepts_fixture } }
	mut window := render_test_window(mut cx)
	cx.render.elements[10] = ElementCallbacks{ request_layout: root_fixture_request, prepaint_root: root_fixture_prepaint, paint: root_fixture_paint }
	mut clear := window.draw(mut cx) or { panic(err) }
	clear.clear(mut cx)
	assert cx.effects.filter(it.kind.starts_with('fixture.root_')).map(it.kind) == [
		'fixture.root_layout',
		'fixture.root_prepaint',
		'fixture.root_paint',
	]
	assert window.rendered_frame.input_handlers.len == 3
	assert window.rendered_frame.input_handlers[2] == none
	assert (cx.input.input_handler(window.window_id_value()) or { panic('missing input handler') }).id == 88
	assert window.input.focused_text_input == ?u64(99)
	assert window.state.needs_present
	assert window.rendered_frame.scene.finalized
	assert !draw_in_progress(&cx)
	cx.native_handler = reject_present_fixture
	window.present(mut cx) or { assert err.msg() == 'display unavailable' }
	assert window.state.needs_present
	cx.native_handler = render_fixture_native
	window.present(mut cx) or { panic(err) }
	assert !window.state.needs_present
	assert cx.effects.filter(it.kind == 'profiling.finish_frame').len == 1
	retained_scene := window.rendered_frame.scene.clone()
	window.present(mut cx) or { panic(err) }
	assert window.rendered_frame.scene.operations.len == retained_scene.operations.len
	assert window.rendered_frame.scene.operations[0].primitive.quad == retained_scene.operations[0].primitive.quad
	assert cx.effects.filter(it.kind == 'profiling.finish_frame').len == 2
}

fn test_render_missing_native_draw_hook_restores_arena_without_claiming_frame() {
	mut cx := App{}
	mut window := render_test_window(mut cx)
	mut failed := false
	mut clear := window.draw(mut cx) or {
		failed = true
		assert err.msg().contains('native adapter unavailable')
		assert !draw_in_progress(&cx)
		assert !window.state.needs_present
		return
	}
	clear.clear(mut cx)
	assert failed
}

fn measure_fixture(known KnownSize, available AvailableSize, mut _window Window, mut _cx App) !Size {
	return Size{ width: known.width or { f32(8) }, height: available.height.value }
}

fn compute_measure_fixture(callback_id u64, available AvailableSize, mut window Window, mut cx App) ! {
	assert window.render.layout_engine_taken
	window.measure_layout(callback_id, KnownSize{}, available, true, mut cx)!
	return error('measure retry')
}

fn test_render_measure_reuse_keys_and_exclusive_layout_borrow() {
	mut cx := App{ native_handler: render_fixture_native, render: RenderHost{ layout_compute: compute_measure_fixture } }
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.prepaint, mut cx)
	window.request_measured_layout(NativeStyle{}, measure_fixture, mut cx) or { panic(err) }
	unkeyed := json2.decode[NativeLayoutRequest](cx.requests.last().payload) or { panic(err) }
	u1 := unkeyed.measure_callback_id or { panic('missing callback') }
	window.request_measured_layout(NativeStyle{}, measure_fixture, mut cx) or { panic(err) }
	u2 := (json2.decode[NativeLayoutRequest](cx.requests.last().payload) or { panic(err) }).measure_callback_id or { panic('missing callback') }
	assert !(window.reuse_layout_measure(u1, u2) or { panic(err) })
	window.request_keyed_measured_layout(NativeStyle{}, MeasureKey{ type_name: 'width', payload: 'same' }, measure_fixture, mut cx) or { panic(err) }
	k1 := (json2.decode[NativeLayoutRequest](cx.requests.last().payload) or { panic(err) }).measure_callback_id or { panic('missing callback') }
	window.request_keyed_measured_layout(NativeStyle{}, MeasureKey{ type_name: 'width', payload: 'same' }, measure_fixture, mut cx) or { panic(err) }
	k2 := (json2.decode[NativeLayoutRequest](cx.requests.last().payload) or { panic(err) }).measure_callback_id or { panic('missing callback') }
	assert window.reuse_layout_measure(k1, k2) or { panic(err) }
	assert window.measure_layout(k1, KnownSize{ width: f32(22) }, AvailableSize.definite(Size{ height: 9 }), false, mut cx) or { panic(err) } == Size{ width: 22, height: 9 }
	window.compute_layout(k1, AvailableSize.definite(Size{ height: 7 }), mut cx) or { assert err.msg() == 'measure retry' }
	assert !window.render.layout_engine_taken
	window.release_layout_measure(k1)
	assert window.render.layout_measure(k1) == none
}

fn transaction_retry_fixture(mut window Window, mut cx App) !int {
	window.insert_hitbox(Bounds{ size: Size{ width: 2, height: 2 } }, .normal, &cx)
	window.set_tooltip(NativeTooltip{}, &cx)
	window.defer_draw(NativeElement{ id: 4 }, Point{}, 0, none, &cx)
	window.next_frame.dispatch_tree.nodes << DispatchNode{ parent: u64(0) }
	window.next_frame.accessed_element_states << 'temporary'
	return error('autoscroll retry')
}

fn test_render_prepaint_transaction_rolls_back_exact_ranges_and_native_text_layout() {
	mut cx := App{ native_handler: render_fixture_native }
	mut window := render_test_window(mut cx)
	window.invalidator.set_phase(.prepaint, mut cx)
	window.render.rendered_entity_stack << u64(10)
	window.insert_hitbox(Bounds{ size: Size{ width: 1, height: 1 } }, .normal, &cx)
	window.transact[int](transaction_retry_fixture, mut cx) or { assert err.msg() == 'autoscroll retry' }
	assert window.next_frame.hitboxes.len == 1
	assert window.next_frame.tooltip_requests.len == 0
	assert window.next_frame.deferred_draws.len == 0
	assert window.next_frame.dispatch_tree.nodes.len == 1
	assert window.next_frame.accessed_element_states.len == 0
	assert cx.requests.filter(it.kind == 'window_text_system.truncate_layouts').len == 1
}
