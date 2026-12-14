# Zed edit-prediction delegate (rank 998)

All 17 production functions are mapped in the translation record. The upstream
file has no production comments. Entity handles use `sync.arc.Arc`; cloning adds
a real strong owner, and downgrade returns a real `Weak`. The ui2 host associates
native registry entries with these shared identities. `new_native_entity` installs
the native release callback, which runs once when the last strong owner drops;
`new_entity` is an identity-only constructor for hosts without native resources.
The host must not recycle an identity while a strong owner exists. Immutable edit
text also uses `Arc[string]`; cloned edit previews retain their resource owners.

The constructor owns project/buffer/store handles, registers the project, and
installs the detached store observer. The host routes its callback to
`store_changed`, which requests ui2 notification. The host's observer registry
must use weak observer lifetimes so registration does not retain a closed view.
Optional singleton and file handles use zero-or-one owning arrays so callers
borrow stable entries rather than extracting an owning Arc from a borrowed
option. File presence is a native File identity, not a path: different worktrees
and private/local files retain their distinct metadata through the host registry.
Prediction lookups, returned suggestions and optional edit previews use the same
zero-or-one convention. Consume an entry with `pop()` or borrow it in place. This
avoids an observed upstream V C-generation issue where extracting an owning
option field can destroy the original and extracted value twice; ownership
checking remains enabled and the compiler is unmodified.

`Host` supplies only sibling/native operations: store queries, buffer snapshots
and anchor conversion, prediction interpolation, account/organization settings,
filesystem-backed settings writes, refresh scheduling, and UI notification.
`MissingHost` explicitly rejects every operation. The method
`write_collection_choice` receives an explicit `CollectionPatch`; the translated
`apply_collection_patch` initializes optional language edit-prediction settings,
preserves unrelated settings, and assigns the explicit Yes/No value. The host
invokes that mutation inside its native settings-file update. Failures from unavailable
adapters propagate as V errors; an optional prediction remains distinct from an
adapter failure.

Source-local logic retains staff/organization gating, disabled data collection
without a singleton file, account eligibility, local interpolation refresh
suppression, refresh-context ordering, discard-reason mapping, interpolation
failure/empty rejection, jump handling, and nearest-edit grouping. Group expansion
is relative to the original closest edit rather than chaining adjacent ranges;
ties select the first edit. Cursor anchors retain their offset into inserted text,
and refresh durations retain seconds/nanoseconds without truncation. End expansion uses live buffer start rows as the
source does. Invalid empty jump data reports an error instead of a Rust unwrap
panic. Snapshot and edit outputs are independent owned copies; mutable methods
exclusively borrow the delegate.

Focused regressions check nearest-range ties/gaps and actual Arc/Weak expiry.
Native buffer interpolation, RPC/store state, and ui2 event dispatch remain host
integration work and are not fabricated by successful placeholders.
