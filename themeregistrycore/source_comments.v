// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger for the pinned source.
module themeregistrycore

/// The metadata for a theme.
/// The name of the theme.
/// The appearance of the theme.
/// An error indicating that the theme with the given name was not found.
/// An error indicating that the icon theme with the given name was not found.
/// The global [`ThemeRegistry`].
///
/// This newtype exists for obtaining a unique [`TypeId`](std::any::TypeId) when
/// inserting the [`ThemeRegistry`] into the context as a global.
///
/// This should not be exposed outside of this module.
/// Whether the extensions have been loaded yet.
/// The registry for themes.
/// Returns the global [`ThemeRegistry`].
/// Returns the global [`ThemeRegistry`].
///
/// Inserts a default [`ThemeRegistry`] if one does not yet exist.
/// Returns the global [`ThemeRegistry`] if it exists.
/// Sets the global [`ThemeRegistry`].
/// Returns the asset source used by this registry.
/// Creates a new [`ThemeRegistry`] with the given [`AssetSource`].
// We're loading the Zed default theme, as we need a theme to be loaded
// for tests.
/// Returns whether the extensions have been loaded.
/// Sets the flag indicating that the extensions have loaded.
/// Inserts the given theme families into the registry.
/// Registers theme families for use in tests.
/// Registers icon themes for use in tests.
/// Inserts the given themes into the registry.
/// Removes the themes with the given names from the registry.
/// Removes all themes from the registry.
/// Returns the names of all themes in the registry.
/// Returns the metadata of all themes in the registry.
/// Returns the theme with the given name.
/// Returns the default icon theme.
/// Returns the metadata of all icon themes in the registry.
/// Returns the icon theme with the specified name.
/// Removes the icon themes with the given names from the registry.
/// Loads the icon theme from the icon theme family and adds it to the registry.
///
/// The `icons_root_dir` parameter indicates the root directory from which
/// the relative paths to icons in the theme should be resolved against.
