// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments from the pinned Rust source.
module threaditem

// Rust source line 114
/// Renders the given character in place of the icon. Takes precedence over
// Rust source line 115
/// [`Self::icon`] and [`Self::custom_icon_from_external_svg`].
// Rust source line 249
// The fade gradient paints a solid color over the title to blend it into
// Rust source line 250
// the row background, but a transparent window has no opaque surface to
// Rust source line 251
// fade into, so it renders as a visible patch; truncate the title instead.
// Rust source line 491
// Icon Spacing
// Rust source line 542
// When only the branch is shown, lead with a branch icon;
// Rust source line 543
// otherwise keep the worktree icon (which "covers" both the
// Rust source line 544
// worktree and any accompanying branch).
