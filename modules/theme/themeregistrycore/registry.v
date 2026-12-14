// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/theme/src/registry.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module themeregistrycore

import modules.foundation.pathcomponents
import rand
import sync
import sync.arc
import x.json2

pub enum Appearance { light dark }

pub struct Theme implements IClone {
pub:
	name string
	appearance Appearance
	// The sibling theme module owns the complete color/style schema.
	payload string
}

pub struct ThemeFamily {
pub:
	themes []Theme
}

/// The metadata for a theme.
pub struct ThemeMeta implements IClone {
pub:
	/// The name of the theme.
	name string
	/// The appearance of the theme.
	appearance Appearance
}

pub struct DirectoryIcons implements IClone {
pub:
	collapsed ?string
	expanded ?string
}

pub struct IconDefinition implements IClone {
pub:
	path string
}

pub struct IconTheme implements IClone {
pub:
	id string
	name string
	appearance Appearance
	directory_icons DirectoryIcons
	named_directory_icons map[string]DirectoryIcons
	chevron_icons DirectoryIcons
	file_stems map[string]string
	file_suffixes map[string]string
	file_icons map[string]IconDefinition
}

pub struct IconThemeFamily {
pub:
	themes []IconTheme
}

pub const default_icon_theme_name = 'Zed (Default)'

// These typed values adapt the separate AssetSource and fallback/default-theme
// modules. Supply complete default mappings through new_with_defaults when
// attaching the real theme services. Registry algorithms do not replace them.
pub struct AssetSource {
pub:
	files map[string][]u8
}

pub struct Defaults {
pub:
	themes []Theme = [Theme{name: 'One Dark', appearance: .dark}]
	icon_theme IconTheme = IconTheme{name: default_icon_theme_name, appearance: .dark}
}

struct LoadedIconTheme {
	path string
	icons_root_dir string
	contents []u8
}

struct RegistryState implements Drop {
mut:
	lock sync.RwMutex
	themes map[string]arc.Arc[Theme]
	icon_themes map[string]arc.Arc[IconTheme]
	loaded_icon_theme []LoadedIconTheme
	/// Whether the extensions have been loaded yet.
	extensions_loaded bool
}

fn (mut state RegistryState) drop() {
	state.lock.destroy()
	// V custom Drop owns recursive destruction as well as the native lock.
	unsafe {
		state.themes.free()
		state.icon_themes.free()
		state.loaded_icon_theme.free()
	}
}

/// The registry for themes.
pub struct ThemeRegistry implements IClone {
	state arc.Arc[RegistryState]
	assets_source arc.Arc[AssetSource]
	defaults arc.Arc[Defaults]
}

// RwLock permits interior mutation of Arc-backed state. The cast remains
// private; every state access below holds the appropriate reader/writer lock.
fn (registry &'a ThemeRegistry) state_ref['a]() &'a RegistryState {
	return unsafe { &RegistryState(registry.state.get()) }
}

/// The global [`ThemeRegistry`].
///
/// This newtype exists for obtaining a unique [`TypeId`](std::any::TypeId) when
/// inserting the [`ThemeRegistry`] into the context as a global.
///
/// This should not be exposed outside of this module.
struct GlobalThemeRegistry {
mut:
	registry ThemeRegistry
}

fn (global &'a GlobalThemeRegistry) deref['a]() &'a ThemeRegistry { return &global.registry }
fn (mut global GlobalThemeRegistry) deref_mut() &ThemeRegistry { return &global.registry }

pub struct App {
mut:
	registries []GlobalThemeRegistry
}

/// Returns the global [`ThemeRegistry`].
pub fn global(app &App) ThemeRegistry {
	if app.registries.len == 0 { panic('ThemeRegistry global is not initialized') }
	return app.registries[0].deref().clone()
}

/// Returns the global [`ThemeRegistry`].
///
/// Inserts a default [`ThemeRegistry`] if one does not yet exist.
pub fn default_global(mut app App) ThemeRegistry {
	if app.registries.len == 0 { app.registries << GlobalThemeRegistry{registry: default_registry()} }
	return app.registries[0].deref_mut().clone()
}

