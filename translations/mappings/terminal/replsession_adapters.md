# REPL session translation adapters

`replsession` translates the entire 1–1027 production range of
`crates/repl/src/session.rs` at Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers every one of its
20 functions and 22 source comment tokens, including local callbacks and async
closures through explicit additional targets.

## Native services

`NativeApi` contains typed placeholders for imported GPUI entity/context services,
editor/buffer/anchor operations, execution views, kernel constructors, native
channels, task scheduling, timers, telemetry and protocol constructors. An
unconnected operation fails explicitly. The implementation supplies all primary
source logic around those imports; it does not claim to supply a native editor
or a Jupyter kernel.

`Entity` and `WeakEntity` are real Arc/Weak owners of native leases. Their IDs
identify imported native objects, and the final owner invokes its release
callback. The host must retain native state for as long as a returned lease
exists, and must cancel/unsubscribe/release it when that lease is dropped.
Borrowed arguments must not be retained. Owned arguments transfer to the host,
including on native error paths. A filesystem owner is retained by the session;
editor and session identities in event handlers remain weak.

Buffer snapshots and anchors are imported values. Their adapter must implement
actual bias-aware anchor construction, offset/point resolution, validity and
range-overlap/inclusion semantics. The local block constructor appends a newline
only when needed, reads a new snapshot after that edit, and creates both left
biased anchors from that fresh snapshot. Inlay invalidation compares the
saturating current range length to the original length, as the source does.
Gutter operations use the `ReplExecutedRange` marker and the theme's success
color. `clear_output_at_position` retains the source's search of block entries;
an isolated result inlay does not create an additional search branch.

Native message builders must use the imported Jupyter protocol defaults. Execute
requests set code and allow stdin, while retaining the remaining native
`ExecuteRequest::default()` values. Child input replies retain the full parent
header and set OK status with no error. Send failures are ignored for ordinary
request messages and logged for stdin replies. Kernel state, kernel info and
status conversion are imported methods on the typed `RunningKernel`/`Kernel`
mirror; native adapters must keep those values coherent.

## Preserved asynchronous boundaries

`KernelStartTask` owns the native constructor request until it completes. The
constructor receives the same native/remote/SSH/WSL specification, filesystem and
project owners as the source. Python environment specifications are converted
through the imported local-spec adapter. SSH and WSL select the first project
root, with the same temporary-directory fallback; other kernels use the editor's
working directory. Missing SSH projects become an asynchronous launch failure.

The shared startup handle owns an Arc completion state and a shared cancellable
task lease. An execution submitted during startup owns its message and a clone
of that handle in `QueuedExecutionTask`. It waits for startup before updating the
session to send the message. Startup success sets the running kernel and sends
kernel-info first; startup failure applies the source error handling. The native
`update_session` operation must upgrade the weak identity and apply the owned
`SessionUpdate` synchronously, or destroy that update if the identity has expired.
The host must invoke the provided subscription handlers against the live session
inside the matching GPUI update context.

`LifecycleTask` preserves the two distinct shutdown sequences. Ordinary shutdown
sends `restart=false`, awaits the already-created forced-shutdown task, logs its
error if any, waits three seconds, then clears outputs and emits shutdown.
Restart sends `restart=true`, waits one second, awaits the forced task, logs any
error, clears outputs and starts the next kernel. The restart task must be
scheduled in the originating window context. Repeated restart while already
restarting remains a no-op apart from notification. The nonrunning shutdown and
restart branches keep their separate source behavior. Native request and timer
owners remain held while pending and are cleared when consumed or cancelled.

## UI and callback descriptors

`OutputRenderer` owns the execution-view lease and an Arc close action. Its
`OutputElement` descriptor includes the full source layout: mouse handling,
flex alignment, borders/background, gutter dimensions, close-button geometry,
text-line padding, scroll behavior, right margin and optional maximum output
height. The host obtains `BlockContext.text_line_height` from the source plain
output text style and the current rem size, and supplies the current REPL output
height setting, margins and theme colors. The scrolling element's native ID is
the tuple `(element.id, element.scroll_id)`. Button component tokens preserve the
source small/muted/compact/square styling and tooltip. Only custom block IDs run
the close action. The action independently updates a live session and cleans up
a live editor, so editor cleanup still happens after the session has disappeared.

`SessionElement` describes the source kernel list item, name/status labels,
status color and shutdown/interrupt buttons. Its typed button callbacks apply
local session actions through weak identity. Shutdown is disabled while shutting
down or restarting; running-kernel execution states preserve every color branch.
Native UI materialization is the imported component adapter.

## Ownership checks and compiler handling

Successful weak upgrades use an explicit scoped release and do not retain the
editor beyond the call. Owned map values and async results move through named
consuming helpers. The implementation isolates a nested project-upgrade scope in
a named function because the original compiler revision emitted duplicate
cleanup for that nested mutable owner on a return path; no compiler patch or
unsafe ownership bypass is used. Optional native owner collections use
zero-or-one arrays. Async kernel results and session updates pop their owners into fresh destination arrays before the source container is destroyed; this avoids premature array cleanup observed in the current compiler. Task cancellation clears pending owner arrays explicitly. Forced shutdown receives an exclusive mutable borrow of the owned running kernel.

Behavior tests exercise real release counters and Weak expiry in addition to
state assertions: editor upgrades, removed output blocks, startup requests,
failed/cancelled requests, forced-shutdown tasks and timers. Imported ownership
fixtures cover valid shared owners and precise moved-value, active-borrow and
escaping-reference rejections. Focused validation records the actual unmodified
compiler revision used for the final run.
