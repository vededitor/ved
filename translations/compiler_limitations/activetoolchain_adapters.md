# Active toolchain status item

Rank 948 translates task construction, active-buffer tracking, default selection,
persistence, activation, rendering and item callbacks, retaining all comments.
Workspace and buffer identities use Arc/Weak. Native subscriptions are owning
`Drop` values with explicit release callbacks. The current compiler does not
release a nested subscription when replacing an optional aggregate, so the
private buffer slot is an owned array: replacement/final drop pops its value
and calls the idempotent subscription destructor. A release-counter regression
checks both replacement and final-owner cleanup. Tracker task captures own Weak
clones. Toolchain values move into results/state and independent defaults clone
selected list entries. A generation check rejects completions of replaced tasks.

`Host` is the missing workspace/project/database/UI2 executor boundary. Store and
language subscriptions route to `store_changed` and `language_changed`; UI2 runs
`run_pending` to publish metadata before selection/persistence and apply the
final toolchain result. Hosts that split worker/UI execution may use the owned
`pending_task` and `finish_tracker` boundary, publishing the returned metadata on
the UI thread; scheduling and callback attachment remain host work. Database id is required before selection lookup.
An existing selection is returned immediately. Otherwise the first non-global
user toolchain is preferred, then the first detected toolchain, and persistence
must succeed before activation. `Ui2Button` carries all source label, tooltip,
tab-index and click-action properties. `MissingHost` safely reports unavailable
services; it does not fabricate selections.
