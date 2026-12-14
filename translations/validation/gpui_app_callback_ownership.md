# GPUI app callback ownership

Each retained Rust closure is represented by an owned `CallbackCapture` and a
noncapturing dispatch function. Captures own arrays of resources, strings, IDs,
and a closed `CallbackValue` sum. Resource handles use native `sync.arc` sharing.
Cancellation and replacement release them independently of App destruction.

## Construction boundary

The pinned V compiler accepts escaping borrowed references hidden inside raw
closure environments or arbitrary interface values. Safe constructors therefore
accept a private-field static dispatch wrapper and closed owned captures:

```v
fn report(mut capture gpuiapp.CallbackCapture, mut app gpuiapp.App) {
    app.logs << capture.strings[0]
}
capture := gpuiapp.CallbackCapture{ strings: ['message'.clone()] }
dispatch := unsafe { gpuiapp.static_app_dispatch(report) }
callback := gpuiapp.new_owned_app_callback(capture, dispatch)
```

The narrow unsafe operation asserts that the function is named or noncapturing.
It must have no hidden V closure environment. Captures are constructed and moved
outside that block, preserving ownership checks. Native resource release functions
use the same boundary: `StaticResourceRelease` and `static_resource_release`.
All translation call sites wrap named functions or noncapturing literals.

`CallbackValue` accepts IntValue, StringValue, GlobalColors, AsyncApp, Action,
Entity, WeakEntity, Resource, WeakResource, FocusHandle, WindowHandle, and
ResourceValue. External sibling state uses an owned ResourceValue with a type ID.
Arbitrary user structs containing borrowed references cannot enter this storage.

## Lifetime rules

CallbackOwner shares an Arc allocation containing an active flag and a
zero-or-one capture slot. Registrations and subscription cancellation tokens share
that state, while the environment itself is never cloned. Invocation moves it out
under the slot lock, releases the lock, and invokes user code. Reentrant invocation
sees an empty slot. A recurring invocation restores the mutated capture only while
active. An observer returning false cancels before restoration. One-shot invocation
marks the owner inactive and never restores its capture.

Cancellation destroys an idle capture immediately. Cancellation during invocation
marks the owner inactive and destroys the locally borrowed capture after that call
returns. Destruction runs outside the slot lock. Dropping or replacing a callback
record cancels its captures even if a subscription token retains the shared state.
Detached subscriptions leave cancellation to the retained registration.

Helpers with owning invocation locals are ordinary functions; methods delegate to
them. Conditional restoration uses an explicit pending slot and clears any unused
capture. The pinned compiler otherwise omits cleanup on a branch that does not
move an owning function parameter.

## Signatures

| Record | Arguments after mutable capture | Result |
| --- | --- | --- |
| OwnedObserverCallback | event, payload, mutable App | retain boolean |
| OwnedAppCallback | mutable App | unit |
| OwnedQuitCallback | mutable App | Task |
| OwnedGlyphCallback | glyphs, mutable App | unit |
| OwnedActionCallback | Action, phase, mutable App | unit |
| OwnedAsyncCallback | mutable AsyncApp | owning CallbackOutput slot |
| OwnedUrlsCallback | URLs | unit |
| OwnedNotificationCallback | response, mutable App | unit |
| OwnedReleaseCallback | mutable Value and App | unit |
| OwnedReleaseInCallback | mutable Value, Window, App | unit |
| OwnedPromptCallback | prompt fields, sender, mutable Window and App | prompt ID |
| OwnedInspectorCallback | entity, Value, mutable Window and App | element ID |
| OwnedTooltipCallback | Bounds, mutable Window and App | visibility |
| OwnedDragPayloadCallback | mutable Window and App | optional payload |

Constructors are `new_owned_<kind>_callback`; wrappers are
`static_<kind>_dispatch`. `.invoke(...)` borrows recurring records;
`invoke_<kind>_callback_once(record, ...)` consumes one-shot records.

## Verification

The callback regression file covers retained mutation, immediate cancellation
while App remains alive, cancellation during invocation, observer removal,
one-shot invocation, temporary removal/restoration, closed capture payload release,
and transfer of owned callback results. The imported-module example checks native
release counts while App and cancellation tokens remain alive.

The dedicated ownership runner requires a positive control and rejection at each
intended line for callback/capture reuse, moving a borrowed resource, attempting
to erase a local reference, passing a raw function, calling a static wrapper without
unsafe, and constructing its private field. Generated validation JSON contains the
actual diagnostics and compiler flags. These are targeted gates, not a claim that
V currently provides every Rust lifetime or Send/Sync guarantee.

Async invocation returns `CallbackOutput`, an explicit Owned/Drop record with a
zero-or-one `[]Value` slot; the dispatch function still returns one Value. The
pinned compiler omits cleanup for some scalar sums and plain arrays returned
through this borrowed-context boundary. CallbackOutput clears its slot on Drop;
Task completion moves values from it without cloning them. Static-wrapper calls outside
unsafe produce V warnings by default, so the API-negative gate explicitly uses
`-W` to enforce those contracts. Other move, borrow and private-field checks
remain hard errors with ordinary `-ownership`.

Run the native and imported regression binaries with:

```sh
V_COMPILER=/path/to/v bash scripts/test_gpuiapp_callbacks.sh
V_COMPILER=/path/to/v python3 scripts/check_gpuiapp_callback_ownership.py
```

The runtime suite has 14 tests, including actual observer/deferred/glyph/task
registration paths and the shared tooltip callback clone. The imported example
checks final release while App remains alive and takes a scheduled owned task
result exactly once. The ownership gate has 11 rejection fixtures plus a positive
control, including the explicit CallbackOutput owner and native release boundary.
