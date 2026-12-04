module directwrite

import sync.arc

fn (state &State) with_glyph_run(components &Components, params &RenderGlyphParams) GlyphRunRequest {
	return GlyphRunRequest{ face: state.fonts[params.font_id.value].face.get().id(), em_size: params.font_size * params.scale_factor, glyph_ids: [u16(params.glyph_id.value)], advances: [f32(0)], offsets: [GlyphOffset{}], origin: Point{ x: f32(params.subpixel_x) / f32(components.backend.get().subpixel_variants_x), y: f32(params.subpixel_y) / f32(components.backend.get().subpixel_variants_y) } }
}

fn (state &State) rendering_mode(components &Components, params &RenderGlyphParams) !RenderingMode {
	mode := (components.call(NativeCall{ op: .recommended_rendering, target: state.fonts[params.font_id.value].face.get().id(), number: params.font_size * params.scale_factor })!).rendering
	return RenderingMode{ rendering: if mode.rendering == .outline {
		.natural_symmetric
	} else {
		mode.rendering
	}, grid_fit: mode.grid_fit }
}

fn (state &State) glyph_analysis(components &Components, params &RenderGlyphParams) !arc.Arc[directwrite.NativeHandle] {
	mode := state.rendering_mode(components, params)!
	return components.handle(NativeCall{ op: .glyph_analysis, target: components.factory.get().id(), run: state.with_glyph_run(components, params), rendering: mode, antialias: if params.subpixel_rendering {
		.cleartype
	} else {
		.grayscale
	} })
}

fn only_colr(formats &[]NativeImageFormat) bool {
	mut has_colr := false
	for value in *formats {
		if value == .truetype { continue }
		if value != .colr { return false }
		has_colr = true
	}
	return has_colr
}

fn color_layer_from_run(components &Components, native &NativeColorRun, mode RenderingMode) !ColorLayer {
	face := native.run.face_owner() or { return error('DirectWrite color run has no font face') }
	defer { drop_owned(face) }
	run := GlyphRunRequest{ face: face.get().id(), em_size: native.run.em_size, glyph_ids: native.run.glyph_ids.clone(), advances: native.run.advances.clone(), offsets: native.run.offsets.clone(), sideways: native.run.sideways, bidi_level: native.run.bidi_level, origin: native.origin }
	analysis := components.handle(NativeCall{ op: .glyph_analysis, target: components.factory.get().id(), run: run, rendering: mode, antialias: .grayscale })!
	return ColorLayer{ color: native.color, analysis: analysis }
}

fn (state &State) color_layers(components &Components, params &RenderGlyphParams) ![]ColorLayer {
	mode := state.rendering_mode(components, params)!
	enumerator := components.handle(NativeCall{ op: .translate_color_run, target: components.factory.get().id(), run: state.with_glyph_run(components, params), formats: [.colr] }) or {
		if err.code() == int(NativeErrorCode.no_color) { return []ColorLayer{} }
		return err
	}
	defer { drop_owned(enumerator) }
	mut layers := []ColorLayer{}
	for (components.call(NativeCall{ op: .color_move_next, target: enumerator.get().id() })!).boolean {
		append_color_layer(components, enumerator.get(), mode, mut layers)!
	}
	return layers
}

fn append_color_layer(components &Components, enumerator &NativeHandle, mode RenderingMode, mut layers []ColorLayer) ! {
	reply := components.call(NativeCall{ op: .color_current, target: enumerator.id() })!
	defer { drop_owned(reply) }
	if reply.color_runs.len == 0 {
		return error('DirectWrite color enumerator returned no current run')
	}
	if !only_colr(&reply.color_runs[0].formats) { return }
	layers << color_layer_from_run(components, &reply.color_runs[0], mode)!
}

fn (bounds DeviceBounds) empty() bool { return bounds.size.width <= 0 || bounds.size.height <= 0 }

fn (first DeviceBounds) union(second DeviceBounds) DeviceBounds {
	left := if first.origin.x < second.origin.x { first.origin.x } else { second.origin.x }
	top := if first.origin.y < second.origin.y { first.origin.y } else { second.origin.y }
	right := if first.origin.x + first.size.width > second.origin.x + second.size.width {
		first.origin.x + first.size.width
	} else {
		second.origin.x + second.size.width
	}
	bottom := if first.origin.y + first.size.height > second.origin.y + second.size.height {
		first.origin.y + first.size.height
	} else {
		second.origin.y + second.size.height
	}
	return DeviceBounds{ origin: DevicePoint{ x: left, y: top }, size: DeviceSize{ width: right - left, height: bottom - top } }
}

fn (state &State) raster_bounds(components &Components, params &RenderGlyphParams) !DeviceBounds {
	layers := if params.is_emoji {
		state.color_layers(components, params) or {
			components.log(.error, 'Failed to measure color glyph layers: ${err}')
			[]ColorLayer{}
		}
	} else {
		[]ColorLayer{}
	}
	defer { drop_owned(layers) }
	mut analyses := []arc.Arc[directwrite.NativeHandle]{}
	if layers.len == 0 {
		analyses << state.glyph_analysis(components, params)!
	} else {
		for index in 0 .. layers.len { analyses << layers[index].analysis.clone() }
	}
	defer { drop_owned(analyses) }
	texture := if params.subpixel_rendering {
		NativeTexture.cleartype_3x1
	} else {
		NativeTexture.aliased_1x1
	}
	mut result := ?DeviceBounds(none)
	for index in 0 .. analyses.len {
		bounds := (components.call(NativeCall{ op: .alpha_texture_bounds, target: analyses[index].get().id(), texture: texture })!).bounds
		if !bounds.empty() {
			result = if previous := result { previous.union(bounds) } else { bounds }
		}
	}
	return result or { DeviceBounds{} }
}

