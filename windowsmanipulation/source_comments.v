// SPDX-License-Identifier: GPL-3.0-or-later
module windowsmanipulation

// Source comment ledger (exact Rust wording; executable adaptations are documented separately).
// Rust source line 16: /// Default viewport size in pixels. The actual content size doesn't matter
// Rust source line 17: /// because we're using the viewport only for gesture recognition, not for
// Rust source line 18: /// visual output.
// Rust source line 218: // A new gesture interrupted inertia, so end the old sequence.
// Rust source line 226: // Reset the content transform so the viewport is ready for the next gesture.
// Rust source line 227: // ZoomToRect triggers a second RUNNING -> READY cycle, so prevent an infinite loop here.
// Rust source line 269: // Get the 6-element content transform: [scale, 0, 0, scale, tx, ty]
// Rust source line 298: // Direct Manipulation reports both translation and scale in every content update.
// Rust source line 299: // Translation values can shift during a pinch due to the zoom center shifting.
// Rust source line 300: // We classify each gesture as either scroll or pinch and only emit one type of event.
// Rust source line 301: // We allow Scroll -> Pinch (a pinch can start with a small pan) but not the reverse.
