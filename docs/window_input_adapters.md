# GPUI window input translation and native adapters

The input partition translates 92 production functions from the pinned
`crates/gpui/src/window.rs`, beginning with `handle_input` and ending with
`hovered_inspector_hitbox`. Three source test helpers are deliberately excluded.
`window_input_map.json` maps each source function to its V implementation. The
verbatim comment ledger and pinned source information live in the surrounding
window documentation; implementation comments explain the ownership changes.

## Executed window behavior

The V code owns event modality tracking, drag-event conversion, mouse capture
and bubble traversal, pointer release, key interception and observation,
modifier-only recognition, chord timeout policy, paused-owner subscriptions,
pending-input replay, four-phase action dispatch, deferred notifications,
touch-gesture routing, long-press scheduling, momentum rescheduling, prompt
fallback, accessibility action fallback, and inspector hitbox/depth selection.
Registered callbacks are actual V functions receiving the live mutable `Window`
and `App`. The window methods execute those functions; requests are not a
substitute for their bodies.

Keymap matching, native platform operations, portable gesture recognition,
native element rendering, and inspector entity state belong to other Rust
modules. Those remain explicit typed adapter boundaries. This module does not
claim to implement those other modules or a complete native GPUI application.

## Native calls and asynchronous completion

`App.native_handler` is the synchronous native transport hook:

```v
pub type NativeCall = fn (request &HostRequest, mut cx App) !HostReply
```

It must return the requested JSON-encoded value, or an error. An absent hook,
failed response, cancelled operation, and malformed response propagate an error;
the translation does not turn a missing adapter into a successful empty result.
`OptionalKeyBinding`, `OptionalGpuSpecs`, `OptionalSystemWindowTabs`,
`NativePromptReceiver`, and `OptionalNativeElement` distinguish a successful
native `None` from a failed adapter.

Timers use `App.request(HostRequest{kind: 'timer', duration_ns: ...})`. The host
completes the returned request ID with `App.complete(id, reply)` and invokes
`Window.advance_input` or the combined `Window.advance`. A cancelled task removes
its completion and cannot be revived by a late response. Pausing a pending chord
also removes its polling operation. Durations and clock values are nanoseconds;
the translation retains submillisecond remaining time.

`on_next_frame` and `defer_callback` use the core window queues. Momentum and IME
coordinate callbacks therefore execute through the same live window callback
registry, and pending-input notifications run at the end of the effect cycle.
Focus and global observer activation is also deferred. A global observer is
notified by calling `notify_observers('global', input, mut cx)`, with
`input.message` carrying its global type key.

## Callback ownership

`App.register_callback` returns one owned callback reference. Persistent
registrations such as action, modifiers, accessibility, and core observers
borrow an ID and retain their own reference. A caller can release its original
reference with `App.release_callback` once registration is complete. Generated
mouse/key wrappers transfer their initial reference to the frame and retain
their delegates. Their final release recursively releases those delegates.

One-shot next-frame and deferred callbacks transfer their owned reference to
the core queue. The core releases it after invocation or after skipping a closed
window. Requeuing requires a fresh callback or an explicit retained reference.

`Frame.clear_with_callbacks` releases frame listener ownership before clearing
the frame. Cached paint moves nullable callback slots between frames, while
native dispatch-subtree reuse reconciles callback multiplicities in the old and
new trees. Moving a listener has no net effect; copying its shared reference
retains one owner. `Frame.clone`, dispatch snapshots, and JSON transport values
are nonowning descriptors and must not be passed to release methods as though
they were live frames.

`FocusHandle.clone` similarly copies only metadata. Actual strong ownership is
created through `retain(mut cx)` or `FocusHandle.for_id`, followed by an explicit
`release(mut cx)`. Accessibility focus fallback releases its temporary lease.

The explicit `Window.release` boundary calls `release_input_state`. It cancels
pending-key and long-press timers, releases input observer and accessibility
callback owners, clears that window's native input-handler slot, releases the
rendered prompt handle and inspector entity, and cancels pending prompt senders.
A completed prompt receiver belongs to its caller and remains readable after
window release. Releasing input state twice has no additional effect. Inspector
callbacks that can replace the window's inspector retain a temporary entity
lease, mirroring the strong clone in Rust.

## Important typed native interfaces

