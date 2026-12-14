// SPDX-License-Identifier: GPL-3.0-or-later
module uitypography

/// Extends [`gpui::Styled`] with typography-related styling methods.
/// Sets the font family to the buffer font.
/// Sets the font family to the UI font.
/// Sets the text size using a [`TextSize`].
/// The large size for UI text.
///
/// `1rem` or `16px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
///
/// Use `text_ui` for regular-sized text.
/// The default size for UI text.
///
/// `0.825rem` or `14px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
///
/// Use `text_ui_sm` for smaller text.
/// The small size for UI text.
///
/// `0.75rem` or `12px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
///
/// Use `text_ui` for regular-sized text.
/// The extra small size for UI text.
///
/// `0.625rem` or `10px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
///
/// Use `text_ui` for regular-sized text.
/// The font size for buffer text.
///
/// Retrieves the default font size, or the user's custom font size if set.
///
/// This should only be used for text that is displayed in a buffer,
/// or other places that text needs to match the user's buffer font size.
/// A utility for getting the size of various semantic text sizes.
/// The default size for UI text.
///
/// `0.825rem` or `14px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
/// The large size for UI text.
///
/// `1rem` or `16px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
/// The small size for UI text.
///
/// `0.75rem` or `12px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
/// The extra small size for UI text.
///
/// `0.625rem` or `10px` at the default scale of `1rem` = `16px`.
///
/// Note: The absolute size of this text will change based on a user's `ui_scale` setting.
/// The `ui_font_size` set by the user.
/// The `buffer_font_size` set by the user.
// TODO: The terminal settings will need to be passed to
// ThemeSettings before we can enable this.
//// The `terminal.font_size` set by the user.
// Terminal,
/// Returns the text size in rems.
/// The size of a [`Headline`] element
///
/// Defaults to a Major Second scale.
/// An extra small headline - `~14px` @16px/rem
/// A small headline - `16px` @16px/rem
/// A medium headline - `~18px` @16px/rem
/// A large headline - `~20px` @16px/rem
/// An extra large headline - `~22px` @16px/rem
/// Returns the headline size in rems.
/// Returns the line height for the headline size.
/// A headline element, used to emphasize some text and
/// create a visual hierarchy.
/// Create a new headline element.
/// Set the size of the headline.
/// Set the color of the headline.
