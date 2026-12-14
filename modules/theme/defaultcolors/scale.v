// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/theme/src/scale.rs.
module defaultcolors

import modules.theme.themecore

/// A collection of colors that are used to style the UI.
///
/// Each step has a semantic meaning, and is used to style different parts of the UI.
pub enum ColorScaleStep {
	one = 1
	two
	three
	four
	five
	six
	seven
	eight
	nine
	ten
	eleven
	twelve
}

/// All of the steps in a [`ColorScale`].
pub const all_steps = [ColorScaleStep.one, .two, .three, .four, .five, .six, .seven, .eight,
	.nine, .ten, .eleven, .twelve]!

/// A scale of colors for a given [`ColorScaleSet`].
///
/// Each [`ColorScale`] contains exactly 12 colors. Refer to
/// [`ColorScaleStep`] for a reference of what each step is used for.
pub fn from_iter(colors []Hsla) ColorScale {
	return ColorScale{colors: colors}
}

// Keep integer indexing for existing palette consumers.
pub fn (scale &ColorScale) step(step int) Hsla {
	assert step >= 1 && step <= 12
	// Steps are one-based, so we need convert to the zero-based vec index.
	return scale.colors[step - 1]
}

/// Returns the specified step in the [`ColorScale`].
pub fn (scale &ColorScale) at(step ColorScaleStep) Hsla {
	return scale.step(int(step))
}

/// `Step 1` - Used for main application backgrounds.
///
/// This step provides a neutral base for any overlaying components, ideal for applications' main backdrop or empty spaces such as canvas areas.
///
pub fn (scale &ColorScale) step_1() Hsla {
	return scale.at(.one)
}

/// `Step 2` - Used for both main application backgrounds and subtle component backgrounds.
///
/// Like `Step 1`, this step allows variations in background styles, from striped tables, sidebar backgrounds, to card backgrounds.
pub fn (scale &ColorScale) step_2() Hsla {
	return scale.at(.two)
}

/// `Step 3` - Used for UI component backgrounds in their normal states.
///
/// This step maintains accessibility by guaranteeing a contrast ratio of 4.5:1 with steps 11 and 12 for text. It could also suit hover states for transparent components.
pub fn (scale &ColorScale) step_3() Hsla {
	return scale.at(.three)
}

/// `Step 4` - Used for UI component backgrounds in their hover states.
///
/// Also suited for pressed or selected states of components with a transparent background.
pub fn (scale &ColorScale) step_4() Hsla {
	return scale.at(.four)
}

/// `Step 5` - Used for UI component backgrounds in their pressed or selected states.
pub fn (scale &ColorScale) step_5() Hsla {
	return scale.at(.five)
}

/// `Step 6` - Used for subtle borders on non-interactive components.
///
/// Its usage spans from sidebars' borders, headers' dividers, cards' outlines, to alerts' edges and separators.
pub fn (scale &ColorScale) step_6() Hsla {
	return scale.at(.six)
}

/// `Step 7` - Used for subtle borders on interactive components.
///
/// This step subtly delineates the boundary of elements users interact with.
pub fn (scale &ColorScale) step_7() Hsla {
	return scale.at(.seven)
}

/// `Step 8` - Used for stronger borders on interactive components and focus rings.
///
/// It strengthens the visibility and accessibility of active elements and their focus states.
pub fn (scale &ColorScale) step_8() Hsla {
	return scale.at(.eight)
}

/// `Step 9` - Used for solid backgrounds.
///
/// `Step 9` is the most saturated step, having the least mix of white or black.
///
/// Due to its high chroma, `Step 9` is versatile and particularly useful for semantic colors such as
/// error, warning, and success indicators.
pub fn (scale &ColorScale) step_9() Hsla {
	return scale.at(.nine)
}

/// `Step 10` - Used for hovered or active solid backgrounds, particularly when `Step 9` is their normal state.
///
/// May also be used for extremely low contrast text. This should be used sparingly, as it may be difficult to read.
pub fn (scale &ColorScale) step_10() Hsla {
	return scale.at(.ten)
}

/// `Step 11` - Used for text and icons requiring low contrast or less emphasis.
pub fn (scale &ColorScale) step_11() Hsla {
	return scale.at(.eleven)
}

/// `Step 12` - Used for text and icons requiring high contrast or prominence.
pub fn (scale &ColorScale) step_12() Hsla {
	return scale.at(.twelve)
}

pub fn (scales ColorScales) into_iter() []ColorScaleSet {
	return [
		scales.gray,
		scales.mauve,
		scales.slate,
		scales.sage,
		scales.olive,
		scales.sand,
		scales.gold,
		scales.bronze,
		scales.brown,
		scales.yellow,
		scales.amber,
		scales.orange,
		scales.tomato,
		scales.red,
		scales.ruby,
		scales.crimson,
		scales.pink,
		scales.plum,
		scales.purple,
		scales.violet,
		scales.iris,
		scales.indigo,
		scales.blue,
		scales.cyan,
		scales.teal,
		scales.jade,
		scales.green,
		scales.grass,
		scales.lime,
		scales.mint,
		scales.sky,
		scales.black,
		scales.white,
	]
}

/// Provides groups of [`ColorScale`]s for light and dark themes, as well as transparent versions of each scale.
pub fn new_color_scale_set(name string, light ColorScale, light_alpha ColorScale, dark ColorScale,
	dark_alpha ColorScale) ColorScaleSet {
	return ColorScaleSet{
		name_value: name
		light_value: light
		light_alpha_value: light_alpha
		dark_value: dark
		dark_alpha_value: dark_alpha
	}
}

pub fn (set &'a ColorScaleSet) name['a]() &'a string {
	return &set.name_value
}

pub fn (set &ColorScaleSet) step(cx &themecore.App, step ColorScaleStep) Hsla {
	return match cx.theme().get().appearance {
		.light { set.light().at(step) }
		.dark { set.dark().at(step) }
	}
}

pub fn (set &'a ColorScaleSet) light['a]() &'a ColorScale {
	return &set.light_value
}

pub fn (set &'a ColorScaleSet) light_alpha['a]() &'a ColorScale {
	return &set.light_alpha_value
}

pub fn (set &'a ColorScaleSet) dark['a]() &'a ColorScale {
	return &set.dark_value
}

pub fn (set &'a ColorScaleSet) dark_alpha['a]() &'a ColorScale {
	return &set.dark_alpha_value
}

// The explicit Drop marker ties returned borrows to this container's lifetime.
// A custom destructor is responsible for its own fields in V. Each vector is
// uniquely owned here; the scalar elements need no further destruction. The
// string destructor leaves static palette-name literals untouched.
fn (mut set ColorScaleSet) drop() {
	unsafe {
		set.name_value.free()
		set.light_value.colors.free()
		set.light_alpha_value.colors.free()
		set.dark_value.colors.free()
		set.dark_alpha_value.colors.free()
	}
}
