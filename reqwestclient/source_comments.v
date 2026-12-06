// SPDX-License-Identifier: Apache-2.0
module reqwestclient

/// Shared connection-management configuration for every client this type
/// builds. `read_timeout` sets an idle timeout on each body read (see
/// [`ReqwestClient::proxy_user_agent_and_read_timeout`]); `None` leaves
/// reads without a timeout.
// Detect and drop connections that have silently gone bad on a
// flaky path (NAT timeouts, resets) instead of reusing them. A
// stale reused HTTP/2 connection is a common source of
// `BadRecordMac` TLS errors against long-lived endpoints.
/// Like [`ReqwestClient::proxy_and_user_agent`], but also applies a
/// per-read idle timeout. `read_timeout` fires only after that long with no
/// bytes received on a response body and resets on every chunk, so it
/// aborts a silently stalled stream without disturbing a healthy one that
/// merely goes quiet between chunks. Callers streaming long-lived responses
/// (e.g. LLM completions, which can pause for tens of seconds during
/// provider-side reasoning while keep-alive bytes still flow) should size
/// it comfortably above the provider's keep-alive interval.
///
/// Note: on macOS the timeout is measured against a monotonic clock that
/// pauses during system sleep, so it does not fire from a suspend alone;
/// callers that need prompt detection of a connection killed while
/// suspended must re-validate the stream on wake themselves.
// Respect NO_PROXY env var
// Since we now have two executors, let's try to keep our footprint small
// This struct is essentially a re-implementation of
// https://docs.rs/tokio-util/0.7.12/tokio_util/io/struct.ReaderStream.html
// except outside of Tokio's aegis
/// Implementation from <https://docs.rs/tokio-util/0.7.12/src/tokio_util/util/poll_buf.rs.html>
/// Specialized for this use case
// Safety: `chunk_mut()` returns a `&mut UninitSlice`, and `UninitSlice` is a
// transparent wrapper around `[std::mem::MaybeUninit<u8>]`.
// SAFETY: Pin projection
// `futures::AsyncRead` reports the byte count as the poll's return
// value; `read_buf.filled()` stays empty because the reader writes
// through the initialized slice without advancing the `ReadBuf`.
// Safety: `initialize_unfilled()` zero-initialized the entire spare
// capacity, so the first `n` bytes are initialized no matter how many the
// reader actually wrote, and `advance_mut` panics rather than exceeding
// the capacity if `n` overstates the slice length.
