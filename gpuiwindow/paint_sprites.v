// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2
import math

pub struct RenderGlyphParams {
pub mut:
	font_id            u64
	glyph_id           u32
	font_size          f32
	subpixel_variant   DevicePoint
	scale_factor       f32
	is_emoji           bool
	subpixel_rendering bool
	dilation           u8
}

pub struct RenderSvgParams implements IClone {
pub mut:
	path string
	size DeviceSize
}

pub struct RenderImageParams {
pub mut:
	image_id    u64
	frame_index int
}

pub struct NativeAtlasKey implements IClone {
pub mut:
	kind  string
	glyph RenderGlyphParams
	svg   RenderSvgParams
	image RenderImageParams
}

pub struct NativeAtlasLookup implements IClone {
pub mut:
	tile ?AtlasTile
}

pub struct NativeRaster implements IClone {
pub mut:
	size  DeviceSize
	bytes []u8
}

pub struct NativeAtlasInsert implements IClone {
pub mut:
	key    NativeAtlasKey
	raster NativeRaster
}

pub struct NativeRasterBounds {
pub mut:
	bounds DeviceBounds
}

pub struct NativeSvgRasterInput implements IClone {
pub mut:
	params RenderSvgParams
	data   ?[]u8
}

pub struct NativeSvgRasterResult implements IClone {
pub mut:
	raster ?NativeRaster
}

pub struct NativeRenderingMode {
pub mut:
	mode TextRenderingMode
}

pub struct NativeFontSize {
pub mut:
	font_id   u64
	font_size f32
}

fn (window &Window) atlas_lookup(key NativeAtlasKey, mut cx App) !NativeAtlasLookup {
	lookup := cx.native_value[NativeAtlasLookup](HostRequest{ kind: 'sprite_atlas.lookup', window_id: window.window_id_value(), entity_id: window.state.sprite_atlas_id, payload: json2.encode(key) })!
	return lookup
}

fn (window &Window) atlas_insert(key NativeAtlasKey, raster NativeRaster, mut cx App) !AtlasTile {
	return cx.native_value[AtlasTile](HostRequest{ kind: 'sprite_atlas.insert', window_id: window.window_id_value(), entity_id: window.state.sprite_atlas_id, payload: json2.encode(NativeAtlasInsert{ key: key, raster: raster }) })!
}

fn (window &Window) glyph_tile(params RenderGlyphParams, mut cx App) !AtlasTile {
	key := NativeAtlasKey{ kind: 'glyph', glyph: params }
	lookup := window.atlas_lookup(key.clone(), mut cx)!
	if tile := lookup.tile { return tile }
	// The source get_or_insert_with closure executes only on a cache miss.
	// Rasterization is an actual native query; no substitute bitmap is made.
	raster := cx.native_value[NativeRaster](HostRequest{ kind: 'text_system.rasterize_glyph', entity_id: window.state.text_system_id, payload: json2.encode(params) })!
	return window.atlas_insert(key, raster, mut cx)!
}

fn rust_u8(value f32) u8 {
	// Rust's float-to-u8 cast truncates and saturates, including negative
	// fractional offsets before the first pixel.
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= 255 { return 255 }
	return u8(value)
}

pub fn (mut window Window) paint_glyph(origin Point, font_id u64, glyph_id u32, font_size f32, color Hsla, mut cx App) ! {
	window.invalidator.debug_assert_paint(&cx)
	if cx.render.subpixel_variants_x <= 0 || cx.render.subpixel_variants_y <= 0 {
		return error('native text rasterization constants are unavailable')
	}
	scale := window.state.scale_factor
	glyph_origin := origin.scaled(scale)
	variants_x := f32(cx.render.subpixel_variants_x)
	variants_y := f32(cx.render.subpixel_variants_y)
	quantized := Point{ x: round_half_toward_zero(glyph_origin.x * variants_x) / variants_x, y: round_half_toward_zero(glyph_origin.y * variants_y) / variants_y }
	integer_origin := Point{ x: f32(math.trunc(quantized.x)), y: f32(math.trunc(quantized.y)) }
	variant := DevicePoint{ x: int(rust_u8((quantized.x - integer_origin.x) * variants_x)), y: int(rust_u8((quantized.y - integer_origin.y) * variants_y)) }
	subpixel := window.should_use_subpixel_rendering(font_id, font_size, mut cx)!
	dilation := cx.native_value[RenderIntegerResult](HostRequest{ kind: 'text_system.glyph_dilation_for_color', entity_id: window.state.text_system_id, payload: json2.encode(color) })!
	params := RenderGlyphParams{ font_id: font_id, glyph_id: glyph_id, font_size: font_size, subpixel_variant: variant, scale_factor: scale, subpixel_rendering: subpixel, dilation: u8(dilation.value) }
	raster := cx.native_value[NativeRasterBounds](HostRequest{ kind: 'text_system.raster_bounds', entity_id: window.state.text_system_id, payload: json2.encode(params) })!
	if raster.bounds.is_zero() { return }
	tile := window.glyph_tile(params, mut cx)!
	bounds := Bounds{ origin: integer_origin.add(raster.bounds.origin.scaled_point()), size: tile.bounds.size.scaled_size() }
	window.next_frame.scene.insert_primitive(ScenePrimitive{
		kind:   if subpixel {
			PrimitiveKind.subpixel_sprite
		} else {
			PrimitiveKind.monochrome_sprite
		}
		sprite: Sprite{ bounds: bounds, content_mask: window.snapped_content_mask(&cx), color: color.opacity(window.element_opacity(&cx)), tile: tile }
	})
}

