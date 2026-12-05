# Outline picker translation

Rank 320 translates all 23 production functions and the one production comment
of `crates/outline/src/outline.rs` at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The trailing Rust test module is outside
this production scope. The original comment is retained next to its logic and in
the source-comment archive. Historical validation metadata is preserved separately.

The port implements editor registration, global-action downcasting, weak editor
actions, modal toggling, outline loading and all anchor conversion branches,
preview configuration, focus/render/dismissal, scroll restoration, row navigation,
preview buffer consistency, asynchronous search completion, selection and styled
rows. Mandatory anchor conversion failures discard one item; optional body and
annotation failures leave those fields absent. Conversion preserves source order.
Empty queries select the deepest containing symbol and keep the earliest tie.
Nonempty queries ignore parent-only entries and matches without positions, compare
scores with Rust's total floating-point order, and also keep the earliest tie.

## Ownership and asynchronous boundaries

Native entities, snapshots and immutable outlines use actual `sync.arc.Arc`
owners. Registered actions hold Weak editor owners; search completion targets a
Weak picker, and dismissal separately targets a Weak view. `NativeHandle` owns a
`NativeRelease` interface. Its final release invokes the destructor once and
consumes that interface and its captured owners.
The empty release collection is reset after draining it so its backing allocation
is freed as well. Empty-query search continuations explicitly drop their outline
Arc, including in an isolated module build where no external search-task type
contributes ownership metadata.

`OutlineTask` owns the snapshot and native source task, and `ToggleTask` owns the
editor and workspace until completion or cancellation. Empty outlines and a
vanished window release all captures without opening a modal. `MatchTask` owns
a native search and the latter's query/outline captures. Its worker completion
awaits without borrowing the UI delegate, releases the completed native task, and
returns an owned `MatchCompletion`. Only the separate UI continuation upgrades
the picker and borrows the delegate. Successful and rejected Weak upgrades and
temporary preview buffers release their owners before the operation returns.
The named `first_handle['a]` helper ties owner-array borrows to their lifetime.

Native schedulers own these tasks, invoke their worker continuations outside the
UI borrow, and drop replaced pending tasks. `OutlineSourceTask.await_items` and
`OutlineSearchTask.await_matches` are imported await boundaries: a concrete host
may suspend its owning worker. Their destruction must cancel outstanding work.

## Required native adapters

`Host` supplies missing GPUI/editor/workspace/picker operations, native fuzzy
search, anchor conversion and highlight combination. It installs the translated
observer and action objects, retains the returned `OutlineView` with its native
view, and routes picker callbacks to that view's delegate. `PickerConfig.project`
selects the preview-capable native picker; the ordinary picker is used without a
project. Display fields retain complete native style and path/anchor identities.
`window_available` represents the async window update failure that Rust ignores.
These required interfaces have no fake success implementation.

## Verification

Seventeen behavior groups cover all source branches plus native ownership:
mandatory/optional anchor failures, conversion order, global/editor actions,
modal toggling and window loss, selection ties, styling, preview failures,
confirmation/dismissal, late and mismatched completions, pending cancellation,
completed-task release, successful Weak-upgrade release, and captured destructor
context expiry. Three exact-line rejection fixtures cover moved data, borrowing
across a move and escaped native storage. An imported positive control exercises
valid Arc/Weak ownership. The batch9 validator runs production, normal behavior,
ASAN/UBSAN and those controls with the latest unmodified upstream compiler.
