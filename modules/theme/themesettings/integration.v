// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import modules.theme.icontheme
import sync.arc
import modules.settings.themecontent
import modules.theme.themeschema

//! # Theme Settings
//!
//! This crate provides theme settings integration for Zed,
//! bridging the theme system with the settings infrastructure.

// The Rust provider has no state. Its accessors are module functions so that
// each returned font has exactly one source borrow: the application's lifetime.
pub fn ui_font['a](cx &'a App) &'a Font {
	return &cx.settings.ui_font
}

pub fn buffer_font['a](cx &'a App) &'a Font {
	return &cx.settings.buffer_font
}

pub fn ui_font_size(cx &App) f32 {
	return clamp_font_size(cx.adjustments.ui or { cx.settings.sizes.ui })
}

pub fn buffer_font_size(cx &App) f32 {
	return clamp_font_size(cx.adjustments.buffer or { cx.settings.sizes.buffer })
}

pub fn ui_density(cx &App) themecontent.UiDensity {
	return cx.settings.ui_density
}

struct SettingsObserver implements Owned {
	sizes                  FontSizes
	theme_name             string
	icon_theme_name        string
	experimental_overrides []ThemeStyleContent
	theme_overrides        map[string]ThemeStyleContent
}

struct SettingsChanges implements Copy {
	buffer       bool
	ui           bool
	agent_ui     bool
	agent_buffer bool
	git          bool
	markdown     bool
	theme        bool
	icon         bool
}

fn settings_changes(current &SettingsObserver, previous &SettingsObserver) SettingsChanges {
	return SettingsChanges{
		buffer:       current.sizes.buffer != previous.sizes.buffer
		ui:           current.sizes.ui != previous.sizes.ui
		agent_ui:     current.sizes.agent_ui != previous.sizes.agent_ui
		agent_buffer: current.sizes.agent_buffer != previous.sizes.agent_buffer
		git:          current.sizes.git_commit_buffer != previous.sizes.git_commit_buffer
		markdown:     current.sizes.markdown_preview != previous.sizes.markdown_preview
		theme:        current.theme_name != previous.theme_name || current.experimental_overrides != previous.experimental_overrides || current.theme_overrides != previous.theme_overrides
		icon:         current.icon_theme_name != previous.icon_theme_name
	}
}

fn settings_snapshot(settings &ThemeSettings, appearance themeschema.Appearance) SettingsObserver {
	assert settings.experimental_theme_overrides.len <= 1
	mut per_theme := map[string]ThemeStyleContent{}
	for name, style in settings.theme_overrides { per_theme[name.clone()] = style.clone() }
	return SettingsObserver{
		sizes:                  settings.sizes
		theme_name:             theme_selection_name(&settings.theme, appearance)
		icon_theme_name:        icon_theme_selection_name(&settings.icon_theme, appearance)
		experimental_overrides: settings.experimental_theme_overrides.clone()
		theme_overrides:        per_theme
	}
}

/// Initialize the theme system with settings integration.
///
/// This is the full initialization for the application. It calls [`theme::init`]
/// and then wires up settings observation for theme/font changes.
pub fn init(themes_to_load LoadThemes, mut cx App) ! {
	load_user_themes := themes_to_load == .all
	cx.runtime.initialize_themes(themes_to_load, mut cx.registry)!
	cx.runtime.install_provider(ThemeSettingsProviderImpl{})
	if load_user_themes { load_bundled_themes(mut cx.registry, mut cx.diagnostics) }
	theme := configured_theme(mut cx)
	icon_theme := configured_icon_theme(mut cx)
	update_theme(mut cx, theme)
	update_icon_theme(mut cx, icon_theme)
	cx.observers << settings_snapshot(&cx.settings, cx.system_appearance)
	cx.runtime.observe_settings_store_detached()!
}

// Executable body of the detached SettingsStore observer. A single native event
// dispatches here; each registration retains its independent previous values.
pub fn (mut cx App) settings_changed() {
	for index in 0 .. cx.observers.len {
		current := settings_snapshot(&cx.settings, cx.system_appearance)
		changed := settings_changes(&current, &cx.observers[index])
		cx.observers[index] = current
		if changed.buffer { reset_font_size(mut cx, .buffer) }
		if changed.ui { reset_font_size(mut cx, .ui) }
		if changed.agent_ui { reset_font_size(mut cx, .agent_ui) }
		if changed.agent_buffer { reset_font_size(mut cx, .agent_buffer) }
		if changed.git { reset_font_size(mut cx, .git_commit_buffer) }
		if changed.markdown { reset_font_size(mut cx, .markdown_preview) }
		if changed.theme { reload_theme(mut cx) }
		if changed.icon { reload_icon_theme(mut cx) }
	}
}

