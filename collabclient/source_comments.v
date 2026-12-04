// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

// Rust comments retained; coroutine helpers and typed native adapters are documented
// beside the corresponding V implementation and in the integration guide.

// Rust source line 94.
/// Signs in to Zed account.

// Rust source line 96.
/// Signs out of Zed account.

// Rust source line 98.
/// Reconnects to the collaboration server.

// Rust source line 106.
/// Overrides the key used to store credentials in the system keychain.

// Rust source line 107.
/// Defaults to `server_url` when unset.

// Rust source line 108.
///

// Rust source line 109.
/// Useful when running multiple Zed instances side by side without them

// Rust source line 110.
/// overwriting each other's keychain entries.

// Rust source line 111.
///

// Rust source line 112.
/// Note: changing this after signing in will require signing in again, as

// Rust source line 113.
/// existing credentials are stored under the old key.

// Rust source line 314.
/// Returns whether the client is currently connected or was connected at some point.

// Rust source line 334.
/// Bumped each time the cloud websocket finishes its handshake. Starts at `0` so

// Rust source line 335.
/// subscribers can distinguish "no connection yet" from a real reconnect.

// Rust source line 368.
/// Returns the key used for credential storage in the system keychain.

// Rust source line 374.
/// Reads the credentials from the provider.

// Rust source line 400.
/// Writes the credentials to the provider.

// Rust source line 421.
/// Deletes the credentials from the provider.

// Rust source line 670.
/// Watches successful cloud websocket reconnections.

// Rust source line 671.
///

// Rust source line 672.
/// The value is bumped each time the websocket handshake completes. The

// Rust source line 673.
/// initial `0` means no reconnection yet.

// Rust source line 971.
/// Maintains a WebSocket connection with Cloud for receiving updates from the server.

// Rust source line 972.
///

// Rust source line 973.
/// The connection is re-established with exponential backoff if it drops or fails to

// Rust source line 974.
/// establish.

// Rust source line 1005.
/// Runs a single attempt of the cloud websocket connection, returning once the connection

// Rust source line 1006.
/// closes (cleanly or otherwise) or fails to establish.

// Rust source line 1031.
/// Performs a sign-in and also (optionally) connects to Collab.

// Rust source line 1032.
///

// Rust source line 1033.
/// Only Zed staff automatically connect to Collab.

// Rust source line 1039.
// Don't try to sign in again if we're already connected to Collab, as it will temporarily disconnect us.

// Rust source line 1222.
// Don't starve the main thread when receiving lots of messages at once.

// Rust source line 1375.
// We call `into_client_request` to let `tungstenite` construct the WebSocket request

// Rust source line 1376.
// for us from the RPC URL.

// Rust source line 1377.
//

// Rust source line 1378.
// Among other things, it will generate and set a `Sec-WebSocket-Key` header for us.

// Rust source line 1381.
// We then modify the request to add our desired headers.

// Rust source line 1441.
// Generate a pair of asymmetric encryption keys. The public key will be used by the

// Rust source line 1442.
// zed server to encrypt the user's access token, so that it can'be intercepted by

// Rust source line 1443.
// any other app running on the user's device.

// Rust source line 1461.
// Start an HTTP server to receive the redirect from Zed's sign-in page.

// Rust source line 1477.
// Open the Zed sign-in page in the user's browser, with query parameters that indicate

// Rust source line 1478.
// that the user is signing in from a Zed app running on the same device.

// Rust source line 1496.
// Receive the HTTP request from the user's browser. Retrieve the user id and encrypted

// Rust source line 1497.
// access token from the query params.

// Rust source line 1498.
//

// Rust source line 1499.
// TODO - Avoid ever starting more than one HTTP server. Maybe switch to using a

// Rust source line 1500.
// custom URL scheme instead of this local HTTP server.

// Rust source line 1616.
/// Sends an authenticated request to the Zed LLM service, retrying once

// Rust source line 1617.
/// with a refreshed token if the server signals that the cached LLM

// Rust source line 1618.
/// token is expired or otherwise rejected. Returns the raw response so

// Rust source line 1619.
/// callers can inspect headers and stream the body.

// Rust source line 1686.
/// Requests a sign out to be performed asynchronously.

// Rust source line 1921.
/// prefix for the zed:// url scheme

// Rust source line 1924.
/// A parsed Zed link that can be handled internally by the application.

// Rust source line 1927.
/// Join a channel: `zed.dev/channel/channel-name-123` or `zed://channel/channel-name-123`

// Rust source line 1929.
/// Open channel notes: `zed.dev/channel/channel-name-123/notes` or with heading `notes#heading`

// Rust source line 1936.
/// Parses the given link into a Zed link.

// Rust source line 1937.
///

// Rust source line 1938.
/// Returns a [`Some`] containing the parsed link if the link is a recognized Zed link

// Rust source line 1939.
/// that should be handled internally by the application.

// Rust source line 1940.
/// Returns [`None`] for links that should be opened in the browser.
