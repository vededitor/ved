// Original logic/documentation comments, preserved with Rust source line numbers.
module themesettingscore

// Rust source line 37
/// Customizable settings for the UI and theme system.
// Rust source line 40
/// The UI font size. Determines the size of text in the UI,
// Rust source line 41
/// as well as the size of a [gpui::Rems] unit.
// Rust source line 42
///
// Rust source line 43
/// Changing this will impact the size of all UI elements.
// Rust source line 45
/// The font used for UI elements.
// Rust source line 47
/// The font size used for buffers, and the terminal.
// Rust source line 48
///
// Rust source line 49
/// The terminal font size can be overridden using it's own setting.
// Rust source line 51
/// The font used for buffers, and the terminal.
// Rust source line 52
///
// Rust source line 53
/// The terminal font family can be overridden using it's own setting.
// Rust source line 55
/// The agent UI font family. Determines the family of response text in the agent panel.
// Rust source line 56
/// Falls back to the UI font family if unset.
// Rust source line 58
/// The agent font size. Determines the size of text in the agent panel. Falls back to the UI font size if unset.
// Rust source line 60
/// The agent buffer font family. Determines the family of user messages in the agent panel.
// Rust source line 61
/// Falls back to the buffer font family if unset.
// Rust source line 63
/// The agent buffer font size. Determines the size of user messages in the agent panel.
// Rust source line 66
/// The font family to use for rendering in the markdown preview.
// Rust source line 67
/// Falls back to the UI font family if unset.
// Rust source line 69
/// The font family to use for code in the markdown preview.
// Rust source line 70
/// Falls back to the buffer font family if unset.
// Rust source line 72
/// The font size to use for rendering in the markdown preview.
// Rust source line 73
/// Falls back to the UI font size if unset.
// Rust source line 75
/// The theme to use for the markdown preview.
// Rust source line 76
/// Falls back to the main editor theme if unset.
// Rust source line 78
/// The font family used for Mermaid diagrams.
// Rust source line 79
/// Falls back to the UI font family if unset.
// Rust source line 81
/// The font weight for headings in the markdown preview.
// Rust source line 83
/// The line height for buffers, and the terminal.
// Rust source line 84
///
// Rust source line 85
/// Changing this may affect the spacing of some UI elements.
// Rust source line 86
///
// Rust source line 87
/// The terminal font family can be overridden using it's own setting.
// Rust source line 89
/// The current theme selection.
// Rust source line 91
/// Manual overrides for the active theme.
// Rust source line 92
///
// Rust source line 93
/// Note: This setting is still experimental. See [this tracking issue](https://github.com/zed-industries/zed/issues/18078)
// Rust source line 95
/// Manual overrides per theme
// Rust source line 97
/// The current icon theme selection.
// Rust source line 99
/// The density of the UI.
// Rust source line 100
/// Note: This setting is still experimental. See [this tracking issue](
// Rust source line 102
/// The amount of fading applied to unnecessary code.
// Rust source line 106
/// Returns the name of the default theme for the given [`Appearance`].
// Rust source line 124
/// In-memory override for the UI font size in the agent panel.
// Rust source line 130
/// In-memory override for the buffer font size in the agent panel.
// Rust source line 141
/// In-memory override for the markdown preview font size.
// Rust source line 147
/// Represents the selection of a theme, which can be either static or dynamic.
// Rust source line 151
/// A static theme selection, represented by a single theme name.
// Rust source line 153
/// A dynamic theme selection, which can change based the [ThemeMode].
// Rust source line 155
/// The mode used to determine which theme to use.
// Rust source line 158
/// The theme to use for light mode.
// Rust source line 160
/// The theme to use for dark mode.
// Rust source line 177
/// Returns the theme name for the selected [ThemeMode].
// Rust source line 192
/// Returns the [ThemeMode] for the [ThemeSelection].
// Rust source line 201
/// Represents the selection of an icon theme, which can be either static or dynamic.
// Rust source line 204
/// A static icon theme selection, represented by a single icon theme name.
// Rust source line 206
/// A dynamic icon theme selection, which can change based on the [`ThemeMode`].
// Rust source line 208
/// The mode used to determine which theme to use.
// Rust source line 210
/// The icon theme to use for light mode.
// Rust source line 212
/// The icon theme to use for dark mode.
// Rust source line 229
/// Returns the icon theme name based on the given [`Appearance`].
// Rust source line 244
/// Returns the [`ThemeMode`] for the [`IconThemeSelection`].
// Rust source line 253
/// Sets the theme for the given appearance to the theme with the specified name.
// Rust source line 254
///
// Rust source line 255
/// The caller should make sure that the [`Appearance`] matches the theme associated with the name.
// Rust source line 256
///
// Rust source line 257
/// If the current [`ThemeAppearanceMode`] is set to [`System`] and the user's system [`Appearance`]
// Rust source line 258
/// is different than the new theme's [`Appearance`], this function will update the
// Rust source line 259
/// [`ThemeAppearanceMode`] to the new theme's appearance in order to display the new theme.
// Rust source line 260
///
// Rust source line 261
/// [`System`]: ThemeAppearanceMode::System
// Rust source line 295
/// Sets the icon theme for the given appearance to the icon theme with the specified name.
// Rust source line 320
/// Sets the mode for the theme.
// Rust source line 378
/// Returns the buffer font size.
// Rust source line 387
/// Returns the UI font size.
// Rust source line 396
/// Returns the agent panel font size. Falls back to the UI font size if unset.
// Rust source line 411
/// Returns the agent panel buffer font size.
// Rust source line 434
/// Returns the font family to use in the markdown preview,
// Rust source line 435
/// falling back to the UI font family when unset.
// Rust source line 442
/// Returns the font family to use for code in the markdown preview,
// Rust source line 443
/// falling back to the buffer font family when unset.
// Rust source line 450
/// Returns the font family to use for Mermaid diagrams,
// Rust source line 451
/// falling back to the UI font family when unset.
// Rust source line 458
/// Returns the font weight to use for headings in the markdown preview.
// Rust source line 463
/// Returns the markdown preview font size.
// Rust source line 464
///
// Rust source line 465
/// Note: the fallback deliberately uses `self.ui_font_size` instead of `ui_font_size(cx)`,
// Rust source line 466
/// so that temporary UI zoom does not also resize the markdown preview.
// Rust source line 475
/// Returns the buffer font size, read from the settings.
// Rust source line 476
///
// Rust source line 477
/// The real buffer font size is stored in-memory, to support temporary font size changes.
// Rust source line 478
/// Use [`Self::buffer_font_size`] to get the real font size.
// Rust source line 483
/// Returns the UI font size, read from the settings.
// Rust source line 484
///
// Rust source line 485
/// The real UI font size is stored in-memory, to support temporary font size changes.
// Rust source line 486
/// Use [`Self::ui_font_size`] to get the real font size.
// Rust source line 491
/// Returns the agent font size, read from the settings.
// Rust source line 492
///
// Rust source line 493
/// The real agent font size is stored in-memory, to support temporary font size changes.
// Rust source line 494
/// Use [`Self::agent_ui_font_size`] to get the real font size.
// Rust source line 499
/// Returns the agent buffer font size, read from the settings.
// Rust source line 500
///
// Rust source line 501
/// The real agent buffer font size is stored in-memory, to support temporary font size changes.
// Rust source line 502
/// Use [`Self::agent_buffer_font_size`] to get the real font size.
// Rust source line 511
/// Returns the markdown preview font size, read from the settings.
// Rust source line 512
///
// Rust source line 513
/// The real markdown preview font size is stored in-memory, to support temporary
// Rust source line 514
/// font size changes. Use [`Self::markdown_preview_font_size`] to get the real font size.
// Rust source line 519
/// Returns the buffer's line height.
// Rust source line 524
/// Applies the theme overrides, if there are any, to the current theme.
// Rust source line 564
/// Observe changes to the adjusted buffer font size.
// Rust source line 572
/// Gets the font size, adjusted by the difference between the current buffer font size and the one set in the settings.
// Rust source line 585
/// Adjusts the buffer font size, without persisting the result in the settings.
// Rust source line 586
/// This will be effective until the app is restarted.
// Rust source line 596
/// Resets the buffer font size to the default value.
// Rust source line 616
/// Sets the adjusted UI font size.
// Rust source line 626
/// Resets the UI font size to the default value.
// Rust source line 634
/// Sets the adjusted font size of agent responses in the agent panel.
// Rust source line 644
/// Resets the agent response font size in the agent panel to the default value.
// Rust source line 652
/// Sets the adjusted font size of user messages in the agent panel.
// Rust source line 662
/// Resets the user message font size in the agent panel to the default value.
// Rust source line 686
/// Sets the adjusted font size of the markdown preview.
// Rust source line 696
/// Resets the markdown preview font size to the default value.
// Rust source line 704
/// Ensures font size is within the valid range.
