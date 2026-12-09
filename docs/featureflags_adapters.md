# Feature flag application extensions (rank 982)

Pinned source: `crates/feature_flags/src/feature_flags.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).

The source's 34 function declarations/implementations are mapped, including default trait behavior, presence values, app fallbacks, view observers, one-shot enable observers and ready notifications. Presence defaults Off but resolves On for every received wire value. Enum descriptors retain ordered variants, independent default/on values and a required wire decoder. Stable value tags represent Eq-distinct enum values; the host must assign them consistently.

`App` is the typed boundary to the existing store and ui2 application event loop. It creates the default store for update/set operations, resolves store values, retains registered Observer values, resolves weak view/window identities and runs DeferredCall on a later turn. Source-local `Observer.notify` tracks the last resolved value, emits only transitions, forwards every flags-ready event after receipt and disables a one-shot observer only after its callback completes. Already-enabled callbacks are deferred immediately without registering an observer.

Subscriptions and observer state share real `sync.arc.Atomic[bool]` ownership. Dropping an attached Subscription cancels it; detached watch/one-shot observers remain registered until host lifetime/cancellation rules remove them. The ui2 host must purge inactive observers and implement the native weak-view lifetime. No Rust UI module is imported.

`DisableStaffCache` evaluates the environment lazily once; the application must retain one cache per process to match Rust's LazyLock. Values and descriptors own their strings; observing and resolving use borrowed values and exclusive app updates. All 41 original production comment tokens remain in the source ledger. Tests exercise presence semantics, fallback values, change deduplication, cancellation, deferred callbacks and ready notifications. Validation is recorded in `docs/top1000_tail20_featureflags_validation.json`.
