# Copilot sign-in translation

Source: `crates/copilot_ui/src/sign_in.rs`, pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, top400 rank 360. All 38 production
functions and all six source comment tokens are mapped in
`copilotsignin_translation.json`.

## Imported APIs and ownership

`Host` supplies typed placeholders for GPUI/App/window operations, Copilot and
Copilot Chat models, LSP requests, clipboard, settings, release-channel app ID,
workspace notifications and native task scheduling. It does not implement a
source-local controller or switch over untyped operation names. Source status
branches, lifecycle callbacks, response handling, render branches and async
continuations execute in this module.

`Entity` uses real `sync.arc.Arc[NativeLease]` ownership. Its final owner releases
the native resource; `WeakEntity` observes that same allocation without retaining
the value. `NativeLease` models unique subscriptions and has an idempotent Drop.
Explicit apostrophe lifetimes govern borrowed resources. The startup task is
another shared native entity, matching `Shared<Task<()>>`. Native models,
requests, callbacks, focus handles and subscription captures remain alive for
the corresponding source lifetimes. An owned `Authentication` closure environment
and typed function pointer represent the source's boxed authentication predicate.

Imported status values contain their exact state discriminants, pending startup
task/prompt, awaiting-sign-in flag and textual errors. The native host supplies
these immutable snapshots; missing and present values use zero-or-one owned
arrays. `Command` retains its LSP title, command and optional argument vector.
`ExecuteCommandParams` carries the exact command, resolved argument vector and
absent default work-done progress token into the imported LSP request.
`JsonValue` is an immutable typed native serde JSON value, not an untyped
operation. The host must decode it into the complete `SignInStatus` variants;
failed or absent responses and failed decoding are ignored exactly where the
source ignores them. Command argument ownership transfers to the native request
adapter, which releases it after encoding or retains it in its owned native task.

## Async continuations and window factories

`StartupContinuation`, `SignOutContinuation` and `ExecuteContinuation` are owned
pollable futures. The host scheduler owns spawned values and repeatedly polls
them when their native operation wakes. Pending polls keep all captures.
Completion retires task/model/server/request captures; dropping a pending
continuation releases its task, providing cancellation. Startup completion
re-reads live model status, preserves the distinct authorized/non-authorized
toasts and the source's different sign-in detach logging policies. Sign-out
preserves workspace error display versus debug-formatted error logging. Closed
window handling differs between the startup and sign-out continuations as in
their source result handling.

`WindowFactory.build` runs the original view constructor after the imported
floating-window API has provided its native entity identity and window. Both
source windows have a 450 by 350 outer size; the chat source deliberately names
its intermediate dimensions in the opposite order. The prediction window alone
receives the source title and release-channel app ID. Window-open errors receive
their distinct context strings.

The window host registers `window_should_close` against the current root of the
matching product type and returns true when that root is absent, just as the
source closure does. Its detached dismiss subscription upgrades `DismissHook`'s
weak entity, routes the matching view's `dismissed` method, and retires the hook
with the native window. Those methods locally remove the window and run the
source cancellation decision. Observation dispatch routes `observed` on the
live weak target. Prediction verification only accepts Authorized, Unauthorized
or SigningIn updates; chat verification stores/notifies all updates and then
dismisses Authorized/Error. Configuration observations always store and notify.

`ToastCallback` is deferred and retains its workspace strongly. Its local `run`
method shows/dismisses the same typed notification identity; it is not run
eagerly by `copilot_toast`. Global lookup/init distinctions are preserved for
configuration construction, sign-in, reinstall and authenticated sign-out.

## Rendering and callbacks

The complete typed `Element` tree preserves labels, IDs, icons, colors, full or
content width, button sizes/styles, loading/disabled state, tab index, padding,
gaps, centering, elevation, focus tracking, the logo dimensions and the two-second
spinner. Each callback has an owning Arc environment. Captured model/command
values stay strong; callbacks that act on a verification view capture a Weak
identity. Global callbacks can run without a live verification model.

The prediction connect action reads the current request timeout, starts the LSP
continuation only if a language server exists, and always sets `connect_clicked`.
The chat action opens its captured URI and sets the same flag. The source does
not call notify in those click closures, so the translation does not add one.
Clipboard copies refresh the window. Unauthorized/authorized/error renders
reset connection state only in the branches where the source resets it.

Compact chat controls omit explanatory labels and use content-sized buttons.
The prediction renderer retains its two-column explanation even when compact is
set, matching the actual source implementation rather than extending its comment
to behavior not present there. The authenticated configured card is returned
before either product's other configuration branches.

## Validation

Compiler: latest unmodified upstream V 0.5.2,
`6d98ebd4b2500a8a3916552cb74eeda432aeecff`. The production gate uses
`-ownership -nocache -cc gcc -gc none -no-parallel -W -no-skip-unused -shared`.
Focused tests cover startup/sign-out decisions, deferred notifications, floating
window options, observers/close handlers, clipboard, both device flows, request
pending/error/decode paths, configuration predicates and compact modes. Native
weak expiry and strong-count checks cover view/focus/auth/callback lifetimes,
request completion after the verification window closes, argument release and
cancellation. Unique observation and detached-dismiss subscriptions have counted
release assertions. The gate also includes AddressSanitizer/UndefinedBehaviorSanitizer,
two intended ownership rejection fixtures and an imported positive control.

GPUI, model and network implementations are explicit imported dependencies;
this independently compiling module does not start a native editor or issue
network authentication requests on its own. No compiler source or ownership
checks are modified.
