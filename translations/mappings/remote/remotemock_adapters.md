# Mock remote transport adapters

Rank 620 translates all 31 production functions, including MockDelegate after
the excluded inline Unix tests. All 71 production comments are retained in the
source ledger, including the original usage example. The V implementation has no
Rust UI dependency; context tokens and executor integration belong to ui2.

The registry creates unique identifiers, replaces pending entries for reconnection,
checks exclusive ownership before enabling TCP proxying, and removes entries when
taken. The returned pending future waits until the connection guard is sent or
dropped and can yield its owned connection only once. MockConnectionOptions is
explicitly Owned/IClone although its only field is scalar, matching Rust's Clone
without Copy. Shared connections, contexts, interceptors and external forwarding
handles use real Arc owners; guard state uses Arc atomic ownership.

The mock channel clients use real in-memory, mutex-protected queues. Sender clones
keep channels open; dropping the receiver closes it. Proxy polling drains server
messages before client messages, applies the correct interceptor, sends lossy
bounded activity notifications only for server traffic, and exits with 1 when a
source channel closes. Reconnection replaces server endpoints and disconnects the
old pump. Exit-code overrides and external forwarding preserve the original
future behavior, including holding the activity sender while forwarded work
remains pending. `ProxyTask.poll` is the explicit future that ui2's background
executor must drive; this module does not start a native event loop automatically.

Command construction preserves mock shell flags, optional TCP working directory,
launch versus attach arguments, port forwarding, and the exact binary stdio
bootstrap script. The RemoteCommand encoder remains a required typed callback
from the sibling command codec. Envelopes retain an opaque encoded protobuf
payload. External connection options retain their serialized payload, because
SSH/WSL/Docker option parsing belongs to the sibling module. Context release and
interceptor/forwarding callbacks are static entrypoints over owned handles.
The disconnected ChannelClient implements the transport endpoint behavior;
protobuf service handlers and global App registry binding remain integration work.
MockDelegate's unreachable methods panic, and the source's deliberate no-op kill,
upload and status operations are preserved.

Repeated owning-option projections were observed to consume an interceptor after
its first message on the current compiler. Internal presence flags and shared
callback handles therefore represent optional configuration. The unset interceptor
is a private pass-through; unset external forwarding reports an error if somehow
invoked, and its presence flag prevents such calls. This preserves repeated
borrowed access and does not modify or disable the compiler's ownership checker.
Short-lived context and delegate clones have explicit deterministic release.

Six behavior groups cover registry guard and reconnection behavior, all command
forms, biased forwarding/interception and activity pressure, overrides, final
connection/context release after ordinary scope exit, and real `/bin/sh` execution
of exact and truncated binary frames with PATH=/nonexistent. Imported ownership
fixtures allow shared queue access and reject moved receivers and non-Copy options.
