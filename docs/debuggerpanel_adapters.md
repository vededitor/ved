# Debugger panel translation

This module translates `crates/debugger_ui/src/debugger_panel.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 140 in `top 200.txt`.
The source crate is GPL-3.0-or-later. All 54 production functions are mapped in
`debuggerpanel_translation_map.json`; the one standalone `#[cfg(test)]` session
iterator is excluded. All eight production comments appear in the indexed
`debuggerpanel/source_comments.v` ledger. Comments whose wording conflicts with
the implementation are retained: scenario navigation follows the source's
**forward** first matching row even though its comment describes reverse search.

## Implemented local behavior

The port owns the ordered session collection, weak child links, active session,
zoom state, menus, subscriptions, and scheduling preference. Session startup
resolves the requested or active-buffer worktree, falls back to the first visible
worktree, records the original task context, registers the view, resolves its
scenario, and boots it. Failure reporting redacts commands before console output
and shuts the session down. Restart ascends to the root parent, captures its
metadata before shutdown, removes only that root from the ordered collection,
then awaits shutdown, creates and boots a replacement, registers it, and handles
boot failure. Child startup captures request metadata, starts boot before view
registration, and decides whether to focus using the parent's stopped-event
history at registration time. Closing preserves layout, prompts only for an
existing live session, honors the second prompt choice, removes matching roots
and weak child links, and chooses the first remaining session when necessary.

Registration preserves insertion immediately after the parent, prunes terminated
sessions and dead child links, loads any saved layout, retains the parent's debug
terminal, and wires session events and running-state notifications. Focus,
directional activation, pane activation, axis inversion, zoom events, setting
changes, clipboard argument extraction, and the debugger provider's scheduling
state are implemented locally.

`render`, `top_controls_strip`, and the history/context-menu builders construct
an owned `Node` tree containing the source's layout, identifiers, styles,
disabled-state decisions, tooltips, entity references, and executable `Binding`
objects. The tree includes all keyboard actions, running/paused controls,
single-thread capabilities, detach and terminate controls, lazy history choices,
right-click pane toggles, dock-dependent layout, empty state, and breakpoint
controls. `Binding.invoke`, `Binding.menu`, and `dispatch_subscription` implement
the source-local callback bodies. The only external widgets are the thread
dropdown, session picker, and breakpoint control renderer defined in companion
Rust modules.

Scenario document jobs implement absolute and worktree task paths, the `.vscode`
`launch.json` choice, otherwise `debug.json`, first-label navigation, creation of
the local settings directory and initial file, project-path lookup, pretty JSON
indentation, editor insertion, and saving. A save retains its project while
checking the weak panel again before opening the editor. Directory inputs in
`TaskSource` represent the source's validated Unix `RelPath`; platform filesystem
joining is a typed host operation.

## Missing native dependencies and contracts

`Host` is a concrete table of typed native-service callbacks with a real owned
`Arc[NativeResource]`. Its default methods report explicit unavailable errors;
there are no success-valued policy substitutes. `placeholder_host()` can be
linked but cannot create a functioning debugger panel until services are supplied.

| Boundary | External responsibility |
| --- | --- |
| `initialize` | Obtain workspace project and filesystem, create the focus handle, two popover handles, and base breakpoint list with no active debug session. |
| Snapshot callbacks | Read actual project, debugger session, running-state, task-inventory, settings and feature-flag state. An absent adapter is represented by `found: false`; inability to read a service is an error. |
| `create_session`, `create_debug_session` | Create the native DAP session and companion `DebugSession::running` view with the complete captured arguments. |
| `resolve`, `boot`, `shutdown`, `wait` | Resolve scenarios and begin/await the native tasks. `boot.via_store` selects DAP-store startup versus direct session boot. Dropping an attached task must release or cancel it according to the native task's semantics. |
| `schedule` | Take ownership of a `Job`, enqueue it on the application executor, and return an owning task handle. Run it once through `Job.run`. Do not run it inline before the caller installs its boot task. `detach_task` transfers responsibility to the executor and reports background errors where the native API does. |
| `subscribe` | Retain the typed `SubscriptionRequest`, attach the corresponding native focus/observer/session/menu event, and dispatch through `dispatch_subscription`. The `breakpoint_store` target is a project whose breakpoint store is observed. Attached subscription handles detach on release; `detach_subscription` transfers their lifetime to the native event system. |
| `command` | Execute one typed native primitive. The enum differentiates panel events, focus, DAP control, picker toggles, layout persistence, scenario recording, provider installation, clipboard, and settings mutations. `dispatch_extensions` means the source's debug-adapter extension filter with no specific extension ID; `dispatch_start` is the default start action. `register_clear_breakpoints` installs the workspace action that clears its current project's breakpoint store. |
| `create_menu`, `widget` | Create/render actual GPUI menu and companion widgets from the complete owned node tree and arguments. A renderer invokes bindings on the application thread; it respects disabled controls and uses `Binding.menu` when opening the lazy history popover. |
| `persist` | Perform the specified filesystem, project-path, editor, key-value-store, or JSON-library primitive. `serialize_scenario` produces the source's JSON value with pretty serialization; `serialize_binary` produces pretty JSON. `insert_task` is the existing `tasks_ui::insert_task_json_into_editor` function, and `save_editor` uses the supplied owning project and default save options. |
| `join_path`, `redact`, `prompt` | Preserve host-platform path push semantics, command redaction, and the warning prompt with `Yes`/`No` choices. |

