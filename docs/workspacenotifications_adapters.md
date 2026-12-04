# Workspace notifications translation

This module translates `crates/workspace/src/notifications.rs` (rank 142) at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The workspace crate and this translation use GPL-3.0-or-later. All 104 production function declarations/implementations and all 46 production comments are mapped. The inventory includes the component preview, its nested error implementations, and the result/task extension traits after the main widgets; test-only helpers and the inline Rust tests are excluded.

## Implemented policy

The V implementation owns notification IDs, builders, models, widget views, event subscriptions and task continuations. Workspace insertion replaces matching IDs, suppression prevents rebuilding, dismissal notifies once per removed entry, and clearing always notifies. Toasts retain the source's five-second dismissal task, including when suppression prevents insertion. Empty-action language-server requests are deduplicated by level, server name and message; actionable requests are not deduplicated. Responding takes the request before calling the external responder, preventing a second response. A failed response logs the stream error without dismissing the notification.

`AutoHideState` implements remaining-time subtraction, hover cancellation/resumption, the two-second fade out, the 200-millisecond return to full opacity, saturation, reduced-motion dismissal and the source's independent clock samples. The source's workspace-error helper uses the sibling `WorkspaceError` contract: critical errors stay visible; errors wait 30 seconds; warnings wait 20 seconds. Message actions, secondary menu closures, copy controls, modifier-sensitive suppression, markdown links, all renderer branches and all 13 component-preview examples are represented explicitly.

Application-wide show/dismiss operations are deferred. Their bodies update the shared registry before visiting multi-workspace windows. The registry supplies builders to workspaces created later. Dismiss events remove the application notification globally; suppress events affect only their originating workspace. `AppController` is the explicit app-owned equivalent of the Rust process-global mutex. One controller must be shared by all windows of an application.

`Outcome[T]` and the result extension functions retain generic owning success values. Their zero-or-one `[]T` return represents Rust `Option<T>` without returning a borrowed aggregate. Native task result payloads are owning `Native` values supplied by the task adapter. `NotifyTask.poll` implements success, error notification, error formatting, optional custom detail, native prompt completion and ignored prompt-response errors. The local punctuation rule intentionally appends a period whenever the formatted error does not end in a newline.

## Genuine external boundaries

`Backend` is the typed adapter for unavailable GPUI, project, platform, theme and workspace services. Every default callback returns an explicit unavailable error. None supplies a successful dummy entity or completed task. A `Native` owner has an opaque identity, a resource kind and a release function; its identity is never dereferenced by this module.

| Adapter or projection | External responsibility | Local responsibility |
| --- | --- | --- |
| `create` / `CreateRequest` | Construct native focus, scroll, markdown and notification entities. A markdown request supplies the complete source text. | Choose every resource, retain it, and construct the source-local model. |
| `effect` / `Effect` | Deliver GPUI notify/dismiss/suppress events, request an animation frame, copy text, dispatch actions, open URLs/files and write log messages. | Decide when, where and with which payload each effect occurs. |
| `observe` / `Observation` | Connect a native notification's typed event to `handle_notification_event`; the observation carries weak workspace/entity references, ID and scope. | Register both dismiss and suppress subscriptions and retain their real leases in the notification entity. |
| `settings` | Read `ProjectSettings`' optional language-server dismiss timeout. | Disable timeout for requests with actions, absent timeouts and zero timeouts. |
| `now`, `timer`, `poll` | Supply monotonic nanoseconds and real timer/future resources and poll outcomes. | All timer state, fade math, hover behavior and completion transitions. |
| `respond` | Send the selected action through `LanguageServerPromptRequest.respond`. | Consume the request once and retain the response continuation. |
| `workspace_for_window` | Supply the current window's optional workspace as a weak owner. | Route markdown URLs to workspace URL/file handling or the application URL opener. |
| `window_available`, `prompt` | Perform the native window-update availability check, then show the critical error dialog and return its real pending task. A closed window returns `false`; an unavailable adapter returns an error. | Build the title, formatted detail and sole `OK` choice, then await completion. |
| `schedule_response`, `schedule_task`, `schedule_deferred` | Retain and schedule a continuation and drive its `poll`/`run` method on the GPUI application thread. Each callback borrows its input and must clone any retained owner. Deferred operations run once, after the original app call returns. | Complete named continuation bodies and own every capture until execution/cancellation. |
| `ContentBuilder`, `Callback`, `NotificationBuilder`, `ErrorDetailCallback` | Implement caller-provided closures where the Rust API accepts a closure. | Built-in label/error/prompt builders, source action dispatch, wrapper dismissal and capture ownership. |
| `WorkspaceError` | Supply the sibling error trait's type identity, text, severity and action descriptors. Opaque custom actions retain native owners. | Convert all fields into the exact source notification policy and preserve start/end icons and secondary actions. |
| `RenderEnvironment`, `ThemeInputs` | Supply current modifier state, viewport/line metrics, theme colors/fonts and the remaining native text style. | Every local layout, tooltip, visibility, sizing, color, style-refinement and handler branch. |
| `MessageView`, `PromptView`, `Preview` | Materialize typed layout descriptors as the platform's GPUI element tree and connect their named handlers. | The descriptor contains the complete source-local render tree policy; it is not an already-rendered native placeholder. |

Native callbacks borrow requests. They must clone an owner before retaining it. Native events must be queued with GPUI's event ordering rather than recursively replacing a model during its current update. The integration drives `poll_notification`, `Workspace.poll_toasts`, `PromptResponse.poll` and `NotifyTask.poll` when the corresponding native task becomes ready. The polling API makes suspension explicit; it does not replace asynchronous bodies with immediate success.

Rust `TypeId` and `ElementId` are represented by stable type and canonical element strings. `unique[T]`/`composite[T]` use V's type name; native integrations must use the same canonical key for the same source type. Language-server IDs use the typed `u64:<value>` element encoding. String/array option fields own zero or one element; scalar options retain V `?T`.

## Ownership

`Native`, `WeakNative`, notification entities, workspace entities, shared callbacks/builders and app state use the standard library's real `sync.arc.Arc`/`Weak`. `Native.resource['a]` returns a lifetime-bound borrow of the resource. Shared state is protected by an actual native read/write mutex. Snapshots are owning clones; no borrowed model or array escapes a lock. `Notifications.deref` is a lifetime-bound read-only borrow; its mutable counterpart invokes a callback while the mutable receiver is exclusively borrowed.

Concrete `Drop` implementations release actual fields, including task handles, observation leases, callback captures, nested models, native resources and mutexes. Array destructors clear owning elements before freeing their storage. Named owner guards and lexical `defer` clean fallible and borrowed paths on the current compiler. Returned render descriptors retain only the source's intended owners: weak notification listeners, strong language-server action-button captures and their content/scroll/style resources.

The behavior suite uses real native resource counters, timer/status controls and event records. It verifies release counts independently of ASan/UBSan. Ownership fixtures reject moving a native resource into a workspace and subsequently using it, and reject escaping `Native.resource()` from a local owner. The positive control compiles and executes natively, exercises clone/weak ownership and verifies final release.

## Validation

Run the shared source audit and current-compiler native/sanitizer/ownership driver:

```sh
python3 scripts/audit_top200_batch_111_143.py ../zed-upstream --module workspacenotifications
python3 scripts/validate_top200_batch_111_143.py --module workspacenotifications --sanitizers
```

The driver records the actual unmodified upstream V revision, module fingerprint, all-declaration shared-library build, behavior executable and exact-line ownership diagnostics. This translation is an independently compilable module with explicit external services; completing those services is necessary to display native notifications in a running editor.
