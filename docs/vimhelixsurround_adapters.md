# Helix surround translation boundaries

All ten production functions are translated. `SurroundHost` names the missing
editor transaction, display movement, stable anchor, literal/tree-sitter pair
lookup and bracket-pair services. `UnavailableHost.snapshot` reports an explicit
unavailable error before an edit can run. Native hosts provide source-buffer
identity/offset mappings in snapshots, so excerpt aliases share insertion
counts exactly as in the source. Continuous buffers can use the default map. Optional `left_offsets` and
`right_offsets` retain the distinct biased mappings of display endpoints at
excerpt boundaries; absent entries use identity offsets.

The V code performs cursor-containment checks, direction-aware selection heads,
UTF-8 delimiter lengths, preserved anchors, requested insertion accounting,
stable edit sorting, edge clamping to actual inserted storage, and all add,
replace and delete control flow. A concrete deterministic editor host in tests
exercises the real edits and selection results, including touching selections,
read-only edits, aliasing excerpt offsets and syntax fallback.

Owned edit strings, operations, arrays and snapshots transfer by value.
Mutable hosts and Vim states borrow for the operation. `SurroundedEdge` carries
`Owned` even though its anchor fields are scalar, preserving its non-Copy Rust
semantics. Anchors are opaque revision-bound native handles; host resolution
must keep their originating buffer version available. Error paths restore the
clip state and close the transaction. Original production comments are retained
in `source_comments.v` and key ordering/clamping comments accompany the code.