An adapter must serialize application/entity updates as GPUI does. The local
state mutex protects short reads and replacements; native callbacks are made
outside that mutex so they may safely re-enter the panel. Native ownership must
not introduce a service-owner-to-panel cycle: workspace/provider ownership is
external, while the panel stores a weak workspace.

`LoadJob`, `DocumentJob`, and `Job` make Rust async captures explicit owning
values. Their `run` methods perform the original operation sequence, and the
native `wait`/persistence callbacks bridge the application's asynchronous
executor. Creating a document job itself is lazy; the source's synchronous
preflight is performed when that job is run. This changes the API's launch
boundary while retaining its operations, branch decisions, and error handling.

## Ownership representation

`DebugPanel` and `DebugSession` use actual `sync.arc.Arc` owners, and their weak
counterparts use `sync.arc.Weak`. Native entities and task contexts retain an Arc
whose final drop invokes a native release callback exactly once. There are no
empty ownership-marker destructors. The only local native allocation is the
panel mutex; its destructor destroys and frees it. Owning deferred jobs and load/
document jobs move their arguments and keep the source's weak panel/workspace
captures. The history-menu closure deliberately retains a strong running-state
handle, matching the source's explicit capture; ordinary `listener_for` control
buttons retain weak running-state handles. `project()` is an apostrophe-lifetime
borrow, and a native positive control verifies that a cloned project survives
the panel while an escaping borrowed project is rejected.

Owned optional payloads exposed by callbacks are private and have `*_clone()`
accessors. These borrowed accessors clone the option's payload and return a new owner.
This avoids the current compiler's unsafe direct option-projection pattern,
where an `if value := borrowed_struct.owned_option` used for a scalar read can
drop the original payload. Use, for example, `command.target_clone()` and drop
or retain the resulting handle. `persist_reply` and `session_info` construct
result snapshots, and `entity_node` constructs an owning entity view. Public
scalar options such as thread IDs and history indices remain copyable. Nested
`Result<Option<T>>` returns use small typed wrappers because current V does not
support the Rust shape directly.

Render builders return explicit cloned trees at their ownership boundary to
avoid current recursive-aggregate move inference. Session-array insertion builds
a fresh ordered array with explicit retained owners. These adaptations add
allocation/refcount work while preserving ownership lifetimes and visible
behavior.

## Validation

Use the current unmodified compiler through:

```sh
python3 scripts/audit_top200_batch_115_149.py ../zed-upstream --module debuggerpanel
python3 scripts/validate_top200_batch_115_149.py --module debuggerpanel --sanitizers
```

The driver compiles every production declaration using `-ownership -W -gc none
-no-parallel -cc gcc -no-skip-unused -shared`, allocates a fresh `TMPDIR` for each
invocation, and runs behavior and positive ownership controls with native
AddressSanitizer and UndefinedBehaviorSanitizer. The behavior fixture supplies
explicit native service state, queued jobs, commands, and filesystem/editor
responses; it does not change unavailable production defaults. Negative cases
check real moved handles and a borrowed project escaping a local panel.

Nine behavior groups cover Arc/Weak release and callbacks; panel traits and
scheduling preference; topology and activation; startup and redacted failure
shutdown; restart and child sequencing; close prompts and menu actions; lazy
history and capability controls; and scenario paths, save order, and navigation.
The validation report records the exact compiler revision and final module
fingerprint. Leak detection is disabled by the shared harness for V standard
library internals under `-gc none`; native owner counts are checked explicitly, including repeated optional reads, retained project handles, service owners, and an exactly-once native release callback.
