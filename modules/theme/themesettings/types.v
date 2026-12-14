// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import modules.theme.defaultcolors
import modules.theme.icontheme
import sync.arc
import modules.settings.themecontent
import modules.theme.themeschema

pub struct Font implements Owned, IClone, Drop {
pub mut:
	family    string
	fallbacks []string
	features  []themecontent.FontFeature
	weight    f32 = 400
	style     themecontent.FontStyleContent
}

pub fn (mut font Font) drop() {
	font.family = ''
	font.fallbacks = []string{}
	font.features = []themecontent.FontFeature{}
}

// Optional color text is represented directly. This retains the source values
// without introducing a second owning destructor around an Option payload.
pub struct PlayerColorContent implements Owned, IClone {
pub:
	cursor     ?string
	background ?string
	selection  ?string
}

pub struct AccentContent implements Owned, IClone {
pub:
	value ?string
}

pub struct ThemeStyleContent implements Owned, IClone {
pub:
	window_background_appearance ?themecontent.WindowBackgroundContent
	accents                      []AccentContent
	colors                       themeschema.ThemeColorsContent
	status                       themeschema.StatusColorsContent
	players                      []PlayerColorContent
	syntax                       map[string]themeschema.HighlightStyleContent
}

pub struct ThemeContent implements Owned, IClone {
pub:
	name       string
	appearance themeschema.Appearance
	style      ThemeStyleContent
}

pub struct ThemeFamilyContent implements Owned, IClone {
pub:
	name   string
	author string
	themes []ThemeContent
}

pub struct PlayerColor implements Copy {
pub:
	cursor     themeschema.Hsla
	background themeschema.Hsla
	selection  themeschema.Hsla
}

pub struct PlayerColors implements Owned, IClone {
pub mut:
	colors []PlayerColor
}

pub struct AccentColors implements Owned, Drop {
pub mut:
	colors arc.Arc[[]themeschema.Hsla]
}

pub fn (colors &AccentColors) clone() AccentColors {
	return AccentColors{ colors: colors.colors.clone() }
}

pub fn (mut colors AccentColors) drop() { colors.colors.drop() }

pub struct SyntaxEntry implements Owned, IClone {
pub:
	token string
	style themeschema.HighlightStyle
}

pub struct SyntaxTheme implements Owned, IClone {
pub:
	highlights []SyntaxEntry
}

pub struct ThemeStyles implements Owned, Drop {
pub mut:
	system                       defaultcolors.SystemColors
	window_background_appearance themecontent.WindowBackgroundContent
	accents                      AccentColors
	colors                       ThemeColors
	status                       StatusColors
	player                       PlayerColors
	syntax                       arc.Arc[SyntaxTheme]
}

pub fn (styles &ThemeStyles) clone() ThemeStyles {
	return ThemeStyles{
		system:                       styles.system
		window_background_appearance: styles.window_background_appearance
		accents:                      styles.accents.clone()
		colors:                       styles.colors
		status:                       styles.status
		player:                       styles.player.clone()
		syntax:                       styles.syntax.clone()
	}
}

pub fn (mut styles ThemeStyles) drop() {
	styles.accents.drop()
	styles.syntax.drop()
	styles.player.colors = []PlayerColor{}
}

pub struct Theme implements Owned, Drop {
pub mut:
	id         string
	name       string
	appearance themeschema.Appearance
	styles     ThemeStyles
}

pub fn (theme &Theme) clone() Theme {
	return Theme{ id: theme.id.clone(), name: theme.name.clone(), appearance: theme.appearance, styles: theme.styles.clone() }
}

pub fn (mut theme Theme) drop() {
	theme.styles.drop()
	theme.id = ''
	theme.name = ''
}

// Registry entries share the same theme allocation. Refinement eagerly creates
// the Arc that the Rust registry would create on inserting a ThemeFamily.
pub struct ThemeFamily implements Owned {
pub:
	id     string
	name   string
	author string
	themes []arc.Arc[Theme]
	scales defaultcolors.ColorScales
}

pub struct Palette implements Owned {
pub:
	status  StatusColors
	colors  ThemeColors
	players PlayerColors
	accents []themeschema.Hsla
}

// Palette construction is supplied by the sibling native theme service. No
// incomplete or invented light/dark palette is substituted for that service.
pub interface PaletteProvider {
	palette(appearance themeschema.Appearance) !Palette
}

pub struct MissingPaletteProvider {}

pub fn (_ MissingPaletteProvider) palette(_ themeschema.Appearance) !Palette {
	return error('theme palette provider is unavailable')
}

pub interface Assets {
	list(prefix &string) ![]string
	load(path &string) !AssetBytes
}

