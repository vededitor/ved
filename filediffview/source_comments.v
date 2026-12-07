// SPDX-License-Identifier: GPL-3.0-or-later
module filediffview

// Exact production comment inventory from the pinned Rust source.
// Rust line 1
//! FileDiffView provides a UI for displaying differences between two buffers.
// Rust line 150
// The buffers' languages may load after the diff was built, e.g. when
// Rust line 151
// opening the view on startup via `zed --diff`. Propagate them to the
// Rust line 152
// base text buffer, which the split view's left-hand side displays.
