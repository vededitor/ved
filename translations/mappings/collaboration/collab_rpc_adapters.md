# Collaboration RPC translation (rank 59)

`collabrpc` translates the production code of `crates/collab/src/rpc.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The pinned inventory has 134 function bodies,
two trait declarations, 112 comments, 80 macros, 81 closures, four derive sites and
11 async blocks. `Server.reset` and `Server.id` are test-support-only and excluded.
The source has no trailing inline test module. Source comments are retained in
`collabrpc/source_comments.v`, with explanations at important translated operations.

The ordered catalogue contains all 176 registrations: 141 request handlers,
33 message handlers and two stream handlers. Read-only, mutating and forbidden
requests remain distinct. Native leaf calls do not replace handlers: room/project
updates, contact/channel notifications, permissions, forwarding, response/error
handling, source ordering and reconnect cleanup execute in V.

## Ownership and scheduling

Build with `v -ownership -enable-globals -nocache -no-parallel`. The validated
compiler is V revision `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`.

- `Host`, `Server` and `Session` retain real `sync.arc` allocations. A cloned
  session shares its principal, service handles and connection identity.
- `ConnectionGuard` is a unique `Drop` owner. Production handshakes use one
  process-global atomic connection counter. The source's increment, limit check
  at 512, failure rollback and final decrement use sequentially consistent atomics.
- `Response` and `StreamResponse` are consumed at response/end boundaries.
  Their shared `Atomic[bool]` records whether a handler responded or ended.
  `response_send` marks before attempting transport; `stream_response_end` marks
  even when transport fails. The enclosing wrapper then returns the transport
  error to the client. Forbidden guest requests mark their response only after
  the explicit Forbidden response succeeds, matching the Rust ordering.
- `DbHandle` and `ConnectionPoolGuard` own native lock tokens. `DbReply` can own
  separate transaction guards, preserving database row locks after a temporary
  session mutex guard ends. A native adapter supplies `transaction_token` only
  for results corresponding to a Rust lock-bearing guard.
- `ResponseStream` owns a native stream token and its host. Each `stream_next`
  reads one item, checks its response message type and propagates the item's
  error. Scope exit or `close_response_stream` closes the native receiver.
- A successful `Handshake` owns its pre-upgrade guard. `accept_upgrade` consumes
  it and the socket resource. `handle_connection` retains the guard through the
  initial Hello/contact update, then releases it before normal message handling.
- `ConnectionLoop` owns the socket/session/server. Its polling order preserves
  teardown, I/O, foreground completion, then incoming-message selection. It
  reserves from a shared 256-permit counter before receiving each envelope.
  Foreground and background jobs own permits. Foreground cancellation drops
  its jobs; detached background jobs retain their own captured session/server.
- A disconnected connection removes itself from the peer/pool immediately.
  Room/buffer cleanup waits 30 seconds, unless teardown wins first. When the
  timeout and teardown are simultaneously ready, timeout is checked first,
  matching the source's second biased selection.

The pinned V compiler does not provide Rust's `Send`/`!Send` trait system.
Lock adapters must keep connection-pool and database guard tokens on the
executor thread that acquired them. This is an external lock contract; no
`unsafe` escape is used to bypass V move/borrow checks.

## Native leaf contracts

`Services` contains typed callbacks. Uninstalled database, transport, lock,
executor, stream, protobuf splitter, user-service, LiveKit and metrics operations
return explicit missing-adapter errors. Notifications whose source uses
`trace_err` log and continue; errors on `?` paths propagate.

| Boundary | Contract |
| --- | --- |
| Database | `DbRequest.operation` identifies one exact upstream database method. Arguments include acting user, connection, capability and typed payload. A callback returns an owned `DbReply`. |
| Locks | `acquire`/`unlock` implement the session DB mutex and connection-pool lock. `release_transaction` releases a lock-bearing query result. The session mutex and result transaction are separate resources. |
| Peer | `PeerRequest.operation` distinguishes sends, forwarded sends/requests, responses, error responses, stream opening/end, connection insertion/removal and ring requests. |
| Streaming | Opening returns a token. `response_type` supplies protobuf type metadata. `stream_next` returns one owned item or end, or fails. `stream_close` cancels/releases the receiver exactly once. |
| Concurrent calls | All `start_request` calls begin before `poll_requests` waits for a completion. Polling consumes the next completed future, in completion order. Canceling an already completed token is harmless. |
| Executor | `schedule` consumes a `Job` and retains it until completion/cancellation. It must not run cleanup before `not_before_us`. Call `run_job` to execute local policy. A canceled job is dropped. |
| Connection events | `connection_poll` returns a non-consuming readiness snapshot. `connection_commit` consumes only the selected event; lower-priority messages remain queued. A receive reservation permits at most one incoming envelope. |
| WebSocket | Native routing attaches `auth::validate_header` only to `/rpc`. The upgrade callback supplies `NativeConnection`; the V layer validates protocol/version/cap before accepting it. |
| One-shot sender | Optional `send_connection_id` is delivered once, after Hello and before initial contacts. Delivery failure is ignored by the adapter, as in the Rust source. |
| Protobuf | `Packet` retains its name and typed `Payload`; `opaque` retains uninterpreted fields of forwarded messages. Encoding merges the typed projection with those fields. Splitters implement imported worktree/repository chunking. |
| LiveKit | Token generation, permission updates, participant removal and room deletion are native leaves. Guest token selection and publish permission are local V decisions. |
| Prometheus | The metrics callback updates the process registry's two once-registered gauges and encodes the entire registry. Non-admin connection counting and project-count lookup order are local. |

The broad `Payload` record is a typed projection of many protobuf message types,
not a replacement wire schema. A production adapter must preserve protobuf field
presence, normalize typed enums and faithfully retain opaque fields. Native
protocol serialization, database implementation, Axum/Tungstenite sockets and
Tokio execution are missing sibling dependencies, not simulated successful work.

## Verification

The standalone example imports `collabrpc` and checks final native service,
connection-guard and stream release across an ordinary helper scope. The focused
V suite checks policy branches, response flags, incremental streams, database
lock release, transaction lifetime, message ordering, contact enum values,
notification pagination, connection limits and reconnect selection.

The compile-negative runner checks intended file/line/diagnostic for moved or
borrowed response, stream, host, guard and socket-message values and an escaping
borrow. Every negative case has a compiling positive control. Source inventories
prove coverage and provenance, not semantic equivalence; native integration still
requires the contracts above.

Commands:

```sh
V_COMPILER=/path/to/v bash scripts/test_collabrpc.sh
V_COMPILER=/path/to/v python3 scripts/check_collabrpc_ownership.py
python3 scripts/record_collab_rpc_translation.py /path/to/zed/crates/collab/src/rpc.rs
```
