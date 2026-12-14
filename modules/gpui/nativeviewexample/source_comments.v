module nativeviewexample

//! Shows a live `WKWebView` composited into a GPUI window on macOS.
//!
//! Things to try:
//! - Press `cmd-shift-p` while typing in the page. The palette opens across the page's
//!   edge, takes keyboard input, and `escape` returns the caret to the same page field.
//! - Click the palette's button where it overlaps the page, then scroll the exposed page.
//! - Click the page while the palette is open, which dismisses the palette.
//! - Click the GPUI text box, type, then click back into the page.
//! - Click an empty part of the page and press some keys. The page sees every key first,
//!   and the sidebar lists the ones it left for GPUI. It keeps `cmd-k` for itself, while
//!   `cmd-shift-p` is reserved, so it opens the palette whatever the page does.
//! - Drag the divider, then load the other page or toggle the page's colors, and drag it
//!   again. The strip that shows for a frame where the page is catching up takes the
//!   page's own background color.
/// Runs in every page and reports its background color, so that GPUI can show
/// that color wherever the web view is still catching up with its element.
///
/// It reports again when the color changes, which a page does by restyling
/// its root elements, changing its stylesheets, or following the system's
/// appearance. Checks are limited to one per frame, and only run after one
/// of those happens.
// SAFETY: `WKWebView` is a view class in the linked WebKit framework, and
// windows are opened on the main thread.
// A web view fills the area its page has not painted yet with the
// system's text background, which shows as a sliver while it grows.
// Without it, the window's native view background shows there instead.
// The page sees keys before GPUI does, so without this a page that
// handled this key itself would keep the palette from opening.
// SAFETY: The web view is live, and listeners run on
// the main thread.
// The web view blocks the mouse from everything behind it, so the
// drag is followed by an element in front of it.
// SAFETY: `text` is a valid, nul-terminated UTF-8 string.
/// # Safety
///
/// `web_view` must be a `WKWebView`, and this must be called on the main thread.
/// Creates the object the page's script posts its background color to.
// SAFETY: The ivar holds the sender leaked below, WebKit passes a live
// `WKScriptMessage`, and the script only posts strings.
// The example's window is gone if nothing is receiving.
// SAFETY: The function matches the signature of
// `-userContentController:didReceiveScriptMessage:`.
// SAFETY: The class was built from `NSObject` above. The web view keeps the
// reporter for as long as the example runs, so the sender is never freed.
/// Parses the `rgb(r, g, b)` and `rgba(r, g, b, a)` forms that computed styles use.
