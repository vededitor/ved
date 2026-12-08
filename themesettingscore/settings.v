// Translation of crates/theme_settings/src/settings.rs (top800 rank 408).
module themesettingscore

import sync.arc

pub const min_font_size = f32(6)
pub const max_font_size = f32(100)
pub const min_line_height = f32(1)
pub const default_light_theme = 'One Light'
pub const default_dark_theme = 'One Dark'
pub const default_icon_theme = 'Zed (Default)'

pub enum UiDensity {
	compact
	default
	comfortable
}

pub enum Appearance {
	light
	dark
}

pub enum ThemeAppearanceMode {
	system
	light
	dark
}

pub enum LineHeightKind {
	comfortable
	standard
	custom
}

pub struct BufferLineHeight {
pub:
	kind  LineHeightKind
	value f32
}

pub fn ui_density_from_settings(value UiDensity) UiDensity { return value }

pub fn appearance_to_mode(appearance Appearance) ThemeAppearanceMode {
	return if appearance == .light { .light } else { .dark }
}

pub fn default_theme(appearance Appearance) string {
	return if appearance == .light { default_light_theme } else { default_dark_theme }
}

pub fn buffer_line_height_from_settings(value BufferLineHeight) BufferLineHeight { return value }

// SharedString adapters retain immutable owned copies; public getters return
// checked borrows. OptionalString allows a borrow of the actual field storage.
pub struct OptionalString implements IClone {
pub:
	present bool
	value   string
}

pub struct Font implements IClone {
pub:
	family    string
	features  map[string]int
	fallbacks ?[]string
	weight    f32    = 400
	style     string = 'normal'
}

pub struct ThemeSelection implements IClone {
pub mut:
	dynamic         bool
	static_name     string
	appearance_mode ThemeAppearanceMode
	light           string
	dark            string
}

pub struct IconThemeSelection implements IClone {
pub mut:
	dynamic         bool
	static_name     string
	appearance_mode ThemeAppearanceMode
	light           string
	dark            string
}

pub fn theme_selection_from(selection ThemeSelection) ThemeSelection { return selection }

pub fn icon_theme_selection_from(selection IconThemeSelection) IconThemeSelection {
	return selection
}

pub fn (selection &ThemeSelection) name(system_appearance Appearance) string {
	if !selection.dynamic { return selection.static_name.clone() }
	if selection.appearance_mode == .light || (selection.appearance_mode == .system && system_appearance == .light) {
		return selection.light.clone()
	}
	return selection.dark.clone()
}

pub fn (selection &ThemeSelection) mode() ?ThemeAppearanceMode {
	if !selection.dynamic { return none }
	return selection.appearance_mode
}

pub fn (selection &IconThemeSelection) name(system_appearance Appearance) string {
	if !selection.dynamic { return selection.static_name.clone() }
	if selection.appearance_mode == .light || (selection.appearance_mode == .system && system_appearance == .light) {
		return selection.light.clone()
	}
	return selection.dark.clone()
}

pub fn (selection &IconThemeSelection) mode() ?ThemeAppearanceMode {
	if !selection.dynamic { return none }
	return selection.appearance_mode
}

// Content and schema conversion are sibling-module contracts. Defaults are
// provided by the settings merger before from_settings, as Rust's unwraps require.
pub struct MarkdownPreviewContent implements IClone {
pub:
	font_family         OptionalString
	code_font_family    OptionalString
	font_size           ?f32
	theme               ?ThemeSelection
	heading_font_weight ?f32
}

pub struct SettingsContent implements IClone {
pub mut:
	theme                        ?ThemeSelection
	icon_theme                   ?IconThemeSelection
	ui_font_size                 ?f32
	ui_font_family               OptionalString
	ui_font_features             ?map[string]int
	ui_font_fallbacks            ?[]string
	ui_font_weight               ?f32
	buffer_font_size             ?f32
	buffer_font_family           OptionalString
	buffer_font_features         ?map[string]int
	buffer_font_fallbacks        ?[]string
	buffer_font_weight           ?f32
	buffer_line_height           ?BufferLineHeight
	agent_ui_font_family         OptionalString
	agent_ui_font_size           ?f32
	agent_buffer_font_family     OptionalString
	agent_buffer_font_size       ?f32
	git_commit_buffer_font_size  ?f32
	mermaid_font_family          OptionalString
	markdown_preview             ?MarkdownPreviewContent
	experimental_theme_overrides ?ThemeStyleContent
	theme_overrides              map[string]ThemeStyleContent
	ui_density                   ?UiDensity
	unnecessary_code_fade        ?f32
}