pub fn configured_theme(mut cx App) arc.Arc[Theme] {
	name := theme_selection_name(&cx.settings.theme, cx.system_appearance)
	theme := cx.registry.get(&name) or {
		if cx.registry.extensions_loaded { cx.diagnostics.error(err.msg()) }
		fallback := if cx.system_appearance == .light {
			themecontent.default_light_theme
		} else {
			themecontent.default_dark_theme
		}
		cx.registry.get(&fallback) or { cx.registry.get(&themecontent.default_dark_theme) or { panic(err) } }
	}
	return cx.settings.apply_theme_overrides(theme)
}

pub fn configured_icon_theme(mut cx App) arc.Arc[icontheme.IconTheme] {
	name := icon_theme_selection_name(&cx.settings.icon_theme, cx.system_appearance)
	return cx.registry.get_icon_theme(&name) or {
		if cx.registry.extensions_loaded { cx.diagnostics.error(err.msg()) }
		cx.registry.get_icon_theme(&icontheme.default_icon_theme_name) or { panic(err) }
	}
}

fn update_theme(mut cx App, theme arc.Arc[Theme]) {
	cx.runtime.update_theme(theme.clone())
	for mut old in cx.current_theme { old.drop() }
	cx.current_theme = [theme]
}

fn update_icon_theme(mut cx App, theme arc.Arc[icontheme.IconTheme]) {
	cx.runtime.update_icon_theme(theme.clone())
	for mut old in cx.current_icon_theme { old.drop() }
	cx.current_icon_theme = [theme]
}

/// Reloads the current theme from settings.
pub fn reload_theme(mut cx App) {
	theme := configured_theme(mut cx)
	update_theme(mut cx, theme)
	cx.runtime.refresh_windows()
}

/// Reloads the current icon theme from settings.
pub fn reload_icon_theme(mut cx App) {
	theme := configured_icon_theme(mut cx)
	update_icon_theme(mut cx, theme)
	cx.runtime.refresh_windows()
}

fn theme_selection_name(selection &themecontent.ThemeSelection, appearance themeschema.Appearance) string {
	index := selection_index(selection.kind, selection.mode, appearance)
	assert selection.names.len > index
	return selection.names[index].str()
}

fn icon_theme_selection_name(selection &themecontent.IconThemeSelection, appearance themeschema.Appearance) string {
	index := selection_index(selection.kind, selection.mode, appearance)
	assert selection.names.len > index
	return selection.names[index].str()
}

fn selection_index(kind themecontent.SelectionKind, mode themecontent.ThemeAppearanceMode, appearance themeschema.Appearance) int {
	if kind == .static_ { return 0 }
	return match mode {
		.light { 0 }
		.dark { 1 }
		.system {
			if appearance == .light { 0 } else { 1 }
		}
	}
}

fn clamp_font_size(size f32) f32 {
	return if size < 6 {
		f32(6)
	} else if size > 100 {
		f32(100)
	} else {
		size
	}
}

fn reset_font_size(mut cx App, kind FontKind) {
	had_adjustment := match kind {
		.buffer { cx.adjustments.buffer != none }
		.ui { cx.adjustments.ui != none }
		.agent_ui { cx.adjustments.agent_ui != none }
		.agent_buffer { cx.adjustments.agent_buffer != none }
		.git_commit_buffer { cx.adjustments.git_commit_buffer != none }
		.markdown_preview { cx.adjustments.markdown_preview != none }
	}
	match kind {
		.buffer { cx.adjustments.buffer = none }
		.ui { cx.adjustments.ui = none }
		.agent_ui { cx.adjustments.agent_ui = none }
		.agent_buffer { cx.adjustments.agent_buffer = none }
		.git_commit_buffer { cx.adjustments.git_commit_buffer = none }
		.markdown_preview { cx.adjustments.markdown_preview = none }
	}
	cx.runtime.reset_font_size(kind)
	if had_adjustment { cx.runtime.refresh_windows() }
}

/// Increases or decreases the buffer font size based on the scroll delta,
/// without persisting the result in the settings.
/// This will be effective until the app is restarted.
pub fn adjust_buffer_font_size_for_scroll(delta ScrollDelta, mut cx App) {
	delta_y := match delta.kind {
		.pixels { delta.y }
		.lines { delta.y }
	}
	if delta_y > 0 {
		increase_buffer_font_size(mut cx)
	} else if delta_y < 0 {
		decrease_buffer_font_size(mut cx)
	}
}

/// Increases the buffer font size by 1 pixel, without persisting the result in the settings.
/// This will be effective until the app is restarted.
pub fn increase_buffer_font_size(mut cx App) { adjust_buffer_font_size(mut cx, 1) }

/// Decreases the buffer font size by 1 pixel, without persisting the result in the settings.
/// This will be effective until the app is restarted.
pub fn decrease_buffer_font_size(mut cx App) { adjust_buffer_font_size(mut cx, -1) }

fn adjust_buffer_font_size(mut cx App, amount f32) {
	current := cx.adjustments.buffer or { cx.settings.sizes.buffer }
	next := clamp_font_size(current + amount)
	cx.adjustments.buffer = next
	cx.runtime.set_buffer_font_size(next)
	cx.runtime.refresh_windows()
}
