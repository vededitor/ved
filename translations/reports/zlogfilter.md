# Log scope filtering

The port preserves breadth-first scope-tree construction, duplicate replacement,
default/environment/settings precedence, inherited scope limits, exact module
matching, crate-name fallback, platform defaults, all log-level spellings, and
the maximum-level fast path from the pinned Rust source. Empty scope components
and the four-component depth boundary follow the original iterator behavior.

Rust's process-wide statics are an explicitly owned `Filter` context. The host
keeps one context for global logging. `Filter.clone()` retains the same actual
`sync.arc.Arc` allocation; it does not copy the environment or map. Atomics retain
the fast-path counters and a native reader/writer lock protects the map and
one-time environment installation. A narrowly scoped interior-mutation conversion
is guarded by that lock. The native lock has an independent Arc lease with a
custom destructor; the enclosing state uses V's generated recursive destructor,
so its map, environment and atomic owners are also released. A separate
initialization bit models `OnceLock`; refresh borrows the installed environment
directly in place, preserving it across every settings update without allocating
temporary optional headers. The last owner destroys the lock and owned state. The
native lock is non-poisoning; V panics terminate the process instead of Rust's
recoverable lock poisoning.

`EnvFilter`, scope constants and crate-name extraction provide the absent sibling
module boundaries. Invalid-setting diagnostics currently use stderr in place of
the zlog warning sink. Native logging integration must forward configuration-change
trace notifications to the host logger. No source-local filtering function is a
placeholder. Settings, scope strings and lookup structures are borrowed; retained
keys and map nodes own independent strings. Tests cover tree structure, precedence,
strict module matching, shared reads, repeated environment-preserving refreshes,
rejected reinitialization, and final resource destruction observed through a weak
lock lease, plus positive and negative ownership compilation.
