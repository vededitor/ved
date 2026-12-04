// SPDX-License-Identifier: GPL-3.0-or-later
module themeschema

pub enum Appearance { light dark }
pub enum FontStyle { normal italic oblique }

pub struct HighlightStyleContent implements Owned, IClone {
pub:
	color ?string
	background_color ?string
	font_style ?FontStyle
	font_weight ?f32
}

pub struct HighlightStyle {
pub:
	color ?Hsla
	background_color ?Hsla
	font_style ?FontStyle
	font_weight ?f32
}

pub struct ThemeStyleContent implements Owned, IClone, Drop {
pub mut:
	syntax map[string]HighlightStyleContent
	colors ThemeColorsContent
	status_colors StatusColorsContent
}

pub fn (mut style ThemeStyleContent) drop() {
	style.syntax = map[string]HighlightStyleContent{}
	style.colors = ThemeColorsContent{}
	style.status_colors = StatusColorsContent{}
}

pub struct ThemeContent implements Owned, IClone {
pub:
	name string
	appearance Appearance
	style ThemeStyleContent
}

pub struct ThemeFamilyContent implements Owned, IClone {
pub:
	name string
	author string
	themes []ThemeContent
}

pub struct SyntaxOverride implements Owned, IClone {
pub:
	name string
	style HighlightStyle
}

pub struct SyntaxOverrides implements Owned, IClone {
pub:
	entries []SyntaxOverride
}

// Returns syntax overrides with independent copies of retained map keys.
pub fn syntax_overrides(this &ThemeStyleContent) SyntaxOverrides {
	mut entries := []SyntaxOverride{cap: this.syntax.len}
	for key, style in this.syntax {
		entries << SyntaxOverride{ name: key.clone(), style: HighlightStyle{
			color: if text := style.color { parsed_color(&text) } else { none }
			background_color: if text := style.background_color { parsed_color(&text) } else { none }
			font_style: style.font_style
			font_weight: style.font_weight
		} }
	}
	return SyntaxOverrides{ entries: entries }
}
