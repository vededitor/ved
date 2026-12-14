# Copilot language-server client (rank 183)

Source: `crates/copilot/src/copilot.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`7ff12f6ec1c9c766ba678b1fbafb684afae7c0ff`. The translated production ranges are
1–520 and 567–1397. The two explicitly test/test-support-gated fake constructors
at 521–566 and the trailing inline test module are excluded. All **32 production
functions** and all **six real production comment tokens** are mapped in the
translation ledger. Callback and asynchronous-closure bodies are V functions,
including those nested inside the constructor and request methods.

## Executable behavior

The port implements global initialization/removal, AI and provider startup
gates, the server state machine, shared startup/sign-in tasks, device-flow
progress, authorized/unauthorized/signed-out transitions, buffer re-registration,
settings observers, shutdown and reinstall. It preserves the source's unusual
proxy behavior: without a configured proxy, `build_env` returns no override
map before examining token environment variables. With a proxy, it classifies
HTTP/HTTPS, handles the TLS verification override, logs an unsupported scheme,
and inserts only the first available Copilot token variable.

Installation checks npm's latest package version, selects the platform and CPU
specific native executable, creates the installation directory, and preserves
the missing-binary short circuit before `should_install_npm_package`. It installs
when required and verifies that the native binary exists afterward. Startup
constructs the `--stdio` binary invocation, root path, editor/plugin identity,
ShowDocument capability, configuration notification and initial CheckStatus
request. Forced-error handling and the distinction between app-quit shutdown
and settings-driven awaited shutdown follow the pinned source.

Buffer registration tracks genuine weak native owners and creates owned event
and release subscriptions. DidOpen/DidChange/DidSave/DidClose payloads, version
increments and file/language replacement ordering are built in V. Change jobs
retain their predecessor task and await it before reading the registered
snapshot version. UTF-16 change end points use the new start plus the old span;
inserted text comes from the new snapshot's byte range. Empty edit batches leave
the stored snapshot and LSP document version unchanged. Rename/language events
close the old URI and reopen the new one using the registered snapshot, as in
Rust. Native errors from notifications remain ignored where the source ignores
them.

Completion jobs wait for the reported version/snapshot, convert the original
anchor against that snapshot, and start both NextEditSuggestions and
InlineCompletions before polling either. The loop polls NES first, returns the
first ready nonempty result, swallows request errors into empty result sets,
and waits until both finish when neither yields a result. Disabled NES still
starts the inline request. Range clipping uses left bias for both endpoints;
results retain distinct before/after anchors, buffer owners, snapshot owners,
commands and their completion source. Acceptance constructs ExecuteCommand with
an empty argument array when absent.

## Ownership and asynchronous adapters

`ClientCell` is a real `sync.arc.Arc` payload with ordinary owning fields and a
module-private mutex/RAII guard. `ServerView` provides the source's lifetime-bound
borrow of its running server Arc. Other native handles are unique `Resource`
owners; shared Rust entities, snapshots, language servers and dependency handles
use actual Arc/Weak values. No owning field uses V `shared`.

`SharedTask` owns a reference-counted cancellation lease. Each lease owns its
native scheduling resource and a result signal; each queued `Job` owns only its
signal, a weak client reference and an immutable owned payload. Dropping the
last lease cancels the job and releases its native handle. The host's release
callback removes/drops a queued continuation or cancels its active native wait.
The V continuation checks cancellation between waits and state writes.
`ClientTask` is a unique wrapper around a shared lease, reflecting the source's
mapped/returned task. `ReportReceiver` owns only its signal, so retaining a
receiver cannot keep an unregistered buffer's producer task alive. Polling and
waiting expose owned snapshots of completed results; no returned value borrows
the internal mutex-protected result.

A job's captured payload uses an ordinary Arc allocation whose fields receive
recursive destruction. Custom Drop calls the Arc's drop method directly. It
does not pass a borrowed owning field to `drop_owned`, which the current V
compiler can clone before dropping. Indexed borrows avoid additional IClone
iteration temporaries in result/status cloning. The predecessor wait examines
completion state without cloning an unused snapshot result. Owned local result
and request scopes are explicitly released where current compiler-generated
cleanup would otherwise omit a promoted owner.

## Missing-module boundaries

`Host` supplies typed adapters for imported GPUI application globals, observers,
subscriptions and scheduling; Settings/Project configuration; Fs and NodeRuntime
operations; native language-server construction/initialization/shutdown;
request/notification transport; URI conversion; buffer/snapshot metadata and
edit iteration; and the imported UTF-16/anchor primitives. Every source-local
choice, state transition, loop, request payload and callback body remains V.
The native scheduler queues jobs until after `enqueue` returns. Subscriptions
must call the exported event handlers and own their supplied weak target until
released or detached into the native application's observer lifetime.

The source's global borrowed wrapper is represented at the native App boundary
by a cloned Arc; `OptionalGlobal` contains zero or one actual owner. The
application-state input to `try_get_or_init` moves by value. The registered
buffer map and weak set are represented by ID-indexed arrays; Rust's hash
iteration order is not a defined ordering contract, and the V arrays preserve
uniqueness and source state transitions. Owned values are removed with `pop`
and moved into retained/output arrays without cloning unique resources.

Missing operational adapters return dependency errors. Passive logging and
notification hooks default to no-ops; adapters that cannot provide a meaningful
synchronous default, such as native anchor conversion, report a missing
dependency. The module compiles independently but requires a native event loop,
LSP process/transport, filesystem and buffer implementation for live editor use.

## Validation

The source/function/comment audit passes for all 32 functions and six comments.
Validation uses unmodified V 0.5.2 revision
`ec332e490be962418b1a9fabb43b1f763f8171a1`, built with ownership support, a private
temporary directory and:

```text
-ownership -nocache -W -gc none -enable-globals -cc gcc
-no-parallel -no-skip-unused -shared
```

The focused groups cover environment/install/platform decisions, startup and
authentication, settings/shutdown/forced error, serial edits and rename/save
notifications, biased completion racing and acceptance, cancellation/global
ownership, and receiver lifetime after producer cancellation. Exact release
assertions cover every fixture allocation: filesystem, runtime, LSP, buffers,
snapshots, request futures, subscriptions and native task handles. Weak owners
also prove that client state and cancellation producers do not remain alive.
Normal and AddressSanitizer/UndefinedBehaviorSanitizer builds use ownership
checking; sanitizer runs disable leak detection and halt on UB. Final status and
actual completed gates are recorded in `copilotclient_translation.json`.
