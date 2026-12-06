// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

// State-field comments retained from the Rust data model. Shared Rust Rc fields
// use retained V Arc owners; callback slots are unique owned values.
// Source line 68: /// Set when the next `draw_window` call must be treated as a forced
// Source line 69: /// render. Used after a GPU device-lost recovery, where the next frame
// Source line 70: /// must both re-enable drawing (via `mark_drawable`) and bypass the GPUI
// Source line 71: /// view cache (which would otherwise replay stale atlas tile references
// Source line 72: /// from the previous frame and panic in `DirectXAtlasTextures::texture`),
// Source line 73: /// and when a forced render was requested while another draw was in
// Source line 74: /// progress and had to be deferred.
// Source line 79: /// Shared with [`WindowsPlatformState::cursor_visible`].
// Source line 84: /// Flag to instruct the `VSyncProvider` thread to invalidate the directx devices
// Source line 85: /// as resizing them has failed, causing us to have lost at least the render target.
// Source line 87: /// Shared with [`WindowsPlatformState::draw_coordinator`] and every other window.
