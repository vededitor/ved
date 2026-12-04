# Debugger running session translation

This module translates rank 166, `crates/debugger_ui/src/session/running.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its 70 production
functions, nested closures, render branches and 12 real comment tokens are
mapped in `debuggerrunning_translation.json`. Four `cfg(test)` accessors and
the trailing inline test module are excluded. `source_comments.v` retains the
original comments, including the NodeJS terminal explanation.

## Implemented behavior

`RunningState` creates the child views, owns subscriptions, restores the imported
pane layout when available, and otherwise builds the source's three-pane layout.
The first pane contains frames and breakpoints; the second contains console and
variables; the third contains the debug terminal. The group axis is the inverse
of the dock axis. The frames view in the default layout intentionally uses the
plain constructor; the separate stack-frame constructor installs its control
strip when called by imported deserialization.

Typed element trees preserve the source's zoomed-pane selection, search actions,
variable disabling, focus and hover behavior, tab backgrounds/tooltips,
indicators, extra controls, drag previews, drop targets and zoom controls. The
native renderer materializes these trees and routes `UiAction` values to
`handle_pane_action`; hover events call `SubView.on_hover`. The zoom handler reads
the current state when clicked, while its tooltip describes the rendered state.

Pane operations preserve the supported-kind ordering, append previously absent
items to the last pane, locate the first matching item for removal, refresh only
active terminal toolbars, and delegate directional navigation to the workspace
when no debugger pane lies in that direction. Pane events update the host pane,
active pane and serialization request. Default pane construction, subscription
replacement and layout inversion are local code.

Thread selection preserves an existing matching thread, otherwise chooses the
first thread, and leaves the selection unchanged for an empty list. Re-selecting
the current thread does not refresh the stack. Thread commands require a selected
thread; stepping reads the current granularity. Rerun takes both saved scenario
options even when it falls back to restart. Session stop/shutdown clears the
active breakpoint position; shutdown kills the terminal task only when the
session is booting. The quit job retains the debug terminal until shutdown ends.

Configuration transforms recursively visit object values and arrays, strip the
source's quoted `$ZED_` wrappers, and preserve the separate program/cwd path
resolution pass. Process substitution replaces every occurrence inside string
values. A process placeholder in the scenario label triggers selection, but the
label itself is left unchanged, as in Rust.

Scenario resolution validates the adapter configuration, resolves an optional
build template or named task, determines a locator when needed, applies a remote
shell only to a system-shell task, saves according to task policy, creates the
terminal view, waits for a successful build, and runs the locator/configuration
conversion and merge when the original configuration was invalid. A valid
configuration still runs its requested build. Local error branches retain the
source messages and ordering.

Run-in-terminal handling starts with the session's project environment, accepts
only string-valued request environment entries, selects request cwd or binary
cwd, and applies the NodeJS inspector exception exactly: a bare Node executable
with flags has no command, while more than one non-flag argument selects the
first argument as the command. The returned terminal result is sent through the
response sender, including missing-PID errors. A sender failure becomes the
outer job error.

## Ownership and execution

Native entity, focus, terminal and registry handles use real
`sync.arc.Arc[debuggerrunning.Resource]`; weak captures use the corresponding
`Weak`. A `Resource` owns one native token and releases it through `Drop`.
Native bindings must allocate one wrapper per independently owned native token;
shared entity references clone the Arc. Subscriptions and scheduled task handles
are unique values whose destruction cancels the native registration/task.

`RunningState.active_pane`, `session` and `stack_frame_list` return explicit
apostrophe-lifetime borrows. Native reads return owned snapshots so no GPUI read
guard escapes a callback. Read-only arrays of owning handles are traversed by
indexed borrows. Temporaries that were promoted by earlier ownership compilers
have explicit `drop_owned` boundaries; tests assert the observable Arc counts.
All Arc/Weak generic arguments are module-qualified. No owning V `shared` fields
are used.

Deferred split, panel activation, serialization, quit, resolution and terminal
jobs implement `Owned`, so they are consumed once. Resolution jobs retain the
project, task context and registry and weakly capture the running view. Terminal
request jobs retain the running view strongly, matching `cx.entity()` in Rust.
Error-ready jobs have no payload, so they release input owners immediately.
Arrays representing optional imported handles or configuration contain zero or
one owned value; adapters preserve that cardinality.

A native scheduler consumes a job and invokes its `run` method on the appropriate
window/background execution context. The imported wait functions represent the
source await boundaries; they must suspend or wait through the host executor.
The jobs do not hold a borrowed `RunningState` across those operations. Instead,
`running_update` temporarily borrows the native view and calls the provided local
`RunningUpdate.apply`; `split_running` calls local `SplitRequest.apply`;
`read_serialization` calls local `RunningState.serialization_input`. These host
entry points perform the entity lookup/update, not the source-local body.
Canceled jobs must be dropped, releasing their captured owners.

The deferred drop job never reads the possibly updating source pane before it is
scheduled. Split eligibility accepts the already borrowed current-pane snapshot;
it queries another pane only when needed. Hosts should likewise construct render
snapshots from an existing native pane borrow when callbacks run inside that
pane's update. No additional read/update of the same entity is necessary.

Layout serialization coalesces requests while its unique task handle is present,
waits 100 milliseconds, snapshots the adapter/layout, writes through the imported
key-value store, and clears the scheduled handle after completion. Weak lookup
failures retain the source's early return/ignored-update behavior.

## Imported boundaries

`Host` has typed, named functions for GPUI entity creation and observation,
pane/group operations, persistence, native child views, DAP registry/adapter
operations, task inventories and resolution, shell building, terminal creation,
workspace actions and runtime scheduling. Missing functions panic with their
specific boundary name. The default adapters do not invent success.

`PaneCallbacks` supplies local can-drop, can-split and tab-bar bodies; the native
pane adapter installs these alongside the recorded tab/navigation configuration.
Observer kinds route to the corresponding local `on_*` methods. Debug-terminal
focus callbacks call `DebugTerminal.on_focus`; installing a terminal calls its
local `install` method, which notifies the native context. Imported subview
mounting consumes the complete local `SubView`, including its owned callbacks,
and releases it when the native entity is destroyed.

`ChildInit` describes the imported constructors. The dependency order is
stack-frame then memory for variables, stack-frame then variables for console;
memory weakly captures the stack-frame list. `RestoreContext` supplies named
handles to imported persistence. `TaskTemplate` retains an immutable imported
template through an Arc; the external resolver returns the actual resolved task.
`TcpConnection.configuration` preserves the imported optional configuration as
an owning JSON value without imposing a new schema. An empty terminal `save`
tag denotes the imported `SaveStrategy::default()`; resolved build tasks carry
their explicit save tag. JSON merging and task variable expansion remain the
original imported services, with local traversal and call ordering implemented
here.

The manifest records actual compiler and test results. Focused fixtures exercise
local behavior, adapter inputs and capture lifetimes; they do not provide a full
native debugger, terminal emulator or GPUI host.
