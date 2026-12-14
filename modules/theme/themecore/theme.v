// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/theme/src/theme.rs at 1ee5d079.
module themecore

import sync.arc
import math

pub const default_dark_theme = 'One Dark'
pub const client_side_decoration_rounding = f32(10)
pub const client_side_decoration_shadow = f32(10)
pub const client_side_decoration_border = f32(1)

pub struct Tiling implements Copy { pub: top bool left bool bottom bool right bool }
pub struct Decorations implements Copy { pub: top_left f32 top_right f32 bottom_left f32 bottom_right f32 }

pub fn (decorations Decorations) rounded_client_corners(tiling Tiling) Decorations {
	return Decorations{
		top_left: if !tiling.top && !tiling.left { client_side_decoration_rounding } else { decorations.top_left }
		top_right: if !tiling.top && !tiling.right { client_side_decoration_rounding } else { decorations.top_right }
		bottom_left: if !tiling.bottom && !tiling.left { client_side_decoration_rounding } else { decorations.bottom_left }
		bottom_right: if !tiling.bottom && !tiling.right { client_side_decoration_rounding } else { decorations.bottom_right }
	}
}

pub enum Appearance { light dark }
pub enum WindowAppearance { light dark vibrant_light vibrant_dark }
pub enum WindowBackgroundAppearance { opaque transparent blurred }
pub fn (appearance Appearance) is_light() bool { return appearance == .light }
pub fn appearance_from_window(value WindowAppearance) Appearance {
	return match value { .dark, .vibrant_dark { .dark } .light, .vibrant_light { .light } }
}

pub struct Hsla implements Copy { pub: h f32 s f32 l f32 a f32 = 1 }
pub struct SystemColors implements IClone { pub: values map[string]Hsla }
pub struct AccentColors implements IClone { pub: values []Hsla }
pub struct PlayerColors implements IClone { pub: values []Hsla }
pub struct ThemeColors implements IClone { pub: values map[string]Hsla }
pub struct StatusColors implements IClone { pub: values map[string]Hsla }
pub struct SyntaxTheme implements IClone { pub: values map[string]string }
pub struct ColorScales implements IClone { pub: values map[string][]Hsla }
pub struct IconTheme implements IClone { pub: id string name string icons map[string]string }

// These sibling style payloads retain all supplied values; this source only
// exposes borrowed accessors and does not construct or interpret those fields.
pub struct ThemeStyles implements IClone {
pub mut:
	system SystemColors
	accents AccentColors
	player PlayerColors
	colors ThemeColors
	syntax arc.Arc[SyntaxTheme]
	status StatusColors
	window_background_appearance WindowBackgroundAppearance
}

pub fn new_theme_styles() ThemeStyles { return ThemeStyles{syntax: arc.new(SyntaxTheme{})} }

pub struct Theme implements IClone, Drop {
mut:
	disposed bool
pub mut:
	id string
	name string
	appearance Appearance = .dark
	styles ThemeStyles
}

// The explicit destructor makes every projected style borrow depend on the
// theme owner, including projections unrelated to its shared syntax payload.
@[markused]
pub fn (mut theme Theme) drop() {
	if theme.disposed { return }
	theme.disposed = true
	theme.styles.syntax.drop()
	// These are owned fields of the disposed theme, never borrowed snapshots.
	// Direct cleanup avoids cloning a projected field before drop_owned.
	unsafe {
		theme.styles.system.values.free()
		theme.styles.accents.values.free()
		theme.styles.player.values.free()
		theme.styles.colors.values.free()
		theme.styles.status.values.free()
		theme.id.free()
		theme.name.free()
	}
}

pub struct ThemeFamily implements IClone {
pub:
	id string
	name string
	author string
	themes []Theme
	scales ColorScales
}

pub fn (theme &'a Theme) system['a]() &'a SystemColors { return &theme.styles.system }
pub fn (theme &'a Theme) accents['a]() &'a AccentColors { return &theme.styles.accents }
pub fn (theme &'a Theme) players['a]() &'a PlayerColors { return &theme.styles.player }
pub fn (theme &'a Theme) colors['a]() &'a ThemeColors { return &theme.styles.colors }
pub fn (theme &'a Theme) syntax['a]() &'a arc.Arc[SyntaxTheme] { return &theme.styles.syntax }
pub fn (theme &'a Theme) status['a]() &'a StatusColors { return &theme.styles.status }
pub fn (theme &Theme) appearance() Appearance { return theme.appearance }
pub fn (theme &Theme) window_background_appearance() WindowBackgroundAppearance { return theme.styles.window_background_appearance }
pub fn (theme &Theme) darken(color Hsla, light_amount f32, dark_amount f32) Hsla {
	amount := if theme.appearance == .light { light_amount } else { dark_amount }
	return Hsla{h: color.h, s: color.s, l: math.max(f32(0), color.l - amount), a: color.a}
}

