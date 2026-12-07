# iOS platform

`iosplatform` translates all 65 production function declarations and all 39
comment tokens in rank 711, `crates/gpui_ios/src/ios/platform.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source map records the verified
Git blob `f1c5be758de38256a2e1ca1c4d4815f428817ecd` and every declaration.

## Ownership and scheduling

`IosPlatform` owns an Arc to one `IosPlatformState`. Cloning a platform keeps the
same application callbacks and native services; it does not copy mutable state.
The native text system and executor handles use the same explicit shared-owner
representation. `Resource` can retain a concrete native owner or an owned callback
environment, and its final release runs the payload's `Drop` implementation.
Borrowed `payload()` access has a named lifetime tied to its owner.

Custom `resource(Payload)` construction is an explicit unsafe boundary: the
concrete payload must own everything it retains and must not contain borrowed
local references. The current V compiler loses lifetime provenance when a value
is erased into an interface; the accepted compile-only probe is preserved in
`iosplatform/compiler_limitations/interface_lifetime.v.txt` and is never run.
The safe API therefore does not claim that arbitrary erased payloads are checked.
`native_resource` accepts a private static-release wrapper. `static_release`,
`callback_dispatch`, and `native_api` are explicit unsafe construction points
whose raw function arguments must be named or noncapturing. Native API function
fields and dispatch pointers are private, so safe callers cannot inject a hidden
borrowed closure environment. Captured state moves separately as an owned
`Resource`; all subsequent source-local logic remains safe V.

Display observers only enqueue notifications. An owned foreground `DisplayTask`
drains that queue after the native callback returns, upgrading a weak platform
reference for each event. Dropping the platform unregisters all three native
observers and releases the task. Callback slots remove their value while invoking
it, then restore it only if no replacement was installed during the callback.
Quit callbacks cannot veto iOS termination. Callback captures and replacement
subscriptions have real, idempotent cleanup.

Credential jobs own copies of the borrowed URL, username, and password before
entering the native background scheduler. The scheduler owns the job and returns
a cancellable task token plus a shared oneshot receiver. Local channel state
handles successful completion, receiver cancellation, and sender cancellation.

## Missing native services

`NativeApi` is the typed boundary for UIKit, SafariServices, NSBundle,
UIPasteboard, AppleDispatcher, AppleTextSystem, keychain services, process
observers, and the `IosWindow` constructor/registry. Each default adapter fails
explicitly at the missing service. A host supplies native implementations; the
module does not claim to create an iOS application or render native windows on a
Linux test host.

Native observer tokens must retain their `DisplayNotifier` until unregistered.
The foreground task token must retain its `DisplayTask` and cancel/drop it when
released. Process-observer tokens own their callback and scheduler dependency.
Background tokens own their credential job and sender until completion or
cancellation. Implementations can store these owners in a concrete `Payload`.
The native application runner consumes its launch callback once. Window creation
returns an owning handle that is registered only after construction succeeds.

The V layer implements controller selection and traversal, Safari versus system
URL routing, unsupported-operation results, bundle-path joining, clipboard text
filtering, subscription replacement, and all source-local control flow.

## Validation

Eight behavior groups cover shared ownership and weak expiration, deferred
display notifications, reentrant callback replacement, non-vetoing quit,
controller traversal, URL routing and parse failure, window construction errors,
display/layout/path helpers, clipboard filtering, observer replacement, deferred
credential operations and cancellation, ready-task errors, and unsupported hooks.
Native release counters verify final destruction rather than only successful
compilation. Imported positive ownership controls exercise borrowed payloads,
shared-handle retention, weak expiration, and task completion. Negative controls
reject callback reuse after registration, a payload reference escaping its
local owner, and custom payload construction without an explicit unsafe block.

The gate uses the unmodified upstream V 0.5.3 compiler, revision
`e34fe25f53d38cdd1174b562bc70da33b4e2824b`, through `v3_ownership`, with
`-ownership -nocache -cc gcc -gc none -no-skip-unused`. The batch validator records
fresh production, behavior, AddressSanitizer/UndefinedBehaviorSanitizer, and
ownership-fixture results and hashes all validated inputs. LeakSanitizer is
disabled for the runtime's process-level allocations; native ownership release
counts are asserted directly.