pub fn (window &Window) should_use_subpixel_rendering(font_id u64, font_size f32, mut cx App) !bool {
	// Keep this cheap platform check first: reading background appearance may
	// acquire a window lock, and this path runs for every glyph.
	supported := cx.native_value[RenderBoolResult](HostRequest{ kind: 'platform_window.is_subpixel_rendering_supported', window_id: window.window_id_value() })!
	if !supported.value { return false }
	appearance := cx.native_value[NativeBackgroundAppearance](HostRequest{ kind: 'platform_window.background_appearance', window_id: window.window_id_value() })!
	if appearance.appearance != .opaque { return false }
	mut mode := cx.core.text_rendering_mode
	if mode == .platform_default {
		result := cx.native_value[NativeRenderingMode](HostRequest{ kind: 'text_system.recommended_rendering_mode', entity_id: window.state.text_system_id, payload: json2.encode(NativeFontSize{ font_id: font_id, font_size: font_size }) })!
		mode = result.mode
	}
	return mode == .subpixel
}

pub struct NativeBackgroundAppearance {
pub mut:
	appearance WindowBackgroundAppearance
}

pub fn (mut window Window) paint_emoji(origin Point, font_id u64, glyph_id u32, font_size f32, mut cx App) ! {
	window.invalidator.debug_assert_paint(&cx)
	scale := window.state.scale_factor
	origin_device := origin.scaled(scale)
	integer_origin := Point{ x: round_half_toward_zero(origin_device.x), y: round_half_toward_zero(origin_device.y) }
	params := RenderGlyphParams{ font_id: font_id, glyph_id: glyph_id, font_size: font_size, scale_factor: scale, is_emoji: true }
	raster := cx.native_value[NativeRasterBounds](HostRequest{ kind: 'text_system.raster_bounds', entity_id: window.state.text_system_id, payload: json2.encode(params) })!
	if raster.bounds.is_zero() { return }
	tile := window.glyph_tile(params, mut cx)!
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .polychrome_sprite, sprite: Sprite{ bounds: Bounds{ origin: integer_origin.add(raster.bounds.origin.scaled_point()), size: tile.bounds.size.scaled_size() }, content_mask: window.snapped_content_mask(&cx), tile: tile, opacity: window.element_opacity(&cx) } })
}

pub fn (mut window Window) paint_svg(bounds Bounds, path string, data ?[]u8, transformation TransformationMatrix, color Hsla, mut cx App) ! {
	window.paint_animated_svg(bounds, path, data, transformation, none, color, mut cx)!
}

pub fn (mut window Window) paint_animated_svg(bounds Bounds, path string, data ?[]u8, transformation TransformationMatrix, animation ?SpriteAnimation, color Hsla, mut cx App) ! {
	window.invalidator.debug_assert_paint(&cx)
	smooth := cx.render.smooth_svg_scale_factor
	if smooth <= 0 { return error('native SVG smoothing scale is unavailable') }
	snapped := window.snap_bounds(bounds)
	params := RenderSvgParams{ path: path, size: DeviceSize{ width: int(math.ceil(snapped.size.width * smooth)), height: int(math.ceil(snapped.size.height * smooth)) } }
	key := NativeAtlasKey{ kind: 'svg', svg: params.clone() }
	lookup := window.atlas_lookup(key.clone(), mut cx)!
	mut tile := lookup.tile
	if tile == none {
		rendered := cx.native_value[NativeSvgRasterResult](HostRequest{ kind: 'svg_renderer.render_alpha_mask', payload: json2.encode(NativeSvgRasterInput{ params: params, data: data }) })!
		raster := rendered.raster or { return }
		tile = window.atlas_insert(key, raster, mut cx)!
	}
	atlas_tile := tile or { return error('SVG atlas insertion returned no tile') }
	size := atlas_tile.bounds.size.scaled_size().scaled(1 / smooth)
	origin := snapped.center().sub(Point{ x: size.width / 2, y: size.height / 2 })
	final_bounds := Bounds{ origin: Point{ x: round_half_toward_zero(origin.x), y: round_half_toward_zero(origin.y) }, size: Size{ width: f32(math.ceil(size.width)), height: f32(math.ceil(size.height)) } }
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .monochrome_sprite, sprite: Sprite{ bounds: final_bounds, content_mask: window.snapped_content_mask(&cx), color: color.opacity(window.element_opacity(&cx)), tile: atlas_tile, transformation: transformation, animation: animation } })
}

