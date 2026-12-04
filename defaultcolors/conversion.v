// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed contributors. V translation of crates/theme/src/default_colors.rs.
module defaultcolors

// The constant owns one process-lifetime Sand scale. Rust's LazyLock can be
// initialized eagerly here because its initializer only converts static color
// literals: no external state or fallible input is observed. Every call borrows
// the same owner, matching the lifetime and identity of Rust's &'static result.
const neutral_cache = sand()

pub fn neutral() &ColorScaleSet {
	return &neutral_cache
}

// TryFrom<StaticColorScaleSet>: each owned scale moves into the result.
pub fn color_scale_set_from_static(value StaticColorScaleSet) !ColorScaleSet {
	light_scale := to_color_scale(value.light)!
	light_alpha_scale := to_color_scale(value.light_alpha)!
	dark_scale := to_color_scale(value.dark)!
	dark_alpha_scale := to_color_scale(value.dark_alpha)!
	return ColorScaleSet{
		name_value:        value.scale
		light_value:       light_scale
		light_alpha_value: light_alpha_scale
		dark_value:        dark_scale
		dark_alpha_value:  dark_alpha_scale
	}
}

// Rust's nested to_color_scale function is promoted to module scope in V.
pub fn to_color_scale(scale [12]string) !ColorScale {
	mut colors := []Hsla{cap: 12}
	for color in scale {
		rgba := parse_rgba(&color)!
		colors << rgba.to_hsla()
	}
	return ColorScale{ colors: colors }
}

// Color scales used to build the default themes.
pub fn default_color_scales() ColorScales {
	return ColorScales{
		gray:    gray()
		mauve:   mauve()
		slate:   slate()
		sage:    sage()
		olive:   olive()
		sand:    sand()
		gold:    gold()
		bronze:  bronze()
		brown:   brown()
		yellow:  yellow()
		amber:   amber()
		orange:  orange()
		tomato:  tomato()
		red:     red()
		ruby:    ruby()
		crimson: crimson()
		pink:    pink()
		plum:    plum()
		purple:  purple()
		violet:  violet()
		iris:    iris()
		indigo:  indigo()
		blue:    blue()
		cyan:    cyan()
		teal:    teal()
		jade:    jade()
		green:   green()
		grass:   grass()
		lime:    lime()
		mint:    mint()
		sky:     sky()
		black:   black()
		white:   white()
	}
}
