// SPDX-License-Identifier: GPL-3.0-or-later
// Preserved production comments from the pinned Rust source; V adaptations
// are placed next to the corresponding implementation.
module uilabellike

// Rust source line 5:
/// Sets the size of a label

// Rust source line 8:
/// The default size of a label.

// Rust source line 11:
/// The large size of a label.

// Rust source line 13:
/// The small size of a label.

// Rust source line 15:
/// The extra small size of a label.

// Rust source line 17:
/// An arbitrary custom size specified in rems.

// Rust source line 21:
/// Sets the line height of a label

// Rust source line 24:
/// The default line height style of a label,

// Rust source line 25:
/// set by either the UI's default line height,

// Rust source line 26:
/// or the developer's default buffer line height.

// Rust source line 29:
/// Sets the line height to 1.

// Rust source line 33:
/// A common set of traits all labels must implement.

// Rust source line 35:
/// Sets the size of the label using a [`LabelSize`].

// Rust source line 38:
/// Sets the font weight of the label.

// Rust source line 41:
/// Sets the line height style of the label using a [`LineHeightStyle`].

// Rust source line 44:
/// Sets the color of the label using a [`Color`].

// Rust source line 47:
/// Sets the strikethrough property of the label.

// Rust source line 50:
/// Sets the italic property of the label.

// Rust source line 53:
/// Sets the underline property of the label

// Rust source line 56:
/// Sets the alpha property of the label, overwriting the alpha value of the color.

// Rust source line 59:
/// Truncates overflowing text with an ellipsis (`…`) at the end if needed.

// Rust source line 62:
/// Sets the label to render as a single line.

// Rust source line 65:
/// Sets the font to the buffer's

// Rust source line 68:
/// Styles the label to look like inline code.

// Rust source line 72:
/// A label-like element that can be used to create a custom label when

// Rust source line 73:
/// prebuilt labels are not sufficient. Use this sparingly, as it is

// Rust source line 74:
/// unconstrained and may make the UI feel less consistent.

// Rust source line 75:
///

// Rust source line 76:
/// This is also used to build the prebuilt labels.

// Rust source line 102:
/// Creates a new, fully custom label.

// Rust source line 103:
/// Prefer using [`Label`] or [`HighlightedLabel`] where possible.

// Rust source line 124:
// Style methods.

// Rust source line 134:
/// Truncates overflowing text with an ellipsis (`…`) at the start if needed.

// Rust source line 140:
/// Truncates overflowing text with an ellipsis (`…`) in the middle if needed.

// Rust source line 141:
/// Preserves the start and end of the text. Useful for filenames.

// Rust source line 147:
/// Wraps the text and truncates it with an ellipsis (`…`) at the end of

// Rust source line 148:
/// the last visible line if it exceeds the given number of lines.

// Rust source line 150:
// `line_clamp` alone hard-cuts the text; the ellipsis on the last

// Rust source line 151:
// visible line is only rendered when a text overflow style is set.

// Rust source line 198:
/// Truncates overflowing text with an ellipsis (`…`) at the end if needed.

