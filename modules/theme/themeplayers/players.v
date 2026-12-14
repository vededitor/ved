// Zed crates/theme/src/styles/players.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module themeplayers

import modules.gpui.gpuicolor

pub struct PlayerColor {
pub:
	cursor gpuicolor.Hsla
	background gpuicolor.Hsla
	selection gpuicolor.Hsla
}

// A collection of colors that are used to color players in the editor.
//
// The first color is always the local player's color, usually a blue.
// The rest of the default colors crisscross back and forth on the
// color wheel so that the colors are as distinct as possible.
pub struct PlayerColors implements IClone {
pub:
	colors []PlayerColor
}

pub enum Hue {
	blue
	orange
	pink
	lime
	purple
	amber
	jade
	red
}

// Sibling theme palette adapter: return the named scale step (1–12)
// from the light/dark palette used by the V UI theme.
pub interface Palette {
	step(hue Hue, dark bool, step int) gpuicolor.Hsla
}

// Don't use this!
// We have to have a default to be Refinable.
// TODO "Find a way to not need this for Refinable"
pub fn default_colors(palette &Palette) PlayerColors {
	return dark(palette)
}

fn palette_colors(palette &Palette, dark_mode bool) PlayerColors {
	mut colors := []PlayerColor{cap: 8}
	for hue in [Hue.blue, .orange, .pink, .lime, .purple, .amber, .jade, .red] {
		colors << PlayerColor{
			cursor: palette.step(hue, dark_mode, 9)
			background: palette.step(hue, dark_mode, if dark_mode { 5 } else { 4 })
			selection: palette.step(hue, dark_mode, 3)
		}
	}
	return PlayerColors{colors: colors}
}

pub fn dark(palette &Palette) PlayerColors { return palette_colors(palette, true) }
pub fn light(palette &Palette) PlayerColors { return palette_colors(palette, false) }

pub fn (players &PlayerColors) local() PlayerColor { return players.colors[0] }
pub fn (players &PlayerColors) agent() PlayerColor { return players.colors[players.colors.len - 1] }
pub fn (players &PlayerColors) absent() PlayerColor { return players.colors[players.colors.len - 1] }

pub fn (players &PlayerColors) read_only() PlayerColor {
	local := players.local()
	return PlayerColor{
		cursor: local.cursor.grayscale()
		background: local.background.grayscale()
		selection: local.selection.grayscale()
	}
}

pub fn (players &PlayerColors) color_for_participant(participant_index u32) PlayerColor {
	length := players.colors.len - 1
	return players.colors[int(participant_index % u32(length)) + 1]
}
