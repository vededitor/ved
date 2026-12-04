// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

// Exact Rust comment tokens in the production scope, keyed by source line.

// Rust line 238
// Safety: The raw pointers in RawWindow point to X11 connection

// Rust line 239
// which is valid for the window's lifetime. These are used only for

// Rust line 240
// passing to wgpu which needs Send+Sync for surface creation.

// Rust line 272
/// Taken when the window is dropped. Its GPU objects use the X connection, so they mustn't

// Rust line 273
/// outlive the window, which a display mode switch relies on.

// Rust line 283
/// Owned by the client's `WindowRef`, which combines the mapped state with

// Rust line 284
/// `VisibilityNotify`; this is the last value it reported.

// Rust line 310
// A maximized window that gets minimized will still retain its maximized state.

// Rust line 410
/// Sets or clears the ICCCM WM_HINTS urgency flag, preserving the other hints.

// Rust line 411
///

// Rust line 412
/// Clearing when the flag isn't set is skipped: writing it back would create a

// Rust line 413
/// WM_HINTS property on windows that never requested attention, and would add an

// Rust line 414
/// X round trip to every window state change.

// Rust line 443
/// Convert X11 connection errors to `anyhow::Error` and panic for unrecoverable errors.

// Rust line 482
// Native popups are not implemented on X11 yet. Rejecting lets callers fall back to

// Rust line 483
// gpui's in-window popovers.

// Rust line 516
// https://stackoverflow.com/questions/43218127/x11-xlib-xcb-creating-a-window-requires-border-pixel-if-specifying-colormap-wh

// Rust line 569
// Collect errors during setup, so that window can be destroyed on failure.

// Rust line 586
// Work around a bug where our rendered content appears

// Rust line 587
// outside the window bounds when opened at the default position

// Rust line 588
// (14px, 49px on X + Gnome + Ubuntu 22).

// Rust line 636
// WM_TRANSIENT_FOR hint indicating the main application window. For floating windows, we set

// Rust line 637
// a parent window (WM_TRANSIENT_FOR) such that the window manager knows where to

// Rust line 638
// place the floating window in relation to the main window.

// Rust line 639
// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html

// Rust line 664
// _NET_WM_WINDOW_TYPE_DIALOG indicates that this is a dialog (floating) window

// Rust line 665
// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html

// Rust line 677
// We set the modal state for dialog windows, so that the window manager

// Rust line 678
// can handle it appropriately (e.g., prevent interaction with the parent window

// Rust line 679
// while the dialog is open).

// Rust line 730
// x11rb 0.13 doesn't define XIEventMask constants for gesture

// Rust line 731
// events, so we construct them from the event opcodes (each

// Rust line 732
// XInput event type N maps to mask bit N).

// Rust line 774
// Note: this has to be done after the GPU init, or otherwise

// Rust line 775
// the sizes are immediately invalidated.

// Rust line 777
// We set it to transparent by default, even if we have client-side

// Rust line 778
// decorations, since those seem to work on X11 even without `true` here.

// Rust line 779
// If the window appearance changes, then the renderer will get updated

// Rust line 780
// too

// Rust line 789
// Set max window size hints based on the GPU's maximum texture dimension.

// Rust line 790
// This prevents the window from being resized larger than what the GPU can render.

// Rust line 809
// https://specifications.freedesktop.org/wm-spec/1.4/ar01s05.html#id-1.6.13

// Rust line 848
// The window is not mapped until the client sees `MapNotify`.

// Rust line 895
// The renderer's GPU objects use the X connection, and a display mode switch closes the

// Rust line 896
// connection once no window is left in the client's window map, so both go now.

// Rust line 920
// Remove = 0,

// Rust line 921
// Add = 1,

// Rust line 1037
// Left mouse button

// Rust line 1154
// The urgency hint has no withdrawal signal of its own; ICCCM leaves that to

// Rust line 1155
// the client, and focus is the conventional means for the user to zero it.

// Rust line 1160
// Maximized changes without a geometry change get no ConfigureNotify, so report them as a move.

// Rust line 1161
// This ignores `hidden`, since minimizing shouldn't notify bounds observers.

// Rust line 1209
// Expose events can present a frame before the refresh timer runs,

// Rust line 1210
// so every frame request must rebuild stale atlas references after recovery.

// Rust line 1231
// only allow shift modifier when inserting text

// Rust line 1323
// If it's a resize event (only width/height changed), we ignore `bounds.origin`

// Rust line 1324
// because it contains wrong values.

// Rust line 1464
// After the wgpu migration, X11WindowState::content_size() returns logical pixels

// Rust line 1465
// (bounds.size is already divided by scale_factor in set_bounds), so no further

// Rust line 1466
// division is needed here. This matches the Wayland implementation.

// Rust line 1630
// instance https://unix.stackexchange.com/a/494170

// Rust line 1632
// class

// Rust line 1759
// A GPUI display on X11 is an X screen, which spans every monitor, and a

// Rust line 1760
// window never changes screen.

// Rust line 1876
// Client window decorations require compositor support

// Rust line 1889
// https://source.chromium.org/chromium/chromium/src/+/main:ui/ozone/platform/x11/x11_window.cc;l=2519;drc=1f14cc876cc5bf899d13284a12c451498219bb2d

// Rust line 1961
// https://github.com/rust-windowing/winit/blob/master/src/platform_impl/linux/x11/util/hint.rs#L53-L87

// Rust line 2015
// Volume 0% means don't increase or decrease from system volume
