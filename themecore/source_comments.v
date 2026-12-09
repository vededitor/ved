module themecore

// Original Rust documentation and logic comments, retained verbatim.
//! # Theme
//!
//! This crate provides the theme system for Zed.
//!
//! ## Overview
//!
//! A theme is a collection of colors used to build a consistent appearance for UI components across the application.
/// The name of the default dark theme.
/// Defines window border radius for platforms that use client side decorations.
/// Defines window shadow size for platforms that use client side decorations.
/// Defines window border width for platforms that use client side decorations.
/// Styling helpers for elements that follow client-side window decorations.
/// Rounds each corner whose two adjacent edges are both untiled.
/// The appearance of the theme.
/// A light appearance.
/// A dark appearance.
/// Returns whether the appearance is light.
/// Which themes should be loaded. This is used primarily for testing.
/// Only load the base theme.
///
/// No user themes will be loaded.
/// Load all of the built-in themes.
/// Initialize the theme system with default themes.
///
/// This sets up the [`ThemeRegistry`], [`FontFamilyCache`], [`SystemAppearance`],
/// and [`GlobalTheme`] with the default dark theme. It does NOT load bundled
/// themes from JSON or integrate with settings — use `theme_settings::init` for that.
/// Implementing this trait allows accessing the active theme.
/// Returns the active theme.
/// The appearance of the system.
/// Initializes the [`SystemAppearance`] for the application.
/// Returns the global [`SystemAppearance`].
/// Returns a mutable reference to the global [`SystemAppearance`].
/// A theme family is a grouping of themes under a single name.
///
/// For example, the "One" theme family contains the "One Light" and "One Dark" themes.
///
/// It can also be used to package themes with many variants.
///
/// For example, the "Atelier" theme family contains "Cave", "Dune", "Estuary", "Forest", "Heath", etc.
/// The unique identifier for the theme family.
/// The name of the theme family. This will be displayed in the UI, such as when adding or removing a theme family.
/// The author of the theme family.
/// The [Theme]s in the family.
/// The color scales used by the themes in the family.
/// Note: This will be removed in the future.
/// A theme is the primary mechanism for defining the appearance of the UI.
/// The unique identifier for the theme.
/// The name of the theme.
/// The appearance of the theme (light or dark).
/// The colors and other styles for the theme.
/// Returns the [`SystemColors`] for the theme.
/// Returns the [`AccentColors`] for the theme.
/// Returns the [`PlayerColors`] for the theme.
/// Returns the [`ThemeColors`] for the theme.
/// Returns the [`SyntaxTheme`] for the theme.
/// Returns the [`StatusColors`] for the theme.
/// Returns the [`Appearance`] for the theme.
/// Returns the [`WindowBackgroundAppearance`] for the theme.
/// Darkens the color by reducing its lightness.
/// The resulting lightness is clamped to ensure it doesn't go below 0.0.
///
/// The first value darkens light appearance mode, the second darkens appearance dark mode.
///
/// Note: This is a tentative solution and may be replaced with a more robust color system.
/// Deserializes an icon theme from the given bytes.
/// The active theme.
/// Creates a new [`GlobalTheme`] with the given theme and icon theme.
/// Updates the active theme.
/// Updates the active icon theme.
/// Returns the active theme.
/// Returns the active icon theme.
