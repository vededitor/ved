// SPDX-License-Identifier: GPL-3.0-or-later
module themeselector

// Original production commentary; executable translations live beside this file.
// Rust source line 26
// /// Reloads all themes from disk.
// Rust source line 131
// /// The theme that was selected before the `ThemeSelector` menu was opened.
// Rust source line 132
// ///
// Rust source line 133
// /// We use this to return back to theme that was set if the user dismisses the menu.
// Rust source line 135
// /// The current system appearance.
// Rust source line 137
// /// The id of the original theme in the list of themes.
// Rust source line 138
// /// Using `Option<usize>` instead of `usize` because it's possible that the
// Rust source line 139
// /// original theme is not present in the list of themes when it is first
// Rust source line 140
// /// built, depending on the provided `themes_filter`. For example, when a
// Rust source line 141
// /// theme is installed, the `themes_filter` is set to the new theme names
// Rust source line 142
// /// and, if we used `unwrap_or(0)` as a fallback, the first theme in the
// Rust source line 143
// /// list would be shown as "active".
// Rust source line 145
// /// The currently selected new theme.
// Rust source line 177
// // Sort by dark vs light, then by name.
// Rust source line 200
// // The current theme is likely in this list, so default to first showing that.
// Rust source line 213
// // Start with the original theme.
// Rust source line 260
// // Update the global (in-memory) theme settings.
// Rust source line 274
// /// Overrides the global (in-memory) theme settings.
// Rust source line 275
// ///
// Rust source line 276
// /// Note that this does **not** update the user's `settings.json` file (see the
// Rust source line 277
// /// [`ThemeSelectorDelegate::confirm`] method and [`theme_settings::set_theme`] function).
// Rust source line 291
// // Override the currently selected static theme.
// Rust source line 296
// // If the current theme selection is dynamic, then only override the global setting for the
// Rust source line 297
// // specific mode (light or dark).
// Rust source line 323
// // The theme selection mode changed while selecting new themes (someone edited the settings
// Rust source line 324
// // file on disk while we had the dialogue open), so don't do anything.
// Rust source line 331
// /// Helper function for determining the new [`ThemeAppearanceMode`] for the new theme.
// Rust source line 332
// ///
// Rust source line 333
// /// If the the original theme mode was [`System`] and the new theme's appearance matches the system
// Rust source line 334
// /// appearance, we don't need to change the mode setting.
// Rust source line 335
// ///
// Rust source line 336
// /// Otherwise, we need to change the mode in order to see the new theme.
// Rust source line 337
// ///
// Rust source line 338
// /// [`System`]: ThemeAppearanceMode::System
// Rust source line 351
// /// Helper function for updating / displaying the [`ThemeSelection`] while using the theme selector.
// Rust source line 352
// ///
// Rust source line 353
// /// We want to retain the alternate theme selection of the original settings (before the menu was
// Rust source line 354
// /// opened), not the currently selected theme (which likely has changed multiple times while the
// Rust source line 355
// /// menu has been open).
// Rust source line 496
// // Preserve the previously selected theme when the filter yields no results.
