// SPDX-License-Identifier: GPL-3.0-or-later
module themecolors

import math
import sync.arc

// GPUI and sibling theme types are concrete compatibility boundaries. They
// preserve value/Arc ownership without importing the whole application graph.
pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Rgba {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub fn rgba(value u32) Hsla {
	return Rgba{
		r: f32((value >> 24) & 255) / 255
		g: f32((value >> 16) & 255) / 255
		b: f32((value >> 8) & 255) / 255
		a: f32(value & 255) / 255
	}.to_hsla()
}

pub fn (color Rgba) to_hsla() Hsla {
	high := math.max(color.r, math.max(color.g, color.b))
	low := math.min(color.r, math.min(color.g, color.b))
	delta := high - low
	lightness := (high + low) / f32(2)
	saturation := if lightness == 0 || lightness == 1 {
		f32(0)
	} else if lightness < f32(0.5) {
		delta / (f32(2) * lightness)
	} else {
		delta / (f32(2) - f32(2) * lightness)
	}
	mut hue := f32(0)
	if delta != 0 {
		if high == color.r {
			hue = f32(math.fmod(f64((color.g - color.b) / delta), 6))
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

pub fn (color Hsla) to_rgba() Rgba {
	chroma := (f32(1) - math.abs(f32(2) * color.l - 1)) * color.s
	x := chroma * (f32(1) - math.abs(f32(math.fmod(f64(color.h * 6), 2)) - 1))
	m := color.l - chroma / 2
	cm := chroma + m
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

// This is GPUI's RGB interpolation, which retains the destination alpha.
pub fn (color Hsla) blend(other Hsla) Hsla {
	if other.a >= 1 { return other }
	if other.a <= 0 { return color }
	a := color.to_rgba()
	b := other.to_rgba()
	return Rgba{
		r: a.r * (1 - b.a) + b.r * b.a
		g: a.g * (1 - b.a) + b.g * b.a
		b: a.b * (1 - b.a) + b.b * b.a
		a: a.a
	}.to_hsla()
}

pub fn (color Hsla) rgba_u32() u32 {
	rgb := color.to_rgba()
	// Rust's float-to-u8 casts truncate after clamping to the channel range.
	return (u32(math.clamp(rgb.r, f32(0), f32(1)) * 255) << 24) |
		(u32(math.clamp(rgb.g, f32(0), f32(1)) * 255) << 16) |
		(u32(math.clamp(rgb.b, f32(0), f32(1)) * 255) << 8) |
		u32(math.clamp(rgb.a, f32(0), f32(1)) * 255)
}

fn hex_digit(ch u8) !u8 {
	return match ch {
		`0`...`9` { ch - `0` }
		`a`...`f` { ch - `a` + 10 }
		`A`...`F` { ch - `A` + 10 }
		else { return error('invalid hexadecimal color digit') }
	}
}

pub fn parse_color(value &string) !Hsla {
	text := value.trim_space()
	if !text.starts_with('#') || text.len !in [4, 5, 7, 9] {
		return error('invalid RGBA hex color')
	}
	width := if text.len <= 5 { 1 } else { 2 }
	count := if text.len in [5, 9] { 4 } else { 3 }
	mut result := u32(0)
	for i in 0 .. 4 {
		mut component := u8(255)
		if i < count {
			offset := 1 + i * width
			high := hex_digit(text[offset])!
			low := if width == 1 { high } else { hex_digit(text[offset + 1])! }
			component = high * 16 + low
		}
		result = (result << 8) | u32(component)
	}
	return rgba(result)
}

pub enum WindowBackgroundAppearance {
	opaque
	transparent
	blurred
}

pub struct SystemColors {
pub:
	transparent                 Hsla
	mac_os_traffic_light_red    Hsla
	mac_os_traffic_light_yellow Hsla
	mac_os_traffic_light_green  Hsla
}

pub struct AccentColors {
pub:
	colors arc.Arc[[]Hsla]
}

pub struct PlayerColor {
pub:
	cursor     Hsla
	background Hsla
	selection  Hsla
}

pub struct PlayerColors implements IClone {
pub:
	colors []PlayerColor
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub struct HighlightStyle {
pub:
	color       ?Hsla
	font_style  ?FontStyle
	font_weight ?int
}

pub struct SyntaxEntry implements IClone {
pub:
	name  string
	style HighlightStyle
}

pub struct SyntaxTheme implements IClone {
pub:
	highlights []SyntaxEntry
}

pub struct App {
	styles arc.Arc[ThemeStyles]
}

pub fn new_app(styles ThemeStyles) App { return App{ styles: arc.new(styles) } }

pub fn (app &App) clone() App { return App{ styles: app.styles.clone() } }

pub fn (app &'a App) colors['a]() &'a ThemeColors { return &app.styles.get().colors }

pub fn (app &App) strong_count() int { return app.styles.strong_count() }

pub fn new_theme_styles(colors ThemeColors) ThemeStyles {
	return ThemeStyles{
		colors:  colors
		accents: AccentColors{ colors: arc.new([]Hsla{}) }
		syntax:  arc.new(SyntaxTheme{})
	}
}

pub fn (styles &ThemeStyles) clone() ThemeStyles {
	return ThemeStyles{
		window_background_appearance: styles.window_background_appearance
		system:                       styles.system
		accents:                      AccentColors{ colors: styles.accents.colors.clone() }
		colors:                       styles.colors.clone()
		status:                       styles.status
		player:                       styles.player.clone()
		syntax:                       styles.syntax.clone()
	}
}

pub fn (styles &ThemeStyles) equal(other &ThemeStyles) bool {
	return styles.window_background_appearance == other.window_background_appearance
		&& styles.system == other.system && styles.colors == other.colors
		&& styles.status == other.status && styles.player == other.player
		&& *styles.accents.colors.get() == *other.accents.colors.get()
		&& *styles.syntax.get() == *other.syntax.get()
}