fn int_clamp(value int, low int, high int) int {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn image_sub_tile(tile AtlasTile, visible Bounds, image_bounds Bounds) AtlasTile {
	if visible == image_bounds { return tile.clone() }
	x_ratio := (visible.origin.x - image_bounds.origin.x) / image_bounds.size.width
	y_ratio := (visible.origin.y - image_bounds.origin.y) / image_bounds.size.height
	width_ratio := visible.size.width / image_bounds.size.width
	height_ratio := visible.size.height / image_bounds.size.height
	x := tile.bounds.origin.x
	y := tile.bounds.origin.y
	width := tile.bounds.size.width
	height := tile.bounds.size.height
	// Texture cropping uses Rust round (ties away from zero), deliberately
	// distinct from logical-to-device pixel snapping's half-toward-zero rule.
	sub_x := x + int(math.round(x_ratio * f32(width)))
	sub_y := y + int(math.round(y_ratio * f32(height)))
	sub_width := int(math.round(width_ratio * f32(width)))
	sub_height := int(math.round(height_ratio * f32(height)))
	clamped_x := int_clamp(sub_x, x, x + width)
	clamped_y := int_clamp(sub_y, y, y + height)
	mut result := tile.clone()
	result.bounds = DeviceBounds{ origin: DevicePoint{ x: clamped_x, y: clamped_y }, size: DeviceSize{ width: int_max(0, int_min(sub_width, x + width - clamped_x)), height: int_max(0, int_min(sub_height, y + height - clamped_y)) } }
	return result
}

pub fn (mut window Window) paint_image(bounds Bounds, image_bounds Bounds, corner_radii Corners, data RenderImage, frame_index int, grayscale bool, mut cx App) ! {
	window.invalidator.debug_assert_paint(&cx)
	visible := bounds.intersect(image_bounds)
	if visible.is_empty() || image_bounds.is_empty() { return }
	assert frame_index >= 0 && frame_index < data.frames.len, "It's the caller's job to pass a valid frame index"
	params := RenderImageParams{ image_id: data.id, frame_index: frame_index }
	key := NativeAtlasKey{ kind: 'image', image: params }
	lookup := window.atlas_lookup(key.clone(), mut cx)!
	mut tile := lookup.tile
	if tile == none {
		frame := &data.frames[frame_index]
		tile = window.atlas_insert(key, NativeRaster{ size: frame.size, bytes: frame.bytes.clone() }, mut cx)!
	}
	atlas_tile := tile or { return error('image atlas insertion returned no tile') }
	sub_tile := image_sub_tile(atlas_tile, visible, image_bounds)
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .polychrome_sprite, sprite: Sprite{ bounds: window.snap_bounds(visible), content_mask: window.snapped_content_mask(&cx), corner_radii: corner_radii.clamp_radii_for_quad_size(visible.size).scaled(window.state.scale_factor), tile: sub_tile, opacity: window.element_opacity(&cx), grayscale: grayscale } })
}

// Native CVPixelBuffer retains are represented by the owned host handle. The
// method is available only on the two source platform branches.
pub fn (mut window Window) paint_surface(bounds Bounds, image_buffer u64, cx &App) ! {
	window.invalidator.debug_assert_paint(cx)
	if cx.core.platform !in [.macos, .ios] {
		return error('paint_surface is only available on macOS and iOS')
	}
	window.next_frame.scene.insert_primitive(ScenePrimitive{ kind: .surface, surface: Surface{ bounds: window.snap_bounds(bounds), content_mask: window.snapped_content_mask(cx), image_buffer_id: image_buffer } })
}

pub fn (mut window Window) drop_image(data RenderImage, mut cx App) ! {
	for index in 0 .. data.frames.len {
		cx.emit(HostEffect{ kind: 'sprite_atlas.remove', window_id: window.window_id_value(), entity_id: window.state.sprite_atlas_id, payload: json2.encode(NativeAtlasKey{ kind: 'image', image: RenderImageParams{ image_id: data.id, frame_index: index } }) })
	}
}
