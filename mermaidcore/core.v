// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/mermaid_render/src/mermaid_render.rs.
module mermaidcore

import math

// UI2 colors are plain scalar values. No Rust UI types cross this boundary.
pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct AccentColor implements Copy {
pub:
	foreground Hsla
	background Hsla
}

// Rust's String and Vec belong to the theme. Borrow the theme during rendering;
// cloning it explicitly creates independent font/array storage.
pub struct MermaidTheme implements IClone {
pub:
	dark_mode bool
	font_family string
	background Hsla
	primary_color Hsla
	primary_text_color Hsla
	primary_border_color Hsla
	secondary_color Hsla
	tertiary_color Hsla
	line_color Hsla
	text_color Hsla
	edge_label_background Hsla
	cluster_background Hsla
	cluster_border Hsla
	note_background Hsla
	note_border Hsla
	actor_background Hsla
	actor_border Hsla
	activation_background Hsla
	activation_border Hsla
	git_branch_colors [8]Hsla
	git_branch_label_colors [8]Hsla
	er_attr_bg_odd Hsla
	er_attr_bg_even Hsla
	error_color Hsla
	warning_color Hsla
	accent_colors []AccentColor
}

// Formats a color as a CSS hex color for embedding in SVG/CSS.
// Opaque colors emit #rrggbb; translucent colors emit #rrggbbaa so UI2 theme
// alpha survives both rendering stages. Preserve the source's f32 arithmetic.
pub fn css_color(color Hsla) string {
	c := (f32(1) - math.abs(f32(2) * color.l - f32(1))) * color.s
	hue := color.h * f32(6)
	x := c * (f32(1) - math.abs(f32(math.fmod(hue, 2)) - f32(1)))
	m := color.l - c / f32(2)
	channels := match rust_i32(math.floorf(hue)) {
		0, 6 { [c + m, x + m, m]! }
		1 { [x + m, c + m, m]! }
		2 { [m, c + m, x + m]! }
		3 { [m, x + m, c + m]! }
		4 { [x + m, m, c + m]! }
		else { [c + m, m, x + m]! }
	}
	r := color_byte(channels[0])
	g := color_byte(channels[1])
	b := color_byte(channels[2])
	a := color_byte(color.a)
	if a == 255 { return '#${r:02x}${g:02x}${b:02x}' }
	return '#${r:02x}${g:02x}${b:02x}${a:02x}'
}

// Rust saturates float-to-i32 casts, including NaN -> 0. C's unchecked cast
// would be undefined for non-finite/out-of-range theme hue values.
fn rust_i32(value f32) int {
	if math.is_nan(value) { return 0 }
	if value >= f32(2147483647) { return 2147483647 }
	if value <= f32(-2147483648) { return -2147483648 }
	return int(value)
}

fn color_byte(channel f32) u8 {
	clamped := if channel < 0 { f32(0) } else if channel > 1 { f32(1) } else { channel }
	if math.is_nan(clamped) { return 0 }
	return u8(math.round(clamped * f32(255)))
}

// Missing sibling functions are explicit UI2/native adapter callbacks. They
// borrow source/theme/SVG for the call and return an independently owned SVG.
pub struct Ui2SvgRenderer {
pub:
	render_mermaid fn (&string, &MermaidTheme) !string = unavailable_render
	postprocess fn (&string, &MermaidTheme) !string = unavailable_postprocess
	text_color_for_background fn (Hsla) Hsla = unavailable_text_color
}

pub fn unavailable_render(_ &string, _ &MermaidTheme) !string {
	return error('UI2 Mermaid render::render_mermaid adapter is not attached')
}

pub fn unavailable_postprocess(_ &string, _ &MermaidTheme) !string {
	return error('Mermaid postprocess::postprocess adapter is not attached')
}

pub fn unavailable_text_color(_ Hsla) Hsla {
	panic('Mermaid postprocess::util::text_color_for_background adapter is not attached')
}

// Re-exported sibling functionality remains an explicit dependency boundary.
pub fn text_color_for_background(color Hsla, renderer &Ui2SvgRenderer) Hsla {
	return renderer.text_color_for_background(color)
}

// Render raster-safe SVG first, then apply editor theme and accent styling.
// Both Result errors propagate unchanged; postprocessing is skipped on failure.
pub fn render_to_svg(source &string, theme &MermaidTheme, renderer &Ui2SvgRenderer) !string {
	svg := renderer.render_mermaid(source, theme)!
	return renderer.postprocess(&svg, theme)
}
