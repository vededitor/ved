module editorui

import math
import modules.platform.native.editorplatform

// Zed's default minimum_contrast_for_highlights: the APCA contrast that text
// keeps over selections and other highlight backgrounds.
const zed_minimum_highlight_contrast = 45.0

// Hsla mirrors GPUI's color space, in which Zed adjusts text lightness.
struct Hsla {
	h f64
	s f64
	l f64
}

fn hsla_from_color(color editorplatform.Color) Hsla {
	max := fmax(color.r, fmax(color.g, color.b))
	min := fmin(color.r, fmin(color.g, color.b))
	delta := max - min
	l := (max + min) / 2
	s := if l == 0 || l == 1 {
		0.0
	} else if l < 0.5 {
		delta / (2 * l)
	} else {
		delta / (2 - 2 * l)
	}
	h := if delta == 0 {
		0.0
	} else if max == color.r {
		euclid_mod((color.g - color.b) / delta, 6) / 6
	} else if max == color.g {
		((color.b - color.r) / delta + 2) / 6
	} else {
		((color.r - color.g) / delta + 4) / 6
	}
	return Hsla{ h: h, s: s, l: l }
}

fn euclid_mod(value f64, modulus f64) f64 {
	rest := math.fmod(value, modulus)
	return if rest < 0 { rest + modulus } else { rest }
}

fn (color Hsla) rgb() editorplatform.Color {
	c := (1 - math.abs(2 * color.l - 1)) * color.s
	x := c * (1 - math.abs(math.fmod(color.h * 6, 2) - 1))
	m := color.l - c / 2
	cm := c + m
	xm := x + m
	r, g, b := match int(math.floor(color.h * 6)) {
		0, 6 { cm, xm, m }
		1 { xm, cm, m }
		2 { m, cm, xm }
		3 { m, xm, cm }
		4 { xm, m, cm }
		else { cm, m, xm }
	}
	return editorplatform.Color{ r: clamp01(r), g: clamp01(g), b: clamp01(b) }
}

fn clamp01(value f64) f64 {
	return fmax(0, fmin(1, value))
}

// blend_color composites over onto base like GPUI's Rgba::blend.
fn blend_color(base editorplatform.Color, over editorplatform.Color) editorplatform.Color {
	if over.a >= 1 { return over }
	if over.a <= 0 { return base }
	return editorplatform.Color{
		r: base.r * (1 - over.a) + over.r * over.a
		g: base.g * (1 - over.a) + over.g * over.a
		b: base.b * (1 - over.a) + over.b * over.a
		a: base.a
	}
}

fn srgb_to_y(color editorplatform.Color) f64 {
	return 0.2126729 * math.pow(color.r, 2.4) + 0.7151522 * math.pow(color.g, 2.4) +
		0.0721750 * math.pow(color.b, 2.4)
}

// apca_contrast is ui::utils::apca_contrast: the APCA lightness contrast of
// text over a background, positive for dark text on a light background.
fn apca_contrast(text editorplatform.Color, background editorplatform.Color) f64 {
	threshold := 0.022
	mut text_y := srgb_to_y(text)
	mut background_y := srgb_to_y(background)
	if text_y <= threshold { text_y += math.pow(threshold - text_y, 1.414) }
	if background_y <= threshold { background_y += math.pow(threshold - background_y, 1.414) }
	if math.abs(background_y - text_y) < 0.0005 { return 0 }
	if background_y > text_y {
		sapc := (math.pow(background_y, 0.56) - math.pow(text_y, 0.57)) * 1.14
		return if sapc < 0.1 { 0.0 } else { (sapc - 0.027) * 100 }
	}
	sapc := (math.pow(background_y, 0.65) - math.pow(text_y, 0.62)) * 1.14
	return if sapc > -0.1 { 0.0 } else { (sapc + 0.027) * 100 }
}

