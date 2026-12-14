// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed contributors. V translation of crates/theme/src/default_colors.rs.
module defaultcolors

import math

// These concrete adapters implement the narrow external APIs used by this
// source. They can be replaced by the full theme/gpui modules without replacing
// any palette or default-theme logic.
pub fn default_system_colors() SystemColors {
	return SystemColors{
		transparent:                 transparent_black()
		mac_os_traffic_light_red:    Hsla{ h: 0.0139, s: 0.79, l: 0.65, a: 1 }
		mac_os_traffic_light_yellow: Hsla{ h: 0.114, s: 0.88, l: 0.63, a: 1 }
		mac_os_traffic_light_green:  Hsla{ h: 0.313, s: 0.49, l: 0.55, a: 1 }
	}
}

pub fn transparent_black() Hsla {
	return Hsla{}
}

pub fn (color Hsla) alpha(alpha f32) Hsla {
	return Hsla{ h: color.h, s: color.s, l: color.l, a: math.clamp(alpha, f32(0), f32(1)) }
}

pub fn (color Hsla) opacity(factor f32) Hsla {
	return Hsla{ h: color.h, s: color.s, l: color.l, a: color.a * math.clamp(factor, f32(0), f32(1)) }
}

fn hex_digit(ch u8) !u8 {
	return match ch {
		`0`...`9` { ch - `0` }
		`a`...`f` { ch - `a` + 10 }
		`A`...`F` { ch - `A` + 10 }
		else { return error('invalid hexadecimal color digit') }
	}
}

pub fn parse_rgba(value &string) !Rgba {
	hex := value.trim_space()
	if !hex.starts_with('#') || hex.len !in [4, 5, 7, 9] {
		return error('invalid RGBA hex color: ${*value}. Expected #rgb, #rgba, #rrggbb, or #rrggbbaa')
	}
	short := hex.len <= 5
	count := if hex.len in [5, 9] { 4 } else { 3 }
	mut channels := [f32(0), f32(0), f32(0), f32(1)]!
	for i in 0 .. count {
		offset := 1 + i * if short { 1 } else { 2 }
		high := hex_digit(hex[offset])!
		low := if short { high } else { hex_digit(hex[offset + 1])! }
		channels[i] = f32(high * 16 + low) / f32(255)
	}
	return Rgba{ r: channels[0], g: channels[1], b: channels[2], a: channels[3] }
}

pub fn (color Rgba) to_hsla() Hsla {
	high := math.max(color.r, math.max(color.g, color.b))
	low := math.min(color.r, math.min(color.g, color.b))
	delta := high - low
	lightness := (high + low) / f32(2)
	saturation := if lightness == 0 || lightness == 1 {
		f32(0)
	} else if lightness < 0.5 {
		delta / (2 * lightness)
	} else {
		delta / (2 - 2 * lightness)
	}
	mut hue := f32(0)
	if delta != 0 {
		if high == color.r {
			raw := (color.g - color.b) / delta
			hue = f32(math.fmod(f64(raw), 6))
			if hue < 0 { hue += 6 }
			hue /= 6
		} else if high == color.g {
			hue = ((color.b - color.r) / delta + 2) / 6
		} else {
			hue = ((color.r - color.g) / delta + 4) / 6
		}
	}
	return Hsla{ h: hue, s: saturation, l: lightness, a: color.a }
}
