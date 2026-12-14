// SPDX-License-Identifier: GPL-3.0-or-later
module httpproxy

// Complete original production comment inventory.

// Source line 1
//! The proxy itself: listener, connection handlers, upstream chaining.

// Source line 2
//!

// Source line 3
//! All synchronous, thread-per-connection. `ProxyHandle::spawn` binds a

// Source line 4
//! `std::net::TcpListener` on `127.0.0.1:0` and returns once the listener

// Source line 5
//! is bound and the listener thread has been spawned. Drop the handle to

// Source line 6
//! shut everything down — the listener thread stops accepting new

// Source line 7
//! connections; in-flight connection threads finish on their own when

// Source line 8
//! either side closes.

// Source line 9
//!

// Source line 10
//! See the crate-level docs for trust assumptions and the "no proxy here"

// Source line 11
//! principle.

// Source line 29
/// Cap on concurrently handled connections. Each connection costs the

// Source line 30
/// editor process two threads and two pump buffers; the cap keeps a

// Source line 31
/// runaway (or malicious) sandboxed command from exhausting the editor's

// Source line 32
/// thread/fd budget. Well above what parallel package managers open.

// Source line 37
/// Configuration for spawning a proxy.

// Source line 40
/// Hosts the proxy will allow to be reached.

// Source line 42
/// Optional upstream HTTP proxy to chain through, with `NO_PROXY`-style

// Source line 43
/// bypasses for hosts that should connect direct.

// Source line 45
/// Where the proxy reports per-connection events. Use

// Source line 46
/// [`mpsc::unbounded`] so connection threads (which are sync) never

// Source line 47
/// block on send. The receiver is async-friendly so `gpui` / `tokio`

// Source line 48
/// callers can poll it from their executor of choice.

// Source line 52
/// A request method seen by the proxy.

// Source line 53
///

// Source line 54
/// Either a CONNECT (HTTPS tunnel) or an HTTP forward request.

// Source line 70
/// Outcome of a single connection's policy decision.

// Source line 77
/// Why an attempted connection was denied.

// Source line 80
/// Hostname (in punycode form on the wire) wasn't in the allowlist.

// Source line 82
/// CONNECT or HTTP request targeted an IP literal. Denied unless the

// Source line 83
/// allowlist allows any host.

// Source line 85
/// The hostname resolved only to loopback / private / link-local

// Source line 86
/// addresses, which the sandbox policy never reaches via the allowlist

// Source line 87
/// (DNS-rebinding protection). Not applied when the allowlist allows

// Source line 88
/// any host.

// Source line 117
/// Events emitted by the proxy as it handles connections.

// Source line 120
/// Sent once after the listener is bound. Always the first event for

// Source line 121
/// a given proxy instance.

// Source line 124
/// Emitted at policy-decision time, before bytes flow to the upstream.

// Source line 132
/// Emitted after an `Allowed` connection finishes. Carries throughput

// Source line 133
/// totals for diagnostics. Not emitted for denied connections.

// Source line 144
/// Handle to a running proxy. Drop to stop the listener; in-flight

// Source line 145
/// connection threads finish on their own as soon as either side closes.

// Source line 150
/// Listener thread sees this flip to `true` after `accept` returns and

// Source line 151
/// then exits.

// Source line 153
/// Joined on drop to make shutdown deterministic in tests; ignored if

// Source line 154
/// the listener has already exited.

// Source line 159
/// Spawns the proxy: binds a listener on `127.0.0.1:0`, spawns the

// Source line 160
/// listener thread, sends a `Ready` event, and returns. The returned

// Source line 161
/// port is what callers should use for `HTTPS_PROXY`/`HTTP_PROXY` env

// Source line 162
/// vars and for the seatbelt rule narrowing `localhost:<port>`.

// Source line 171
// Inform the parent the proxy is ready before starting the accept

// Source line 172
// loop. Send is fire-and-forget on an unbounded channel — never

// Source line 173
// blocks, never errors meaningfully.

// Source line 186
// Listener thread does almost nothing on its stack — accept,

// Source line 187
// spawn, loop. 128 KiB is plenty.

// Source line 204
/// Spawns the proxy on a fresh pathname Unix socket under the system temp

// Source line 205
/// directory and reserves a loopback port number for the in-sandbox bridge.

// Source line 213
/// Spawns the proxy on a pathname Unix socket and reserves a loopback port

// Source line 214
/// number for the in-sandbox bridge to listen on.

// Source line 272
/// The loopback TCP port clients should use for proxy environment variables.

// Source line 277
/// Path of the Unix socket listener, for Linux bridge mode.

// Source line 286
// The listener is blocked in `accept()`. Waking it up cleanly via

// Source line 287
// a flag alone isn't possible with `std::net::TcpListener` — there's

// Source line 288
// no way to interrupt the syscall. Connect to ourselves: the

// Source line 289
// listener wakes up, accepts the connection, sees the shutdown

// Source line 290
// flag, breaks the loop. The accepted connection's worker thread

// Source line 291
// will read the empty stream and exit too.

// Source line 302
// Give the listener a chance to clean up. A join error means the

// Source line 303
// listener thread panicked; there's nothing to recover, but it

// Source line 304
// shouldn't pass unnoticed.

// Source line 344
/// State shared across all connection threads for a single proxy instance.

// Source line 352
/// Decrements the active-connection count when a connection thread finishes

// Source line 353
/// (normally or by panic).

// Source line 381
// EMFILE / per-process fd exhaustion is the realistic

// Source line 382
// failure here. Log and keep going — accept errors are

// Source line 383
// usually transient.
