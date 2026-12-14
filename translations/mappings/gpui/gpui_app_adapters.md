# GPUI app adapters

`gpuiapp` translates the production portion of
[`crates/gpui/src/app.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/app.rs)
at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`: 266 function bodies
and 585 comments through line 3,836. The inline test module and three guarded
test helpers are excluded. The [provenance](gpui_app_upstream.json),
[function map](gpui_app_translation_map.json), and
[comment ledger](gpui_app_comment_preservation.json) identify the exact source.

Application borrowing, update/effect ordering, observer dispatch, tab groups,
entity and global leases, window bookkeeping, action propagation, and callback
ownership are implemented in V. Native platform operations, executor scheduling,
rendering, and missing sibling implementations enter through the contracts below.
These contracts make the translated module compilable and exercise its local
logic; a native editor runtime still requires host implementations.

## Native requests, snapshots and events

[`PlatformHost`](../gpuiapp/platform_host.v) shares an Arc-owned request queue,
completion registry, and `PlatformSnapshot`. A host creates it with
`new_platform(snapshot)`, supplies it to `with_platform` or `new_app`, and retains
an explicit clone when it needs to drive the native side. `new_app` requires the
snapshot's main-thread flag and queues text-system, menu, callback, and applicable
profiler initialization requests.

`PlatformSnapshot` supplies synchronous platform observations: displays and window
stack, keyboard layout and mapper, appearance, power and thermal state, clipboard
contents, bundle and executable paths, menus, environment, capabilities, and
diagnostics. `snapshot()` returns an owned copy; `set_snapshot` replaces the host
state. Updating the snapshot does not itself deliver an app event. After changing
the relevant state, the host sends the corresponding `PlatformEvent` through
`AppCell.platform_event`, or through an upgraded async context and
`App.handle_platform_event`. A quit event that encounters an active app borrow
returns false so the platform can retry asynchronously.

`take_requests()` transfers queued `PlatformRequest` owners to the host in order.
The `operation` identifies the requested native action. Requests retain their
strings, bytes, IDs and scalar parameters, as well as typed clipboard entries,
notifications, path options, windowing requests, menus, key bindings and jump-list
entries. The producing functions in `platform_host.v` define the parameter order
for each operation. Clipboard, notification, environment, path-prompt and
window-option types reuse the corresponding `gpuiplatform` contracts.

The host executes each requested operation and completes its task with
`resolve(id, payload)` or `fail(id, message)`. `complete(id)` is a convenience for
`UnitReply`. A queued request or an unimplemented host operation does not become
successful merely because the V function returned.

[`tasks.v`](../gpuiapp/tasks.v) defines the closed native reply variants:

| Reply | Native result represented |
| --- | --- |
| `UnitReply`, `BooleanReply` | Completion without data, or a boolean result |
| `ClipboardReply`, `CredentialsReply` | Owned clipboard entries or credential values |
| `CaptureReply` | Capture-source metadata and owning native source handles |
| `PathsReply`, `PathReply` | Selected paths and cancellation/absence information |
| `JumpListReply` | Entries rejected by the native jump list |
| `ActivityReply` | An owning resource guard, such as an idle-sleep inhibition token |

Typed task readers reject an unexpected payload variant. `resolve` and `fail`
reject unknown or nonpending completions. Native callbacks, OS event delivery,
thread affinity and scheduling remain host responsibilities; the request queue
does not implement an OS event loop.

## Launch, asynchronous work and task lifetime

Use `run_embedded_owned(application, callback)` for an owning launch callback.
It consumes the `Application`, returns an `ApplicationHandle`, and queues a
`.run` request. That request deliberately retains a **strong `AppCell`** until
launch. Once the native connection is ready, the host calls
`launch_request(mut request)` exactly once. This consumes the stored launch
context, refreshes displays, queues feature-gated hot-reload initialization,
invokes the launch callback, and retires the request. The returned
`ApplicationHandle` retains the app for the embedder's intended run-loop lifetime.
The host must finish or dispose of outstanding launch requests to release their
additional strong owners.

`spawn_owned`, `spawn_with_priority_owned`, and `background_spawn_owned` instead
queue an `OwnedAsyncCallback` with an `AsyncApp`. `AsyncApp` holds a **weak app
context** and explicit strong executor-resource handles. Its `update` operation
upgrades the app or returns `application has been released`. Keeping a scheduled
task therefore does not by itself retain the entire application. The host selects
the correct executor and invokes `run_scheduled_request(mut request)` when that
request is scheduled; priority is carried in the request.

The continuation consumes its callback and weak context once. Its `CallbackOutput`
owns the returned `Value` until the value moves into task completion state.
`poll()`/`status()` observe readiness without cloning the result.
`take_async_result()` and `take_result()` transfer the completed output once;
subsequent takes return an error. Native typed results and generic async results
use separate owning slots.

Dropping a pending executor task cancels it unless it was detached. Cancellation
also cancels its callback captures. Ordinary native requests use their operation's
completion path rather than the executor's cancel-on-drop policy. Terminal
resolution, failure, cancellation, and completed scheduled requests retire their
completion-registry entries and queued request owners. Removed requests are
destroyed after releasing the registry lock so resource release can reenter the
host. The host owns any requests it has already drained and must release them
when finished.

Shutdown preserves app-side observer and window cleanup and the source's
200 ms wait limit. The host supplies executor progress through the foreground
poller and native shutdown requests; the WebAssembly branch transfers detached
task owners to the host. `set_foreground_poller` accepts only a noncapturing native
function under its explicit unsafe contract.

## Typed sibling boundaries

[`native_adapters.v`](../gpuiapp/native_adapters.v),
[`types.v`](../gpuiapp/types.v), and the focused modules expose these leaves:

| Boundary | Contract and local behavior |
| --- | --- |
| Native window construction | Install `set_window_builder(fn (WindowHandle, WindowOptions, mut App) !Window)`. The default returns an explicit `Window::new adapter unavailable` error. `App.open_window` retains root construction, update-stack handling, deferred appearance work, and initial draw/clear ordering. |
| Window rendering and operations | `Window` retains the state consumed by `app.rs` and an ordered `WindowOperation` collection. Native window/render-tree modules must execute drawing, presentation, focus, invalidation, image disposal and other recorded work. The app's window removal and entity bookkeeping remain local. |
| Default colors | Install `set_default_colors(fn () GlobalColors)` for the sibling `Colors::default` implementation. `init_colors` inserts its result through the normal global path. The missing factory panics explicitly. |
| Diagnostics | `PlatformSnapshot.platform_debug` contains the full platform JSON value, defaulting to `null`. `set_window_debug(fn (&Window) string)` supplies each native window's full diagnostic JSON. `debug_state` preserves these values in the app diagnostic shape; malformed JSON or a missing window-debug adapter fails explicitly. |
| Assets | The caller supplies the asset type ID and source hash. `ensure_asset` creates one `.load_asset` task per cache key. `complete_asset` supplies an owning `Value` plus a noncapturing clone adapter for the sibling `Asset::Output: Clone` contract. Cache removal and readiness are implemented locally; loading, decoding and source hashing belong to the asset service. |
| Entity, global and event values | The closed `Value` sum contains built-in owned values and `ResourceValue { type_id, resource }`. The latter represents missing sibling state through a real owned native allocation and explicit dynamic type identity. An arbitrary borrowed interface value cannot enter this storage. |
| HTTP, SVG, text system and executors | `Resource` handles identify and retain the corresponding sibling/native services. `new_app` starts with placeholder text-system/executor tokens; `with_platform` supplies default placeholder asset/HTTP handles. These tokens do not execute native work. `NullHttpClient.send` returns the explicit `No HttpClient available` failure. |

The window, color, diagnostic and asset-clone function adapters are retained
noncapturing pointers. Their unsafe registration contracts must not be used to
hide a V closure environment. Stateful retained callbacks use the owning callback
API instead.

## Resources and retained callbacks

`Resource` and its clones share the same `sync.arc` allocation. Its native release
function runs on final strong release; `WeakResource` upgrades fail afterward.
Construct a resource with `new_resource(id, release)`, where `release` is a
`StaticResourceRelease` produced by the narrow unsafe
`static_resource_release(named_function)` conversion. Only the static function
pointer assertion belongs inside that unsafe block. Resource and capture moves
remain outside it and stay ownership checked.

Retained callbacks use `CallbackCapture` and a private-field static dispatch
wrapper. The capture owns resources, strings, IDs, and a closed sum of supported
owned values. `new_owned_*_callback` consumes it; the corresponding `*_owned`
registration APIs retain it. Subscriptions cancel idle captures immediately,
replacement releases the previous capture, and an in-flight cancellation releases
the active capture when invocation finishes. One-shot continuations consume their
callback. See the [callback ownership guide](gpui_app_callback_ownership.md) for
all signatures, construction rules, and the exact cancellation protocol.

## App guards and scoped access

`AppCell.borrow` and `try_borrow_mut` enforce shared-reader/exclusive-writer counts.
`AppRef` and `AppRefMut` also own a strong Arc, so moving or dropping the original
`AppCell` while a guard exists is safe. Their destruction releases the dynamic
borrow and retained allocation. This intentionally extends the allocation
lifetime instead of returning a pointer into the original wrapper.

`AppRef.read`, `AppRefMut.update`, and generic entity/global/window readers permit
only a closed set of known owned or scalar result types, checked by
[`validate_scoped_result`](../gpuiapp/scoped.v). Unchecked result aggregates and
returned interior references are rejected. The compiler instantiates this guard
during native compilation; a `-check` run alone does not establish that gate.

Interior getters use synchronous inspectors with no return value. Borrowed inputs
are valid for that call. Callers that need an independent retained value use the
explicit copy or clone operation:

| Scoped getter | Owning counterpart |
| --- | --- |
| `key_bindings` | `copy_key_bindings` |
| `deprecated_actions_to_preferred_actions` | `copy_deprecated_actions_to_preferred_actions` |
| `action_deprecation_messages`, `action_documentation` | Corresponding `copy_...` methods |
| `keyboard_layout`, `keyboard_mapper` | `copy_keyboard_layout`, `copy_keyboard_mapper` |
| `background_executor`, `foreground_executor` | `clone_background_executor`, `clone_foreground_executor` |
| `asset_source`, `text_system` | `clone_asset_source`, `clone_text_system` |

Globals, tab groups, cached asset entries and `GpuiBorrow` use the same lexical
inspection pattern. Mutable entity/global updates move the value into an exclusive
lease and restore it at the prescribed boundary. `remove_global` transfers an
owning `CallbackOutput`. These adaptations address demonstrated gaps in returned
interior-reference lifetime tracking in the pinned V compiler; they do not rely
on a raw getter retaining a borrow that the compiler failed to enforce.

## Validation and integration scope

The [batch ownership guide](ranks_57_59_61_ownership.md) and
[toolchain record](ranks_57_59_61_toolchain.json) specify the unmodified compiler
and ownership flags. The source audit establishes coverage and comment
preservation, independently of runtime equivalence. Native behavior regressions,
imported-module release checks, and compile-negative API fixtures exercise the
translated logic and its ownership boundaries.

`scripts/test_gpuiapp.sh` builds and executes the app regressions and the
[deterministic launch/executor example](../examples/gpuiapp/main.v).
`scripts/test_gpuiapp_callbacks.sh` covers the separate callback suite and imported
callback example. The batch runners also compile every production body and run
the focused sanitizer suites. These examples supply controlled native responses;
they do not establish a working renderer, real network/HTTP transport, asset
loader, OS window loop, or complete Zed application.

This is a modified Apache-2.0 translation of Zed GPUI. The retained license is
[`LICENSES/Apache-2.0.txt`](../LICENSES/Apache-2.0.txt).
