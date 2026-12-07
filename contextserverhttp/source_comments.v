module contextserverhttp

// Original Rust production comments, with exact source-line attribution.
// Rust line 14
/// Typed errors returned by the HTTP transport that callers can downcast from
// Rust line 15
/// `anyhow::Error` to handle specific failure modes.
// Rust line 18
/// The server returned 401 and token refresh either wasn't possible or
// Rust line 19
/// failed. The caller should initiate the OAuth authorization flow.
// Rust line 35
// Constants from MCP spec
// Rust line 41
/// HTTP Transport with session management and SSE support
// Rust line 46
/// Negotiated MCP protocol version, populated by `set_protocol_version`
// Rust line 47
/// after the initialize handshake. From 2025-06-18 onward the server
// Rust line 48
/// requires clients to echo this in the `MCP-Protocol-Version` header on
// Rust line 49
/// every subsequent request.
// Rust line 56
/// Static headers to include in every request (e.g. from server config).
// Rust line 58
/// When set, the transport attaches `Authorization: Bearer` headers and
// Rust line 59
/// handles 401 responses with token refresh + retry.
// Rust line 61
/// The challenge from the last 401 this transport gave up on; cleared at
// Rust line 62
/// the start of each send so it always describes the most recent attempt.
// Rust line 63
/// See [`Transport::auth_challenge`].
// Rust line 103
/// Build a POST request for the given message body, attaching all standard
// Rust line 104
/// headers (content-type, accept, session ID, static headers, and bearer
// Rust line 105
/// token if available).
// Rust line 120
// Attach bearer token when a token provider is present.
// Rust line 125
// Add session ID if we have one (except for initialize).
// Rust line 130
// Echo the negotiated protocol version once initialization has
// Rust line 131
// completed. Required by servers speaking MCP 2025-06-18 or later.
// Rust line 141
/// Record the challenge so it remains observable after the failed send
// Rust line 142
/// tears down the client (see [`Transport::auth_challenge`]), and build
// Rust line 143
/// the typed error for the send itself.
// Rust line 149
/// Send a message and handle the response based on content type.
// Rust line 151
// The same server instance can be restarted over this transport; a
// Rust line 152
// challenge recorded by a previous client generation must not be
// Rust line 153
// observed by the current one.
// Rust line 159
// If we currently have no access token, try refreshing before sending
// Rust line 160
// the request so restored but expired sessions do not need an initial
// Rust line 161
// 401 round-trip before they can recover.
// Rust line 171
// On 401, try refreshing the token and retry once.
// Rust line 189
// Retry with the refreshed token.
// Rust line 193
// If still 401 after refresh, give up.
// Rust line 205
// Handle different response types based on status and content-type.
// Rust line 208
// Check content type
// Rust line 214
// Extract session ID from response headers if present
// Rust line 226
// JSON response - read and forward immediately
// Rust line 231
// Only send non-empty responses
// Rust line 240
// SSE stream - set up streaming
// Rust line 244
// For notifications, 202 Accepted with no content type is ok
// Rust line 254
// Accepted - notification acknowledged, no response needed
// Rust line 271
/// Set up SSE streaming from the response
// Rust line 276
// Spawn a task to handle the SSE stream
// Rust line 289
// Empty line signals end of event
// Rust line 293
// Filter out ping messages and empty data
// Rust line 304
// Handle data lines
// Rust line 307
// Check if this is a ping message
// Rust line 319
// Ignore other SSE fields
// Rust line 322
// Continuation of data
// Rust line 364
// Try to cleanup session on drop
// Rust line 380
// Add static authentication headers.
// Rust line 385
// Attach bearer token if available.
// Rust line 391
// Stamp the negotiated MCP protocol version on the DELETE
// Rust line 392
// too, matching what `build_request` does for POSTs.
