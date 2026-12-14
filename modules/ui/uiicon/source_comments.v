// SPDX-License-Identifier: GPL-3.0-or-later
// Production comments from crates/ui/src/components/icon.rs.
module uiicon

// Rust line 26
/// Returns a new [`AnyIcon`] after applying the given mapping function

// Rust line 27
/// to the contained [`Icon`].

// Rust line 59
/// 10px

// Rust line 61
/// 12px

// Rust line 63
/// 14px

// Rust line 66
/// 16px

// Rust line 68
/// 48px

// Rust line 85
/// Returns the individual components of the square that contains this [`IconSize`].

// Rust line 86
///

// Rust line 87
/// The returned tuple contains:

// Rust line 88
///   1. The length of one side of the square

// Rust line 89
///   2. The padding of one side of the square

// Rust line 98
// TODO: Wire into dynamic spacing

// Rust line 105
/// Returns the length of a side of the square that contains this [`IconSize`], with padding.

// Rust line 133
/// The source of an icon.

// Rust line 136
/// An SVG embedded in the Zed binary.

// Rust line 138
/// An image file located at the specified path.

// Rust line 139
///

// Rust line 140
/// Currently our SVG renderer is missing support for rendering polychrome SVGs.

// Rust line 141
///

// Rust line 142
/// In order to support icon themes, we render the icons as images instead.

// Rust line 144
/// An SVG not embedded in the Zed binary.

// Rust line 170
/// Create an icon from a path. Uses a heuristic to determine if it's embedded or external:

// Rust line 171
/// - Paths starting with "icons/" are treated as embedded SVGs

// Rust line 172
/// - Other paths are treated as external raster images (from icon themes)

// Rust line 217
/// Sets the color used while the enclosing unnamed (`""`) group is hovered,

// Rust line 218
/// such as the one set up by [`crate::ButtonLike`].

// Rust line 219
///

// Rust line 220
/// Not to be exposed outside of the `ui` crate.

// Rust line 226
/// Sets a custom size for the icon, in [`Rems`].

// Rust line 227
///

// Rust line 228
/// Not to be exposed outside of the `ui` crate.

// Rust line 241
/// Has no effect on icons loaded from raster image files.
