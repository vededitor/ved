# Buffer diagnostic sets

Port of `crates/language/src/diagnostic_set.rs` (rank 805) at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all 21 production functions and all 48 source comment tokens, including the full generic coordinate, reference, group, and summary implementations.

## Entries, coordinates and LSP output

`DiagnosticEntry[T]` owns its range, a `DiagnosticHandle` containing the existing `languagediagnostic.Diagnostic`, and optional shared related information. The optional related list uses zero or one `Arc`, preserving both None and Some(empty). `new_entry` starts with no related information. `map_coordinates` consumes its entry and takes a mutable typed context and mapping function, representing Rust's `FnMut`. It maps the main range first, then the related locations in this buffer in their original order. Other-file locations and their messages retain their values. The complete diagnostic metadata follows the entry, including code, registration, markup message, source, severity, group, flags, and nested JSON data.

`DiagnosticEntryRef` owns a read guard for the diagnostic and owns its coordinate range. `reference.diagnostic.borrow()` exposes the original immutable diagnostic through a lifetime-checked borrow. Equality against an owned entry compares the range and diagnostic, excluding related information as in the source. `to_owned` clones those values and deliberately leaves related information absent. Resolving an entry, reference, or group converts both coordinate endpoints while retaining the original diagnostic payload through its guard.

The LSP stub validates coordinate narrowing, emits code/severity/source/message/data, converts in-buffer related ranges using the supplied file URI, and preserves external-file locations. It retains Some(empty) related information and leaves the remaining LSP fields at their defaults. Message conversion uses the existing language diagnostic module, including original LSP markup and untrimmed text where that module retains it.

## Construction, interval queries and grouping

`from_sorted_entries` consumes entries in their supplied order. `new_set` consumes UTF-16 entries, orders starts ascending and ends descending, then anchors both main and related coordinates with `anchor_before` semantics.

The original source constructs and queries a `SumTree`; it does not modify an existing tree. This port implements that subset with an immutable balanced interval tree and owned entry arena. Every internal node aggregates the source `Summary` fields. A set clone retains one `Arc`, so its entries and tree are shared without copying. Traversal uses an explicit node stack and prunes subtrees whose maximum end and minimum start cannot intersect the query. It stays lazy and emits the original entry order or its reverse. Raw entry iteration returns an owning `EntryLease`; `lease.borrow()` exposes the entry with a lifetime tied to that lease.

Range boundaries use the source biases: the start is anchored before its offset, and the end uses right bias for inclusive queries and left bias for strict queries. Inclusive overlap accepts equality at either edge; strict overlap requires both inequalities. The iterator resolves output coordinates against the supplied current buffer snapshot, so stored anchors can follow edits rather than retaining stale offsets.

Grouping collects each diagnostic group, orders its entries by start, discards groups without a primary diagnostic, and selects the first primary in that order. New output groups are ordered by their primary position and language-server ID. Existing output entries retain their order; the implementation sorts the new groups before appending, which produces the same suffix ordering as the Rust operation. A single-group iterator filters in stored order and resolves each matching entry lazily.

Summary initialization uses the buffer's minimum and maximum anchors. Aggregation retains the minimum start, maximum end, and total count, while `start` and `end` become the last added summary's coordinates, matching the source's separate use of extrema and final-item positions.

## Ownership and native boundaries

Entries move under `-ownership`. `map_coordinates` consumes its input into a mutable owner and explicitly invokes its generic destructor. That destructor drains and releases related `Arc` handles, then destroys the diagnostic and range. This avoids relying on an implicit generic-array cleanup path that the current compiler did not emit for every coordinate instantiation. The only unsafe block frees the now-empty array allocation after its owned elements have been drained; it does not bypass a borrow or duplicate a resource.

The port uses owning guards at generic result boundaries. A direct generic record containing `&Diagnostic` was accepted by the current compiler when its field escaped a local entry, and an address-sanitizer probe demonstrated that its storage could already be freed. That representation is not shipped. `DiagnosticHandle` and `EntryLease` instead retain concrete Arc owners, and only their concrete named-lifetime borrow methods expose pointers. Imported negative fixtures verify that those pointers cannot escape their local guards. Returning an owning guard itself is safe and is exercised by the positive fixture.

Iterators retain the immutable tree. Range and group iterators also clone the snapshot owner, so the native snapshot remains valid even if an iterator is returned from the scope that created it. An entry lease can then outlive its iterator while keeping the entry arena alive. Reference/group results retain their diagnostic values independently. These retained owners strengthen the runtime lifetime guarantee while preserving the source's immutable read values, order, overlap rules and coordinate conversion.

Snapshot adapters share one native release obligation through Arc; comparison and coordinate functions borrow it for each operation. No raw borrowed snapshot or diagnostic pointer is stored in an escaping generic result. The typed snapshot interface covers the missing text module's stable anchors, comparison, `ToOffset`, and `FromAnchor` operations; absent implementations fail explicitly. Behavioral tests use a deterministic snapshot adapter, including a changed-coordinate snapshot, rather than claiming integration with Zed's full text buffer.

The port reuses `languagediagnostic` for diagnostics, shared messages, related-location records, and LSP message conversion. JSON cloning recursively preserves the existing value variants. Coordinate input arrays are built with owned append operations before transfer, an idiom accepted by the current ownership checker. The compiler is the latest unmodified managed build; no compiler patch or downgrade is used.

## Validation

Twelve behavior groups cover stateful mapping order, related-coordinate conversion, reference equality, owned-copy behavior, LSP markup and related URIs, optional empty lists, conversion failures, construction ordering, strict/inclusive/reversed and zero-width queries, lazy pruning, current-snapshot resolution, group ordering and primary selection, summary aggregation, and shared-owner cleanup.

Weak observers check the actual lifetime transitions: mapping releases its consumed related-list owner, mapped messages disappear after their final owner, and a cloned set retains its messages until the final set drops. The snapshot resource also has an exact final-release counter. The escape tests return owning diagnostic guards and iterators from factory scopes and then read their payloads after the original entry, set and snapshot have gone. Exact release counters verify that the iterator retains its snapshot and that an entry lease retains its arena after the iterator drops. Five negative public import fixtures require rejection of a moved entry, a moved set, and diagnostic, entry-lease, or summary borrows escaping their local owners. The positive fixture exercises an imported owned entry, shared set, lazy range query, owned result, and safely escaped diagnostic guard.

The focused gate audits the source mapping, compiles every declaration with `-ownership -gc none -no-skip-unused`, runs all behavior groups and public fixtures, and repeats successful executions with address and undefined-behavior sanitizers. Its report fingerprints this module, its dependency, and the unmodified compiler.
