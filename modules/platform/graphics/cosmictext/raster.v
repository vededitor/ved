module cosmictext

fn (mut state State) render_glyph_image(params &RenderGlyphParams, mut host Host) !GlyphImage {
	loaded := state.loaded_font(params.font_id)
	if state.context.subpixel_variants_x == 0 || state.context.subpixel_variants_y == 0 { return error('missing cosmictext GPUI subpixel variant constants') }
	offset := Point{x: f32(params.subpixel_x) / f32(state.context.subpixel_variants_x) / params.scale_factor, y: f32(params.subpixel_y) / f32(state.context.subpixel_variants_y) / params.scale_factor}
	sources := if params.is_emoji { [RenderSource.color_outline_zero, .color_bitmap_best_fit, .outline] } else { [RenderSource.bitmap_exact_size, .outline] }
	format := if params.subpixel_rendering { RenderFormat.subpixel_bgra } else { RenderFormat.alpha }
	if params.glyph_id.value > 65535 { return error('glyph id does not fit in u16') }
	request := RenderRequest{pixel_size: params.font_size * params.scale_factor, hint: true, offset: offset, sources: sources, format: format, glyph_id: u16(params.glyph_id.value)}
	return host.render(&state.context, loaded.font.get(), request) or { return error('unable to render glyph via swash for ${*params}: ${err}') }
}

fn (mut state State) raster_bounds(params &RenderGlyphParams, mut host Host) !DeviceBounds {
	image := state.render_glyph_image(params, mut host)!
	bounds := DeviceBounds{origin: DevicePoint{x: image.placement.left, y: -image.placement.top}, size: DeviceSize{width: int(image.placement.width), height: int(image.placement.height)}}
	if bounds.size.width != 0 && bounds.size.height != 0 { state.pending_glyph_images[params.identity()] = image }
	return bounds
}

fn (mut state State) rasterize_glyph(params &RenderGlyphParams, bounds DeviceBounds, mut host Host) !RasterizedGlyph {
	if bounds.size.width == 0 || bounds.size.height == 0 { return error('glyph bounds are empty') }
	key := params.identity()
	mut image := GlyphImage{}
	if cached := state.pending_glyph_images[key] { image = cached.clone(); state.pending_glyph_images.delete(key) }
	else { image = state.render_glyph_image(params, mut host)! }
	if image.content in [.color, .subpixel_mask] {
		for i := 0; i + 3 < image.data.len; i += 4 { temp := image.data[i]; image.data[i] = image.data[i + 2]; image.data[i + 2] = temp }
		return RasterizedGlyph{size: bounds.size, data: image.data}
	}
	if params.subpixel_rendering {
		mut expanded := []u8{cap: image.data.len * 4}
		for alpha in image.data { expanded << [alpha, alpha, alpha, alpha] }
		return RasterizedGlyph{size: bounds.size, data: expanded}
	}
	return RasterizedGlyph{size: bounds.size, data: image.data}
}
