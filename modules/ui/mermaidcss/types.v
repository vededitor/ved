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
	// Preserve GPUI's f32 operation order so CSS bytes round identically.
	c := (f32(1) - math.abs(f32(2) * color.l - f32(1))) * color.s
	hue := color.h * f32(6)
	x := c * (f32(1) - math.abs(f32(math.fmod(hue, 2)) - f32(1)))
	m := color.l - c / f32(2)
	cm := c + m
	xm := x + m
	rgb := match int(math.floorf(hue)) {
		0, 6 { Rgba{cm, xm, m, color.a} }
		1 { Rgba{xm, cm, m, color.a} }
		2 { Rgba{m, cm, xm, color.a} }
		3 { Rgba{m, xm, cm, color.a} }
		4 { Rgba{xm, m, cm, color.a} }
		else { Rgba{cm, m, xm, color.a} }
	}
	return Rgba{clamp_channel(rgb.r), clamp_channel(rgb.g), clamp_channel(rgb.b), color.a}
}
fn clamp_channel(value f32) f32 {
	return if value < 0 { f32(0) } else if value > 1 { f32(1) } else { value }
}
pub fn rgba_to_hsla(color Rgba) Hsla {
	maximum := f32(math.max(color.r, math.max(color.g, color.b)))
	minimum := f32(math.min(color.r, math.min(color.g, color.b)))
	delta := maximum - minimum
	l := (maximum + minimum) / f32(2)
	s := if l == 0 || l == 1 { f32(0) } else if l < 0.5 {
		delta / (f32(2) * l)
	} else { delta / (f32(2) - f32(2) * l) }
	h := if delta == 0 {
		f32(0)
	} else if maximum == color.r {
		remainder := f32(math.fmod((color.g - color.b) / delta, 6))
		(if remainder < 0 { remainder + f32(6) } else { remainder }) / f32(6)
	} else if maximum == color.g {
		((color.b - color.r) / delta + f32(2)) / f32(6)
	} else { ((color.r - color.g) / delta + f32(4)) / f32(6) }
	return Hsla{h: h, s: s, l: l, a: color.a}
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
