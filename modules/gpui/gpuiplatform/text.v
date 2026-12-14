// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import math

pub struct NoopTextSystem {}

pub fn new_noop_text_system() NoopTextSystem { return NoopTextSystem{} }

pub fn (system &NoopTextSystem) add_fonts(fonts [][]u8) ! { drop_owned(fonts) }

pub fn (system &NoopTextSystem) all_font_names() []string { return []string{} }

pub fn (system &NoopTextSystem) font_id(descriptor &Font) !FontId { return FontId{ value: 1 } }

pub fn (system &NoopTextSystem) font_metrics(font_id FontId) FontMetrics {
	return FontMetrics{ units_per_em: 1000, ascent: 1025, descent: -275, line_gap: 0, underline_position: -95, underline_thickness: 60, cap_height: 698, x_height: 516, bounding_box: Bounds{ origin: Point{ x: -260, y: -245 }, size: Size{ width: 1501, height: 1364 } } }
}

pub fn (system &NoopTextSystem) typographic_bounds(font_id FontId, glyph_id GlyphId) !Bounds {
	return Bounds{ origin: Point{ x: 54 }, size: Size{ width: 392, height: 528 } }
}

pub fn (system &NoopTextSystem) advance(font_id FontId, glyph_id GlyphId) !Size {
	return Size{ width: 600 * f32(glyph_id.value) }
}

pub fn (system &NoopTextSystem) glyph_for_char(font_id FontId, ch rune) ?GlyphId {
	return GlyphId{ value: if ch > 0xffff { u32(2) } else { u32(1) } }
}

pub fn (system &NoopTextSystem) glyph_raster_bounds(params &RenderGlyphParams) !DeviceBounds {
	return DeviceBounds{}
}

pub fn (system &NoopTextSystem) rasterize_glyph(params &RenderGlyphParams, bounds DeviceBounds) !RasterizedGlyph {
	return RasterizedGlyph{ size: bounds.size }
}

pub fn (system &NoopTextSystem) layout_line(text &string, font_size f32, font_runs &[]FontRun) LineLayout {
	mut position := f32(0)
	metrics := system.font_metrics(FontId{})
	glyph := system.glyph_for_char(FontId{}, `m`) or { panic('m has a glyph') }
	advance := system.advance(FontId{}, glyph) or { panic(err) }
	em_width := font_size * advance.width / f32(metrics.units_per_em)
	mut glyphs := []ShapedGlyph{}
	mut byte_offset := 0
	for ch in text.runes() {
		if glyph_id := system.glyph_for_char(FontId{}, ch) {
			glyphs << ShapedGlyph{ id: glyph_id, position: Point{ x: position }, index: byte_offset, is_emoji: glyph_id.value == 2 }
			position += if glyph_id.value == 2 { em_width * 2 } else { em_width }
		} else {
			position += em_width
		}
		byte_offset += ch.str().len
	}
	mut runs := []ShapedRun{}
	if glyphs.len > 0 {
		runs << ShapedRun{ font_id: FontId{}, glyphs: glyphs }
	} else {
		position = 0
	}
	return LineLayout{ font_size: font_size, width: position, ascent: font_size * metrics.ascent / f32(metrics.units_per_em), descent: font_size * metrics.descent / f32(metrics.units_per_em), runs: runs, len: text.len }
}

pub fn (system &NoopTextSystem) recommended_rendering_mode(font_id FontId, font_size f32) TextRenderingMode {
	return .grayscale
}

pub fn (system &NoopTextSystem) glyph_dilation_for_color(color Hsla) u8 { return 0 }

pub fn (system &NoopTextSystem) prewarm_fonts(ids &[]FontId) {}

pub fn (system &NoopTextSystem) set_missing_glyph_sink(sink ?SharedService[MissingGlyphSink]) {
	drop_owned(sink)
}

// Adapted from microsoft/terminal's atlas/dwrite.cpp (MIT); source table is exact.
pub fn get_gamma_correction_ratios(gamma f32) [4]f32 {
	ratios := gamma_incorrect_target_ratios
	mut scaled := math.round(f64(gamma * 10))
	if math.is_nan(scaled) || scaled < 10 { scaled = 10 }
	if scaled > 22 { scaled = 22 }
	index := int(scaled) - 10
	norm13 := f32(f64(0x10000) / (255.0 * 255.0) * 4.0)
	norm24 := f32(f64(0x100) / 255.0 * 4.0)
	return [ratios[index][0] * norm13, ratios[index][1] * norm24, ratios[index][2] * norm13,
		ratios[index][3] * norm24]!
}

const gamma_incorrect_target_ratios = [
	[f32(0.0000 / 4.0), 0.0000 / 4.0, 0.0000 / 4.0, 0.0000 / 4.0]!,
	[f32(0.0166 / 4.0), -0.0807 / 4.0, 0.2227 / 4.0, -0.0751 / 4.0]!,
	[f32(0.0350 / 4.0), -0.1760 / 4.0, 0.4325 / 4.0, -0.1370 / 4.0]!,
	[f32(0.0543 / 4.0), -0.2821 / 4.0, 0.6302 / 4.0, -0.1876 / 4.0]!,
	[f32(0.0739 / 4.0), -0.3963 / 4.0, 0.8167 / 4.0, -0.2287 / 4.0]!,
	[f32(0.0933 / 4.0), -0.5161 / 4.0, 0.9926 / 4.0, -0.2616 / 4.0]!,
	[f32(0.1121 / 4.0), -0.6395 / 4.0, 1.1588 / 4.0, -0.2877 / 4.0]!,
	[f32(0.1300 / 4.0), -0.7649 / 4.0, 1.3159 / 4.0, -0.3080 / 4.0]!,
	[f32(0.1469 / 4.0), -0.8911 / 4.0, 1.4644 / 4.0, -0.3234 / 4.0]!,
	[f32(0.1627 / 4.0), -1.0170 / 4.0, 1.6051 / 4.0, -0.3347 / 4.0]!,
	[f32(0.1773 / 4.0), -1.1420 / 4.0, 1.7385 / 4.0, -0.3426 / 4.0]!,
	[f32(0.1908 / 4.0), -1.2652 / 4.0, 1.8650 / 4.0, -0.3476 / 4.0]!,
	[f32(0.2031 / 4.0), -1.3864 / 4.0, 1.9851 / 4.0, -0.3501 / 4.0]!,
]!
