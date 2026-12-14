# Workspace modal layer

Translates rank 904, `crates/workspace/src/modal_layer.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 24 production functions/declarations and 35 source comments are mapped. The original comment tokens remain in `source_comments.v`; the V implementation preserves their described behavior.

## State and behavior

The app owns a weak focus registry. Registration prunes expired entries, deduplicates focus identity, and never keeps a picker alive; deregistration removes expired and matching entries. `ModalView` supplies the mutable before-dismiss decision, its focus handle, and background-fade preference. The Rust trait defaults are the callable `default_on_before_dismiss` and `default_fade_out_background` helpers.

`ModalLayer` owns shared layer state, and `ModalEntity` owns the actual mutable `ModalView` through an Arc, rather than replacing the view with an identifier. Active modal records own both subscriptions, the original focus, and the focus-tracking handle. Stashing retains the same view and its prior state. Non-reopenable modal dismissal leaves an existing stash intact. A queued reveal runs only after the active modal closes; an explicit toggle clears a pending reveal. A same-type toggle never calls the factory again. Replacement preserves the original pre-modal focus and is blocked by either a denied or pending dismissal. Denial arms the focus-out retry, while a pending decision disarms it. Dismiss callbacks always retry. Focus restoration occurs only while focus remains inside the modal layer.

The render descriptor preserves the empty-layer case, full absolute overlay, inset and occlusion, optional 20% background fade, zero-height centered content at five rems (the source `top_20` spacing), tracked focus, inner horizontal row, retained view, and left-button propagation rules. Outer left clicks attempt dismissal; inner left clicks stop propagation.

## Typed external boundaries

`Host` is the missing GPUI App/Window/Context integration. It supplies focus queries and actions, deferred focus scheduling, dismiss/focus-out subscriptions, notifications, the opened event, and event propagation. `focused()` returns an empty or single-element owned array, representing `Option<FocusHandle>`. Focus IDs are globally unique identities for the lifetime of each native focus object. `new_focus_handle` attaches a mandatory final-release callback to its owner. The host must share one `App` registry across the application and preserve native focus containment.

A subscription owns a cancellation callback and an active flag. Its native host retains `LayerCallback` records with weak layer references and a clone of that flag; cancellation disables invocation and unregisters the native callback. Callbacks must be dispatched after the current layer operation returns, matching GPUI's serialized event/update contract. `defer_focus` takes ownership of a `FocusTask` and executes it later. This avoids re-entering a locked layer from native event delivery. Host operation errors propagate; no absent host operation is reported as a success.

`ModalFactory` represents the consuming Rust `FnOnce` builder. Its `modal_type_name()` must return the stable, unique concrete-view type key used by the entity it builds. Building is delayed until the current modal has successfully closed; the consumed factory is released on every exit, including toggles that never build. The key-based downcast boundary replaces Rust's generic runtime `AnyView` downcast while retaining a real owned view. Native UI integration must supply canonical keys, not user-facing labels.

`Renderer` consumes the complete `Overlay`; `MissingRenderer` returns an unavailable-adapter error. Native event queues, GPUI entities, rendering, and concrete modal contents remain typed external integration points. They are not emulated by no-op success functions.

## Ownership and validation

Owning strings, interfaces, arrays, modal/focus entities, subscriptions, and deferred tasks use V `-ownership`. Borrowed methods expose no pointer into the shared state. Explicit Arc clones implement source shared-handle clones, while weak references keep registries, subscriptions, and overlay callbacks from extending layer lifetimes. Subscription release cancels registrations, and the final view owner drops its actual modal payload.

Current-compiler adaptations are local and explicit. The factory method is named `modal_type_name` because the current V backend treats an interface method named `type_name` as builtin introspection. Stashing clones the same Arc before releasing the active record: conditional field moves otherwise cause generated cleanup to destroy the stored entity. Deferred cleanup releases consumed factory captures and temporary weak handles at each exit. Zero-or-one owning arrays replace optional owning payloads where their ownership is clearer to the compiler. These representation changes retain the same mutable view and observable behavior.

Six behavior groups cover weak registry pruning/deduplication, blocked and pending toggles, replacement and typed lookup, persistent stash and both event-order cases, focus/dismiss callback retries, retained overlay views, shared layer destruction, subscription cancellation, and release of consumed factory captures. Imported fixtures check valid ownership and reject use of a moved layer. The batch validator records normal and AddressSanitizer/UBSan executions with the unmodified current V compiler. Leak detection is disabled by the batch policy; these tests explicitly count final view and focus owners rather than claiming a whole-runtime leak audit.
