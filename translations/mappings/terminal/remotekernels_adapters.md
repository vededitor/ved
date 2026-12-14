# Remote Jupyter kernel adapters (rank 964)

The port translates `crates/repl/src/kernels/remote_kernels.rs`: launching kernels,
listing and comparing specifications, connection setup, the two message loops,
debug output, accessors, state changes, shutdown and channel closure. All original
production comments are retained; adapted explanations accompany the V logic.

## Ownership

`RemoteServer`, specifications, requests, replies and task payloads own their
strings and arrays. Launch borrows its server/client; listing consumes its server
and shared client handle, and clones the server URL/token into every returned
specification. Specification equality uses name and URL only.

`NativeLease implements Drop` releases its native handle once. `Arc` clones retain
native object identity for HTTP clients, sessions, sockets and channel senders.
The routing and receiving task objects move into the UI2 host, which must retain
them until completion or cancellation and release them when its returned task
lease is dropped. The receiving task owns the session, so returning from the
constructor cannot invalidate a callback capture. Both input senders share the
same channel; killing closes it through both handles as the Rust source does.

The current checker accepted an escaping reference from a consumed kernel even
with explicit lifetimes. Working-directory and kernel-info accessors therefore
return independent owned read snapshots, and execution state returns a scalar
copy. This preserves the values while closing that lifetime hole; callers pay
for cloning the directory or kernel-info text. Optional kernel info uses zero
or one owned array elements. Replacing it requires an exclusive mutable borrow.
`DirectorySnapshot implements Owned` also preserves move tracking for the
returned path; a bare returned string did not produce the required move-reuse
diagnostic in the ownership probe. Callers read its `path` or explicitly clone it.

## Typed external services

The host supplies HTTP sending and status display, the Jupyter protocol schema
encoder/decoders, remote API URL construction, JSON websocket connection, a bounded
channel of capacity 100, stream polling, native task scheduling/cancellation and
`KernelSession::route`. `MissingHost` reports disconnected transport/decoder
errors. Its sentinel handles are placeholders, not connected native objects.
HTTP and websocket adapters must validate URI and header syntax just as Rust's
`Request::builder` and `IntoClientRequest` do, and propagate construction errors.
`IncomingMessage` explicitly wraps the optional message inside a V result.

The port preserves the original decision to leave the local working directory
out of the launch request (`path: none`); the Jupyter schema adapter determines
its serialized representation. It preserves the original websocket URL
transformation, token query parameter, User-Agent, JSON protocol selection,
idle initial state, continued processing after send/receive errors, and HTTP
success checks. Debug output excludes the authentication token.

Tests use a deterministic host to check requests, errors, task captures, sender
sharing, message routing, state and shutdown. They do not perform real network
requests, start a remote kernel, or attach the desktop UI2 application.
The lifecycle fixture retains task captures inside their native leases and checks
that all task/session weak handles expire when the kernel owner leaves scope.
The current compiler calls the custom `NativeLease.drop` directly from Arc's final
release without appending field cleanup. Its idempotent destructor therefore pops
and drops retained captures and frees their array explicitly. The fixture also
uses named owners for successful Weak upgrades; an unnamed upgrade compared with
`none` in an assertion is not cleaned up by the current assertion lowering.
