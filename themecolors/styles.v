// SPDX-License-Identifier: GPL-3.0-or-later
module themecolors

import sync.arc

pub struct ThemeStyles implements Owned {
pub mut:
	/// The background appearance of the window.
	window_background_appearance WindowBackgroundAppearance
	system                       SystemColors
	/// An array of colors used for theme elements that iterate through a series of colors.
	///
	/// Example: Player colors, rainbow brackets and indent guides, etc.
	accents AccentColors

	colors ThemeColors

	status StatusColors

	player PlayerColors

	syntax arc.Arc[SyntaxTheme]
}

// The nested fields marked #[refineable] in Rust merge their refinements;
// the remaining fields replace the old value only when explicitly supplied.
pub struct ThemeStylesRefinement {
pub mut:
	window_background_appearance ?WindowBackgroundAppearance
	system                       ?SystemColors
	accents                      ?AccentColors
	colors                       ThemeColorsRefinement
	status                       StatusColorsRefinement
	player                       ?PlayerColors
	syntax                       ?arc.Arc[SyntaxTheme]
}

pub fn (mut styles ThemeStyles) refine(value &ThemeStylesRefinement) {
	if appearance := value.window_background_appearance {
		styles.window_background_appearance = appearance
	}
	if system := value.system { styles.system = system }
	if accents := value.accents { styles.accents = AccentColors{ colors: accents.colors.clone() } }
	styles.colors.refine(&value.colors)
	styles.status.refine(&value.status)
	if player := value.player { styles.player = player.clone() }
	if syntax := value.syntax { styles.syntax = syntax.clone() }
}
