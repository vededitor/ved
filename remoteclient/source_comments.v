// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

// Source comments retained with their corresponding typed adapter terminology.

// Rust source line 77.
/// A human-readable OS name for telemetry. Matches `client::telemetry::os_name`

// Rust source line 78.
/// ignoring the compositor (as we run headless on remotes).

// Rust source line 128.
/// Whether a command should be run with TTY allocation for interactive use.

// Rust source line 131.
/// Allocate a pseudo-TTY for interactive terminal use.

// Rust source line 133.
/// Do not allocate a TTY - for commands that communicate via piped stdio.

// Rust source line 311.
/// The state of the ssh connection.

// Rust source line 353.
/// Identifies the socket on the remote server so that reconnects

// Rust source line 354.
/// can re-join the same project.

// Rust source line 367.
// This string gets used in a socket name, and so must be relatively short.

// Rust source line 368.
// The total length of:

// Rust source line 369.
//   /home/{username}/.local/share/zed/server_state/{name}/stdout.sock

// Rust source line 370.
// Must be less than about 100 characters

// Rust source line 371.
//   https://unix.stackexchange.com/questions/367008/why-is-socket-path-length-limited-to-a-hundred-chars

// Rust source line 372.
// So our strings should be at most 20 characters or so.

// Rust source line 401.
/// Returns `true` if the global [`ConnectionPool`] already has a live

// Rust source line 402.
/// connection for the given options. Callers can use this to decide

// Rust source line 403.
/// whether to show interactive UI (e.g., a password modal) before

// Rust source line 404.
/// connecting.

// Rust source line 535.
// Use the same `remote_*` property schema as the forwarded

// Rust source line 536.
// remote events (see `client::telemetry::report_remote_event`)

// Rust source line 537.
// so all remote-origin telemetry can be queried uniformly.

// Rust source line 592.
// We wait 50ms instead of waiting for a response, because

// Rust source line 593.
// waiting for a response would require us to wait on the main thread

// Rust source line 594.
// which we want to avoid in an `on_app_quit` callback.

// Rust source line 598.
// Drop `multiplex_task` because it owns our remote_connection_proxy_process, which is a

// Rust source line 599.
// child of master_process.

// Rust source line 601.
// Now drop the rest of state, which kills master process.

// Rust source line 1107.
/// The platform (OS and architecture) of the remote host, detected during

// Rust source line 1108.
/// connection setup.

// Rust source line 1113.
/// The OS version of the remote host (e.g. `"ubuntu 24.04"`), detected

// Rust source line 1114.
/// during connection setup. `None` if it could not be determined.

// Rust source line 1119.
/// A stable identifier for the kind of remote connection (e.g. `"ssh"`,

// Rust source line 1120.
/// `"wsl"`, `"docker"`, `"podman"`).

// Rust source line 1125.
/// Forcibly disconnects from the remote server by killing the underlying connection.

// Rust source line 1126.
/// This will trigger the reconnection logic if reconnection attempts remain.

// Rust source line 1127.
/// Useful for testing reconnection behavior in real environments.

// Rust source line 1141.
/// Simulates a timeout by pausing heartbeat responses.

// Rust source line 1142.
/// This will cause heartbeat failures and eventually trigger reconnection

// Rust source line 1143.
/// after MAX_MISSED_HEARTBEATS are missed.

// Rust source line 1144.
/// Useful for testing timeout behavior in real environments.

// Rust source line 1208.
/// Creates a mock connection pair for testing.

// Rust source line 1209.
///

// Rust source line 1210.
/// This is the recommended way to create mock remote connections for tests.

// Rust source line 1211.
/// It returns the `MockConnectionOptions` (which can be passed to create a

// Rust source line 1212.
/// `HeadlessProject`), an `AnyProtoClient` for the server side and a

// Rust source line 1213.
/// `ConnectGuard` for the client side which blocks the connection from

// Rust source line 1214.
/// being established until dropped.

// Rust source line 1215.
///

// Rust source line 1216.
/// # Example

// Rust source line 1217.
/// ```ignore

// Rust source line 1218.
/// let (opts, server_session, connect_guard) = RemoteClient::fake_server(cx, server_cx);

// Rust source line 1219.
/// // Set up HeadlessProject with server_session...

// Rust source line 1220.
/// drop(connect_guard);

// Rust source line 1221.
/// let client = RemoteClient::fake_client(opts, cx).await;

// Rust source line 1222.
/// ```

// Rust source line 1233.
/// Registers a new mock server for existing connection options.

// Rust source line 1234.
///

// Rust source line 1235.
/// Use this to simulate reconnection: after forcing a disconnect, register

// Rust source line 1236.
/// a new server so the next `connect()` call succeeds.

// Rust source line 1251.
/// Creates a `RemoteClient` connected to a mock server.

// Rust source line 1252.
///

// Rust source line 1253.
/// Call `fake_server` first to get the connection options, set up the

// Rust source line 1254.
/// `HeadlessProject` with the server session, then call this method

// Rust source line 1255.
/// to create the client.

// Rust source line 1421.
/// The connection key prefix used in created worktree registry.

// Rust source line 1466.
/// A stable identifier for the kind of remote connection, suitable for

// Rust source line 1467.
/// telemetry (e.g. `"ssh"`, `"wsl"`, `"docker"`, `"podman"`).

// Rust source line 1515.
/// Open a wsl path (\\wsl.localhost\<distro>\path)

// Rust source line 1546.
/// Returns the launch and attach commands for exposing TCP over stdio.

// Rust source line 1547.
/// The attach command connects to the existing adapter without starting another one.

// Rust source line 1577.
/// The remote platform (OS and architecture), detected during connection setup.

// Rust source line 1579.
/// The remote host's OS version (e.g. `"ubuntu 24.04"` or `"15.6.1"`),

// Rust source line 1580.
/// detected during connection setup. `None` if it could not be determined.

// Rust source line 1708.
// Handshake replies do not acknowledge buffered messages that still need replay.

// Rust source line 1756.
// An incoming response with no payload is malformed; drop

// Rust source line 1757.
// it. The request future and any stream consumers will

// Rust source line 1758.
// remain pending until either a real response arrives or

// Rust source line 1759.
// the connection is torn down.

// Rust source line 1906.
// Queue the flush before waiting for the handshake, or its ack_id could

// Rust source line 1907.
// cause the server to discard messages we missed while disconnected.

// Rust source line 2004.
// Keep the cleanup guard alive until the returned stream is dropped.

// Rust source line 2034.
// ignore errors on send (happen while we're reconnecting)

// Rust source line 2035.
// assume that the global "disconnected" overlay is sufficient.
