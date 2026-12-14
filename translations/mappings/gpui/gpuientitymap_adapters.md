# GPUI entity map translation

`gpuientitymap` translates the complete production section of
`crates/gpui/src/app/entity_map.rs`, including its leak detector and backtrace
formatter. The mapping inventories all 91 source functions and 213 comment
tokens. The implementation stores heterogeneous, owned V values in typed boxes;
it does not substitute native numeric handles for entity values.

The map owns a real `sync.arc.Arc` allocation containing synchronized reference
counts. Strong entity handles retain their own logical count and only a Weak
reference to that allocation, matching the Rust layout. Cloning and upgrading
increment the count under the same lock used for releasing the last handle.
Upgrade cannot resurrect a zero count. The last handle queues an entity for the
next effect-cycle cleanup; the payload remains owned by the map until
`take_dropped`. Removed slots receive a new odd generation before reuse. The
representation follows the pinned slotmap 1.0.7 key layout: low 32 bits for the
slot index, high 32 bits for its generation. FFI conversion forces an odd
generation, as `KeyData::from_ffi` does. See
[slotmap's key source](https://docs.rs/slotmap/1.0.7/src/slotmap/lib.rs.html).

`EntityMap.read` and `Lease.get` return explicit lifetime-bound borrows.
`lease` removes the value from the map while it is updated; double reads or
updates fail instead of aliasing the mutable payload. `end_lease` consumes its
guard and restores the owned value. Abandoning an unended lease panics.
`Lease.with_mut` and `Lease.update` provide safe mutation of primitive values
without raw pointer writes. Downcasting consumes the erased handle and returns
either a typed handle or the original rejected handle, preserving its count.
The optional map-retention handle is also a real Arc owner.

The source's `AppContext`, `VisualContext`, `App`, `Window`, and `GpuiBorrow`
belong to other modules. Their missing integration is represented by typed
generic context adapters and native guard owners. A context adapter must provide
`read_entity`, `update_entity`, `update_window_entity`, `with_window_entity`, and
`as_mut` when the corresponding forwarding method is used. Its `GpuiBorrow`
native guard must restore the leased entity when released. The entity wrapper
implements the local upgrade, failure-context, callback and notify behavior;
tests drive read/update/write/window operations through a deterministic adapter.

Access tracking records only the innermost scope, merges a completed scope into
its parent, and eventually returns all accesses for the frame. Deferred release
removes IDs from every open scope as well as the frame. Reused draws filter IDs
whose generations were already cleaned up. Entity comparison and hashing
preserve the source's ID-only semantics, while context validation compares the
actual reference-count allocation identity.

Leak tracking is enabled for test builds and `-d gpui_leak_detection`, with an
explicit constructor available for integration tests. Snapshots ignore entities
that were already alive. Handle IDs distinguish individual clones; release
diagnostics consume their tracking records as in the source. The
`LEAK_BACKTRACE` setting is cached on first use. Native stack capture, symbol
resolution and frame formatting require the callbacks in `Runtime`; missing
callbacks report that their adapter is absent. Frame stripping and current-dir
path shortening remain translated local logic. V panics abort rather than
unwind; the default panic-state callback therefore reports false, and a runtime
with unwinding can supply its own state callback.

The synchronized count table uses one lock instead of per-slot atomic counts
under a reader lock. This preserves count/update ordering and upgrade behavior
while trading fine-grained concurrency for a smaller integration surface.
Map context validation remains active in all V builds.

Successful upgrades of the count-table Weak reference use explicit idempotent
`defer owner.drop()` guards, including early returns under locks. A regression
observes the actual shared allocation through Weak after a whole map scope ends,
covering allocation, clone, upgrade, release, context validation and release-error
queries. Logical entity-count tests alone do not detect an accidentally retained
Arc owner of this table.

`take_dropped` transfers its erased payloads into `DroppedEntities`, a concrete
`Owned, Drop` collection representing the source's returned `Vec`. `len` reads
the collection, `at` borrows an entry with a lifetime tied to the collection,
and `pop` transfers one owned entry out. Both the collection and a removed
`DroppedEntity` explicitly destroy their remaining erased payloads. Native Weak
expiry tests verify that deferred values stay alive until collection destruction,
and that popped values survive the collection and release exactly once when
consumed. A negative fixture rejects a borrow escaping the collection's scope.
