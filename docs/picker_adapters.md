# Picker translation and ownership adapters

## Source and scope

This module translates rank 168, `crates/picker/src/picker.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Production ranges are lines 1–1641
and 2116–2119; the inline Rust tests at 1642–2115 are excluded. All 112
non-test functions are mapped individually in `picker_translation.json`.
The two additional `test-support` methods, `logical_scroll_top_index` and
`results_width`, are also executable V methods. All 184 actual production
comment tokens are retained in `picker/source_comments.v` with their source
line numbers. The final marker implementations are represented by the
pickers' focus, dismiss-event, modal presentation, and owned builder APIs.

The selection traversal, optional history overrides, query actions,
multi-selection rules, editor/empty-head blur policy, synchronous and
asynchronous matching, pending confirmation, preview transitions, persistence
fallbacks, row construction, virtual-list processors, and every local event
closure execute in V. `NativeOp` contains only operations imported from other
Rust modules. There is no host operation for updating a picker, choosing a
selection, rendering a picker row, or deciding which confirm action to take.

## Ownership representation

`Picker` is an explicitly cloned and dropped `sync.arc.Arc[picker.PickerCell]`.
Its strong owner stores the delegate, head, scroll container, preview backend,
menu, pending tasks, and ordinary owned state. Native objects and shared text
use real Arc allocations behind `Object` and `TextOwner`. Native leases
carry `NativeResource`, whose idempotent `Drop` calls the provided release
function exactly once. A nonzero native resource without a release function
raises an explicit missing-dependency error by panic; zero resources are
valid empty adapter contexts.

The two source `Rc` bounds trackers are represented by a shared
`BoundsTracker` Arc containing a container-bound option and item-bound map.
Rows retain the tracker, so a canvas layout callback can still update bounds
after the picker entity has been released. Event listeners and scheduled
continuations use actual `sync.arc.Weak` owners, so they do not keep the
picker alive. Tooltip bindings retain their focus object. Rows and lists
own their children, native leaf objects, scroll handles, and event bindings.
Native callback contexts remain alive for the lifetime of the bindings
that need them. Placeholder Arc values are released after head creation or
placeholder refresh; the imported editor receives the text, not an additional
persistent placeholder Arc owner.

Mutable cells contain ordinary owned payloads and a private mutex, not
owning `shared` fields. The mutex is initialized only after the Arc reaches
its final address. The guards have explicit apostrophe borrow lifetimes,
implement `Owned, Drop`, and are explicitly released before native calls,
delegate callbacks, resource destruction, or callback-driven reentry.
Explicit wrapper destructors invoke Arc/Weak release methods. All Arc and
Weak type arguments are module-qualified, including callback and array
contexts. Owner arrays are drained with moves or accessed through indexed
borrows; the implementation does not value-iterate arrays of Arc owners.

Native and delegate requests are owned by their dispatch helpers, borrowed
only for the duration of the external callback, and explicitly destroyed
after it returns. The callback must clone a returned or retained object.
This explicit cleanup is significant on the validated compiler: taking a
request's address can promote it to a temporary allocation without emitting
its nested-owner cleanup automatically. The row lifetime tests caught the
otherwise retained checkbox binding context. Optional checkbox defaults also
explicitly consume their owned indicator when returning no custom item.

## Delegate contract

The Rust generic `PickerDelegate` is expressed as a typed `Delegate` with a
resource, stable persistence name, override set, and callback taking borrowed
`Picker` and `DelegateRequest` arguments. `DelegateMethod` is an enum, and
requests/replies have typed indices, booleans, optional text, directions,
durations, elements, actions, shared text, objects, and owned tasks.

The public delegate accessor returns an explicit lifetime-bound borrow.
`set_query` and history lookup borrow their strings, while update/finalization
and completion hooks consume owned query values as in Rust.

Required delegate operations are `match_count`, `selected_index`,
`set_selected_index`, `placeholder_text`, `update_matches`, `confirm`,
`dismissed`, and `render_match`, together with a nonempty stable name. Missing
required callbacks return an explicit error. Required one-value replies are
validated, and optional object/element replies may contain at most one value.

Every optional trait default is implemented locally. Among these defaults,
hover selection calls `set_selected_index`; items are selectable and select on
hover; the no-match message is `No matches`; the editor position is `start`;
dismissal is allowed; multi-selection is unsupported; optional query/history,
preview, rendering, and documentation hooks return no value; action lists are
empty; and optional mutation hooks do nothing. These are the source's actual
defaults, not missing-function placeholders. `PickerAction` retains a typed
action identifier and label with optional native action owners for the
imported footer module. Native preview updates and optional selected-index
effects are owned `Object` values whose interpretation belongs to their
imported modules.

## Imported UI and persistence boundary

`Backend.call` implements the following imported operations:

| Operation group | Contract |
| --- | --- |
| Head creation | Create an editor head, wrap a provided editor, or create an empty head; retain the requested placeholder/editor values as needed. Return one retained object. |
| Lists and menu | Create uniform scroll state, a top-aligned zero-item list with a 1000-pixel overdraw parameter, and an actions menu. List measure/reset/offset/reveal and uniform nearest-item scrolling follow the imported APIs. |
| Editor and focus | Read/set text, move the selection to the end, select all, update the placeholder, obtain/focus a head focus handle, and register/deregister reopenable focus. |
| Context and window | Notify, propagate actions, stop propagation, prevent default, emit a dismiss event, and report active-window/menu focus/deployment state. |
| Preview | Clear the preview backend or retain the imported update payload from `NativeCall.objects`. The callback clones that owner if its preview keeps the update. Picker layout gating and timing stay local. |
| Persistence and shape | Read/store the optional last preview layout; load a shape for the supplied layout; provide `SizeBounds::default`, horizontal clamping and results-position calculations from `shape.rs`. Load failures are logged and use the source's local fallback. |
| Primitive UI leaves | Resolve a key binding for the captured focus handle and provide dynamic Base04 spacing. Local V builds all surrounding tooltip/row/list structure. |

`Backend.bind_head` connects an owned weak `HeadListener` to editor edited/blur
or empty-head blur events. Text-setting must emit the ordinary editor event
through that connection: `set_query` intentionally does not call
`update_matches` itself, matching the source's subscription-driven behavior.
An adapter renders the `Element` primitive tree and invokes each `Binding`
with the actual typed event. `UiEvent.secondary` is the platform's result of
`ClickEvent.modifiers().secondary`; right-button release uses the separate
`platform` field as in the Rust macOS Ctrl-click workaround.

The sibling files `head.rs`, `preview.rs`, `shape.rs`, `persistence.rs`,
`render.rs`, and `footer.rs` are external dependencies of this one-source
translation. Their platform/UI/persistence bodies are not claimed as part of
rank 168. The simple hidden default (34 by 24 rem) and visible-preview default
(60% by 60%, preview fraction 30%) are represented directly as typed values.
Shape initial-width/height assignments preserve the centered-versus-resizing
branch. Other shape calculations remain explicit imported contracts.

## Matching and cancellation

`update_matches_with_options` starts the delegate's owned `Task`, immediately
applies synchronous results, then installs a `PendingUpdate` containing both
the not-yet-awaited delegate task and the runner. The backend receives a
`WeakMatchJob` delivery token and returns an owned scheduler resource.

**The scheduler must enqueue delivery and must not poll inline during
`schedule`.** This is the same scheduling boundary as `cx.spawn_in`: the
pending slot is installed before the first continuation executes. It must
poll on the window's UI execution context. It may upgrade the weak job and
call `MatchJob.poll`; `false` means the imported delegate task is still
pending, and `true` means the continuation is complete or cancelled.

The first poll moves the delegate task out of the pending slot. Later polls
wait for its imported readiness predicate. On completion the local state
machine checks entity/generation liveness, applies `matches_updated`, then
takes and executes a deferred confirm. Replacing or dropping the picker
marks cancellation, releases an unstarted delegate task synchronously, clears
any suspended delegate task from the runner, and releases the scheduler
lease. Even an externally retained delivery owner cannot keep a cancelled
delegate task alive. No cell mutex spans polling or a delegate/native call.

The source's confirmation asymmetry is retained: successful normal confirm
takes and cancels a pending update before confirming; successful secondary
confirm leaves that pending update in place. Both defer when finalization
cannot complete within the requested 16 milliseconds. Constructor
finalization uses the original four-millisecond budget. Preview layout
changes also preserve the source's initial `shape_loaded_from_persistence`
flag rather than overwriting it on later loads.

## Validation

Validation uses the unmodified upstream ownership compiler recorded in
`picker_translation.json`, with a private `TMPDIR=build/tmp_native3` and
`-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel`.
The full native shared-library gate additionally enables
`-no-skip-unused`, so all production method bodies are checked and compiled.
Focused tests compile as a native executable and are also run with AddressSanitizer.

The twelve behavior groups cover delegate defaults and all seven constructor
paths; owned builder chains; selection wrap/skip/history and effects;
pre-start and suspended task cancellation; weak entity lifetime; deferred
normal/secondary confirmation; list offset preservation and empty preview
clearing; multi-select/query/click routing; preview persistence and automatic
vertical layout; editor/query/focus/blur behavior; fallback/custom checkbox,
tooltip, canvas, hover and right-button callbacks; uniform/list virtualization;
and dependency failures. Every fixture checks native handle counts return to
their baseline and then that each of 16 native resources releases once. It
also checks one delegate/backend release, task/runner releases, shared-text
counts, and strong/weak picker lifetime. Native windows or actual GPUI widgets
are not created by these dependency-contract fixtures.

The source audit and validated file SHA256 map are recorded in the manifest.
A dependency-free integration check is:

```v
assert picker.default_shape_for_layout(picker.Centered{
    width: picker.rems(34)
    height: picker.rems(24)
}, .right).width == picker.viewport(0.6)
```