pub struct SystemAppearance implements Copy { pub mut: appearance Appearance = .dark }
pub struct GlobalSystemAppearance implements Copy { pub mut: value SystemAppearance }
pub fn (appearance &'a SystemAppearance) deref['a]() &'a Appearance { return &appearance.appearance }
pub fn default_system_appearance() SystemAppearance { return SystemAppearance{appearance: .dark} }
pub fn (appearance &'a GlobalSystemAppearance) deref['a]() &'a SystemAppearance { return &appearance.value }
pub fn (mut appearance GlobalSystemAppearance) deref_mut() &SystemAppearance { return &appearance.value }

pub struct GlobalTheme implements IClone {
	theme arc.Arc[Theme]
	icon_theme arc.Arc[IconTheme]
}

pub struct App {
mut:
	system GlobalSystemAppearance
	global GlobalTheme
	initialized bool
pub:
	window_appearance WindowAppearance = .dark
}

// App is the typed global-context adapter. An uninitialized theme accessor
// fails explicitly, matching the absence of the corresponding GPUI global.
pub fn new_app(appearance WindowAppearance) App {
	return App{
		window_appearance: appearance
		global: new_global_theme(arc.new(Theme{styles: new_theme_styles()}), arc.new(IconTheme{}))
	}
}
pub fn init_system_appearance(mut app App) {
	app.system = GlobalSystemAppearance{value: SystemAppearance{appearance: appearance_from_window(app.window_appearance)}}
}
pub fn global_system_appearance(app &App) SystemAppearance { return app.system.value }
pub fn global_system_appearance_mut(mut app App) &SystemAppearance { return &app.system.value }

pub fn new_global_theme(theme arc.Arc[Theme], icon_theme arc.Arc[IconTheme]) GlobalTheme {
	return GlobalTheme{theme: theme, icon_theme: icon_theme}
}
pub fn update_theme(mut app App, theme arc.Arc[Theme]) {
	assert app.initialized
	app.global = GlobalTheme{theme: theme, icon_theme: app.global.icon_theme.clone()}
}
pub fn update_icon_theme(mut app App, icon_theme arc.Arc[IconTheme]) {
	assert app.initialized
	app.global = GlobalTheme{theme: app.global.theme.clone(), icon_theme: icon_theme}
}
pub fn global_theme['a](app &'a App) &'a arc.Arc[Theme] {
	assert app.initialized
	return &app.global.theme
}
pub fn global_icon_theme['a](app &'a App) &'a arc.Arc[IconTheme] {
	assert app.initialized
	return &app.global.icon_theme
}
pub fn (app &'a App) theme['a]() &'a arc.Arc[Theme] { return global_theme(app) }

pub interface ActiveTheme { theme() &arc.Arc[Theme] }

pub struct AssetSource implements IClone { pub: files map[string][]u8 }
pub struct LoadThemes {
	all bool
	assets AssetSource
}
pub fn just_base() LoadThemes { return LoadThemes{} }
pub fn all_themes(assets AssetSource) LoadThemes { return LoadThemes{all: true, assets: assets} }

pub struct ThemeRegistry {
pub:
	themes []arc.Arc[Theme]
	default_icon arc.Arc[IconTheme]
}

// The registry and font cache are dependencies outside this selected source.
// Implementations consume the asset source and return their actual base themes.
pub interface ThemeServices {
mut:
	set_registry(assets AssetSource) !ThemeRegistry
	init_font_family_cache()
}

pub fn init(themes_to_load LoadThemes, mut app App, mut services ThemeServices) ! {
	init_system_appearance(mut app)
	assets := if themes_to_load.all { themes_to_load.assets } else { AssetSource{} }
	registry := services.set_registry(assets)!
	services.init_font_family_cache()
	if registry.themes.len == 0 { return error('theme registry has no base themes') }
	mut selected := 0
	for i, theme in registry.themes {
		if theme.get().name == default_dark_theme { selected = i; break }
	}
	app.global = new_global_theme(registry.themes[selected].clone(), registry.default_icon.clone())
	app.initialized = true
}

pub struct IconThemeFamilyContent implements IClone {
pub:
	name string
	author string
	themes []IconTheme
}

// serde_json_lenient and the icon-theme schema are an explicit adapter so the
// decoder retains their complete validation policy instead of weakening it.
pub interface IconThemeDecoder {
mut:
	from_slice(bytes &[]u8) !IconThemeFamilyContent
}
pub fn deserialize_icon_theme(bytes &[]u8, mut decoder IconThemeDecoder) !IconThemeFamilyContent {
	return decoder.from_slice(bytes)!
}
