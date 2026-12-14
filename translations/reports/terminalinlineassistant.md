# Terminal inline assistant

Translated rank 739, `crates/agent_ui/src/terminal_inline_assistant.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port covers assistant creation and global installation, increasing assist IDs,
prompt/editor/codegen setup, initial and resized terminal blocks, focus/select-all,
all prompt events, bounded and deduplicated prompt history, input clearing,
start/stop/confirm/cancel, model/context lookup, deferred request construction,
telemetry, dismissal, and the subscribed codegen-finished callback including error
toasts and automatic cleanup of dismissed assists.

GPUI entities and shared services use actual `sync.arc.Arc` and `sync.arc.Weak`.
Only weak terminal/workspace handles are kept by assists. A terminal render block
owns its captured prompt-editor clone. `Subscription implements Drop` executes
its cancellation callback when an assist is removed. Assists retain their stable IDs in an owned array. Extraction uses `array.pop`
to transfer the selected owner without copying V map projections; subscriptions
are neither copied nor silently detached. Lookup order is unobservable in the
source HashMap, so the changed internal order preserves its behavior. The removed
owner slot is cleared in a defer after host callbacks. Scoped snapshot and upgrade
owners use V's `drop_owned` intrinsic in defers to make their release explicit:
current upstream V otherwise retains some owners extracted through optional
aggregate returns. Reference-count assertions verify that completion leaves only
the host's retained editor and its buffer/codegen owners. Redundant clone-then-drop
pairs at construction are expressed as direct moves with identical final ownership.

Requests capture owned prompt, session and context-loading tasks in move-only
`RequestTask`; `run_request` consumes the pending operation and appends the prompt
after loaded context. All request defaults from the source are represented.
`UiHost` is the explicit typed integration boundary for missing GPUI, terminal,
model, prompt, context-loader and telemetry services. Its subscription methods
bind the exposed prompt/codegen handlers, and its task method supplies scheduling.
The standalone module does not claim to run the native editor.

Behavior tests exercise request content ordering/defaults, resize and completion,
history bounds/deduplication, stop and cancel telemetry, subscription cancellation,
dismissed codegen errors, model lookup error ordering, cancellation on assistant
destruction, and independent removal of multiple assists. Ownership controls check
real shared-owner cloning, weak expiration, and rejected reuse after consuming the
filesystem owner through the assistant constructor.
