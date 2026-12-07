# System window tabs translation

`systemwindowtabs` translates rank 645, including settings change observation,
action registration, native tab selection and closing, context menu targeting,
drag reordering and detachment, measured widths, visibility and drag previews.
The render models retain the source's labels, colors, close-button placement,
hover mode, tab dimensions, scroll state and action routing.

`NativeTabs` is the missing GPUI/native platform boundary. `execute` must perform
both controller bookkeeping and the platform operation for move/merge commands;
`open_recent` opens a new window. Window IDs are weak native identifiers, resolved
by the adapter for each dispatch, matching `AnyWindowHandle::update`. The explicit
missing implementation returns errors. Failed updates in multi-window loops are
ignored as upstream does; direct calls expose failures to the embedding code.

Tabs, titles, render models and drag snapshots own their storage. Read methods
borrow receivers and input vectors. Snapshots copied into callbacks are cloned;
the optional drag state is cleared before native drop/detach dispatch. The native
renderer supplies actual pixel painting, focus routing, controller subscriptions
and settings-observer registration; the module provides their complete callback
bodies and render decisions. It does not start an OS window by itself.
