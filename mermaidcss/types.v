// SPDX-License-Identifier: GPL-3.0-or-later
module mermaidcss

import math

// GPUI color boundary: scalars copy, while the theme owns its font and accents.
pub struct Hsla implements Copy {
pub mut:
	h f32
	s f32
	l f32
	a f32 = 1
}
pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}
pub struct Accent implements Copy {
pub:
	foreground Hsla
	background Hsla
}
pub struct MermaidTheme implements IClone {
pub:
	dark_mode bool
	font_family string
	background Hsla
	primary_color Hsla
	primary_border_color Hsla
	secondary_color Hsla
	tertiary_color Hsla
	line_color Hsla
	text_color Hsla
	edge_label_background Hsla
	actor_background Hsla
	actor_border Hsla
	error_color Hsla
	warning_color Hsla
	note_background Hsla
	note_border Hsla
	er_attr_bg_odd Hsla
	er_attr_bg_even Hsla
	git_branch_colors [8]Hsla
	accent_colors []Accent
}

// Missing sibling OKLCH contrast helper: require an explicit typed adapter.
pub struct ColorAdapters {
pub:
	text_color_for_background fn (Hsla) Hsla = missing_text_color
}
fn missing_text_color(_ Hsla) Hsla {
	panic('mermaid_render::postprocess::util::text_color_for_background is unavailable')
}

pub fn hsla_to_rgba(color Hsla) Rgba {
	if color.s == 0 { return Rgba{color.l, color.l, color.l, color.a} }
	q := if color.l < 0.5 { color.l * (1 + color.s) } else { color.l + color.s - color.l * color.s }
	p := 2 * color.l - q
	return Rgba{hue_channel(p, q, color.h + f32(1.0 / 3)), hue_channel(p, q, color.h), hue_channel(p, q, color.h - f32(1.0 / 3)), color.a}
}
fn hue_channel(p f32, q f32, hue f32) f32 {
	t := if hue < 0 { hue + 1 } else if hue > 1 { hue - 1 } else { hue }
	if t < f32(1.0 / 6) { return p + (q - p) * 6 * t }
	if t < 0.5 { return q }
	if t < f32(2.0 / 3) { return p + (q - p) * (f32(2.0 / 3) - t) * 6 }
	return p
}
pub fn rgba_to_hsla(color Rgba) Hsla {
	maximum := f32(math.max(color.r, math.max(color.g, color.b)))
	minimum := f32(math.min(color.r, math.min(color.g, color.b)))
	l := (maximum + minimum) / 2
	if maximum == minimum { return Hsla{h: 0, s: 0, l: l, a: color.a} }
	delta := maximum - minimum
	s := if l > 0.5 { delta / (2 - maximum - minimum) } else { delta / (maximum + minimum) }
	h := if maximum == color.r {
		(color.g - color.b) / delta + if color.g < color.b { f32(6) } else { f32(0) }
	} else if maximum == color.g { (color.b - color.r) / delta + 2 } else { (color.r - color.g) / delta + 4 }
	return Hsla{h: h / 6, s: s, l: l, a: color.a}
}

// Match the sibling css_color byte rounding and alpha retention.
pub fn css_color(color Hsla) string {
	rgba := hsla_to_rgba(color)
	r := u8(math.round(math.max(0, math.min(1, rgba.r)) * 255))
	g := u8(math.round(math.max(0, math.min(1, rgba.g)) * 255))
	b := u8(math.round(math.max(0, math.min(1, rgba.b)) * 255))
	a := u8(math.round(math.max(0, math.min(1, rgba.a)) * 255))
	if a == 255 { return '#${r:02x}${g:02x}${b:02x}' }
	return '#${r:02x}${g:02x}${b:02x}${a:02x}'
}