/// Returns the global [`ThemeRegistry`] if it exists.
pub fn try_global(app &App) ?ThemeRegistry {
	if app.registries.len == 0 { return none }
	return app.registries[0].registry.clone()
}

/// Sets the global [`ThemeRegistry`].
pub fn set_global(assets AssetSource, mut app App) {
	app.registries = [GlobalThemeRegistry{registry: new(assets)}]
}

/// Returns the asset source used by this registry.
pub fn (registry &'a ThemeRegistry) assets['a]() &'a AssetSource { return registry.assets_source.get() }

/// Creates a new [`ThemeRegistry`] with the given [`AssetSource`].
pub fn new(assets AssetSource) ThemeRegistry { return new_with_defaults(assets, Defaults{}) }

pub fn new_with_defaults(assets AssetSource, defaults Defaults) ThemeRegistry {
	registry := ThemeRegistry{
		state: arc.new(RegistryState{})
		assets_source: arc.new(assets)
		defaults: arc.new(defaults)
	}
	// We're loading the Zed default theme, as we need a theme to be loaded
	// for tests.
	mut themes := []Theme{}
	for theme in registry.defaults.get().themes { themes << theme.clone() }
	registry.insert_theme_families([ThemeFamily{themes: themes}])
	mut state := registry.state_ref()
	state.lock.lock()
	default_theme := registry.defaults.get().icon_theme.clone()
	state.icon_themes[default_theme.name.clone()] = arc.new(default_theme)
	state.lock.unlock()
	return registry
}

/// Returns whether the extensions have been loaded.
pub fn (registry &ThemeRegistry) extensions_loaded() bool {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	return state.extensions_loaded
}

/// Sets the flag indicating that the extensions have loaded.
pub fn (registry &ThemeRegistry) set_extensions_loaded() {
	mut state := registry.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	state.extensions_loaded = true
	state.loaded_icon_theme.clear()
}

/// Inserts the given theme families into the registry.
pub fn (registry &ThemeRegistry) insert_theme_families(families []ThemeFamily) {
	for family in families { registry.insert_themes(family.themes.clone()) }
}

/// Inserts the given themes into the registry.
pub fn (registry &ThemeRegistry) insert_themes(themes []Theme) {
	mut state := registry.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	for theme in themes { state.themes[theme.name.clone()] = arc.new(theme.clone()) }
}

/// Removes the themes with the given names from the registry.
pub fn (registry &ThemeRegistry) remove_user_themes(names &[]string) {
	mut state := registry.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	for name in *names { state.themes.delete(name) }
}

/// Removes all themes from the registry.
pub fn (registry &ThemeRegistry) clear() {
	mut state := registry.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	state.themes.clear()
}

/// Returns the names of all themes in the registry.
pub fn (registry &ThemeRegistry) list_names() []string {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	mut names := state.themes.keys()
	names.sort()
	return names
}

/// Returns the metadata of all themes in the registry.
pub fn (registry &ThemeRegistry) list() []ThemeMeta {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	mut result := []ThemeMeta{}
	for _, theme in state.themes {
		result << ThemeMeta{name: theme.get().name.clone(), appearance: theme.get().appearance}
	}
	return result
}

/// Returns the theme with the given name.
pub fn (registry &ThemeRegistry) get(name &string) !arc.Arc[Theme] {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	if *name !in state.themes { return error('theme not found: ${*name}') }
	return state.themes[*name].clone()
}

/// Returns the default icon theme.
pub fn (registry &ThemeRegistry) default_icon_theme() !arc.Arc[IconTheme] {
	return registry.get_icon_theme(&default_icon_theme_name)
}

/// Returns the metadata of all icon themes in the registry.
pub fn (registry &ThemeRegistry) list_icon_themes() []ThemeMeta {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	mut result := []ThemeMeta{}
	for _, theme in state.icon_themes {
		result << ThemeMeta{name: theme.get().name.clone(), appearance: theme.get().appearance}
	}
	return result
}

