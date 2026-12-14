# Fake language-model provider (rank 919)

Although named a test provider, this is a production source in the ranking; all
its provider/model/request/stream operations are implemented. The provider's
interior mutable state and completion channels use stable Arc allocations and
mutexes. Requests are moved into recorded history; returned histories/models
are independent copies. Streams retain their channel and mark receiver closure
on destruction; deleting pending requests closes the sender while preserving
already queued events. Request matching is oldest-first; last-send methods find
the newest request for the selected model. Token counts are FIFO.

The missing language-model request type is a complete typed JSON payload with
structural equality and deep copies; the host maps its request DTO losslessly.
Completion events carry their discriminator, text, and an opaque sibling
payload string. GPUI observable/settings entities are absent exactly as Rust
returns None, and authentication succeeds exactly as this fake provider does.

Rust futures/mpsc are represented by a thread-safe unbounded queue and explicit
`CompletionStream.poll` states (pending/event/closed). The application's executor
must attach scheduling/wakeups if it exposes this stream through an async ABI;
this data/state adapter does not claim native GPUI executor integration.
