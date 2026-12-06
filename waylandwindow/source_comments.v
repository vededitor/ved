// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

// Original source commentary retained with source coordinates.
// Rust line 72: // Safety: The raw pointers in RawWindow point to Wayland surface/display
// Rust line 73: // which are valid for the window's lifetime. These are used only for
// Rust line 74: // passing to wgpu which needs Send+Sync for surface creation.
// Rust line 106: /// Child surfaces mapped to whether they block this window's input (dialogs
// Rust line 107: /// block, popups don't). Children are closed before this window closes.
// Rust line 118: /// Taken when the window is dropped. Its GPU objects use the Wayland connection, so they
// Rust line 119: /// mustn't outlive the window, which a display mode switch relies on.
// Rust line 128: /// `Hidden` while the `xdg_toplevel` `suspended` state (xdg-shell v6) is set.
// Rust line 163: // For layer_shell windows, create a layer surface instead of an xdg surface
// Rust line 226: // A layer-shell parent takes a null xdg parent and is attached via the layer
// Rust line 227: // surface. Every other surface kind has an xdg_surface to parent to directly.
// Rust line 246: // Non-blocking: the parent keeps its input so it can dismiss the popup on
// Rust line 247: // clicks in its own window.
// Rust line 258: // All other WindowKinds result in a regular xdg surface
// Rust line 290: // Attempt to set up window decorations based on the requested configuration
// Rust line 322: // Kept so the popup can be re-anchored via `xdg_popup.reposition` when resized.
// Rust line 334: // A zero or negative size is a protocol error.
// Rust line 340: // The protocol wants the anchor rect relative to the parent's window geometry, while
// Rust line 341: // `options.anchor_rect` is in gpui window coordinates (surface-local). A rect extending
// Rust line 342: // outside the geometry or with a zero size is a protocol error, so translate, then clamp
// Rust line 343: // to at least one pixel inside the geometry, pulling the origin inward at the edges.
// Rust line 437: // cannot set window position of a layer surface
// Rust line 446: // Re-anchors a mapped popup at a new size via `xdg_popup.reposition`. Repositioning an
// Rust line 447: // unmapped popup (before the first configure) is a protocol error.
// Rust line 482: /// An exclusive edge must be a single edge that the surface is anchored to,
// Rust line 483: /// otherwise the compositor raises a fatal `invalid_exclusive_edge` protocol
// Rust line 484: /// error. An invalid edge is logged and ignored. Returns whether it applied.
// Rust line 522: // drop the dialog before toplevel so compositor can explicitly unapply it's effects
// Rust line 527: // The role object (toplevel) must always be destroyed before the xdg_surface.
// Rust line 528: // See https://wayland.app/protocols/xdg-shell#xdg_surface:request:destroy
// Rust line 540: // Role object before its xdg_surface, as with the toplevel above.
// Rust line 586: // Prefer Mailbox to avoid blocking. Falls back to FIFO if Mailbox is unsupported.
// Rust line 601: // Set max window size based on the GPU's maximum texture dimension.
// Rust line 602: // This prevents the window from being resized larger than what the GPU can render.
// Rust line 669: // Keep the display the surface last left only while it is on no
// Rust line 670: // other output.
// Rust line 789: // Destroy blur first, this has no dependencies.
// Rust line 794: // Destroy background effects, this has no dependencies.
// Rust line 799: // Decorations must be destroyed before the xdg state.
// Rust line 800: // See https://wayland.app/protocols/xdg-decoration-unstable-v1#zxdg_toplevel_decoration_v1
// Rust line 805: // Surface state might contain xdg_toplevel/xdg_surface which can be destroyed now that
// Rust line 806: // decorations are gone. layer_surface has no dependencies.
// Rust line 809: // Viewport must be destroyed before the wl_surface.
// Rust line 810: // See https://wayland.app/protocols/viewporter#wp_viewport
// Rust line 815: // The wl_surface itself should always be destroyed last.
// Rust line 891: // Kick things off
// Rust line 911: /// The `xdg_surface` backing this window, if it has one. Used to anchor child popups.
// Rust line 916: /// The layer-shell surface backing this window, if it is one. Used to anchor child popups.
// Rust line 921: /// This window's xdg window geometry in surface-local coordinates. Child popup anchor
// Rust line 922: /// rectangles are relative to it, while gpui coordinates are surface-local.
// Rust line 950: // GPUI may throttle this tick without calling draw, so leave the request
// Rust line 951: // latched until a draw actually reaches the renderer.
// Rust line 982: // Before the first present, or when throttling skipped draw, a
// Rust line 983: // callback may never arrive. Otherwise let the compositor pace
// Rust line 984: // retries so an occluded window does not keep polling.
// Rust line 1018: // Another wl_surface commit may have carried this callback while a retry
// Rust line 1019: // timer owned the render-loop wakeup.
// Rust line 1028: // Stamped when the frame turn starts rather than when it was
// Rust line 1029: // scheduled, as display-driven signals are on other platforms:
// Rust line 1030: // input dispatched before then isn't the frame's work. The wait
// Rust line 1031: // from the first invalidation is journaled as the pending frame.
// Rust line 1061: // A wake is already armed: a ping or retry timer is in flight, or a
// Rust line 1062: // presented buffer guarantees a compositor frame callback.
// Rust line 1124: // Limit interactive resizes to once per vblank
// Rust line 1160: // Same-size mode changes skip the resize callback, so report them as a move.
// Rust line 1211: // Update background to be transparent
// Rust line 1283: // noop
// Rust line 1378: // just do the same thing we'd do as an xdg_surface
// Rust line 1384: // unlike xdg, we don't have a choice here: the surface is closing.
// Rust line 1391: // Returns `true` if the popup should be closed.
// Rust line 1394: // Only the size is needed, the position is the compositor's. The following
// Rust line 1395: // xdg_surface.configure applies the change.
// Rust line 1415: // Precedes the reposition's Configure, which does the work. The token is not needed.
// Rust line 1445: // We use `PreferredBufferScale` instead to set the scale if it's available
// Rust line 1467: // We use `PreferredBufferScale` instead to set the scale if it's available
// Rust line 1481: // We use `WpFractionalScale` instead to set the scale if it's available
// Rust line 1587: // Closing is deferred to a task, which can run after the client is dropped by a switch to
// Rust line 1588: // headless mode. The client's window map, and so any child window, is gone with it.
// Rust line 1663: /// Updates the window's copy of an output it is on after the compositor
// Rust line 1664: /// changes the output's properties, such as its mode.
// Rust line 1789: // A popup's placement is the compositor's, so a resize re-runs the positioner and the
// Rust line 1790: // configure reply drives the buffer resize. Before the first configure the popup is
// Rust line 1791: // unmapped and cannot reposition, but the initial positioner already carries the size.
// Rust line 1806: // Keep window geometry consistent with configure handling. On Wayland, window geometry is
// Rust line 1807: // surface-local: resizing should not attempt to translate the window; the compositor
// Rust line 1808: // controls placement. We also account for client-side decoration insets and tiling.
// Rust line 1844: // The compositor only names the window's output after mapping it. With
// Rust line 1845: // one output the window can only be there, so don't wait for `enter`.
// Rust line 1902: // Without a recent press the compositor won't grant focus, but still request a
// Rust line 1903: // token: KWin and Mutter mark the window as demanding attention and end their
// Rust line 1904: // launch feedback once the token is passed to `activate`.
// Rust line 2079: // Surface state changed during this GPUI tick is included in this presentation.
// Rust line 2158: // Commit to apply it immediately, otherwise it only takes effect
// Rust line 2159: // on the next frame.
// Rust line 2167: // Commit to apply it immediately, otherwise it only takes effect
// Rust line 2168: // on the next frame.
// Rust line 2176: // No region means the whole surface receives input.
// Rust line 2178: // A region restricts input to its rectangles. An empty region
// Rust line 2179: // receives no input at all.
// Rust line 2199: // Commit so the new input region applies immediately. Otherwise it
// Rust line 2200: // waits for the next frame, which could be the very click we want to
// Rust line 2201: // allow passing through.
// Rust line 2305: // Wayland doesn't expose window position, so this is a no-op
// Rust line 2485: // Client decorations include transparent shadows and antialiased corners,
// Rust line 2486: // so don't promise the compositor an opaque region.
// Rust line 2497: // Promise the compositor that this region of the window surface
// Rust line 2498: // contains no transparent pixels. This allows the compositor to skip
// Rust line 2499: // updating whatever is behind the surface for better performance.
// Rust line 2505: // Prefer the ext-background-effect protocol, as it is DE agnostic and
// Rust line 2506: // replaces the deprecated kde-blur protocol, which is no longer supported
// Rust line 2507: // since KDE Plasma 6.7.
// Rust line 2508: // https://invent.kde.org/plasma/kwin/-/commit/7f9e0aa1cd2c2ab4fea1097800893b6f780089eb
// Rust line 2584: /// The configuration event is in terms of the window geometry, which we are constantly
// Rust line 2585: /// updating to account for the client decorations. But that's not the area we want to render
// Rust line 2586: /// to, due to our intrusize CSD. So, here we calculate the 'actual' size, by adding back in the insets