pub fn set_theme(mut current SettingsContent, theme_name string, theme_appearance Appearance, system_appearance Appearance) {
	if current.theme == none {
		current.theme = ThemeSelection{ static_name: theme_name }
		return
	}
	mut selection := (current.theme or { panic('missing theme') }).clone()
	if !selection.dynamic {
		selection.static_name = theme_name
	} else {
		if theme_appearance == .light {
			selection.light = theme_name
		} else {
			selection.dark = theme_name
		}
		should_update_mode := !(selection.appearance_mode == .system && theme_appearance == system_appearance)
		if should_update_mode { selection.appearance_mode = appearance_to_mode(theme_appearance) }
	}
	current.theme = selection
}

pub fn set_icon_theme(mut current SettingsContent, name string, appearance Appearance) {
	if current.icon_theme == none {
		current.icon_theme = IconThemeSelection{ static_name: name }
		return
	}
	mut selection := (current.icon_theme or { panic('missing icon theme') }).clone()
	if !selection.dynamic {
		selection.static_name = name
	} else if selection.appearance_mode == .light || (selection.appearance_mode == .system && appearance == .light) {
		selection.light = name
	} else {
		selection.dark = name
	}
	current.icon_theme = selection
}

pub fn set_mode(mut content SettingsContent, mode ThemeAppearanceMode) {
	if existing := content.theme {
		if existing.dynamic {
			mut selection := existing.clone()
			selection.appearance_mode = mode
			content.theme = selection
		} else {
			// A static editor theme transitions to System, even if mode requests Light/Dark.
			content.theme = ThemeSelection{ dynamic: true, appearance_mode: .system, light: default_light_theme, dark: default_dark_theme }
		}
	} else {
		content.theme = ThemeSelection{ dynamic: true, appearance_mode: mode, light: default_light_theme, dark: default_dark_theme }
	}
	if existing := content.icon_theme {
		if existing.dynamic {
			mut selection := existing.clone()
			selection.appearance_mode = mode
			content.icon_theme = selection
		} else {
			content.icon_theme = IconThemeSelection{ dynamic: true, appearance_mode: mode, light: existing.static_name.clone(), dark: existing.static_name.clone() }
		}
	} else {
		content.icon_theme = IconThemeSelection{ static_name: default_icon_theme }
	}
}

pub struct ThemeSettings implements IClone {
pub:
	configured_ui_size                 f32
	ui_font                            Font
	configured_buffer_size             f32
	buffer_font                        Font
	configured_agent_ui_family         OptionalString
	configured_agent_ui_size           ?f32
	configured_agent_buffer_family     OptionalString
	configured_agent_buffer_size       ?f32
	configured_git_commit_size         ?f32
	configured_markdown_family         OptionalString
	configured_markdown_code_family    OptionalString
	configured_markdown_size           ?f32
	markdown_preview_theme             ?ThemeSelection
	configured_mermaid_family          OptionalString
	configured_markdown_heading_weight f32 = 600
	buffer_line_height                 BufferLineHeight
	theme                              ThemeSelection
	experimental_theme_overrides       ?ThemeStyleContent
	theme_overrides                    map[string]ThemeStyleContent
	icon_theme                         IconThemeSelection
	ui_density                         UiDensity
	unnecessary_code_fade              f32
}

pub enum FontSizeKind {
	buffer
	ui
	agent_ui
	agent_buffer
	git_commit_buffer
	markdown_preview
}

pub struct FontSizeObserver {
pub:
	id       u64
	callback fn (f32) = fn (_ f32) {}
}

pub struct App {
pub mut:
	settings          ThemeSettings
	overrides         map[FontSizeKind]f32
	refresh_count     int
	observers         []FontSizeObserver
	next_subscription u64
}

pub struct Window {
pub mut:
	rem_size f32
}

pub struct Subscription {
pub:
	id u64
}

pub fn observe_buffer_font_size_adjustment(mut app App, callback fn (f32)) Subscription {
	app.next_subscription++
	app.observers << FontSizeObserver{ id: app.next_subscription, callback: callback }
	return Subscription{ id: app.next_subscription }
}

