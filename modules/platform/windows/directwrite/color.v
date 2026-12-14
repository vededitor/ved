module directwrite

import math

pub struct ColorGlyphBitmap {
	width  int
	height int
mut:
	blue  []f32
	green []f32
	red   []f32
	alpha []f32
}

pub fn new_color_bitmap(size DeviceSize) ColorGlyphBitmap {
	width := if size.width > 0 { size.width } else { 0 }
	height := if size.height > 0 { size.height } else { 0 }
	len := width * height
	return ColorGlyphBitmap{ width: width, height: height, blue: []f32{len: len}, green: []f32{len: len}, red: []f32{len: len}, alpha: []f32{len: len} }
}

fn clamp_f32(value f32, low f32, high f32) f32 {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

fn clamp_int(value int, low int, high int) int {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

pub fn (mut bitmap ColorGlyphBitmap) composite(color Color, bounds DeviceBounds, coverage &[]u8, correction &FontCorrection) bool {
	brightness := color_brightness([color.r, color.g, color.b]!)
	contrast := light_on_dark_contrast(correction.grayscale_enhanced_contrast, brightness)
	left := clamp_int(bounds.origin.x, 0, bitmap.width)
	right := clamp_int(bounds.origin.x + bounds.size.width, left, bitmap.width)
	top := clamp_int(bounds.origin.y, 0, bitmap.height)
	bottom := clamp_int(bounds.origin.y + bounds.size.height, top, bitmap.height)
	len := right - left
	skipped_columns := left - bounds.origin.x
	for y in top .. bottom {
		coverage_start := (y - bounds.origin.y) * bounds.size.width + skipped_columns
		pixel_start := y * bitmap.width + left
		if coverage_start < 0 || coverage_start + len > coverage.len || pixel_start < 0 || pixel_start + len > bitmap.blue.len || pixel_start + len > bitmap.green.len || pixel_start + len > bitmap.red.len || pixel_start + len > bitmap.alpha.len {
			return false
		}
		for index in 0 .. len {
			corrected := apply_alpha_correction(enhance_contrast(f32((*coverage)[coverage_start + index]) / 255, contrast), brightness, correction.gamma_ratios)
			alpha := clamp_f32(corrected * color.a, 0, 1)
			remaining := 1 - alpha
			pixel := pixel_start + index
			bitmap.blue[pixel] = color.b * alpha + bitmap.blue[pixel] * remaining
			bitmap.green[pixel] = color.g * alpha + bitmap.green[pixel] * remaining
			bitmap.red[pixel] = color.r * alpha + bitmap.red[pixel] * remaining
			bitmap.alpha[pixel] = alpha + bitmap.alpha[pixel] * remaining
		}
	}
	return true
}

pub fn (bitmap ColorGlyphBitmap) into_straight_bgra() []u8 {
	defer { drop_owned(bitmap) }
	mut bytes := []u8{len: bitmap.alpha.len * 4}
	for index in 0 .. bitmap.alpha.len {
		alpha := clamp_f32(bitmap.alpha[index], 0, 1)
		factor := if alpha > 0 { f32(1) / alpha } else { f32(0) }
		bytes[index * 4] = to_unorm8(bitmap.blue[index] * factor)
		bytes[index * 4 + 1] = to_unorm8(bitmap.green[index] * factor)
		bytes[index * 4 + 2] = to_unorm8(bitmap.red[index] * factor)
		bytes[index * 4 + 3] = to_unorm8(alpha)
	}
	return bytes
}

pub fn to_unorm8(value f32) u8 {
	if math.is_nan(value) { return 0 }
	return u8(clamp_f32(value, 0, 1) * 255 + 0.5)
}

pub fn color_brightness(rgb [3]f32) f32 { return rgb[0] * 0.30 + rgb[1] * 0.59 + rgb[2] * 0.11 }

pub fn light_on_dark_contrast(enhanced f32, brightness f32) f32 {
	return enhanced * clamp_f32(4 * (0.75 - brightness), 0, 1)
}

pub fn enhance_contrast(alpha f32, contrast f32) f32 {
	return alpha * (contrast + 1) / (alpha * contrast + 1)
}

pub fn apply_alpha_correction(alpha f32, brightness f32, gamma [4]f32) f32 {
	adjustment := gamma[0] * brightness + gamma[1]
	correction := adjustment * alpha + gamma[2] * brightness + gamma[3]
	return alpha + alpha * (1 - alpha) * correction
}
