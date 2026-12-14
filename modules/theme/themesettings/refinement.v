// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import modules.theme.defaultcolors
import rand
import sync.arc
import modules.settings.themecontent
import modules.theme.themeschema

/// Refines a [`ThemeFamilyContent`] and its [`ThemeContent`]s into a [`ThemeFamily`].
pub fn refine_theme_family(content ThemeFamilyContent, provider &PaletteProvider) !ThemeFamily {
	id := rand.uuid_v4()
	mut themes := []arc.Arc[Theme]{cap: content.themes.len}
	for theme in content.themes { themes << arc.new(refine_theme(&theme, provider)!) }
	return ThemeFamily{ id: id, name: content.name.clone(), author: content.author.clone(), themes: themes, scales: defaultcolors.default_color_scales() }
}

/// Refines a [`ThemeContent`] into a [`Theme`].
pub fn refine_theme(theme &ThemeContent, provider &PaletteProvider) !Theme {
	appearance := theme.appearance
	defaults := provider.palette(appearance)!
	mut refined_status := defaults.status
	mut status_refinement := themeschema.status_colors_refinement(&theme.style.status)
	apply_status_color_defaults(mut status_refinement)
	refined_status.refine(&status_refinement)

	mut players := defaults.players.clone()
	merge_player_colors(mut players, &theme.style.players)

	mut colors := defaults.colors
	mut colors_refinement := themeschema.theme_colors_refinement(&theme.style.colors, &status_refinement, appearance == .light)
	apply_theme_color_defaults(mut colors_refinement, &players)
	colors.refine(&colors_refinement)

	mut accents := AccentColors{ colors: arc.new(defaults.accents.clone()) }
	merge_accent_colors(mut accents, &theme.style.accents)
	syntax := syntax_theme(&theme.style)
	window_background := theme.style.window_background_appearance or { themecontent.WindowBackgroundContent.opaque }
	return Theme{
		id:         rand.uuid_v4()
		name:       theme.name.clone()
		appearance: appearance
		styles:     ThemeStyles{
			system:                       defaultcolors.default_system_colors()
			window_background_appearance: window_background
			accents:                      accents
			colors:                       colors
			status:                       refined_status
			player:                       players
			syntax:                       arc.new(syntax)
		}
	}
}

fn parsed_color(text &string) ?themeschema.Hsla {
	return themeschema.try_parse_color(text) or { none }
}

/// Merges player color overrides into the given [`PlayerColors`].
pub fn merge_player_colors(mut player_colors PlayerColors, user_player_colors &[]PlayerColorContent) {
	if user_player_colors.len == 0 { return }
	for index in 0 .. user_player_colors.len {
		player := &(*user_player_colors)[index]
		cursor := if color := player.cursor { parsed_color(&color) } else { none }
		background := if color := player.background { parsed_color(&color) } else { none }
		selection := if color := player.selection { parsed_color(&color) } else { none }
		if index < player_colors.colors.len {
			existing := player_colors.colors[index]
			player_colors.colors[index] = PlayerColor{
				cursor:     cursor or { existing.cursor }
				background: background or { existing.background }
				selection:  selection or { existing.selection }
			}
		} else {
			player_colors.colors << PlayerColor{
				cursor:     cursor or { themeschema.Hsla{} }
				background: background or { themeschema.Hsla{} }
				selection:  selection or { themeschema.Hsla{} }
			}
		}
	}
}

/// Merges accent color overrides into the given [`AccentColors`].
pub fn merge_accent_colors(mut accent_colors AccentColors, user_accent_colors &[]AccentContent) {
	if user_accent_colors.len == 0 { return }
	mut colors := []themeschema.Hsla{}
	for index in 0 .. user_accent_colors.len {
		accent := &(*user_accent_colors)[index]
		if color := accent.value {
			if parsed := parsed_color(&color) { colors << parsed }
		}
	}
	if colors.len > 0 {
		accent_colors.colors.drop()
		accent_colors.colors = arc.new(colors)
	}
}

fn syntax_theme(style &ThemeStyleContent) SyntaxTheme {
	mut highlights := []SyntaxEntry{cap: style.syntax.len}
	for name, highlight in style.syntax {
		highlights << SyntaxEntry{
			token: name.clone()
			style: themeschema.HighlightStyle{
				color:            if color := highlight.color { parsed_color(&color) } else { none }
				background_color: if color := highlight.background_color {
					parsed_color(&color)
				} else {
					none
				}
				font_style:       highlight.font_style
				font_weight:      highlight.font_weight
			}
		}
	}
	return SyntaxTheme{ highlights: highlights }
}

