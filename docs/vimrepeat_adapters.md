# Vim macro and dot replay integration

`vimrepeat` translates all production code at lines 1–410 of
`crates/vim/src/normal/repeat.rs` from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. The source blob is
`e85614cbe74c699a815817d6c019bf21b1a88db9`. The source crate declares
GPL-3.0-or-later. Its inline Rust test module is replaced by focused V regressions.
The translation map lists every production function and every comment token;
`source_comments.v` preserves those comments exactly in addition to the adapted
comments beside the corresponding V logic.

## Implemented behavior

The V code owns and executes the replay queue. It inserts a nested replay at the
current next-action index, starts only one deferred chain, preserves action
dispatch and observation ordering, finalizes the editor transaction after the
first replay step, and aborts before action 10,001. Completion clears the global
replayer and resets `dot_replaying`, including the focus-change case where the
editor never handles `EndRepeat`. Character palette actions are skipped.

The insertion branch preserves the source's early return when no workspace or
active editor exists. In that case no next callback is scheduled and the source's
global replayer remains installed. An adapter must not silently clear it as a
convenience. `stop` clears actions without resetting the running flag or cursor,
matching Rust.

Macro recording and replay preserve count and forced-motion consumption, operator
clearing, `@@`, last-recorded and last-replayed registers, and owning copies of
recorded actions. Dot replay preserves active-operator cancellation, recording a
`Repeat` action inside a macro, recorded-register selection and the `1`–`9`
increment rule, visual selection reconstruction, insert-position normalization,
remaining insert repetitions, `EndRepeat`, and temporary-mode restoration.

## Owning action and task contracts

`Action` is the boundary for Rust `Box<dyn gpui::Action>`. `kind` identifies known
unit action types; unrelated actions return `other`. `boxed_clone` must create a
complete independent action owner, preserving any native payload and captured
owners. Its concrete implementation must implement `Drop` and destroy those
owners. `NativeAction` provides this contract using a native box ID plus
stateless clone and release hooks. Missing clone/release hooks fail explicitly.

`ReplayableAction` uses an explicit tag and one-slot owning payload arrays for the
action and insertion variants. Insertion text is an `arc.Arc[string]`, preserving
Rust's shared immutable string owner. `Utf16Range` uses platform-width signed V
`int`, matching Rust `Range<isize>`, and is passed unchanged to the editor. Counts
and the replay cursor use platform-width unsigned V `uint`, matching `usize`.

`Replayer` is a real reference-counted state owner. Rust's `Rc<RefCell<_>>` becomes
an `arc.Arc[ReplayerCell]` with a private checked exclusive interior borrow. The
mutex is initialized after the cell reaches its stable heap allocation.
`try_lock` rejects reentrant mutable access; no host callback runs while that
borrow is held. Unsafe interior access is limited to these private methods and
does not expose mutable references to callers. The native integration must
retain the original single UI event-thread scheduling contract.

`replay` borrows a mutable replayer and consumes its incoming action list. It
queues a `WindowTask` that owns a cloned replayer. `next` and `stop` consume their
replayer argument. An action observation is an `ObservationTask` that owns the
actual cloned action until the application invokes or cancels it. These tasks
preserve captures directly rather than storing raw closures with environments.

The host's `defer_window` and `defer_app` hooks consume tasks. They must put the
task into the native queue, invoke it exactly once through `run_window_task` or
`run_observation_task`, or destroy it if cancelled. They must never invoke the
task inline. The queue must respect the ordering of GPUI's window and application
deferrals, including observing a dispatched action before progressing the
subsequent deferred replay step. Dropping a queued task must release its replayer
or action capture immediately.

## Typed sibling and native boundaries

All `Host` function pointers are stateless. Their `id` refers to application-owned
integration state; no raw function pointer may capture a V closure environment.
The host and any native context selected by its ID must outlive queued tasks.

| Hook | Required native operation |
| --- | --- |
| `install_action` | Install the supplied `RegisteredAction` and invoke its real handler against the current Vim/global state. The four handlers are `EndRepeat`, `Repeat`, `ToggleRecord`, and `ReplayLastRecording`. |
| `defer_window`, `defer_app` | Move the owning task into the appropriate native queue; invoke or cancel it under the ownership contract above. |
| `workspace_for_window` | Resolve the window's workspace and return an owning `Arc[Workspace]`, or `none`. |
| `active_editor` | Resolve the active item and perform its editor conversion, returning an owning `Arc[Editor]`, or `none`. |
| `finalize_last_transaction` | Update the editor's multibuffer and finalize its last transaction. |
| `dispatch_action` | Consume the cloned dynamic action and dispatch it through the actual window. Synchronous Vim/global effects and nested replay must be visible before this returns. |
| `observe_action` | Consume the cloned action and run the sibling `VimGlobals.observe_action` behavior. |
| `replay_insert_event` | Replay the borrowed insertion text and optional UTF-16 replacement range against the current editor. References are valid only during this call. |
| `take_count`, `take_forced_motion` | Consume the original Vim count and forced-motion state. `Globals` includes typed slots usable by a direct binding. |
| `clear_operator`, `push_record_operator` | Perform the sibling operator operation against the current Vim state. |
| `switch_mode`, `visual_motion` | Perform the real mode transition or visual motion, including selection effects and supplied counts. |
| `log_error` | Report the replay cap using the supplied message. |

`Workspace` and `Editor` are explicit native lease owners. A returned Arc must
own the real entity handle, and its stateless release hook must destroy that
lease. Their default release is suitable only for a handle that owns no native
resource. The V translation neither fabricates an editor nor silently succeeds
when a required service is missing: unbound operations fail explicitly.

## Compiler adaptations and verification

The owning payload carriers have concrete `Drop` methods marked used so ordinary
compilation retains dynamic destructor specializations. Destructors drain
payloads with `drop_owned`, then free their uniquely owned empty array storage.
Action-list transfer uses a typed mutable taking helper; it moves every incoming
action without calling `boxed_clone`. Shared string and state owners are
released at the corresponding Rust scope boundaries. No compiler source changes
are required.

Borrowed list traversal uses indexed receiver calls because an ordinary V value
iteration clones an owning element before entering its loop body. The final
action is likewise inspected through a borrowed index rather than a by-value
`last()` call. Appending `Repeat` to an existing macro uses a short private
exclusive map-entry borrow, after ensuring that the entry exists. No map update,
rehash, callback, or escaping reference occurs while this borrow is live. These
choices retain the existing dynamic action boxes and reproduce Rust's exact
clone and destruction points; native capture regressions verify the counts.

The behavior suite uses real queued tasks, typed native editor/workspace leases,
captured Arcs, Weak expiry, clone counts, release counts, and the actual shared
replay state. It covers registration handlers, action normalization, palette
filtering, dispatch/observe/finalize order, UTF-16 ranges, nested replay splicing,
macro counts and registers, dot register effects, visual reconstruction, insert
repetition and temporary mode, cancellation, missing editor/workspace branches,
the 10,000-action cap, and destruction of unexecuted callback captures. A macro
capture regression verifies that replay clones a borrowed recording while the
original remains alive until global state is destroyed.

Run the complete source audit, production build, behavior suite, moved-owner
negative fixture, and actual Arc/Weak positive fixture with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch3.py --module vimrepeat
```

The manifest records the actual unmodified compiler revision and results after
validation. This module's default-constructible public smoke type is `Vim`.
