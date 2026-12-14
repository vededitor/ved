// SPDX-License-Identifier: GPL-3.0-or-later AND Apache-2.0
module apcacontrast

import math

// Typed GPUI boundary. Both source color types derive Copy: passing or returning
// them copies four scalars and does not transfer an owning allocation.
pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32
}

// Exact f32 conversion from pinned crates/gpui/src/color.rs:194-225.
// The clamp avoids negative rounding artifacts before powf.
pub fn (color Hsla) to_rgb() Rgba {
	c := (f32(1) - math.abs(f32(2) * color.l - 1)) * color.s
	x := c * (f32(1) - math.abs(f32(math.fmod(f64(color.h * 6), 2)) - 1))
	m := color.l - c / 2
	cm := c + m
	xm := x + m
	r, g, b := match int(math.floor(f64(color.h * 6))) {
		0, 6 { cm, xm, m }
		1 { xm, cm, m }
		2 { m, cm, xm }
		3 { m, xm, cm }
		4 { xm, m, cm }
		else { cm, m, xm }
	}
	return Rgba{
		r: math.clamp(r, f32(0), f32(1))
		g: math.clamp(g, f32(0), f32(1))
		b: math.clamp(b, f32(0), f32(1))
		a: color.a
	}
}
