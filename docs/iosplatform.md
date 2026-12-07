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
`Resource`. Source-local captures stay owned; private mutable state uses the
lock-scoped cell described below.

Platform callbacks, display queues, and channel values live inline in their
owning Arc payloads. A private `StateCell` owns its mutex allocation and releases
both the protected values and the mutex when its final owner drops. Its internal
mutable references exist only while that mutex is held; they never escape the
lexical scope or pass to native callbacks. Each callback still runs outside the
lock, preserving reentrant replacement. This avoids the separately allocated V
`shared` wrapper whose enclosing storage was not released by a custom Arc-payload
destructor in the current compiler.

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

Twelve behavior groups cover shared ownership and weak expiration, deferred
display notifications, reentrant callback replacement, non-vetoing quit,
controller traversal, URL routing and parse failure, window construction errors,
display/layout/path helpers, clipboard filtering, observer replacement, deferred
credential operations and cancellation, ready-task errors, and unsupported hooks.
Native release counters verify final destruction rather than only successful
compilation. Imported positive ownership controls exercise borrowed payloads,
shared-handle retention, weak expiration, and task completion. Negative controls
reject callback reuse after registration, a payload reference escaping its
local owner, and custom payload construction without an explicit unsafe block.

The four cleanup groups exercise final platform release, channel completion and
cancellation, display-queue cancellation, and two concurrent notification
producers. The concurrent producers must retain all 1,000 notifications. The
other three groups enable fixed-storage allocation hooks around complete owner
lifetimes and require a positive allocation count followed by zero live tracked
allocations. These checks include callback replacement and invocation, dropped
receivers, rejected owned sends, and queued credential payloads. Callback scratch
buffers have explicit owners, constructor scopes release their retained handles,
and the fixed set of three display observers reserves its complete storage.
Generated C is also checked for mutex destruction and matching aligned frees;
those native aligned allocations do not all pass through V's heap hooks.

The gate uses the unmodified upstream V 0.5.3 compiler, revision
`e34fe25f53d38cdd1174b562bc70da33b4e2824b`, through `v3_ownership`, with
`-ownership -nocache -cc gcc -gc none -no-skip-unused`. The batch validator records
fresh production, behavior, AddressSanitizer/UndefinedBehaviorSanitizer, and
ownership-fixture results and hashes all validated inputs. LeakSanitizer is
disabled for the runtime's process-level allocations; native ownership release
counts and the focused tracked-allocation scopes are asserted directly. The
unchanged supplemental helper runs the cleanup groups both normally and with
AddressSanitizer/UndefinedBehaviorSanitizer and records the same source and
compiler fingerprints as the main gate.