| Operation | Input payload / metadata | Successful response |
| --- | --- | --- |
| `dispatch_tree.dispatch_key` | `NativeKeyMatchInput` | `NativeDispatchKeyResult` |
| `dispatch_tree.flush_dispatch` | `NativeFlushInput` | `NativeReplayResult` |
| `dispatch_tree.bindings_for_action` | `NativeBindingsInput` | `NativeBindingResult` |
| `dispatch_tree.highest_precedence_binding_for_action` | `NativeBindingsInput` | `OptionalKeyBinding` |
| `dispatch_tree.possible_next_bindings_for_input` | `NativeBindingsInput` | `NativeBindingResult` |
| `dispatch_tree.is_action_available` | `NativeBindingsInput`, `entity_id` is node | `NativeBool` |
| `dispatch_tree.available_actions` | `DispatchTree`, `entity_id` is node | `NativeActionResult` |
| `dispatch_tree.reuse_subtree` | `NativeSubtreeInput` | `NativeSubtreeResult` |
| `actions.build_action_type` | action-registry ID, `text` type identity | `Action` |
| `keystroke.with_simulated_ime` | `Keystroke` | `Keystroke` |
| `keystroke.display` | `Keystroke`, `text` OS identity | `NativeInputString` |
| `input_handler.accepts_text_input` | window and handler IDs | `NativeInputBool` |
| `input_handler.text_input_configuration` | window and handler IDs | `NativeInputConfiguration` |
| `input_handler.selected_bounds` | window and handler IDs | `NativeInputBounds` |
| `input_handler.dispatch_input` | window and handler IDs, `text` | successful `HostReply` |
| `touch_gestures.handle_event`, `offer_touch_drag`, `offer_long_press`, `resolve_touch_drag`, `resolve_long_press`, `tick_momentum` | `NativeGestureInput` | `NativeGestureResult` |
| `platform_window.prompt` | `PromptInput` | `NativePromptReceiver` |
| `prompt_builder.default` | `PromptInput`, including receiver ID | `RenderablePromptHandle` |
| `inspector.new` | window ID | `InspectorState` |
| `inspector.take_active_element_state` | inspector entity ID, `text` type name | `InspectorElementState` |
| `inspector.replace_active_element_state` | `InspectorElementState`, entity ID, type name | successful `HostReply` |
| `platform_window.gpu_specs` | window ID | `OptionalGpuSpecs` |
| `platform_window.tabbed_windows` | window ID | `OptionalSystemWindowTabs` |
| `platform_window.get_title` | window ID | `NativeInputString` |
| `platform_window.tab_bar_visible` | window ID | `NativeInputBool` |

Action `type_id` is a native identity token that must preserve Rust `TypeId`'s
equality and ordering for sorted action insertion. Key contexts, binding
predicates, platform-only input data, and text-input configuration carry explicit
native payloads; adapters must preserve those values. `DispatchTree` is a native
snapshot with stable node indices, ancestry, listener IDs, contexts, and focus
IDs. Its native keymap and action registry IDs identify the original registries.

Input handlers that need to mutate the window install `InputHandlerCallbacks`
under their handler ID. Each optional function receives `mut Window` and
`mut App`; otherwise the explicit native transport call is used. The handler is
temporarily removed while it runs and restored on success or error, matching
the Rust take/restore boundary. The selected-bounds result preserves `None`.

Inspector hover/select/state-change methods use the required
`InputHost.inspector_handler` callback because their native implementation can
mutate `Window`. A missing callback is an error. Inspector elements use the
renderer’s actual element lifecycle callbacks. Accessibility begin/end-frame
adapters return an actual `A11yState`; `replace_a11y_state` reconciles retained
action-listener ownership when that state is replaced.

Drag restoration and platform handoff requests receive the window ID and return
`NativeInputBool`. Their native callback owns changes to `App.input.active_drag`.
File-drag construction returns `ActiveDrag`; the window sets the source-local
cursor offset and clears cursor/payload-source options. External payload
providers are actual registered window callbacks returning optional payload data.

Native platform effects such as activation, cursor updates, fullscreen, tab
commands, IME position, and the system bell remain explicit `HostEffect` records
for the embedding host to consume. Such records are requests, not assertions
that an operating-system side effect already occurred.

Before each synchronous native query, the core flushes preceding effects through
`native.execute_effects`, whose payload is an ordered `[]HostEffect`. The adapter
must execute the batch before acknowledging. This preserves command/query order;
a failed barrier remains pending. Active platform input handlers are indexed by
window ID in `InputHost.platform_input_handlers`, so removing or restoring one
window's handler cannot affect another window.

Custom prompt channels are created through `App.new_prompt_receiver`, completed
once through `App.complete_prompt`, and removed when their result is taken. A
platform adapter that completes a prompt before returning its receiver should
also allocate that receiver through `new_prompt_receiver`. Failed custom builders
cancel their channel and restore the prompt-builder guard.

## Regression validation

`input_focused_test.v` compiles and executes under the same ownership-enabled
compiler as the module. Its cases cover propagation order and defaults,
registration during dispatch, pause ownership and exact remaining time, chord
replay into text input, changed-focus filtering, deferred notification routing,
touch prediction and long-press cancellation/capture, mutable handler hooks and
configuration deduplication, one-shot prompt completion, missing native adapters,
inspector depth/clamping, accessibility listener precedence, and frame callback
release. These tests use explicit deterministic native adapters; they do not
claim to exercise an installed GPUI renderer or operating-system backend.
