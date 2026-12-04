// SPDX-License-Identifier: GPL-3.0-or-later AND Apache-2.0
// Color adapters follow pinned GPUI color.rs; schema helpers follow schema.rs.
module themeschema

import math

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

struct Rgba {
	r f32
	g f32
	b f32
	a f32
}

fn ensure_non_opaque(color Hsla) Hsla {
	if color.a <= f32(0.7) { return color }
	return Hsla{ ...color, a: f32(0.7) }
}

fn ensure_opaque(color Hsla) Hsla { return Hsla{ ...color, a: 1 } }

fn first_color(preferred ?Hsla, fallback ?Hsla) ?Hsla {
	if color := preferred { return color }
	return fallback
}

fn ensure_non_opaque_option(value ?Hsla) ?Hsla {
	if color := value { return ensure_non_opaque(color) }
	return none
}

fn ensure_opaque_option(value ?Hsla) ?Hsla {
	if color := value { return ensure_opaque(color) }
	return none
}

fn opacity_option(value ?Hsla, opacity f32) ?Hsla {
	if color := value {
		return Hsla{ ...color, a: color.a * math.clamp(opacity, f32(0), f32(1)) }
	}
	return none
}

fn parsed_color(text &string) ?Hsla {
	return try_parse_color(text) or { return none }
}

fn overlay_hover(panel ?Hsla, hover ?Hsla) ?Hsla {
	if panel_color := panel {
		if hover_color := hover { return ensure_opaque(blend(panel_color, hover_color)) }
	}
	return none
}

fn rust_whitespace(character rune) bool {
	return character in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0),
		rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)]
		|| (character >= 0x2000 && character <= 0x200a)
}

fn trim_color(value &string) string {
	chars := value.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) { first++ }
	for last > first && rust_whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

fn hex_component(text &string, start int, width int) !u8 {
	mut index := start
	end := start + width
	if (*text)[index] == `+` { index++ }
	if index == end { return error('empty hexadecimal component') }
	mut value := u8(0)
	for index < end {
		digit := match (*text)[index] {
			`0`...`9` { (*text)[index] - `0` }
			`a`...`f` { (*text)[index] - `a` + 10 }
			`A`...`F` { (*text)[index] - `A` + 10 }
			else { return error('invalid hexadecimal component') }
		}
		value = value * 16 + digit
		index++
	}
	return value
}

fn rgba(value &string) !Rgba {
	hex := trim_color(value)
	if !hex.starts_with('#') || hex.len !in [4, 5, 7, 9] {
		return error('invalid RGBA hex color: ${*value}. Expected #rgb, #rgba, #rrggbb, or #rrggbbaa')
	}
	width := if hex.len <= 5 { 1 } else { 2 }
	count := if hex.len in [5, 9] { 4 } else { 3 }
	mut values := [f32(0), f32(0), f32(0), f32(1)]!
	for i in 0 .. count {
		component := hex_component(&hex, 1 + i * width, width)!
		values[i] = f32(if width == 1 { component * u8(17) } else { component }) / f32(255)
	}
	return Rgba{ r: values[0], g: values[1], b: values[2], a: values[3] }
}

// Executable boundary for palette::Hsla::from_color(Srgba), using f32 channels.
fn to_hsla(color Rgba) Hsla {
	hi := math.max(color.r, math.max(color.g, color.b))
	lo := math.min(color.r, math.min(color.g, color.b))
	delta := hi - lo
	lightness := (hi + lo) / f32(2)
	saturation := if lightness == 0 || lightness == 1 { f32(0) }
		else if lightness < f32(0.5) { delta / (f32(2) * lightness) }
		else { delta / (f32(2) - f32(2) * lightness) }
	mut hue := f32(0)
	if delta != 0 {
		if hi == color.r {
			hue = f32(math.fmod(f64((color.g - color.b) / delta), 6))
			if hue < 0 { hue += 6 }
			hue /= 6
		} else if hi == color.g { hue = ((color.b - color.r) / delta + 2) / 6 }
		else { hue = ((color.r - color.g) / delta + 4) / 6 }
	}
	return Hsla{ h: hue, s: saturation, l: lightness, a: color.a }
}

fn to_rgba(color Hsla) Rgba {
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
	return Rgba{ r: math.clamp(r, f32(0), f32(1)), g: math.clamp(g, f32(0), f32(1)),
		b: math.clamp(b, f32(0), f32(1)), a: color.a }
}

fn blend(base Hsla, other Hsla) Hsla {
	if other.a >= 1 { return other }
	if other.a <= 0 { return base }
	a := to_rgba(base)
	b := to_rgba(other)
	return to_hsla(Rgba{ r: a.r * (1 - b.a) + b.r * b.a,
		g: a.g * (1 - b.a) + b.g * b.a, b: a.b * (1 - b.a) + b.b * b.a, a: a.a })
}

pub fn try_parse_color(value &string) !Hsla { return to_hsla(rgba(value)!) }
