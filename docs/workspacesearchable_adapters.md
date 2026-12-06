# Searchable workspace items

Source: `crates/workspace/src/searchable.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, lines 1–572,
GPL-3.0-or-later. All 65 production function declarations/bodies and all four
source comment lines are represented in the source map and `source_comments.v`.

## Translated behavior

`SearchToken` preserves its Copy/default/value behavior. `Direction` defaults
to Next and reverses direction. Search options preserve their all-false derived
default and the searchable-item trait's separate all-enabled-except-find-in-results
default. `FilteredSearchRange.default_range` represents Rust `Default`.
`SearchEvent` is deliberately non-Copy, although its only field is a discriminant:
the Rust event derives Clone without Copy. Search option records, directions,
filtered-range choices and the imported seed-query setting are Copy.

The default searchable-item methods preserve selection support detection, empty
matches with token zero, no-op visibility/range/selection hooks, ordered
replacement through the supplied iterator, directional wraparound, and the
default find-with-token operation that retains the found matches and pairs them
with token zero. Navigation retains the source's nonempty-match precondition.
Native overrides receive the same values and token. A custom replacement hook
can leave part of the iterator unconsumed.

The handle implementation forwards reads and updates to the shared item owner.
It validates erased match types before update, activation, selection, replacement
and navigation, matching the Rust downcast-and-unwrap behavior. Active-match
lookup returns an empty optional result on a type mismatch. Replacement iterator
downcasts occur as elements are consumed; the temporary cast requirement is
restored when the call finishes. Found matches keep their type identity and
payload order, and explicit or default search tokens survive result conversion.

Strong handle clones and both AnyView conversions retain the same entity.
Equality compares source entity IDs. Weak handles use actual `sync.arc.Weak`
storage; upgrades fail after the final strong owner expires. Consuming conversion
to `AnyWeakEntity` transfers a weak owner. Hashing forwards the entity ID to the
provided typed `write_u64` hasher boundary, corresponding to Rust's generic
`Hasher` input.

## Native and sibling boundaries

| Missing dependency | Typed V adapter |
| --- | --- |
| `Item`, `SearchableItem`, GPUI `Entity<T>` and `Context<T>` | `SearchableItem`, mutable `ItemData`, `ItemCallbacks`, and an Arc-backed `SearchableItemHandle` |
| Arbitrary associated `T::Match` and `AnyVec` | Owned typed payload records with a `u64` type identity and checked `Matches` storage; the host encodes/decodes its native match payload |
| Native project search query | Owned `SearchQuery` record passed by real Arc or borrowed reference as in the source |
| GPUI `Task` scheduling and async awaiting | Ordered synchronous result-returning callback completion; asynchronous host scheduling remains external |
| GPUI `Window` / `App` | Typed application/window context records and required subscription callback |
| GPUI event subscription | Existing translated `gpuisubscription.Subscription`, including cancellation on Drop |
| Boxed event closure | Consumed `SearchEventHandler` with owned payload and a typed borrowed-event callback |

The native item callback implementations, editor matching/replacement engine,
view rendering and scheduler are not provided by this source file. Required
unconnected operations return explicit `service is not connected` errors.
Source-defined no-op/default methods remain operational. Native callbacks that
receive an owned query Arc or event handler must consume/release it or retain it
in their own owner. The supplied unavailable callbacks release owned inputs.

Result-returning V methods expose native boundary errors where the Rust service
is infallible. Because this compiler cannot express `!?uint`, active-match lookup
returns `!OptionalIndex`, whose `index` field preserves `Option<usize>`. Platform
indices use V `uint`. Application updates require exclusive item access;
read-only option access uses a native read lock. Overlapping conflicting item
borrows fail explicitly. This local ownership layer does not implement GPUI's
executor or thread-affinity checks.

## Ownership and lifetime adaptation

Match collections own a concrete Arc storage object. `MatchRef` is an owning
view that retains this storage, and its borrowed `get['a]()` result is tied to
the view's lifetime. Retaining storage lets an element view safely survive the
original collection owner while preventing a raw reference from escaping the
view. Match iterators preserve order and retain element views; advancing clones
only an Arc handle, never a match payload. The native owned payload's explicit
Clone operation copies its string, as Rust's Clone bound permits.

Concrete Drop methods release nested Arcs, Weak handles, array elements and
owned strings. No compiler modifications are used. Regression tests check
final entity-owner expiry, retained match-view cleanup, query cleanup on a
missing-service error, match-result cleanup, and subscription cancellation.

## Verification

Eight focused behavior groups exercise the defaults, wraparound, every item
forwarding operation, default/custom tokens, ordered and partially consumed
replacement iterators, runtime type mismatch handling, strong/weak identity,
view conversions, event forwarding and valid resource cleanup. The imported
positive fixture runs a retained match view after its original collection is
gone. Three compile-only negatives reject reuse of a moved scalar event,
reuse of a consumed handle, and escape of the lifetime-bound borrowed match.
The batch uses latest unmodified V 0.5.3 `7f191cf` with
`-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
Final normal and sanitizer results are recorded by the root batch validator.
