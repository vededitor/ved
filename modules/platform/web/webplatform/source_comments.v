// SPDX-License-Identifier: Apache-2.0
module webplatform

// Rust line 28
/// Provides the GPUI platform implementation for web browsers.
// Rust line 29
///
// Rust line 30
/// The platform starts with an empty font database. Applications must add fonts
// Rust line 31
/// through [`gpui::App::text_system`] before opening a window.
// Rust line 51
/// Gesture feel for the browser, chosen so touch scrolling matches the host
// Rust line 52
/// OS's native applications.
// Rust line 62
// iOS, and also desktops: the default exponential decay. Desktop
// Rust line 63
// browsers rarely reach the portable fling at all (trackpads
// Rust line 64
// deliver their own momentum events), so the distinction only
// Rust line 65
// matters for touch screens.
// Rust line 101
/// Graphics initialization has not completed yet; retrying after it
// Rust line 102
/// finishes (e.g. from the `Platform::run` callback) can succeed.
// Rust line 104
/// Graphics initialization or an earlier window creation failed;
// Rust line 105
/// retrying cannot succeed.
// Rust line 162
/// Configures browser fallback before any fonts or layouts are cached.
// Rust line 163
///
// Rust line 164
/// Loaded fonts remain preferred, except when they cannot supply requested
// Rust line 165
/// emoji presentation. The policy cannot be changed after construction.
// Rust line 216
/// Returns an HTTP client that runs browser Fetch operations on this platform's main thread.
// Rust line 221
/// Returns a browser Fetch HTTP client with the given reported user agent.
// Rust line 376
// The browser is the only display, and it never changes.
// Rust line 520
// Browsers expose no system sleep or wake signal; the nearest thing is the
// Rust line 521
// Page Visibility API, which drives `WindowVisibility` instead.
// Rust line 622
// `navigator.clipboard` is undefined outside secure contexts; probing
// Rust line 623
// first avoids a wasm-bindgen abort from invoking a method on
// Rust line 624
// `undefined`.
// Rust line 630
// `read()` must be called synchronously so it is still covered by the
// Rust line 631
// user activation (e.g. the click on a context-menu item) that
// Rust line 632
// triggered this read.
// Rust line 646
// Only fetch blobs for types we can convert; copies from
// Rust line 647
// other web apps routinely carry `text/html` and
// Rust line 648
// `web application/...` custom formats whose `getType`
// Rust line 649
// fetches would be wasted or rejected.
// Rust line 685
// Fire-and-forget; called synchronously inside the user's input
// Rust line 686
// event, which satisfies the browser's user-activation requirement.
// Rust line 720
/// Maps a `navigator.clipboard.read()` rejection to a [`ClipboardReadError`].
// Rust line 721
///
// Rust line 722
/// Only `NotAllowedError` and `SecurityError` mean the user or browser
// Rust line 723
/// refused access; other rejections (e.g. `DataError`) indicate content the
// Rust line 724
/// clipboard could not represent, where "allow clipboard access" guidance
// Rust line 725
/// would mislead.
