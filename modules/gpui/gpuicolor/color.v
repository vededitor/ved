// SPDX-License-Identifier: Apache-2.0
// Zed crates/gpui/src/color.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuicolor

import math

pub struct Rgba {
pub mut:
	r f32
	g f32
	b f32
	a f32
}

pub struct Hsla {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

fn clamp01(value f32) f32 {
	if value < 0 { return 0 }
	if value > 1 { return 1 }
	return value
}

// Rust's float-to-integer casts saturate; C's casts do not.
fn rust_u32(value f32) u32 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if f64(value) >= 4294967296.0 { return u32(0xffffffff) }
	return u32(value)
}

fn rust_i32(value f32) i32 {
	if math.is_nan(f64(value)) { return 0 }
	if f64(value) >= 2147483648.0 { return i32(2147483647) }
	if f64(value) <= -2147483648.0 { return i32(-2147483647 - 1) }
	return i32(value)
}

fn rust_u8(value f32) u8 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if value >= 255 { return 255 }
	return u8(value)
}

pub fn rgb(hex u32) Rgba {
	return Rgba{f32((hex >> 16) & 0xff) / 255, f32((hex >> 8) & 0xff) / 255, f32(hex & 0xff) / 255, 1}
}

pub fn rgba(hex u32) Rgba {
	return Rgba{f32((hex >> 24) & 0xff) / 255, f32((hex >> 16) & 0xff) / 255, f32((hex >> 8) & 0xff) / 255, f32(hex & 0xff) / 255}
}

pub fn swap_rgba_pa_to_bgra(mut color []u8) {
	assert color.len >= 4
	color[0], color[2] = color[2], color[0]
	if color[3] > 0 {
		a := f32(color[3]) / 255
		color[0] = rust_u8(f32(color[0]) / a)
		color[1] = rust_u8(f32(color[1]) / a)
		color[2] = rust_u8(f32(color[2]) / a)
	}
}

pub fn (color Rgba) to_u32() u32 {
	return (rust_u32(color.r * 255) << 24) | (rust_u32(color.g * 255) << 16) |
		(rust_u32(color.b * 255) << 8) | rust_u32(color.a * 255)
}

pub fn (color Rgba) str() string {
	packed := color.to_u32()
	return 'rgba(0x${packed:08x})'
}

pub fn (color Rgba) blend(other Rgba) Rgba {
	if other.a >= 1 { return other }
	if other.a <= 0 { return color }
	return Rgba{color.r * (1 - other.a) + other.r * other.a, color.g * (1 - other.a) + other.g * other.a, color.b * (1 - other.a) + other.b * other.a, color.a}
}

pub fn (color Rgba) alpha(alpha f32) Rgba {
	return Rgba{color.r, color.g, color.b, clamp01(alpha)}
}

pub fn (color Rgba) opacity(factor f32) Rgba {
	return Rgba{color.r, color.g, color.b, color.a * clamp01(factor)}
}

pub struct RgbaVisitor {}

pub fn (_ RgbaVisitor) expecting() string {
	return 'a string in the format #rrggbb or #rrggbbaa'
}

pub fn (_ RgbaVisitor) visit_str(value &string) !Rgba {
	return parse_rgba(value)!
}

pub fn rgba_schema_name() string { return 'Rgba' }

pub fn rgba_json_schema() string {
	return '{"type":"string","pattern":"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$"}'
}

// Serde's reader/writer boundary: adapters own encoded input/output and expose
// a decoded string value. Parsing, rounding and color conversion stay local.
pub interface ColorDeserializer {
mut:
	read_string() !string
}

pub interface ColorSerializer {
mut:
	write_string(value &string) !
}

pub fn deserialize_rgba(mut reader ColorDeserializer) !Rgba {
	value := reader.read_string()!
	return parse_rgba(&value)!
}

pub struct SerializedColor implements Owned, IClone {
pub:
	value string
}

pub fn (color Rgba) serialize() SerializedColor {
	r := rust_u8(f32(math.round(f64(color.r * 255))))
	g := rust_u8(f32(math.round(f64(color.g * 255))))
	b := rust_u8(f32(math.round(f64(color.b * 255))))
	a := rust_u8(f32(math.round(f64(color.a * 255))))
	return SerializedColor{ value: '#${r:02x}${g:02x}${b:02x}${a:02x}'.to_owned() }
}

pub fn (color Rgba) serialize_to(mut writer ColorSerializer) ! {
	value := color.serialize()
	writer.write_string(&value.value)!
}

