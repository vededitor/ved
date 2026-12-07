# Vim increment and decrement

Complete production port of the pinned Rust source. Numeric wrapping, signed transitions, padding, hexadecimal case, boolean case, UTF-8 scan boundaries, selection traversal and incremental deltas are preserved. `Host` is the missing editor/GPUI boundary for snapshots, tracked anchors, transactions, selection updates and actions; `ActionRegistry` registers the two handlers. Source-local decision logic stays in V. Snapshots own text; queries borrow it; edits transfer owned replacement strings into the host. Anchors are copyable identity values. The host must implement source-compatible anchor bias and transaction semantics.

The source map inventories every production function and comment. Inline Rust tests are excluded; focused V tests cover radix overflow, Unicode scanning, date/version separators, selection truncation and toggle casing. Ownership fixtures check a retained snapshot borrow and reject use after move.
