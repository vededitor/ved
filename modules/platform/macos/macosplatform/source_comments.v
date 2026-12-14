// SPDX-License-Identifier: Apache-2.0
module macosplatform

// Exact production comment tokens from the pinned upstream platform.rs.
// Nearby implementation comments explain the corresponding V ownership APIs.

// Rust source line 101
// Add menu item handlers so that OS save panels have the correct key commands

// Rust source line 197
/// Mirrors `[NSCursor setHiddenUntilMouseMoves:]` state, which AppKit doesn't expose.

// Rust source line 202
/// The activation policy that stands for a windowing mode: an app is headless while it has no

// Rust source line 203
/// Dock icon or menu bar.

// Rust source line 346
// Note that this is intentionally using earlier bindings, whereas typically

// Rust source line 347
// later ones take display precedence. See the discussion on

// Rust source line 348
// https://github.com/zed-industries/zed/issues/23621

// Rust source line 377
// "undo:" and "redo:" are always disabled in our case, as

// Rust source line 378
// we don't have a NSTextView/NSTextField to enable them on.

// Rust source line 487
// Before the app finishes launching there is no delegate yet;

// Rust source line 488
// `did_finish_launching` registers the observers then.

// Rust source line 494
// The shared application must be created through `APP_CLASS`, or `run`

// Rust source line 495
// finds a plain `NSApplication` without the `platform` ivar; only the

// Rust source line 496
// delegate lookup goes through the typed binding.

// Rust source line 497
// SAFETY: APP_CLASS is registered during startup and `sharedApplication`

// Rust source line 498
// returns a live NSApplication instance.

// Rust source line 543
// An accessory app must not register in the Dock during launch, so its

// Rust source line 544
// policy has to precede the run loop. `Regular` is applied in

// Rust source line 545
// `did_finish_launching` instead: setting it this early leaves the menu

// Rust source line 546
// bar of an unbundled app launched from a terminal unclickable.

// Rust source line 582
// Quitting the app causes us to close windows, which invokes `Window::on_close` callbacks

// Rust source line 583
// synchronously before this method terminates. If we call `Platform::quit` while holding a

// Rust source line 584
// borrow of the app state (which most of the time we will do), we will end up

// Rust source line 585
// double-borrowing the app state in the `on_close` callbacks for our open windows. To solve

// Rust source line 586
// this, we make quitting the application asynchronous so that we aren't holding borrows to

// Rust source line 587
// the app state on the stack when we actually terminate the app.

// Rust source line 609
// When the app is not bundled, `app_path` returns the

// Rust source line 610
// directory containing the executable. Disregard this

// Rust source line 611
// and get the path to the executable itself.

// Rust source line 616
// Wait until this process has exited and then re-open this path.

// Rust source line 744
// Returns the windows ordered front-to-back, meaning that the active

// Rust source line 745
// window is the first one in the returned vec.

// Rust source line 755
// Native popups are not implemented on macOS yet. Rejecting lets callers fall back to

// Rust source line 756
// gpui's in-window popovers.

// Rust source line 793
// `None` clears the override by setting a nil appearance, so the app

// Rust source line 794
// falls back to tracking the system-wide light/dark setting.

// Rust source line 817
// API only available post Monterey

// Rust source line 818
// https://developer.apple.com/documentation/appkit/nsworkspace/3753004-setdefaultapplicationaturl

// Rust source line 875
// AppKit can return nil despite the nonnull annotation used by objc2's

// Rust source line 876
// generated binding. This runs on the main thread via the foreground executor.

// Rust source line 877
// TODO: Switch back to NSOpenPanel::openPanel when objc2-app-kit 0.4

// Rust source line 878
// is published and adopted; it fixes the return type to be nullable:

// Rust source line 879
// https://github.com/madsmtm/objc2/commit/b92857df57aa85dc41e9887534b1ccfa3fe902e4

// Rust source line 883
// The receiver may have been dropped while the panel was being created.

// Rust source line 934
// Like openPanel, savePanel may return nil despite its nonnull annotation.

// Rust source line 935
// The foreground executor ensures this call runs on the main thread.

// Rust source line 936
// TODO: Switch back to NSSavePanel::savePanel when objc2-app-kit 0.4

// Rust source line 937
// is published and adopted; it fixes the return type to be nullable:

// Rust source line 938
// https://github.com/madsmtm/objc2/commit/b92857df57aa85dc41e9887534b1ccfa3fe902e4

// Rust source line 942
// The receiver may have been dropped while the panel was being created.

// Rust source line 974
// https://github.com/zed-industries/zed/issues/16969

// Rust source line 975
// Workaround a bug in macOS Sequoia that adds an extra file-extension

// Rust source line 976
// sometimes. e.g. `a.sql` becomes `a.sql.s` or `a.txtx` becomes `a.txtx.txt`

// Rust source line 977
//

// Rust source line 978
// This is conditional on OS version because I'd like to get rid of it, so that

// Rust source line 979
// you can manually create a file called `a.sql.s`. That said it seems better

// Rust source line 980
// to break that use-case than breaking `a.sql`.

// Rust source line 1094
// AppKit's cursor for this app, mapped back to the style GPUI would

// Rust source line 1095
// have set it from. `None` when it is not one GPUI sets.

// Rust source line 1098
// SAFETY: The platform is only used on the main thread.

// Rust source line 1226
/// Match cursor style to one of the styles available

// Rust source line 1227
/// in macOS's [NSCursor](https://developer.apple.com/documentation/appkit/nscursor).

// Rust source line 1347
// The autofill heuristic controller causes slowdown and high CPU usage.

// Rust source line 1348
// We don't know exactly why. This disables the full heuristic controller.

// Rust source line 1349
//

// Rust source line 1350
// Adapted from: https://github.com/ghostty-org/ghostty/pull/8625

// Rust source line 1375
// Posted when a display is connected, disconnected, rearranged, or

// Rust source line 1376
// changes mode, which includes its refresh rate.

// Rust source line 1399
/// `observer` must be the app delegate, whose class declares `onSystemSleep:`

// Rust source line 1400
/// and `onSystemWake:` (see `build_classes`).

// Rust source line 1403
// SAFETY: both selectors are declared on the delegate class with the

// Rust source line 1404
// notification-handler signature these observers are invoked with.

// Rust source line 1466
// Defer to the next run loop iteration to avoid re-entrant borrows of the App RefCell,

// Rust source line 1467
// as NSNotificationCenter delivers this notification synchronously and it may fire while

// Rust source line 1468
// the App is already borrowed (same pattern as quit() above).

// Rust source line 1489
// Deferred to the main queue like the wake and thermal notifications. The

// Rust source line 1490
// machine keeps running the main run loop for well over a frame after the

// Rust source line 1491
// observers return, so the block runs before it suspends.

// Rust source line 1493
// SAFETY: this is the registered app delegate carrying MAC_PLATFORM_IVAR.

// Rust source line 1496
// SAFETY: platform lives for the process lifetime while callbacks are registered.

// Rust source line 1502
// SAFETY: context is the MacPlatform pointer queued above.

// Rust source line 1514
// SAFETY: this is the registered app delegate carrying MAC_PLATFORM_IVAR.

// Rust source line 1517
// SAFETY: platform lives for the process lifetime while callbacks are registered.

// Rust source line 1523
// SAFETY: context is the MacPlatform pointer queued above.
