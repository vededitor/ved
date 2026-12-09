# Browser Fetch client boundaries

Rank 927's 14 production functions/declarations and 16 original comments are
translated. The implementation buffers request bodies, maps credential and
redirect policies, validates header strings, checks Fetch/Response failures,
skips malformed response header entries with warnings and exposes a streamed
response body. A FollowLimit value maps to browser Follow, matching Rust's
intentional use of the browser policy rather than implementing a new limit.

`Host` names the external browser and runtime leaves: foreground dispatch,
Request construction and Headers.set, global Fetch/Promise resolution, asynchronous
request-body reads, bounded async channel operations, ReadableStream reader polls,
cancellation, main-thread pump scheduling and logging. `MissingHost` explicitly
rejects unattached services. A native implementation must schedule Fetch/pump work
on the browser main thread, preserve `browser fetch task was canceled` for a lost
foreground completion channel, and propagate FetchTask's returned errors unchanged.
No network success is fabricated by the port.

The response pump is an executable nonblocking state machine. Native scheduling
resumes `pump_response_body` on readiness. Its bounded channel capacity is eight.
A backpressured send retains its owned chunk; no subsequent read starts until the
send is accepted. `Host.try_send_chunk` borrows the candidate and must copy it only
when returning ready, never retain that borrowed reference. A closed receiver
cancels a data stream; a closed receiver after a stream error logs the original
source message without an extra cancellation. EOF closes the sender. Body reads
retain partially consumed chunks and report Pending, errors and zero-byte EOF.

Requests and send/fetch continuations move their owned fields. Executors, browser
handles and channels use `sync.arc.Arc`; native final release uses a typed resource
destructor. The body owns a cancellation guard: dropping it signals the pump and
releases its channel and buffered data. String accessors return owned copies, and
body/response handle slots and optional byte results use explicit presence flags
with ordinary owned fields. Empty handle slots retain an inert no-op resource. This
avoids the current compiler's double cleanup of owning optional-field projections
while preserving the handle's lifetime. Response bodies are private and are moved
out through `Response.take_body`, which clears the original slot. All acquisition
and destruction still compile and execute with ownership checking enabled.

The pump's mutable optional pending-chunk binding is a move in V ownership mode.
The Pending branch explicitly restores that chunk to the pump before yielding.
This preserves Rust's suspended async send without weakening ownership checking.

Focused behavior tests exercise request buffering, policy/header mapping, malformed
header iteration, error propagation, bounded-channel backpressure, partial reads,
EOF, body-drop cancellation and stream-error delivery. Imported controls retain a
borrowed client and shared executor, and reject request reuse after `send`.
