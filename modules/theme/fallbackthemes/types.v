// SPDX-License-Identifier: GPL-3.0-or-later
module fallbackthemes

import modules.theme.defaultcolors
import sync.arc

pub enum Appearance { dark light }
pub enum WindowBackgroundAppearance { opaque transparent blurred }
pub enum FontStyle { normal italic oblique }
pub struct HighlightStyle {
pub:
	color ?defaultcolors.Hsla
	font_style ?FontStyle
	font_weight ?int
}
pub struct SyntaxEntry {
pub:
	name string
	style HighlightStyle
}
pub struct SyntaxTheme {
pub:
	highlights []SyntaxEntry
}
pub struct PlayerColor {
pub:
	cursor defaultcolors.Hsla
	background defaultcolors.Hsla
	selection defaultcolors.Hsla
}
pub struct PlayerColors {
pub:
	colors []PlayerColor
}
pub fn (player &PlayerColors) local() PlayerColor {
	assert player.colors.len > 0
	return player.colors[0]
}
pub struct ThemeColorsRefinement {
pub mut:
	element_selection_background ?defaultcolors.Hsla
}
pub struct ThemeStyles {
pub:
	window_background_appearance WindowBackgroundAppearance
	system defaultcolors.SystemColors
	accents arc.Arc[[]defaultcolors.Hsla]
	colors defaultcolors.ThemeColors
	status StatusColors
	player PlayerColors
	syntax arc.Arc[SyntaxTheme]
}
pub struct Theme {
pub:
	id string
	name string
	appearance Appearance
	styles ThemeStyles
}
pub struct ThemeFamily {
pub:
	id string
	name string
	author string
	themes []Theme
	scales defaultcolors.ColorScales
}

// Narrow implementations of the sibling GPUI/theme color constructors.
fn hsla(h f32, s f32, l f32, a f32) defaultcolors.Hsla {
	return defaultcolors.Hsla{h: h, s: s, l: l, a: a}
}
fn pure_red() defaultcolors.Hsla { return hsla(0, 1, 0.5, 1) }
fn pure_green() defaultcolors.Hsla { return hsla(1.0 / 3.0, 1, 0.5, 1) }

// Keep each palette owner alive while its scalar color is copied.
enum PaletteName { black white red green yellow blue violet cyan neutral orange gray pink lime purple amber jade }

fn palette_step(name PaletteName, light bool, step int) defaultcolors.Hsla {
	scale := match name {
		.black { defaultcolors.black() }
		.white { defaultcolors.white() }
		.red { defaultcolors.red() }
		.green { defaultcolors.green() }
		.yellow { defaultcolors.yellow() }
		.blue { defaultcolors.blue() }
		.violet { defaultcolors.violet() }
		.cyan { defaultcolors.cyan() }
		.neutral { defaultcolors.sand() }
		.orange { defaultcolors.orange() }
		.gray { defaultcolors.gray() }
		.pink { defaultcolors.pink() }
		.lime { defaultcolors.lime() }
		.purple { defaultcolors.purple() }
		.amber { defaultcolors.amber() }
		.jade { defaultcolors.jade() }
	}
	return if light { scale.light().step(step) } else { scale.dark().step(step) }
}

pub fn dark_player_colors() PlayerColors {
	mut colors := []PlayerColor{}
	for name in [PaletteName.blue, .orange, .pink, .lime, .purple, .amber, .jade, .red] {
		colors << PlayerColor{
			cursor: palette_step(name, false, 9)
			background: palette_step(name, false, 5)
			selection: palette_step(name, false, 3)
		}
	}
	return PlayerColors{colors: colors}
}