pub fn unsubscribe(mut app App, subscription Subscription) {
	for index, observer in app.observers {
		if observer.id == subscription.id {
			app.observers.delete(index)
			return
		}
	}
}

pub fn (settings &ThemeSettings) buffer_font_size(app &App) f32 {
	return clamp_font_size(app.overrides[.buffer] or { settings.configured_buffer_size })
}

pub fn (settings &ThemeSettings) ui_font_size(app &App) f32 {
	return clamp_font_size(app.overrides[.ui] or { settings.configured_ui_size })
}

pub fn (settings &ThemeSettings) agent_ui_font_size(app &App) f32 {
	return clamp_font_size(app.overrides[.agent_ui] or { settings.configured_agent_ui_size or { settings.ui_font_size(app) } })
}

pub fn (settings &ThemeSettings) agent_buffer_font_size(app &App) f32 {
	return clamp_font_size(app.overrides[.agent_buffer] or { settings.configured_agent_buffer_size or { settings.buffer_font_size(app) } })
}

pub fn (settings &ThemeSettings) git_commit_buffer_font_size(app &App) f32 {
	return clamp_font_size(app.overrides[.git_commit_buffer] or { settings.configured_git_commit_size or { settings.buffer_font_size(app) } })
}

pub fn (settings &ThemeSettings) markdown_preview_font_size(app &App) f32 {
	// Note: the fallback deliberately uses configured ui size, so temporary UI zoom
	// does not also resize the markdown preview.
	return clamp_font_size(app.overrides[.markdown_preview] or { settings.configured_markdown_size or { settings.configured_ui_size } })
}

pub fn (settings &ThemeSettings) agent_ui_font_family() &string {
	if settings.configured_agent_ui_family.present {
		return &settings.configured_agent_ui_family.value
	}
	return &settings.ui_font.family
}

pub fn (settings &ThemeSettings) agent_buffer_font_family() &string {
	if settings.configured_agent_buffer_family.present {
		return &settings.configured_agent_buffer_family.value
	}
	return &settings.buffer_font.family
}

pub fn (settings &ThemeSettings) markdown_preview_font_family() &string {
	if settings.configured_markdown_family.present {
		return &settings.configured_markdown_family.value
	}
	return &settings.ui_font.family
}

pub fn (settings &ThemeSettings) markdown_preview_code_font_family() &string {
	if settings.configured_markdown_code_family.present {
		return &settings.configured_markdown_code_family.value
	}
	return &settings.buffer_font.family
}

pub fn (settings &ThemeSettings) mermaid_font_family() &string {
	if settings.configured_mermaid_family.present {
		return &settings.configured_mermaid_family.value
	}
	return &settings.ui_font.family
}

pub fn (settings &ThemeSettings) markdown_preview_heading_font_weight() f32 {
	return settings.configured_markdown_heading_weight
}

pub fn (settings &ThemeSettings) buffer_font_size_settings() f32 {
	return settings.configured_buffer_size
}

pub fn (settings &ThemeSettings) ui_font_size_settings() f32 { return settings.configured_ui_size }

pub fn (settings &ThemeSettings) agent_ui_font_size_settings() ?f32 {
	return settings.configured_agent_ui_size
}

pub fn (settings &ThemeSettings) agent_buffer_font_size_settings() ?f32 {
	return settings.configured_agent_buffer_size
}

pub fn (settings &ThemeSettings) git_commit_buffer_font_size_settings() ?f32 {
	return settings.configured_git_commit_size
}

pub fn (settings &ThemeSettings) markdown_preview_font_size_settings() ?f32 {
	return settings.configured_markdown_size
}

pub fn (settings &ThemeSettings) line_height() f32 {
	value := match settings.buffer_line_height.kind {
		.comfortable { f32(1.618) }
		.standard { f32(1.3) }
		.custom { settings.buffer_line_height.value }
	}
	return if value < min_line_height { min_line_height } else { value }
}

pub fn adjusted_font_size(size f32, app &App) f32 {
	adjusted := if adjustment := app.overrides[.buffer] {
		size + adjustment - app.settings.configured_buffer_size
	} else {
		size
	}
	return clamp_font_size(adjusted)
}

pub fn setup_ui_font(mut window Window, app &App) Font {
	window.rem_size = app.settings.ui_font_size(app)
	return app.settings.ui_font.clone()
}

