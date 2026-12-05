// SPDX-License-Identifier: Apache-2.0
module appletext

// Expand the bounds by 1 pixel on each side to give CG room for anti-aliasing.
fn (state &AppleTextSystemState) raster_bounds(params &RenderGlyphParams) !BoundsI {
	bounds := bounds_from_rect_i(state.backends[0].raster_bounds(&state.fonts[params.font_id.value], params.glyph_id.value, params.font_size, params.scale_factor, .none, .grayscale_aa)!)
	return BoundsI{ origin: PointI{ x: bounds.origin.x - 1, y: bounds.origin.y - 1 }, size: SizeI{ width: bounds.size.width + 2, height: bounds.size.height + 2 } }
}

// Add an extra pixel when the subpixel variant isn't zero to make room for anti-aliasing.
// Move the origin to bottom left and account for scaling, this
// makes drawing text consistent with the font-kit's raster_bounds.
// Convert from RGBA with premultiplied alpha to BGRA with straight alpha.
fn (state &AppleTextSystemState) rasterize_glyph(params &RenderGlyphParams, bounds BoundsI) !RasterizedGlyph {
	if bounds.size.width == 0 || bounds.size.height == 0 { return error('glyph bounds are empty') }
	width := bounds.size.width + if params.subpixel_variant.x > 0 { 1 } else { 0 }
	height := bounds.size.height + if params.subpixel_variant.y > 0 { 1 } else { 0 }
	channels := if params.is_emoji { 4 } else { 1 }
	if width < 0 || height < 0 || u64(width) * u64(height) * u64(channels) > u64(max_int) {
		return error('glyph bitmap size is invalid')
	}
	mut bytes := []u8{len: width * height * channels}
	shift := Point{ x: f32(params.subpixel_variant.x) / subpixel_variants_x, y: f32(params.subpixel_variant.y) / subpixel_variants_x }
	smooth := state.macos && params.dilation > 0
	config := RasterConfig{
		bitmap_size:    SizeI{ width: width, height: height }
		bytes_per_row:  width * channels
		color_space:    if params.is_emoji { .rgb } else { .gray }
		alpha_mode:     if params.is_emoji { u32(1) } else { u32(7) }
		translation:    Point{ x: -f32(bounds.origin.x), y: f32(bounds.origin.y + bounds.size.height) }
		scale:          params.scale_factor
		font_size:      f64(params.font_size)
		glyph_id:       u32(u16(params.glyph_id.value))
		glyph_position: Point{ x: shift.x / params.scale_factor, y: shift.y / params.scale_factor }
		smooth_fonts:   smooth
		gray_fill:      if smooth { f64(params.dilation) * 0.25 } else { 0.0 }
	}
	state.backends[0].draw_glyph(&state.fonts[params.font_id.value], &config, mut bytes)!
	if params.is_emoji {
		for index := 0; index + 4 <= bytes.len; index += 4 {
			red := bytes[index]
			bytes[index] = bytes[index + 2]
			bytes[index + 2] = red
			if bytes[index + 3] > 0 {
				alpha := f32(bytes[index + 3]) / 255
				for channel in 0 .. 3 {
					value := f32(bytes[index + channel]) / alpha
					bytes[index + channel] = if value >= 255 { u8(255) } else { u8(value) }
				}
			}
		}
	}
	return RasterizedGlyph{ size: config.bitmap_size, bytes: bytes }
}
