module remotemock

// Original production comments, including the source usage example.

//! Mock transport for testing remote connections.
//!
//! This module provides a mock implementation of the `RemoteConnection` trait
//! that allows testing remote editing functionality without actual SSH/WSL/Docker
//! connections.
//!
//! # Usage
//!
//! ```rust,ignore
//! use remote::{MockConnection, RemoteClient};
//!
//! #[gpui::test]
//! async fn test_remote_editing(cx: &mut TestAppContext, server_cx: &mut TestAppContext) {
//!     let (opts, server_session) = MockConnection::new(cx, server_cx);
//!
//!     // Create the headless project (server side)
//!     server_cx.update(HeadlessProject::init);
//!     let _headless = server_cx.new(|cx| {
//!         HeadlessProject::new(
//!             HeadlessAppState { session: server_session, /* ... */ },
//!             false,
//!             cx,
//!         )
//!     });
//!
//!     // Create the client using the helper
//!     let (client, server_client) = RemoteClient::new_mock(cx, server_cx).await;
//!     // ... test logic ...
//! }
//! ```
/// Unique identifier for a mock connection.
/// A mock implementation of `RemoteConnection` for testing.
/// Wrapper to pass `AsyncApp` across thread boundaries in tests.
///
/// # Safety
///
/// This is safe because in test mode, GPUI is always single-threaded and so
/// having access to one async app means being on the same main thread.
// SAFETY: In test mode, GPUI is always single-threaded, and SendableCx
// is only accessed from the main thread via the get() method which
// requires a valid AsyncApp reference.
/// Global registry that holds pre-created mock connections.
///
/// When `ConnectionPool::connect` is called with `MockConnectionOptions`,
/// it retrieves the connection from this registry.
/// Called by `ConnectionPool::connect` to retrieve a pre-registered mock connection.
/// Helper for creating mock connection pairs in tests.
/// Makes the connection report `path_style`, as a connection to a host of another OS would.
/// Makes the connection report `reported` as its options, as a real connection reports the
/// options it was opened with, such as a saved SSH connection.
/// Creates a new mock connection pair for testing.
///
/// This function:
/// 1. Creates a unique `MockConnectionOptions` identifier
/// 2. Sets up the server-side channel (returned as `AnyProtoClient`)
/// 3. Creates a `MockRemoteConnection` and registers it in the global registry
/// 4. The connection will be retrieved from the registry when `ConnectionPool::connect` is called
///
/// Returns:
/// - `MockConnectionOptions` to pass to `remote::connect()` or `RemoteClient` creation
/// - `AnyProtoClient` to pass to `HeadlessProject::new()` as the session
///
/// # Arguments
/// - `client_cx`: The test context for the client side
/// - `server_cx`: The test context for the server/headless side
/// Creates a mock connection pair for existing `MockConnectionOptions`.
///
/// This is useful when simulating reconnection: after a connection is torn
/// down, register a new mock server under the same options so the next
/// `ConnectionPool::connect` call finds it.
/// Mock delegate for tests that don't need delegate functionality.
