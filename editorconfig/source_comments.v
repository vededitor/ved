// SPDX-License-Identifier: GPL-3.0-or-later
module editorconfig

// Original production comment ledger, in pinned-source order.

// Rust source line 32
/// called by the Element so we know what style we were most recently rendered with.

// Rust source line 34
// We intentionally do not inform the display map about the minimap style

// Rust source line 35
// so that wrapping is not recalculated and stays consistent for the editor

// Rust source line 36
// and its linked minimap.

// Rust source line 163
/// Normally the text in full mode and auto height editors is padded on the

// Rust source line 164
/// left side by roughly half a character width for improved hit testing.

// Rust source line 165
///

// Rust source line 166
/// Use this method to disable this for cases where this is not wanted (e.g.

// Rust source line 167
/// if you want to align the editor text with some other text above or below)

// Rust source line 168
/// or if you want to add this padding to single-line editors.

// Rust source line 266
// Called by the element. This method is not designed to be called outside of the editor

// Rust source line 267
// element's layout code because it does not notify when rewrapping is computed synchronously.
