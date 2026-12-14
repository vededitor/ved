// SPDX-License-Identifier: Apache-2.0
module iosplatform

// Source comments retained in full; native boundaries are documented next to the adapters.
//! iOS Platform implementation.
//!
//! This implements the Platform trait for iOS using UIKit.
//! Key differences from macOS:
//! - Uses UIApplication instead of NSApplication
//! - No menu bar (iOS apps don't have traditional menus)
//! - No windowed mode (iOS apps are always fullscreen on their display)
//! - Touch-based input instead of mouse
//! - System keyboard handling differs significantly
// Match UIScreen enumeration, including displays without a connected scene.
// UIKit may deliver these synchronously. Defer entering GPUI until the
// current native callback has unwound, as with thermal notifications.
// Screen enumeration is independent of our single connected scene.
// Legacy hosts can create a GPUI window without supplying a scene.
/// A simple iOS keyboard layout.
// iOS apps cannot programmatically quit - they can only be terminated by the user
// or the system. We can suspend to background though.
// iOS apps cannot restart themselves
// iOS apps cannot hide themselves
// Not applicable on iOS
// Not applicable on iOS
// iOS typically has one active window
// This would need to track the current key window
// URL schemes on iOS are registered in Info.plist, not programmatically
// iOS doesn't have a file manager like Finder
// Would use UIDocumentInteractionController or UIActivityViewController
// UIKit's termination notification cannot be vetoed.
// iOS handles app reopening through scene lifecycle
// iOS doesn't have a menu bar
// Could potentially integrate with UIMenuBuilder for context menus
// iOS doesn't have a dock menu
// Not applicable on iOS
// Not applicable on iOS
// Not applicable on iOS
// iOS doesn't have visible cursors (except for Apple Pencil hover on iPad)
// iOS always auto-hides scrollbars
// iOS handles keyboard layout changes differently
// objc2-safari-services 0.3.2 only includes the macOS SafariServices API.
// Keep the missing iOS initializer typed here until the generated crate includes it.
