// SPDX-License-Identifier: Apache-2.0
module appkitfieldexample

//! Shows that an AppKit control outside GPUI keeps keyboard input beside a native view.
//!
//! The window holds a `WKWebView` and, in its top right corner, an `NSTextView`
//! that GPUI knows nothing about. Click that field and type: the text goes into
//! it, and the line at the top says which of the three has keyboard input.
//!
//! A second after it opens, the example also gives the field keyboard input
//! itself and prints whether the field still had it half a second later.
// SAFETY: These are AppKit and WebKit classes used as documented, on
// the main thread.
// A text view takes keyboard input itself, where a text field
// would pass it to an editor that AppKit manages.
// SAFETY: The pointer is the live web view, which is in no view hierarchy.
// SAFETY: Attaching the web view put it in the GPUI window, whose
// content view is live, on the main thread.
// Keeps the field in the corner as the window resizes:
// `NSViewMinXMargin`, with `NSViewMaxYMargin` or `NSViewMinYMargin`.
// SAFETY: The field is live and in the window, on the main thread.
/// Which view the window's first responder is, or is inside.
// SAFETY: The views are live and in the window, on the main thread.
// SAFETY: `text` is nul-terminated, and `NSString` copies it.
