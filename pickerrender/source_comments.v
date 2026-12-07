// SPDX-License-Identifier: GPL-3.0-or-later
module pickerrender

// Exact comment inventory from the pinned Rust production source.
// toggle between BelowForced and Right based on whether it'd clamp if
// horizontal
// render sideways based on bounds
// The border, background and rounding wrap the whole picker (results and
// preview together). When there's a preview, clip the contents so its
// corners follow the rounded border. Avoid clipping otherwise, so a
// documentation aside (which is positioned outside the picker) isn't cut
// off.
/// The multi-select toggle is picker-owned so it can reflect the mode,
/// which delegates don't know about.
// Only render the aside once we have bounds to avoid flicker
