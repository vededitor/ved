# Debugger UI registration and dispatch

This port translates `crates/debugger_ui/src/debugger_ui.rs` at the pinned Zed
revision. It preserves all 28 declared action identities, descriptions, the
deprecated rerun alias, and the optional data-breakpoint payload. The host's
action/schema adapter supplies the external serde/GPUI machinery; its descriptor
retains the `deny_unknown_fields` requirement and an omitted access type defaults
to `none`.

`init` registers the followable debug session, installs workspace and editor
observers, and detaches their actual native leases. Workspace registration calls
the host in source order: spawn, focus toggle, visibility toggle, start, rerun,
adapter shutdown, and the dynamic action renderer. The renderer preserves all
panel/session/termination guards, running/stopped branches, optional capabilities,
attachment checks and action ordering. Its callbacks hold real weak running-state
owners, so they become inert when the entity disappears. Frame filtering reads
the thread status when invoked, as in Rust.

Editor action descriptors retain the active debug session and weakly reference
the editor. Run-to-cursor requires a stopped thread at registration and the bubble
phase at dispatch, resolves the cursor's buffer and absolute path in order, builds
the enabled source breakpoint with unset optional fields, and checks the selected
thread immediately before calling the debugger. Evaluation uses the newest UTF-16
selection, preserves optional text failure, sends the REPL context and optional
stack frame, detaches the task, and stops propagation only after successful text
retrieval and submission. Native geometry, selection-to-buffer conversion and
debugger operations remain explicit typed sibling adapters.

Name/tag task spawning preserves exact equality/membership predicates, cloned
captured names, optional reveal overrides, error-logging detach, and task-modal
behavior. `NativeLease` transfers detached work to its host and cancels abandoned
work. Its custom destructor releases its nested backend Arc explicitly. The
remaining owners use generated recursive destruction; optional Arc acquisitions
have explicit finalizers where needed.

Behavior tests execute the registered callbacks, verify action and side-effect
ordering, all capability/absence guards, dispatch phases, task filters, native
detach/cancel counts, and weak/strong lifetimes after final destruction. The
ownership fixtures reject a consumed native lease and accept borrowed predicates
and shared session owners. Backend interfaces carry their captured state as owned fields rather than raw
V closure fields, so native callback storage has observable final cleanup. The
`MissingServices` implementation fails with named missing-service errors
until the application supplies GPUI, workspace, editor, tasks and debugger hosts.
