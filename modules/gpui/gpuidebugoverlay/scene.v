// SPDX-License-Identifier: Apache-2.0
module gpuidebugoverlay

// Concrete scene-command records expose the missing renderer boundary without
// requesting layout, font shaping or a new frame from the application.
pub struct Size implements Copy { pub: width f32 height f32 }
pub struct Bounds implements Copy { pub: left f32 top f32 width f32 height f32 }
pub struct ContentMask implements Copy { pub: bounds Bounds }
pub struct Hsla implements Copy { pub: h f32 s f32 l f32 a f32 }
pub enum BorderStyle { solid }
pub struct Quad implements Owned {
pub:
	order u32
	border_style BorderStyle
	bounds Bounds
	content_mask ContentMask
	background Hsla
	border_color Hsla
	corner_radii [4]f32
	border_widths [4]f32
}
pub struct Scene implements Owned {
pub mut:
	quads []Quad
}
pub fn (mut scene Scene) insert_primitive(quad Quad) { scene.quads << quad }
pub fn text_color() Hsla { return Hsla{h: f32(1) / 3, s: 1, l: 0.6, a: 1} }
pub fn panel_color() Hsla { return Hsla{a: f32(0xaa) / 255} }
pub fn scaled_bounds(left f32, top f32, width f32, height f32) Bounds { return Bounds{left: left, top: top, width: width, height: height} }
pub fn solid_quad(bounds Bounds, mask &ContentMask, color Hsla) Quad {
	return Quad{order: 0, border_style: .solid, bounds: bounds, content_mask: *mask, background: color, border_color: Hsla{}}
}