fn (state &State) rasterize_monochrome(components &Components, params &RenderGlyphParams, bounds DeviceBounds) ![]u8 {
	analysis := state.glyph_analysis(components, params)!
	defer { drop_owned(analysis) }
	pixels := bounds.size.width * bounds.size.height
	texture := if params.subpixel_rendering {
		NativeTexture.cleartype_3x1
	} else {
		NativeTexture.aliased_1x1
	}
	count := pixels * if params.subpixel_rendering { 3 } else { 1 }
	reply := components.call(NativeCall{ op: .alpha_texture, target: analysis.get().id(), texture: texture, bounds: bounds, count: u32(count) })!
	defer { drop_owned(reply) }
	if reply.bytes.len < count {
		return error('DirectWrite alpha texture is shorter than its bounds')
	}
	if !params.subpixel_rendering { return reply.bytes[..count].clone() }
	mut bytes := []u8{len: pixels * 4}
	for index in 0 .. count { bytes[index] = reply.bytes[index] }
	for pixel := pixels - 1; pixel >= 0; pixel-- {
		source := pixel * 3
		target := pixel * 4
		red := bytes[source]
		green := bytes[source + 1]
		blue := bytes[source + 2]
		bytes[target] = red
		bytes[target + 1] = green
		bytes[target + 2] = blue
		bytes[target + 3] = 0
	}
	return bytes
}

fn composite_layer(components &Components, layer &ColorLayer, bounds DeviceBounds, correction &FontCorrection, mut bitmap ColorGlyphBitmap) ! {
	layer_bounds := (components.call(NativeCall{ op: .alpha_texture_bounds, target: layer.analysis.get().id(), texture: .aliased_1x1 })!).bounds
	if layer_bounds.empty() { return }
	reply := components.call(NativeCall{ op: .alpha_texture, target: layer.analysis.get().id(), texture: .aliased_1x1, bounds: layer_bounds, count: u32(layer_bounds.size.width * layer_bounds.size.height) })!
	defer { drop_owned(reply) }
	relative := DeviceBounds{ origin: DevicePoint{ x: layer_bounds.origin.x - bounds.origin.x, y: layer_bounds.origin.y - bounds.origin.y }, size: layer_bounds.size }
	if !bitmap.composite(layer.color, relative, &reply.bytes, correction) {
		components.log(.error, 'color glyph layer coverage is smaller than its bounds')
	}
}

fn (state &State) rasterize_color(components &Components, params &RenderGlyphParams, bounds DeviceBounds) ![]u8 {
	layers := state.color_layers(components, params)!
	defer { drop_owned(layers) }
	if layers.len == 0 { return error('the glyph has no color layers') }
	mut bitmap := new_color_bitmap(bounds.size)
	correction := (components.call(NativeCall{ op: .renderer_font_info })!).correction
	for index in 0 .. layers.len {
		composite_layer(components, &layers[index], bounds, &correction, mut bitmap)!
	}
	return bitmap.into_straight_bgra()
}

fn (state &State) rasterize_glyph(components &Components, params &RenderGlyphParams, bounds DeviceBounds) !RasterizedGlyph {
	if bounds.empty() { return error('glyph bounds are empty') }
	data := if params.is_emoji {
		state.rasterize_color(components, params, bounds) or {
			monochrome := state.rasterize_monochrome(components, params, bounds)!
			mut pixels := []u8{cap: monochrome.len * 4}
			for pixel in monochrome { pixels << [u8(0), 0, 0, pixel] }
			pixels
		}
	} else {
		state.rasterize_monochrome(components, params, bounds)!
	}
	return RasterizedGlyph{ size: bounds.size, data: data }
}

fn is_color_glyph(components &Components, face &NativeHandle, glyph GlyphId) bool {
	run := GlyphRunRequest{ face: face.id(), em_size: 14, glyph_ids: [u16(glyph.value)], advances: [f32(0)], offsets: [GlyphOffset{}] }
	reply := components.call(NativeCall{ op: .translate_color_run, target: components.factory.get().id(), run: run, formats: [
		.colr,
		.svg,
		.png,
		.jpeg,
		.premultiplied_bgra,
	] }) or { return false }
	defer { drop_owned(reply) }
	return true
}

pub fn (system &DirectWriteTextSystem) glyph_raster_bounds(params &RenderGlyphParams) !DeviceBounds {
	guard := system.state.get().borrow_mut()
	value := guard.data.raster_bounds(&system.components, params) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}

pub fn (system &DirectWriteTextSystem) rasterize_glyph(params &RenderGlyphParams, bounds DeviceBounds) !RasterizedGlyph {
	guard := system.state.get().borrow_mut()
	value := guard.data.rasterize_glyph(&system.components, params, bounds) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return value
}
