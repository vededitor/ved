module themecontent

import sync.arc
import json2

pub struct FontFamilyName implements Drop {
mut:
	storage arc.Arc[NameStorage] @[required]
}

pub fn font_family_name(value string) FontFamilyName {
	return FontFamilyName{ storage: arc.new(NameStorage{ text: value }) }
}

pub fn (value &FontFamilyName) clone() FontFamilyName {
	return FontFamilyName{ storage: value.storage.clone() }
}

pub fn (value &'a FontFamilyName) as_ref['a]() &'a string { return &value.storage.get().text }

pub fn (input FontFamilyName) into_string() string {
	mut value := input
	// Rust consumes the Arc owner after copying its text into the returned String.
	defer { value.drop() }
	return value.storage.get().text.clone()
}

pub fn (value &FontFamilyName) to_json() string { return json2.encode(value.storage.get().text) }

pub fn (value &FontFamilyName) str() string { return value.storage.get().text.clone() }

pub fn (value &FontFamilyName) strong_count() i64 { return i64(value.storage.strong_count()) }

pub fn (mut value FontFamilyName) merge_from(other &FontFamilyName) {
	value.storage = other.storage.clone()
}

@[markused]
pub fn (mut value FontFamilyName) drop() { value.storage.drop() }

pub fn font_family_name_from_json(source &string) !FontFamilyName {
	return font_family_name(json2.decode[string](*source, strict: true)!)
}

pub struct ThemeName implements Drop {
mut:
	storage arc.Arc[NameStorage] @[required]
}

pub fn theme_name(value string) ThemeName {
	return ThemeName{ storage: arc.new(NameStorage{ text: value }) }
}

pub fn (value &ThemeName) clone() ThemeName { return ThemeName{ storage: value.storage.clone() } }

pub fn (value &'a ThemeName) as_ref['a]() &'a string { return &value.storage.get().text }

pub fn (input ThemeName) into_string() string {
	mut value := input
	// Rust consumes the Arc owner after copying its text into the returned String.
	defer { value.drop() }
	return value.storage.get().text.clone()
}

pub fn (value &ThemeName) to_json() string { return json2.encode(value.storage.get().text) }

pub fn (value &ThemeName) str() string { return value.storage.get().text.clone() }

pub fn (value &ThemeName) strong_count() i64 { return i64(value.storage.strong_count()) }

pub fn (mut value ThemeName) merge_from(other &ThemeName) { value.storage = other.storage.clone() }

@[markused]
pub fn (mut value ThemeName) drop() { value.storage.drop() }

pub fn theme_name_from_json(source &string) !ThemeName {
	return theme_name(json2.decode[string](*source, strict: true)!)
}

pub struct IconThemeName implements Drop {
mut:
	storage arc.Arc[NameStorage] @[required]
}

pub fn icon_theme_name(value string) IconThemeName {
	return IconThemeName{ storage: arc.new(NameStorage{ text: value }) }
}

pub fn (value &IconThemeName) clone() IconThemeName {
	return IconThemeName{ storage: value.storage.clone() }
}

pub fn (value &'a IconThemeName) as_ref['a]() &'a string { return &value.storage.get().text }

pub fn (input IconThemeName) into_string() string {
	mut value := input
	// Rust consumes the Arc owner after copying its text into the returned String.
	defer { value.drop() }
	return value.storage.get().text.clone()
}

pub fn (value &IconThemeName) to_json() string { return json2.encode(value.storage.get().text) }

pub fn (value &IconThemeName) str() string { return value.storage.get().text.clone() }

pub fn (value &IconThemeName) strong_count() i64 { return i64(value.storage.strong_count()) }

pub fn (mut value IconThemeName) merge_from(other &IconThemeName) {
	value.storage = other.storage.clone()
}

@[markused]
pub fn (mut value IconThemeName) drop() { value.storage.drop() }

pub fn icon_theme_name_from_json(source &string) !IconThemeName {
	return icon_theme_name(json2.decode[string](*source, strict: true)!)
}

