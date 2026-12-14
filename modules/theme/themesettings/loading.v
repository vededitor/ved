// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import json2
import modules.theme.themeschema

struct SerializedFamily {
	name   string @[required]
	author string @[required]
	themes string @[raw; required]
}

struct SerializedTheme {
	name       string @[required]
	appearance string @[required]
	style      string @[raw; required]
}

fn deserialize_theme_family(text &string) !ThemeFamilyContent {
	json_validate(text)!
	family_names := ['name', 'author', 'themes']
	normalized := json_struct_text(text, &family_names)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &family_names)!
	family := json2.decode[SerializedFamily](normalized, strict: true)!
	theme_names := ['name', 'appearance', 'style']
	mut themes := []ThemeContent{}
	for span in json_array_spans(&family.themes, json_root_span(&family.themes)!)! {
		theme_text := family.themes[span.start..span.end].clone()
		theme_normalized := json_struct_text(&theme_text, &theme_names)!
		theme_members := json_members(&theme_normalized, json_root_span(&theme_normalized)!)!
		reject_known_duplicates(&theme_members, &theme_names)!
		theme := json2.decode[SerializedTheme](theme_normalized, strict: true)!
		appearance := match theme.appearance {
			'light' { themeschema.Appearance.light }
			'dark' { themeschema.Appearance.dark }
			else { return error('unknown appearance: ${theme.appearance}') }
		}
		style := theme_style_content_from_json(&theme.style)!
		themes << ThemeContent{ name: theme.name.clone(), appearance: appearance, style: style }
	}
	return ThemeFamilyContent{ name: family.name.clone(), author: family.author.clone(), themes: themes }
}

/// Loads the themes bundled with the Zed binary into the registry.
pub fn load_bundled_themes(mut registry ThemeRegistry, mut diagnostics Diagnostics) {
	prefix := 'themes/'
	paths := registry.assets.list(&prefix) or { panic('failed to list theme assets: ${err.msg()}') }
	for path in paths {
		if !path.ends_with('.json') { continue }
		asset := registry.assets.load(&path) or {
			diagnostics.error(err.msg())
			continue
		}
		bytes := asset.contents or { continue }
		text := bytes.bytestr()
		content := deserialize_theme_family(&text) or {
			diagnostics.error('failed to parse theme at path "${path}": ${err.msg()}')
			continue
		}
		refined := refine_theme_family(content, &registry.palettes) or {
			diagnostics.error(err.msg())
			continue
		}
		registry.insert_family(refined)
	}
}

/// Loads a user theme from the given bytes into the registry.
pub fn load_user_theme(mut registry ThemeRegistry, bytes &[]u8, mut diagnostics Diagnostics) ! {
	content := deserialize_user_theme(bytes, mut diagnostics)!
	refined := refine_theme_family(content, &registry.palettes)!
	registry.insert_family(refined)
}

/// Deserializes a user theme from the given bytes.
pub fn deserialize_user_theme(bytes &[]u8, mut diagnostics Diagnostics) !ThemeFamilyContent {
	text := bytes.bytestr()
	clean := jsonc_clean(&text)!
	family := deserialize_theme_family(&clean)!
	for theme in family.themes {
		if theme.style.colors.deprecated_scrollbar_thumb_background != none {
			diagnostics.warn('Theme "${theme.name}" is using a deprecated style property: scrollbar_thumb.background. Use `scrollbar.thumb.background` instead.')
		}
	}
	return family
}