/// Returns the icon theme with the specified name.
pub fn (registry &ThemeRegistry) get_icon_theme(name &string) !arc.Arc[IconTheme] {
	mut state := registry.state_ref()
	state.lock.rlock()
	defer { state.lock.runlock() }
	if *name !in state.icon_themes { return error('icon theme not found: ${*name}') }
	return state.icon_themes[*name].clone()
}

/// Removes the icon themes with the given names from the registry.
pub fn (registry &ThemeRegistry) remove_icon_themes(names &[]string) {
	mut state := registry.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	if names.len > 0 { state.loaded_icon_theme.clear() }
	for name in *names { state.icon_themes.delete(name) }
}

fn native_path_style() pathcomponents.PathStyle {
	$if windows { return .windows } $else { return .unix }
}

fn resolve_path(root &string, path string) string {
	// Rust PathBuf::join preserves literal Unix backslashes and noncanonical
	// components, and handles Windows rooted/drive-relative paths distinctly.
	return pathcomponents.styled_push(root, &path, native_path_style())
}

fn paths_equal(left &string, right &string) bool {
	mut a := pathcomponents.new_components(native_path_style(), left)
	mut b := pathcomponents.new_components(native_path_style(), right)
	for {
		first := a.next() or { return b.next() == none }
		second := b.next() or { return false }
		if !first.equal(&second) { return false }
	}
	return true
}

fn resolve_optional(root &string, path ?string) ?string {
	if value := path { return resolve_path(root, value) }
	return none
}

fn resolve_directory(root &string, icons &DirectoryIcons) DirectoryIcons {
	return DirectoryIcons{
		collapsed: resolve_optional(root, icons.collapsed)
		expanded: resolve_optional(root, icons.expanded)
	}
}

/// Loads the icon theme from the icon theme family and adds it to the registry.
///
/// The `icons_root_dir` parameter indicates the root directory from which
/// the relative paths to icons in the theme should be resolved against.
pub fn (registry &ThemeRegistry) load_icon_theme(path &string, icons_root_dir &string, contents []u8) ! {
	mut state := registry.state_ref()
	state.lock.rlock()
	cached := state.loaded_icon_theme.len == 1 && paths_equal(&state.loaded_icon_theme[0].path, path)
		&& paths_equal(&state.loaded_icon_theme[0].icons_root_dir, icons_root_dir)
		&& state.loaded_icon_theme[0].contents == contents
	state.lock.runlock()
	if cached { return }
	family := json2.decode[IconThemeFamily](contents.bytestr())!
	defaults := &registry.defaults.get().icon_theme
	state.lock.lock()
	defer { state.lock.unlock() }
	for theme in family.themes {
		mut file_stems := defaults.file_stems.clone()
		for key, value in theme.file_stems { file_stems[key.clone()] = value.clone() }
		mut file_suffixes := defaults.file_suffixes.clone()
		for key, value in theme.file_suffixes { file_suffixes[key.clone()] = value.clone() }
		mut named := map[string]DirectoryIcons{}
		for key, value in defaults.named_directory_icons { named[key.clone()] = value.clone() }
		for key, value in theme.named_directory_icons { named[key.clone()] = resolve_directory(icons_root_dir, &value) }
		mut file_icons := map[string]IconDefinition{}
		for key, icon in theme.file_icons {
			file_icons[key.clone()] = IconDefinition{path: resolve_path(icons_root_dir, icon.path.clone())}
		}
		icon_theme := IconTheme{
			id: rand.uuid_v4()
			name: theme.name.clone()
			appearance: theme.appearance
			directory_icons: resolve_directory(icons_root_dir, &theme.directory_icons)
			named_directory_icons: named
			chevron_icons: resolve_directory(icons_root_dir, &theme.chevron_icons)
			file_stems: file_stems
			file_suffixes: file_suffixes
			file_icons: file_icons
		}
		state.icon_themes[icon_theme.name.clone()] = arc.new(icon_theme)
	}
	if state.extensions_loaded {
		state.loaded_icon_theme.clear()
	} else {
		state.loaded_icon_theme = [LoadedIconTheme{path: path.clone(), icons_root_dir: icons_root_dir.clone(), contents: contents}]
	}
}

pub fn default_registry() ThemeRegistry { return new(AssetSource{}) }
