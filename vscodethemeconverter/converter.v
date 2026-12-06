module vscodethemeconverter

import log

pub fn try_parse_font_weight(font_style &string) ?int {
	if font_style.contains('bold') { return 700 }
	return none
}

pub fn try_parse_font_style(font_style &string) ?FontStyleContent {
	if font_style.contains('italic') { return .italic }
	if font_style.contains('oblique') { return .oblique }
	return none
}

pub struct VsCodeThemeConverter {
	theme            VsCodeTheme
	theme_metadata   ThemeMetadata
	syntax_overrides map[string][]string
}

pub fn new(theme VsCodeTheme, theme_metadata ThemeMetadata, syntax_overrides map[string][]string) VsCodeThemeConverter {
	return VsCodeThemeConverter{ theme: theme, theme_metadata: theme_metadata, syntax_overrides: syntax_overrides }
}

// Rust self is consumed; all read-only helpers below explicitly borrow it.
pub fn (converter VsCodeThemeConverter) convert() !ThemeContent {
	status := converter.convert_status_colors()!
	colors := converter.convert_theme_colors()!
	syntax := converter.convert_syntax_theme()!
	return ThemeContent{
		name:       converter.theme_metadata.name
		appearance: converter.theme_metadata.appearance
		style:      ThemeStyleContent{
			window_background_appearance: 'opaque'
			accents:                      []string{} // TODO can we read this from the theme?
			colors:                       colors
			status:                       status
			players:                      []string{}
			syntax:                       syntax
		}
	}
}

fn input_color(theme &VsCodeTheme, key string) ?string {
	if value := theme.colors[key] { return value.clone() }
	return none
}

fn first_color(theme &VsCodeTheme, keys []string) ?string {
	for key in keys {
		if value := input_color(theme, key) { return value }
	}
	return none
}

fn default_foreground(theme &VsCodeTheme) ?string {
	for index in 0 .. theme.token_colors.len {
		if theme.token_colors[index].scope == none {
			if value := theme.token_colors[index].settings.foreground { return value.clone() }
			// Rust find stops at the first unscoped entry even when it has no foreground.
			return none
		}
	}
	return none
}

fn base_or_default_foreground(theme &VsCodeTheme, key string) ?string {
	if value := input_color(theme, key) { return value }
	return default_foreground(theme)
}

pub fn (converter &VsCodeThemeConverter) convert_syntax_theme() ![]SyntaxStyle {
	mut result := []SyntaxStyle{}
	for syntax in syntax_catalog() {
		mut best := -1
		if scopes := converter.syntax_overrides[syntax.name] {
			for index in 0 .. converter.theme.token_colors.len {
				if token_scope := converter.theme.token_colors[index].scope {
					if token_scope.many && token_scope.values == scopes {
						best = index
						break
					}
				}
			}
		}
		if best < 0 { best = find_best_token_color_match(&syntax, &converter.theme.token_colors) }
		if best < 0 {
			for fallback in syntax.fallbacks {
				if alternative := syntax_by_name(&fallback) {
					best = find_best_token_color_match(&alternative, &converter.theme.token_colors)
					if best >= 0 { break }
				}
			}
		}
		if best < 0 {
			log.warn("No matching token color found for '${syntax.name}'")
			continue
		}
		token := &converter.theme.token_colors[best]
		identifier := token_identifier(token)
		log.info("Matched '${syntax.name}' to '${identifier}'")
		font_text := token.settings.font_style or { '' }
		style := HighlightStyleContent{
			color:            foreground_copy(&token.settings)
			background_color: background_copy(&token.settings)
			font_style:       try_parse_font_style(&font_text)
			font_weight:      try_parse_font_weight(&font_text)
		}
		if style.is_empty() { continue }
		result << SyntaxStyle{ name: syntax.name.clone(), style: style }
	}
	return result
}

fn foreground_copy(settings &TokenSettings) ?string {
	if present := settings.foreground { return present.clone() }
	return none
}

fn background_copy(settings &TokenSettings) ?string {
	if present := settings.background { return present.clone() }
	return none
}

fn token_identifier(token &TokenColor) string {
	if name := token.name { return name.clone() }
	if scope := token.scope {
		if scope.many { return 'Many(${scope.values})' }
		if scope.values.len > 0 { return 'One("${scope.values[0]}")' }
	}
	return 'no identifier'
}