pub fn clamp_font_size(size f32) f32 {
	return if size < min_font_size {
		min_font_size
	} else if size > max_font_size {
		max_font_size
	} else {
		size
	}
}

pub fn font_fallbacks_from_settings(fallbacks ?[]string) ?[]string { return fallbacks }

pub struct ThemeStyleContent implements IClone {
pub:
	window_background_appearance ?string
	colors                       map[string]string
	status                       map[string]string
	players                      []string
	accents                      []string
	syntax                       map[string]string
}

pub struct Theme implements IClone {
pub:
	name       string
	appearance Appearance
pub mut:
	window_background_appearance string
	colors                       map[string]string
	status                       map[string]string
	player                       []string
	accents                      []string
	syntax                       map[string]string
}

// Schema conversion/merge callbacks are typed placeholders for sibling modules.
// A real host can inject the complete schema implementation without replacing
// the source's ordered orchestration or copy-on-write Arc behavior.
pub struct ThemeAdapters {
pub:
	status_colors    fn (&ThemeStyleContent) map[string]string = identity_status
	theme_colors     fn (&ThemeStyleContent, &map[string]string, bool) map[string]string = identity_colors
	player_colors    fn (mut Theme, &ThemeStyleContent)        = merge_players
	accent_colors    fn (mut Theme, &ThemeStyleContent)        = merge_accents
	syntax_overrides fn (&ThemeStyleContent) map[string]string = identity_syntax
}

fn identity_status(content &ThemeStyleContent) map[string]string { return content.status.clone() }

fn identity_colors(content &ThemeStyleContent, _status &map[string]string, _light bool) map[string]string {
	return content.colors.clone()
}

fn identity_syntax(content &ThemeStyleContent) map[string]string { return content.syntax.clone() }

fn merge_players(mut theme Theme, content &ThemeStyleContent) {
	for i, value in content.players {
		if i < theme.player.len {
			theme.player[i] = value.clone()
		} else {
			theme.player << value.clone()
		}
	}
}

fn merge_accents(mut theme Theme, content &ThemeStyleContent) {
	for i, value in content.accents {
		if i < theme.accents.len {
			theme.accents[i] = value.clone()
		} else {
			theme.accents << value.clone()
		}
	}
}

pub fn modify_theme(mut base_theme Theme, overrides &ThemeStyleContent, adapters &ThemeAdapters) {
	if appearance := overrides.window_background_appearance {
		base_theme.window_background_appearance = appearance.clone()
	}
	status := adapters.status_colors(overrides)
	colors := adapters.theme_colors(overrides, &status, base_theme.appearance == .light)
	for key, value in colors { base_theme.colors[key.clone()] = value.clone() }
	for key, value in status { base_theme.status[key.clone()] = value.clone() }
	adapters.player_colors(mut base_theme, overrides)
	adapters.accent_colors(mut base_theme, overrides)
	syntax := adapters.syntax_overrides(overrides)
	for key, value in syntax { base_theme.syntax[key.clone()] = value.clone() }
}

pub fn (settings &ThemeSettings) apply_theme_overrides(arc_theme arc.Arc[Theme], adapters &ThemeAdapters) arc.Arc[Theme] {
	mut current := arc_theme
	if overrides := settings.experimental_theme_overrides {
		mut theme := current.get().clone()
		modify_theme(mut theme, &overrides, adapters)
		current = arc.new(theme)
	}
	if overrides := settings.theme_overrides[current.get().name] {
		mut theme := current.get().clone()
		modify_theme(mut theme, &overrides, adapters)
		current = arc.new(theme)
	}
	return current
}