pub struct AssetBytes implements Owned {
pub:
	contents ?[]u8
}

pub struct MissingAssets {}

pub fn (_ MissingAssets) list(_ &string) ![]string {
	return error('theme asset service is unavailable')
}

pub fn (_ MissingAssets) load(_ &string) !AssetBytes {
	return error('theme asset service is unavailable')
}

pub interface Diagnostics {
mut:
	error(message string)
	warn(message string)
}

// Rust's ThemeRegistry uses interior mutation. This stand-alone boundary makes
// registry mutation an exclusive V borrow while preserving Arc identity for
// every theme returned by get, inserted, or installed as the current theme.
pub struct ThemeRegistry implements Owned {
pub mut:
	themes            []arc.Arc[Theme]
	icon_themes       []arc.Arc[icontheme.IconTheme]
	families          []ThemeFamily
	extensions_loaded bool
	assets            Assets          = MissingAssets{}
	palettes          PaletteProvider = MissingPaletteProvider{}
}

pub fn (registry &ThemeRegistry) get(name &string) !arc.Arc[Theme] {
	for theme in registry.themes {
		if theme.get().name == *name { return theme.clone() }
	}
	return error('theme not found: ${name}')
}

pub fn (registry &ThemeRegistry) get_icon_theme(name &string) !arc.Arc[icontheme.IconTheme] {
	for theme in registry.icon_themes {
		if shared_icon_name(&theme.get().name) == *name { return theme.clone() }
	}
	return error('icon theme not found: ${name}')
}

fn shared_icon_name(name &arc.Arc[string]) string {
	return name.get().clone()
}

pub fn (mut registry ThemeRegistry) insert_family(family ThemeFamily) {
	for theme in family.themes {
		mut replaced := false
		for index in 0 .. registry.themes.len {
			if registry.themes[index].get().name == theme.get().name {
				registry.themes[index].drop()
				registry.themes[index] = theme.clone()
				replaced = true
				break
			}
		}
		if !replaced { registry.themes << theme.clone() }
	}
	registry.families << family
}

pub enum LoadThemes {
	default_only
	all
}

pub enum FontKind {
	buffer
	ui
	agent_ui
	agent_buffer
	git_commit_buffer
	markdown_preview
}

pub struct FontSizes implements Copy {
pub mut:
	buffer            f32 = 14
	ui                f32 = 14
	agent_ui          ?f32
	agent_buffer      ?f32
	git_commit_buffer ?f32
	markdown_preview  ?f32
}

pub struct FontAdjustments implements Copy {
pub mut:
	buffer            ?f32
	ui                ?f32
	agent_ui          ?f32
	agent_buffer      ?f32
	git_commit_buffer ?f32
	markdown_preview  ?f32
}

pub struct ThemeSettings implements Owned {
pub mut:
	ui_font     Font
	buffer_font Font
	sizes       FontSizes
	ui_density  themecontent.UiDensity
	theme       themecontent.ThemeSelection
	icon_theme  themecontent.IconThemeSelection
	// Zero or one retained override, corresponding to Rust Option<ThemeStyleContent>.
	experimental_theme_overrides []ThemeStyleContent
	theme_overrides              map[string]ThemeStyleContent
}

// Native GPUI initialization and delivery are explicit boundaries. The native
// SettingsStore listener invokes App.settings_changed on this same mutable App;
// it must retain its detached subscription until the App is destroyed. The
// translated observer owns its previous settings in App.observers.
pub interface Runtime {
mut:
	initialize_themes(mode LoadThemes, mut registry ThemeRegistry) !
	install_provider(provider ThemeSettingsProviderImpl)
	observe_settings_store_detached() !
	update_theme(theme arc.Arc[Theme])
	update_icon_theme(theme arc.Arc[icontheme.IconTheme])
	reset_font_size(kind FontKind)
	set_buffer_font_size(size f32)
	refresh_windows()
}

pub struct App implements Owned {
pub mut:
	settings           ThemeSettings
	system_appearance  themeschema.Appearance
	registry           ThemeRegistry
	runtime            Runtime     @[required]
	diagnostics        Diagnostics @[required]
	adjustments        FontAdjustments
	current_theme      []arc.Arc[Theme]
	current_icon_theme []arc.Arc[icontheme.IconTheme]
mut:
	observers []SettingsObserver
}

pub struct ThemeSettingsProviderImpl implements Copy {}

pub enum ScrollDeltaKind {
	pixels
	lines
}

pub struct ScrollDelta implements Copy {
pub:
	kind ScrollDeltaKind
	x    f32
	y    f32
}
