# Crease map ownership port

Rank 728 translates all 22 production functions and three source comments from the pinned `crates/editor/src/display_map/crease_map.rs`.

The module preserves monotonically increasing IDs, cursor insertion order, equal-start outer-range ordering, valid-anchor row queries, exclusive range ends, duplicate-removal behavior, persistent snapshots, metadata, and summary comparisons. Query references carry explicit V lifetimes tied to their owning snapshot. Callback clones retain actual `sync.arc` allocations. Inputs and snapshots are tracked by `-ownership`.

`SnapshotHost` supplies the sibling multi-buffer anchor resolution, ordering, and validity. GPUI callback interfaces are typed service boundaries. A persistent ordered array replaces the missing SumTree backend, preserving behavior with linear search and copy cost. Rendering callbacks remain shared owners; source-specific methods are implemented here.

The source audit, four behavior groups, two rejected ownership violations, and an imported positive control pass using unmodified V 0.5.3 `6e6cd114a0c0e26da3b296a75299bcf7b47a3fef`, including ASAN/UBSAN execution. Native editor integration is not exercised by these isolated module tests.
