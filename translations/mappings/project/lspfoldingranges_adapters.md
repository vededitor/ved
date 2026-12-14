# Folding range boundaries

The rank 859 port implements all six production functions and retains four
comments. It preserves per-buffer/per-server caches, vector-clock comparisons,
missing-server queries, shared in-flight work, the thirty-millisecond debounce,
refresh propagation and fetch-ID guards against stale completion.

An Arc-owned future retains the pending buffer and scheduler token. The cache
and returned task share that owner; the executor gets a weak registration.
Dropping the final owner cancels the native task. Shared state changes occur on
the serialized GPUI context executor, and await_task retains its owner until the
host wait completes. Public failures yield an empty range list as in Rust.

Typed operations provide scheduling, context access, RPC transport, local LSP
requests and response decoding. The port starts every remote decoder before
awaiting results, preserves partial successes and reports an all-error batch.
Snapshots supply exact anchor ordering. Tests cover shared task identity,
cancellation, weak/native lifetimes, server-set changes, version changes,
stale completion, downstream errors and local/remote response behavior.
