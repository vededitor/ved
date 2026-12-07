// SPDX-License-Identifier: GPL-3.0-or-later
module oauthcallback

// Original production comments, retained alongside the translated callback logic.

// Rust source line 1
//! Loopback OAuth 2.0 callback server and shared HTML response page.

// Rust source line 2
//!

// Rust source line 3
//! Used by Zed's OAuth-based sign-in flows (e.g. MCP servers, ChatGPT

// Rust source line 4
//! Subscription) to receive the authorization code redirect from the user's

// Rust source line 5
//! browser. The HTML response page rendered to the browser is kept alongside

// Rust source line 6
//! the server so all OAuth callback presentation lives in one place.

// Rust source line 8
/// Generate a styled HTML page for OAuth callback responses.

// Rust source line 9
///

// Rust source line 10
/// Returns a complete HTML document (no HTTP headers) with a centered card

// Rust source line 11
/// layout styled to match Zed's dark theme. The `title` is rendered as a

// Rust source line 12
/// heading and `message` as body text below it.

// Rust source line 13
///

// Rust source line 14
/// When `is_error` is true, a red X icon is shown instead of the green

// Rust source line 15
/// checkmark.

// Rust source line 135
/// Parsed OAuth callback parameters from the authorization server redirect.

// Rust source line 141
/// Configuration for the loopback OAuth callback server.

// Rust source line 142
///

// Rust source line 143
/// OAuth servers compare `redirect_uri` against a per-client allow-list using

// Rust source line 144
/// exact string matching (RFC 6749 §3.1.2), so the `host`, `preferred_port`,

// Rust source line 145
/// and `path` here must match what's registered for the OAuth client_id.

// Rust source line 148
/// Host portion of the redirect URI (typically `127.0.0.1` or `localhost`).

// Rust source line 150
/// Preferred port. Use `0` for an OS-assigned ephemeral port.

// Rust source line 152
/// Optional fallback port if `preferred_port` is unavailable. Only used

// Rust source line 153
/// when `preferred_port` is non-zero.

// Rust source line 155
/// Callback path on the redirect URI (e.g. `/callback`, `/auth/callback`).

// Rust source line 171
/// Parse the query string from a callback URL like

// Rust source line 172
/// `http://127.0.0.1:<port>/callback?code=...&state=...`.

// Rust source line 221
/// How long to wait for the browser to complete the OAuth flow before giving

// Rust source line 222
/// up and releasing the loopback port.

// Rust source line 225
/// Start a loopback HTTP server to receive the OAuth authorization callback.

// Rust source line 226
///

// Rust source line 227
/// Binds to an ephemeral loopback port. Returns `(redirect_uri, callback_future)`.

// Rust source line 228
/// The caller should use the redirect URI in the authorization request, open

// Rust source line 229
/// the browser, then await the future to receive the callback.

// Rust source line 237
/// Start a loopback HTTP server with custom host/port/path.

// Rust source line 238
///

// Rust source line 239
/// Use this when the OAuth client requires a specific redirect URI that the

// Rust source line 240
/// default ephemeral-port `http://127.0.0.1:<port>/callback` doesn't match.

// Rust source line 367
/// Callback path reserved for evicting a previously-running OAuth callback

// Rust source line 368
/// server bound to the same port. Always handled, regardless of `config.path`.

// Rust source line 376
// Ephemeral ports always succeed; skip the cancel-retry dance entirely.

// Rust source line 411
/// Attempts to bind to a fixed `host:port`. On `AddrInUse`, sends a single

// Rust source line 412
/// `GET /cancel` to the existing listener (to evict a previous OAuth flow

// Rust source line 413
/// from this or a compatible client) and retries.

// Rust source line 456
/// Sends `GET /cancel` to a listener on `host:port`, asking it to shut down.

// Rust source line 457
///

// Rust source line 458
/// Best-effort: errors here are surfaced to the caller for logging but do

// Rust source line 459
/// not block the subsequent rebind attempt.

// Rust source line 481
// Drain the response so the server can close cleanly. We don't care

// Rust source line 482
// about the body; errors here are harmless.
