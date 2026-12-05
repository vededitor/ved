# LSP log store translation

The production code in `crates/project/src/lsp_store/log_store.rs` is translated
in `lsplogstore`, including RPC request timing, bounded log retention, project
events, stream ownership, downstream forwarding and Copilot subscriptions.

`Host` declares the missing GPUI, LSP, RPC and asynchronous-channel operations.
Native integrations must retain consumed handlers and workers, poll channels,
and apply `IoDelivery` on the store's executor. The module implements all local
branching. `Entity` uses a real `sync.arc.Arc` allocation with a native release
callback; `WeakEntity` does not keep the native owner alive. Native identity IDs
must be unique for GPUI entities. Language-server replacement additionally
compares Arc allocation identity, so replacing a server with the same ID still
replaces its subscriptions.

V arrays model Rust deques and ordered maps. An optional owning native resource
uses a zero-or-one element array where repeated optional extraction would move
the owner. The stream set is deduplicated, migration unions peer subscriptions,
and RPC storage exists only while at least one view or downstream stream owns it.
The original ring bound deliberately retains 1,999 messages. Server keys returned
by `server_keys_for_project` are owned clones in an eager snapshot; borrowed log
and trace getters carry explicit lifetimes. Request parsing uses strict JSON
types so numeric and string IDs remain distinct and invalid IDs are ignored.

The included behavior suite exercises filtering, Unicode trimming, bounded
retention, timing, invalid requests, stream refcounts, reconnects, forwarding,
project ID collisions, server generations, workers, and Arc/Weak lifetime rules.
Native services are required adapters, not an embedded editor runtime.
