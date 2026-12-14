// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub fn (quad PaintQuad) with_corner_radii(corner_radii Corners) PaintQuad {
	return PaintQuad{ ...quad, corner_radii: corner_radii }
}

pub fn (quad PaintQuad) with_border_widths(border_widths Edges) PaintQuad {
	return PaintQuad{ ...quad, border_widths: border_widths }
}

pub fn (quad PaintQuad) with_border_color(border_color Hsla) PaintQuad {
	return PaintQuad{ ...quad, border_color: border_color }
}

pub fn (quad PaintQuad) with_background(background Background) PaintQuad {
	return PaintQuad{ ...quad, background: background }
}

pub fn quad(bounds Bounds, corner_radii Corners, background Background, border_widths Edges, border_color Hsla, border_style BorderStyle) PaintQuad {
	return PaintQuad{ bounds: bounds, corner_radii: corner_radii, background: background, border_widths: border_widths, border_color: border_color, border_style: border_style }
}

pub fn fill(bounds Bounds, background Background) PaintQuad {
	return PaintQuad{ bounds: bounds, background: background }
}

pub fn outline(bounds Bounds, border_color Hsla, border_style BorderStyle) PaintQuad {
	return PaintQuad{ bounds: bounds, border_color: border_color, border_style: border_style, border_widths: Edges{ top: 1, right: 1, bottom: 1, left: 1 } }
}
