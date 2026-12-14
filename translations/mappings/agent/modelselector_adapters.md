# Model selector translation

Pinned source: `crates/agent_ui/src/model_selector.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 387. All 24 production
functions (including nested refresh/search helpers) are mapped in the companion
JSON; the trailing Rust test module is excluded. All seven production comment
tokens are preserved verbatim in `modelselector/source_comments.v` and beside the
corresponding logic where useful.

The translation implements favorite extraction and de-duplication, flat/grouped
list order, grouped search candidate construction, selection restoration and
clamping, favorite cycling, disabled-row confirmation, thread-only confirmation,
deferred query clearing, hover documentation, footer visibility and render data.
`Host` is the typed boundary for the missing AgentModelSelector, GPUI picker,
executor and `model_search::search` services. It receives both original fuzzy
candidate strings, so the port does not substitute an approximate search scorer.
The host can move the owned `MatchesTask` from `begin_update_matches` to its
background executor, then move `MatchesCompletion` to `complete_update_matches`
on the UI executor. `update_matches` is the synchronous convenience path over
those same operations.
The returned model/description/icon/cost and callback plans contain all source
render state; native GPUI construction is still required.

`list_models` and `selected_model` are scheduled together; their results enter
`refresh`. Watch notifications call `watch_changed`. Selected-model refreshes
return a generation; completion with a stale generation is ignored. `TaskLease`
owns the native cancellation/release function, so replacing a pending task and
dropping the picker release its task and subscription resources. Its cancel hook
must be idempotent after completion. Settings observation refreshes only when the
favorite set changes. Native weak-view lookup failure is handled before the host
calls a completion method, as GPUI would do.

The selector and favorite callbacks share a real `sync.arc.Arc` allocation, while
task leases and callback model IDs are owned. Read methods borrow their receiver;
The source `active_model` borrow is exposed as an owned `ModelView` retaining
the selected model's Arc allocation; `ModelView.get()` returns a lifetime-bound
borrow. A current compiler gap accepts an escaping reference to plain owning
array storage, so the port uses this retained view without unsafe access or a
compiler patch. The view may safely outlive the picker. An actual picker/API
fixture confirms that returning `view.get()` after its owner drops is rejected.
Models retained in both favorite and regular rows are cloned, matching Rust.
Borrowed option reads use shared helper receivers so an owning V match cannot
consume live picker fields. Flat/grouped model lists and output entries currently
use independent array copies at adapter boundaries.

Validation uses unmodified V 0.5.2, source revision
`929a437f0278ec29a60348bfc04f629b09c28b30`, with `-ownership -nocache -cc gcc
-gc none -no-parallel`; the production library also uses `-no-skip-unused`.
Nine behavior groups cover favorites, search candidate/group handling, stale
refresh cancellation, disabled/secondary confirmation, cycling, descriptions,
callback ownership, and picker configuration. Ownership fixtures check moves and
escaping borrows, with a positive shared-owner/borrow control.