pub const default_light_theme = 'One Light'
pub const default_dark_theme = 'One Dark'

pub enum SelectionKind {
	static_
	dynamic
}

pub struct ThemeSelection implements IClone {
pub:
	kind  SelectionKind
	mode  ThemeAppearanceMode = .system
	names []ThemeName
}

pub fn theme_static(name ThemeName) ThemeSelection { return ThemeSelection{ names: [name] } }

pub fn theme_dynamic(mode ThemeAppearanceMode, light ThemeName, dark ThemeName) ThemeSelection {
	return ThemeSelection{ kind: .dynamic, mode: mode, names: [light, dark] }
}

pub fn (value &ThemeSelection) to_json() string {
	if value.kind == .static_ { return value.names[0].to_json() }
	return '{"mode":' + value.mode.to_json() + ',"light":' + value.names[0].to_json() + ',"dark":' + value.names[1].to_json() + '}'
}

pub fn (mut value ThemeSelection) merge_from(other &ThemeSelection) { value = other.clone() }

pub fn theme_selection_from_json(source &string) !ThemeSelection {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` { return theme_static(theme_name_from_json(source)!) }
	members := json_members(source, root)!
	known := ['mode', 'light', 'dark']
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	light := fields['light'] or { return error('missing light theme') }
	dark := fields['dark'] or { return error('missing dark theme') }
	mut mode := ThemeAppearanceMode.system
	if raw := fields['mode'] {
		mode = theme_appearance_mode_from_json(&(*source)[raw.start..raw.end])!
	}
	return theme_dynamic(mode, theme_name_from_json(&(*source)[light.start..light.end])!, theme_name_from_json(&(*source)[dark.start..dark.end])!)
}

pub struct IconThemeSelection implements IClone {
pub:
	kind  SelectionKind
	mode  ThemeAppearanceMode = .system
	names []IconThemeName
}

pub fn icon_theme_static(name IconThemeName) IconThemeSelection {
	return IconThemeSelection{ names: [name] }
}

pub fn icon_theme_dynamic(mode ThemeAppearanceMode, light IconThemeName, dark IconThemeName) IconThemeSelection {
	return IconThemeSelection{ kind: .dynamic, mode: mode, names: [light, dark] }
}

pub fn (value &IconThemeSelection) to_json() string {
	if value.kind == .static_ { return value.names[0].to_json() }
	return '{"mode":' + value.mode.to_json() + ',"light":' + value.names[0].to_json() + ',"dark":' + value.names[1].to_json() + '}'
}

pub fn (mut value IconThemeSelection) merge_from(other &IconThemeSelection) {
	value = other.clone()
}

pub fn icon_theme_selection_from_json(source &string) !IconThemeSelection {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` { return icon_theme_static(icon_theme_name_from_json(source)!) }
	members := json_members(source, root)!
	known := ['mode', 'light', 'dark']
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	light := fields['light'] or { return error('missing light theme') }
	dark := fields['dark'] or { return error('missing dark theme') }
	mut mode := ThemeAppearanceMode.system
	if raw := fields['mode'] {
		mode = theme_appearance_mode_from_json(&(*source)[raw.start..raw.end])!
	}
	return icon_theme_dynamic(mode, icon_theme_name_from_json(&(*source)[light.start..light.end])!, icon_theme_name_from_json(&(*source)[dark.start..dark.end])!)
}

pub fn default_theme_selection() ThemeSelection {
	return theme_dynamic(.system, theme_name(default_light_theme), theme_name(default_dark_theme))
}

pub fn (value &FontFamilyName) == (other &FontFamilyName) bool {
	return value.storage.get().text == other.storage.get().text
}

pub fn (value &ThemeName) == (other &ThemeName) bool {
	return value.storage.get().text == other.storage.get().text
}

pub fn (value &IconThemeName) == (other &IconThemeName) bool {
	return value.storage.get().text == other.storage.get().text
}