// ensure_minimum_contrast is ui::utils::ensure_minimum_contrast: it searches
// the text's lightness, then its saturation, until it reaches the contrast,
// and falls back to black or white.
fn ensure_minimum_contrast(foreground editorplatform.Color, background editorplatform.Color, minimum f64) editorplatform.Color {
	if minimum <= 0 || math.abs(apca_contrast(foreground, background)) >= minimum { return foreground }
	hsla := hsla_from_color(foreground)
	adjusted := adjust_lightness_for_contrast(hsla, background, minimum)
	if math.abs(apca_contrast(adjusted, background)) >= minimum { return adjusted }
	for multiplier in [1.0, 0.8, 0.6, 0.4, 0.2, 0.0] {
		candidate := adjust_lightness_for_contrast(Hsla{ ...hsla, s: hsla.s * multiplier }, background,
			minimum)
		if math.abs(apca_contrast(candidate, background)) >= minimum { return candidate }
	}
	gray := Hsla{ ...hsla, s: 0 }.rgb()
	if math.abs(apca_contrast(gray, background)) >= minimum { return gray }
	black := editorplatform.Color{}
	white := editorplatform.Color{ r: 1, g: 1, b: 1 }
	return if math.abs(apca_contrast(white, background)) > math.abs(apca_contrast(black, background)) {
		white
	} else {
		black
	}
}

fn adjust_lightness_for_contrast(foreground Hsla, background editorplatform.Color, minimum f64) editorplatform.Color {
	darker := srgb_to_y(background) > 0.5
	mut low := if darker { 0.0 } else { foreground.l }
	mut high := if darker { foreground.l } else { 1.0 }
	mut best := foreground.l
	for _ in 0 .. 20 {
		mid := (low + high) / 2
		contrast := math.abs(apca_contrast(Hsla{ ...foreground, l: mid }.rgb(), background))
		if contrast >= minimum {
			best = mid
			if darker { low = mid } else { high = mid }
		} else if darker {
			high = mid
		} else {
			low = mid
		}
		if math.abs(contrast - minimum) < 1 {
			best = mid
			break
		}
	}
	return Hsla{ ...foreground, l: best }.rgb()
}

// highlight_text_rgb is the color Zed draws text of the given color in over
// an opaque highlight background.
pub fn highlight_text_rgb(rgb u32, background editorplatform.Color) u32 {
	return color_rgb(ensure_minimum_contrast(rgb_color(rgb), background, zed_minimum_highlight_contrast))
}

// HighlightBackground is a background highlight under part of a line, in
// byte offsets of the line's text.
struct HighlightBackground {
	start int
	end   int
	color editorplatform.Color
}

fn color_rgb(color editorplatform.Color) u32 {
	return (u32(math.round(clamp01(color.r) * 255)) << 16) | (u32(math.round(clamp01(color.g) * 255)) << 8) | u32(math.round(clamp01(
		color.b) * 255))
}

fn rgb_color(rgb u32) editorplatform.Color {
	return editorplatform.Color{
		r: f64((rgb >> 16) & 0xff) / 255
		g: f64((rgb >> 8) & 0xff) / 255
		b: f64(rgb & 0xff) / 255
	}
}

// contrast_spans recolors a line's text runs over highlight backgrounds like
// Zed's split_runs_by_bg_segments: overlapping backgrounds blend over the
// editor background in order, and the text over them keeps the minimum
// contrast. The result covers the whole line, with runs merged by color and
// face like GPUI's shape_line.
fn contrast_spans(length int, colors &[]editorplatform.TextColor, foreground u32, backgrounds &[]HighlightBackground, base editorplatform.Color) []editorplatform.TextColor {
	mut rgb := []u32{len: length, init: foreground}
	mut faces := []u8{len: length}
	for span in colors {
		for index in imax(0, span.start) .. imin(length, span.end) {
			rgb[index] = span.rgb
			faces[index] = (if span.bold { u8(1) } else { u8(0) }) | (if span.italic { u8(2) } else { u8(0) })
		}
	}
	mut cache := map[string]u32{}
	for index in 0 .. length {
		mut background := base
		mut covered := false
		for highlight in backgrounds {
			if index >= highlight.start && index < highlight.end {
				background = blend_color(background, highlight.color)
				covered = true
			}
		}
		if !covered { continue }
		key := '${rgb[index]}:${color_rgb(background)}'
		if adjusted := cache[key] {
			rgb[index] = adjusted
		} else {
			adjusted := highlight_text_rgb(rgb[index], background)
			cache[key] = adjusted
			rgb[index] = adjusted
		}
	}
	mut spans := []editorplatform.TextColor{}
	mut start := 0
	for index in 1 .. length + 1 {
		if index < length && rgb[index] == rgb[start] && faces[index] == faces[start] { continue }
		spans << editorplatform.TextColor{
			start:  start
			end:    index
			rgb:    rgb[start]
			bold:   faces[start] & 1 != 0
			italic: faces[start] & 2 != 0
		}
		start = index
	}
	return spans
}
