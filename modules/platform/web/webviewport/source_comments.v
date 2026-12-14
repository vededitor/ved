// SPDX-License-Identifier: GPL-3.0-or-later
// Exact upstream production comments; translated explanations accompany the implementation.
module webviewport

// Rust source line 1
// //! Browser viewport and safe-area frame snapshots in canvas coordinates.
// Rust source line 2
// //!
// Rust source line 3
// //! Browser geometry is sampled before rendering, never by geometry getters.
// Rust source line 4
// //! Safe-area padding is resolved by CSS so display cutouts use the browser's
// Rust source line 5
// //! own environment values rather than device-specific assumptions.
// Rust source line 17
// /// The layout viewport as it was before a software keyboard could open.
// Rust source line 18
// ///
// Rust source line 19
// /// Browsers disagree on what a keyboard resizes: Safari shrinks only the
// Rust source line 20
// /// visual viewport, while Chrome on iOS and `interactive-widget=
// Rust source line 21
// /// resizes-content` shrink the layout viewport with it, and a canvas sized
// Rust source line 22
// /// to the page along with that. Holding the canvas at its keyboard-free
// Rust source line 23
// /// height makes every browser report the keyboard the same way: as the part
// Rust source line 24
// /// of the canvas the visual viewport no longer shows.
// Rust source line 25
// ///
// Rust source line 26
// /// The page gives no other signal, so anything else that shortens the layout
// Rust source line 27
// /// at the same width while held, such as entering split-screen, also reads as
// Rust source line 28
// /// a keyboard until the hold ends.
// Rust source line 32
// /// The inline canvas height to restore on release.
// Rust source line 34
// /// When set, the hold ends once the layout is back at its held height,
// Rust source line 35
// /// or at this `Date.now()` time if it never gets there.
// Rust source line 39
// /// How long a released hold waits for the closing keyboard to give the
// Rust source line 40
// /// layout its height back. Only reached when something other than the
// Rust source line 41
// /// keyboard shortened the layout, which would otherwise hold forever.
// Rust source line 65
// // Separate boxes detect redistribution between edges even when the
// Rust source line 66
// // total inset, and therefore a single combined probe's size, is unchanged.
// Rust source line 86
// // A keyboard only ever makes the layout shorter at the same
// Rust source line 87
// // width. Anything else is a rotation or a window resize, or a
// Rust source line 88
// // hold taken while a keyboard was still up: measure again.
// Rust source line 113
// // VisualViewport offsets and getBoundingClientRect share layout CSS
// Rust source line 114
// // coordinates. Multiplying by the pinch scale here would incorrectly
// Rust source line 115
// // expand the visible rectangle back to its unzoomed size.
// Rust source line 145
// /// Keeps the canvas at its current height while a software keyboard may
// Rust source line 146
// /// be open, until [`Self::release_canvas_height`].
// Rust source line 157
// // Still held, or the keyboard is still closing: the held
// Rust source line 158
// // height predates it, where a fresh measurement would not.
// Rust source line 183
// /// Ends the hold once the keyboard has closed.
// Rust source line 184
// ///
// Rust source line 185
// /// Releasing at once would resize the canvas to the page a still-closing
// Rust source line 186
// /// keyboard has shrunk, and a hold retaken before it finished closing
// Rust source line 187
// /// would measure that page as keyboard-free.
// Rust source line 204
// /// Sets the canvas's own height, which a hold in progress restores to.
// Rust source line 214
// /// The height a docked software keyboard takes from the page.
// Rust source line 215
// ///
// Rust source line 216
// /// Floating and split keyboards overlay the page and read as zero.
// Rust source line 217
// /// Returns `None` when a pinch zoom makes the visual viewport say nothing
// Rust source line 218
// /// about a keyboard.
// Rust source line 250
// // A CSP that blocks inline styles still allows per-property CSSOM writes.
