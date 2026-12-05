# RPC peer ownership translation

`rpcpeer` translates rank 270, `crates/rpc/src/peer.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its source map accounts for all
25 production functions and 21 production comment tokens. Test-support methods
and the inline Rust test module are excluded.

The V code implements connection registration, epoch/connection/message IDs,
one-shot and streaming request registration, forwarding, response receipts,
typed-response checks, structured RPC errors, terminal stream frames, dropped
consumer cleanup, incoming-response barriers, serialization, and the I/O
selection loop. Channel maps and connection maps are local V data structures
protected by mutexes. Atomic counters and all shared state use real `sync.arc`
owners. Connection-ID and protobuf-ID conversions retain both 32-bit fields.

## Native boundaries

`Runtime` supplies the missing `futures` channel primitives, socket
`MessageStream`, protobuf dispatch, and tracing backend. `NativeHandle` owns
each native endpoint through a release adapter. Endpoint release must close or
cancel that native endpoint. Receiver readiness must report closure after the
last corresponding sender disappears, after queued messages have been drained.
One-shot barrier readiness is satisfied when its sender drops.

All `poll_*` methods must register the native executor's wake before returning
`pending`; `IoTask.next_deadline()` supplies the next timer wake. A pending
write or bounded incoming send must resume the same native operation. The
borrowed handle arguments must not be retained beyond each call; adapters may
explicitly clone an Arc if a native operation needs an independent owner.
Owned message/delivery arguments transfer into the native channel even when
the send fails. `poll_incoming_send` borrows the retained pending message and
must copy/encode it exactly once when the send becomes ready.

`add_connection` returns the lazy I/O future as an owned `IoTask`, and the
bounded incoming filter as an owned `IncomingStream`. Call `poll`/`next` from
the executor when woken. The first poll creates the keepalive and receive
deadlines relative to that poll, even if scheduling was delayed after creating
the connection. Before the first poll, `next_deadline()` returns zero to request
an immediate poll; the creation-time argument of `add_connection` is unused.
`IncomingStream.next()` distinguishes pending, a typed envelope, and permanent
closure, and drains queued messages before reporting closure.
The ordering matches Rust's biased selection:
outgoing channel, keepalive, socket read, then receive timeout; a pending write
or bounded send is polled before its timeout. Keepalive is one second, write
and incoming-send timeouts are two seconds, and receive timeout is ten seconds.
The production incoming capacity is 256; outgoing channels are unbounded.

`Request` is the local projection of the generated protocol request trait:
it owns the wire payload and the expected response variant name. The codec
must populate those names from actual protobuf variants. Payload bytes remain
opaque because protobuf definitions live in another module. `RequestFuture`
returns typed envelope metadata; `PayloadFuture` returns just the payload.
`StreamFuture.start()` finishes construction of the response stream, whose
`poll()` yields one response, pending, or closed. Protocol error codes, messages,
and tags are retained in `RpcError`; its `IError.msg()` uses the imported
Rust error's display format. The imported `Internal` error-code discriminant
is zero, checked against the same pinned `zed.proto`.

`Serializer` receives the source's `Peer` struct name, declared field count of
two, and the actual `connections` field, including each connection's next
message counter. Channel endpoints and response tables are skipped, matching
the source's serde annotations. The serializer selects its native key format;
JSON serializers must reject unsupported structured map keys as serde does.

## Ownership and cancellation

`Peer`, `ConnectionState`, native endpoints, response tables, I/O captures,
pending requests, streams, and barriers own their resources. Shared clones
retain identity through actual Arc counts; streams retain a Weak reference to
their registration table. Dropping a started stream removes its transmitter.
An unstarted stream future retains a strong response-table owner until `start`
downgrades it to Weak. Abandoning it leaves its registration until a response
discovers the dropped receiver, matching the source's lazy cleanup guard.

The I/O cleanup guard is armed on its first poll. Completion or cancellation
after that point closes both response tables, removes the connection, and
releases the captured native owners. Dropping a never-polled I/O task releases
its endpoints; the source's not-yet-created guard does not remove the registry
entry. Call `disconnect` or drop the peer to remove that entry.

Borrowed map projections avoid creating accidental Arc owners during lookup.
Scoped explicit `Drop` calls release local channel pairs and connection
snapshots after calls through the native interfaces. This is necessary with the
validated compiler's conservative treatment of references passed to interface
methods, and preserves native resource lifetimes without changing the compiler.
Mutex-protected interior mutation is confined to table/map methods; no raw
storage reference is returned, and the owning Arc retains storage throughout
each locked operation. The final owner destroys the mutex and allocation.
Successful temporary Weak upgrades explicitly drop their Arc lease at scope
exit; exact reference-count and Weak-expiry regressions cover both stream
removal and closed-stream checks. Native handles can only be constructed through
the factory that requires their release adapter.

The test runtime uses real Arc/Weak endpoints and native-release counters. Its
19 behavior groups exercise forwarding and receipts, unary barrier ordering,
type/error handling, streamed terminal and error frames, dropped consumers,
failed sends, cancellation, keepalive and timeout priority, bounded
backpressure, serialization, and exact endpoint-release counts. Negative
fixtures reject peer reuse after a move and escaping a borrow from a local
Arc. The imported positive fixture checks shared identity and Weak expiry.

Reproduce with `python3 scripts/validate_top400_batch5.py --module rpcpeer`
after building the latest unmodified compiler with `scripts/update_v.sh`.
These checks validate local state machines and native integration contracts;
they do not claim a running websocket service or complete editor integration.