// These two sibling helper adapters match the already translated fallbackthemes
// module. Keeping the scalar HSLA adapter local avoids converting entire palettes.
fn apply_status_color_defaults(mut colors themeschema.StatusColorsRefinement) {
	if colors.deleted_background == none {
		if foreground := colors.deleted {
			colors.deleted_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
	if colors.created_background == none {
		if foreground := colors.created {
			colors.created_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
	if colors.modified_background == none {
		if foreground := colors.modified {
			colors.modified_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
	if colors.conflict_background == none {
		if foreground := colors.conflict {
			colors.conflict_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
	if colors.error_background == none {
		if foreground := colors.error {
			colors.error_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
	if colors.hidden_background == none {
		if foreground := colors.hidden {
			colors.hidden_background = themeschema.Hsla{ ...foreground, a: foreground.a * 0.25 }
		}
	}
}

fn apply_theme_color_defaults(mut colors themeschema.ThemeColorsRefinement, players &PlayerColors) {
	if colors.element_selection_background == none {
		assert players.colors.len > 0
		selection := players.colors[0].selection
		colors.element_selection_background = if selection.a == 1 {
			themeschema.Hsla{ ...selection, a: 0.25 }
		} else {
			selection
		}
	}
}

// Adapter for the missing settings.rs methods. Overrides intentionally clone
// only a Theme being modified; unchanged themes retain their registry Arc.
pub fn (settings &ThemeSettings) apply_theme_overrides(theme arc.Arc[Theme]) arc.Arc[Theme] {
	assert settings.experimental_theme_overrides.len <= 1
	mut owned := theme
	for overrides in settings.experimental_theme_overrides {
		mut modified := owned.get().clone()
		modify_theme(mut modified, &overrides)
		owned.drop()
		owned = arc.new(modified)
	}
	name := owned.get().name.clone()
	if overrides := settings.theme_overrides[name] {
		mut modified := owned.get().clone()
		modify_theme(mut modified, &overrides)
		owned.drop()
		owned = arc.new(modified)
	}
	return owned
}

fn modify_theme(mut theme Theme, overrides &ThemeStyleContent) {
	if appearance := overrides.window_background_appearance {
		theme.styles.window_background_appearance = appearance
	}
	status := themeschema.status_colors_refinement(&overrides.status)
	colors := themeschema.theme_colors_refinement(&overrides.colors, &status, theme.appearance == .light)
	theme.styles.colors.refine(&colors)
	theme.styles.status.refine(&status)
	merge_player_colors(mut theme.styles.player, &overrides.players)
	merge_accent_colors(mut theme.styles.accents, &overrides.accents)
	additional := syntax_theme(overrides)
	if additional.highlights.len == 0 { return }
	mut highlights := theme.styles.syntax.get().highlights.clone()
	for incoming in additional.highlights {
		mut found := false
		for index in 0 .. highlights.len {
			if highlights[index].token == incoming.token {
				previous := highlights[index].style
				highlights[index] = SyntaxEntry{
					token: incoming.token.clone()
					style: themeschema.HighlightStyle{
						color:            first_color(incoming.style.color, previous.color)
						background_color: first_color(incoming.style.background_color, previous.background_color)
						font_style:       first_font_style(incoming.style.font_style, previous.font_style)
						font_weight:      first_font_weight(incoming.style.font_weight, previous.font_weight)
					}
				}
				found = true
				break
			}
		}
		if !found { highlights << incoming.clone() }
	}
	theme.styles.syntax.drop()
	theme.styles.syntax = arc.new(SyntaxTheme{ highlights: highlights })
}

fn first_color(preferred ?themeschema.Hsla, fallback ?themeschema.Hsla) ?themeschema.Hsla {
	if value := preferred { return value }
	return fallback
}

fn first_font_style(preferred ?themeschema.FontStyle, fallback ?themeschema.FontStyle) ?themeschema.FontStyle {
	if value := preferred { return value }
	return fallback
}

fn first_font_weight(preferred ?f32, fallback ?f32) ?f32 {
	if value := preferred { return value }
	return fallback
}