pub fn from_settings(content &SettingsContent) ThemeSettings {
	theme := (content.theme or { panic('theme must be set by settings merger') }).clone()
	icons := (content.icon_theme or { panic('icon_theme must be set by settings merger') }).clone()
	if !content.ui_font_family.present || !content.buffer_font_family.present {
		panic('font families must be set by settings merger')
	}
	ui_features := (content.ui_font_features or { panic('ui_font_features must be set') }).clone()
	buffer_features := (content.buffer_font_features or { panic('buffer_font_features must be set') }).clone()
	preview := (content.markdown_preview or { MarkdownPreviewContent{} }).clone()
	fade := content.unnecessary_code_fade or { panic('unnecessary_code_fade must be set') }
	return ThemeSettings{
		configured_ui_size:                 clamp_font_size(content.ui_font_size or { panic('ui_font_size must be set') })
		ui_font:                            Font{ family: content.ui_font_family.value.clone(), features: ui_features, fallbacks: font_fallbacks_from_settings(content.ui_font_fallbacks), weight: content.ui_font_weight or { panic('ui_font_weight must be set') } }
		configured_buffer_size:             clamp_font_size(content.buffer_font_size or { panic('buffer_font_size must be set') })
		buffer_font:                        Font{ family: content.buffer_font_family.value.clone(), features: buffer_features, fallbacks: font_fallbacks_from_settings(content.buffer_font_fallbacks), weight: content.buffer_font_weight or { panic('buffer_font_weight must be set') } }
		buffer_line_height:                 buffer_line_height_from_settings(content.buffer_line_height or { panic('buffer_line_height must be set') })
		configured_agent_ui_family:         content.agent_ui_font_family.clone()
		configured_agent_ui_size:           content.agent_ui_font_size
		configured_agent_buffer_family:     content.agent_buffer_font_family.clone()
		configured_agent_buffer_size:       content.agent_buffer_font_size
		configured_git_commit_size:         content.git_commit_buffer_font_size
		configured_markdown_family:         preview.font_family.clone()
		configured_markdown_code_family:    preview.code_font_family.clone()
		configured_markdown_size:           preview.font_size
		markdown_preview_theme:             preview.theme
		configured_mermaid_family:          content.mermaid_font_family.clone()
		configured_markdown_heading_weight: preview.heading_font_weight or { f32(600) }
		theme:                              theme
		experimental_theme_overrides:       content.experimental_theme_overrides
		theme_overrides:                    content.theme_overrides.clone()
		icon_theme:                         icons
		ui_density:                         ui_density_from_settings(content.ui_density or { UiDensity.default })
		unnecessary_code_fade:              if fade < 0 {
			0
		} else if fade > 0.9 {
			0.9
		} else {
			fade
		}
	}
}

pub fn adjust_buffer_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.configured_buffer_size
	adjusted := app.overrides[.buffer] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.buffer] = value
	for observer in app.observers { observer.callback(value) }
	app.refresh_count++
}

pub fn reset_buffer_font_size(mut app App) {
	if .buffer in app.overrides {
		app.overrides.delete(.buffer)
		for observer in app.observers { observer.callback(app.settings.buffer_font_size(app)) }
		app.refresh_count++
	}
}

pub fn adjust_ui_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.ui_font_size(app)
	adjusted := app.overrides[.ui] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.ui] = value
	app.refresh_count++
}

pub fn reset_ui_font_size(mut app App) {
	if .ui in app.overrides {
		app.overrides.delete(.ui)
		app.refresh_count++
	}
}

pub fn adjust_agent_ui_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.agent_ui_font_size(app)
	adjusted := app.overrides[.agent_ui] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.agent_ui] = value
	app.refresh_count++
}

pub fn reset_agent_ui_font_size(mut app App) {
	if .agent_ui in app.overrides {
		app.overrides.delete(.agent_ui)
		app.refresh_count++
	}
}

pub fn adjust_agent_buffer_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.agent_buffer_font_size(app)
	adjusted := app.overrides[.agent_buffer] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.agent_buffer] = value
	app.refresh_count++
}

pub fn reset_agent_buffer_font_size(mut app App) {
	if .agent_buffer in app.overrides {
		app.overrides.delete(.agent_buffer)
		app.refresh_count++
	}
}

pub fn adjust_git_commit_buffer_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.git_commit_buffer_font_size(app)
	adjusted := app.overrides[.git_commit_buffer] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.git_commit_buffer] = value
	app.refresh_count++
}

pub fn reset_git_commit_buffer_font_size(mut app App) {
	if .git_commit_buffer in app.overrides {
		app.overrides.delete(.git_commit_buffer)
		app.refresh_count++
	}
}

pub fn adjust_markdown_preview_font_size(mut app App, transform fn (f32) f32) {
	base := app.settings.markdown_preview_font_size(app)
	adjusted := app.overrides[.markdown_preview] or { base }
	value := clamp_font_size(transform(adjusted))
	app.overrides[.markdown_preview] = value
	app.refresh_count++
}

pub fn reset_markdown_preview_font_size(mut app App) {
	if .markdown_preview in app.overrides {
		app.overrides.delete(.markdown_preview)
		app.refresh_count++
	}
}