pub fn rgba_from_hsla(color Hsla) Rgba {
	c := (1 - f32(math.abs(2 * color.l - 1))) * color.s
	x := c * (1 - f32(math.abs(f32(math.fmod(f64(color.h * 6), 2)) - 1)))
	m := color.l - c / 2
	cm, xm := c + m, x + m
	mut r, mut g, mut b := f32(0), f32(0), f32(0)
	match rust_i32(math.floorf(color.h * 6)) {
		0, 6 { r, g, b = cm, xm, m }
		1 { r, g, b = xm, cm, m }
		2 { r, g, b = m, cm, xm }
		3 { r, g, b = m, xm, cm }
		4 { r, g, b = xm, m, cm }
		else { r, g, b = cm, m, xm }
	}
	return Rgba{clamp01(r), clamp01(g), clamp01(b), color.a}
}

fn rust_whitespace(value rune) bool {
	return value in [`\t`, `\n`, rune(0xb), rune(0xc), `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)]
		|| (value >= 0x2000 && value <= 0x200a)
}

fn trim_rust_whitespace(value &string) string {
	chars := value.runes()
	mut start, mut end := 0, chars.len
	for start < end && rust_whitespace(chars[start]) { start++ }
	for end > start && rust_whitespace(chars[end - 1]) { end-- }
	return chars[start..end].string()
}

fn char_boundary(text &string, index int) bool {
	return index == 0 || index == text.len || ((*text)[index] & 0xc0) != 0x80
}

fn hex_digit(value u8) !u8 {
	if value >= `0` && value <= `9` { return value - `0` }
	if value >= `a` && value <= `f` { return value - `a` + 10 }
	if value >= `A` && value <= `F` { return value - `A` + 10 }
	return error('invalid digit found in string')
}

fn component(hex &string, start int, end int, channel string, style string, original &string) !u8 {
	if !char_boundary(hex, start) || !char_boundary(hex, end) {
		return error("invalid unicode characters in color: ${channel} component of ${style} for value: '${*original}'")
	}
	mut first := start
	if end - start > 1 && (*hex)[start] == `+` { first++ }
	mut result := u8(0)
	for i in first .. end { result = result * 16 + hex_digit((*hex)[i])! }
	return result
}

fn duplicate(value u8) u8 { return (value << 4) | value }

pub fn parse_rgba(value &string) !Rgba {
	trimmed := trim_rust_whitespace(value)
	if !trimmed.starts_with('#') {
		return error("invalid RGBA hex color: '${*value}'. Expected #rgb, #rgba, #rrggbb, or #rrggbbaa")
	}
	hex := trimmed[1..]
	mut r, mut g, mut b, mut a := u8(0), u8(0), u8(0), u8(255)
	match hex.len {
		3, 4 {
			r = duplicate(component(&hex, 0, 1, 'r', '#rgb/#rgba', value)!)
			g = duplicate(component(&hex, 1, 2, 'g', '#rgb/#rgba', value)!)
			b = duplicate(component(&hex, 2, 3, 'b', '#rgb/#rgba', value)!)
			if hex.len == 4 { a = duplicate(component(&hex, 3, 4, 'a', '#rgba', value)!) }
		}
		6, 8 {
			r = component(&hex, 0, 2, 'r', '#rrggbb/#rrggbbaa', value)!
			g = component(&hex, 2, 4, 'g', '#rrggbb/#rrggbbaa', value)!
			b = component(&hex, 4, 6, 'b', '#rrggbb/#rrggbbaa', value)!
			if hex.len == 8 { a = component(&hex, 6, 8, 'a', '#rrggbbaa', value)! }
		}
		else {
			return error("invalid RGBA hex color: '${*value}'. Expected #rgb, #rgba, #rrggbb, or #rrggbbaa")
		}
	}
	return Rgba{f32(r) / 255, f32(g) / 255, f32(b) / 255, f32(a) / 255}
}

pub interface UnitFloatSampler {
mut:
	next_inclusive() f32
}

pub struct HslaStrategy {
pub:
	opaque bool
}

pub fn opaque_strategy() HslaStrategy { return HslaStrategy{ opaque: true } }

pub fn arbitrary_with() HslaStrategy { return HslaStrategy{} }

pub fn (strategy HslaStrategy) sample(mut sampler UnitFloatSampler) Hsla {
	h, s, l := sampler.next_inclusive(), sampler.next_inclusive(), sampler.next_inclusive()
	a := if strategy.opaque { f32(1) } else { sampler.next_inclusive() }
	assert h >= 0 && h <= 1 && s >= 0 && s <= 1 && l >= 0 && l <= 1 && a >= 0 && a <= 1
	return Hsla{h, s, l, a}
}

fn float_total_cmp(a f32, b f32) int {
	left, right := i32(math.f32_bits(a)), i32(math.f32_bits(b))
	lkey := left ^ i32(u32(left >> 31) >> 1)
	rkey := right ^ i32(u32(right >> 31) >> 1)
	return if lkey < rkey {
		-1
	} else if lkey > rkey {
		1
	} else {
		0
	}
}

pub fn (color Hsla) cmp(other Hsla) int {
	for pair in [[color.h, other.h]!, [color.s, other.s]!, [color.l, other.l]!, [color.a, other.a]!] {
		order := float_total_cmp(pair[0], pair[1])
		if order != 0 { return order }
	}
	return 0
}

pub fn (color Hsla) equals(other Hsla) bool { return color.cmp(other) == 0 }

pub fn (color Hsla) == (other Hsla) bool {
	return color.equals(other)
}

pub fn (color Hsla) partial_cmp(other Hsla) ?int { return color.cmp(other) }

pub interface ColorHasher {
mut:
	write_u32(value u32)
}

pub fn (color Hsla) hash(mut state ColorHasher) {
	state.write_u32(math.f32_bits(color.h))
	state.write_u32(math.f32_bits(color.s))
	state.write_u32(math.f32_bits(color.l))
	state.write_u32(math.f32_bits(color.a))
}

pub fn (color Hsla) str() string {
	return 'hsla(${color.h * 360:.2f}, ${color.s * 100:.2f}%, ${color.l * 100:.2f}%, ${color.a:.2f})'
}

pub fn (color Hsla) debug() string {
	return 'Hsla { h: ${color.h}, s: ${color.s}, l: ${color.l}, a: ${color.a} }'
}

pub fn hsla(h f32, s f32, l f32, a f32) Hsla {
	return Hsla{clamp01(h), clamp01(s), clamp01(l), clamp01(a)}
}

pub fn black() Hsla { return Hsla{0, 0, 0, 1} }

pub fn transparent_black() Hsla { return Hsla{} }

pub fn transparent_white() Hsla { return Hsla{0, 0, 1, 0} }

pub fn opaque_grey(lightness f32, opacity f32) Hsla {
	return Hsla{0, 0, clamp01(lightness), clamp01(opacity)}
}

pub fn white() Hsla { return Hsla{0, 0, 1, 1} }

pub fn red() Hsla { return Hsla{0, 1, 0.5, 1} }

pub fn blue() Hsla { return Hsla{0.6666666667, 1, 0.5, 1} }

pub fn green() Hsla { return Hsla{0.3333333333, 1, 0.25, 1} }

pub fn yellow() Hsla { return Hsla{0.1666666667, 1, 0.5, 1} }

pub fn (color Hsla) to_rgb() Rgba { return rgba_from_hsla(color) }

pub fn Hsla.red() Hsla { return red() }

pub fn Hsla.green() Hsla { return green() }

pub fn Hsla.blue() Hsla { return blue() }

pub fn Hsla.black() Hsla { return black() }

pub fn Hsla.white() Hsla { return white() }

pub fn Hsla.transparent_black() Hsla { return transparent_black() }

pub fn (color Hsla) is_transparent() bool { return color.a == 0 }

pub fn (color Hsla) is_opaque() bool { return color.a == 1 }

pub fn (color Hsla) blend(other Hsla) Hsla {
	if other.a >= 1 { return other }
	if other.a <= 0 { return color }
	return hsla_from_rgba(color.to_rgb().blend(other.to_rgb()))
}

pub fn (color Hsla) grayscale() Hsla { return Hsla{color.h, 0, color.l, color.a} }

pub fn (mut color Hsla) fade_out(factor f32) { color.a *= 1 - clamp01(factor) }

pub fn (color Hsla) opacity(factor f32) Hsla {
	return Hsla{color.h, color.s, color.l, color.a * clamp01(factor)}
}

pub fn (color Hsla) alpha(alpha f32) Hsla { return Hsla{color.h, color.s, color.l, clamp01(alpha)} }

pub fn hsla_from_rgba(color Rgba) Hsla {
	maximum := math.max(color.r, math.max(color.g, color.b))
	minimum := math.min(color.r, math.min(color.g, color.b))
	delta := maximum - minimum
	l := (maximum + minimum) / 2
	s := if l == 0 || l == 1 {
		f32(0)
	} else if l < 0.5 {
		delta / (2 * l)
	} else {
		delta / (2 - 2 * l)
	}
	mut h := f32(0)
	if delta != 0 {
		if maximum == color.r {
			x := f32(math.fmod(f64((color.g - color.b) / delta), 6))
			h = (if x < 0 { x + 6 } else { x }) / 6
		} else if maximum == color.g {
			h = ((color.b - color.r) / delta + 2) / 6
		} else {
			h = ((color.r - color.g) / delta + 4) / 6
		}
	}
	return Hsla{h, s, l, color.a}
}

pub fn hsla_schema_name() string { return rgba_schema_name() }

pub fn hsla_json_schema() string { return rgba_json_schema() }

pub fn (color Hsla) serialize() SerializedColor { return color.to_rgb().serialize() }

pub fn (color Hsla) serialize_to(mut writer ColorSerializer) ! {
	color.to_rgb().serialize_to(mut writer)!
}

pub fn deserialize_hsla(mut reader ColorDeserializer) !Hsla {
	color := deserialize_rgba(mut reader)!
	return hsla_from_rgba(color)
}

pub enum BackgroundTag {
	solid           = 0
	linear_gradient = 1
	pattern_slash   = 2
	checkerboard    = 3
}

pub enum ColorSpace {
	srgb  = 0
	oklab = 1
}

pub fn (space ColorSpace) str() string {
	return match space {
		.srgb { 'sRGB' }
		.oklab { 'Oklab' }
	}
}

pub struct LinearColorStop {
pub mut:
	color      Hsla
	percentage f32
}

pub struct Background {
pub mut:
	tag                              BackgroundTag
	space                            ColorSpace
	solid                            Hsla
	gradient_angle_or_pattern_height f32
	colors                           [2]LinearColorStop
mut:
	pad u32
}

pub fn (stop LinearColorStop) str() string {
	return 'LinearColorStop { color: ${stop.color.debug()}, percentage: ${stop.percentage} }'
}

pub fn (background Background) str() string {
	return match background.tag {
		.solid { 'Solid(${background.solid.debug()})' }
		.linear_gradient {
			'LinearGradient(${background.gradient_angle_or_pattern_height}, ${background.colors[0]}, ${background.colors[1]})'
		}
		.pattern_slash {
			'PatternSlash(${background.solid.debug()}, ${background.gradient_angle_or_pattern_height})'
		}
		.checkerboard {
			'Checkerboard(${background.solid.debug()}, ${background.gradient_angle_or_pattern_height})'
		}
	}
}

pub fn default_background() Background { return Background{} }

pub fn pattern_slash(color Hsla, width f32, interval f32) Background {
	width_scaled, interval_scaled := rust_u32(width * 255), rust_u32(interval * 255)
	return Background{
		tag:                              .pattern_slash
		solid:                            color
		gradient_angle_or_pattern_height: f32(width_scaled * u32(0xffff) + interval_scaled)
	}
}

pub fn checkerboard(color Hsla, size f32) Background {
	return Background{ tag: .checkerboard, solid: color, gradient_angle_or_pattern_height: size }
}

pub fn solid_background(color Hsla) Background { return Background{ solid: color } }

pub fn linear_gradient(angle f32, from LinearColorStop, to LinearColorStop) Background {
	return Background{
		tag:                              .linear_gradient
		gradient_angle_or_pattern_height: angle
		colors:                           [
			from,
			to,
		]!
	}
}

pub fn linear_color_stop(color Hsla, percentage f32) LinearColorStop {
	return LinearColorStop{color, percentage}
}

pub fn (stop LinearColorStop) opacity(factor f32) LinearColorStop {
	return LinearColorStop{stop.color.opacity(factor), stop.percentage}
}

pub fn (background Background) as_solid() ?Hsla {
	if background.tag == .solid { return background.solid }
	return none
}

pub fn (background Background) with_color_space(space ColorSpace) Background {
	mut result := background
	result.space = space
	return result
}

pub fn (background Background) opacity(factor f32) Background {
	mut result := background
	result.solid = background.solid.opacity(factor)
	result.colors = [background.colors[0].opacity(factor), background.colors[1].opacity(factor)]!
	return result
}

pub fn (background Background) is_transparent() bool {
	if background.tag == .linear_gradient {
		return background.colors[0].color.is_transparent() && background.colors[1].color.is_transparent()
	}
	return background.solid.is_transparent()
}

pub fn background_from_hsla(value Hsla) Background { return Background{ solid: value } }

pub fn background_from_rgba(value Rgba) Background {
	return Background{ solid: hsla_from_rgba(value) }
}
