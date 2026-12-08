# REPL editor operations (rank 414)

The port implements all 17 production functions and retains all 11 production comment tokens. It includes Jupytext cell selection, blank-line forward search, trailing-blank trimming, Markdown injection selection, language checks, kernel assignment, install command construction, install completion messages, execution requests, session support classification, and all five editor actions.

`Editor` and `BufferSnapshot` are owning snapshots of the missing editor and language services. Selections use UTF-8 byte columns, as Rust `Point` does. Syntax injections are supplied by the language parser; Markdown ranges are deliberately retained without trimming the trailing newline. `SessionRuntime` is a typed mutable adapter for actual kernel processes. It receives the same create/clear/shutdown/interrupt/restart/execute transitions as the Rust code, while `ReplStore` retains the orchestration state.

`begin_install` returns an owning `InstallJob`. A host may move this job to its background executor, run `Installer.output`, then invoke `finish_install` on the foreground thread. The convenience `install_ipykernel_and_assign` executes those stages synchronously. `Installer` is the missing command runner, not a fake successful installation. Failure messages preserve the last stderr line and spawning errors retain command context.

Stable editor and session IDs stand in for GPUI weak/entity handles. The caller must mark expired editors and deliver session shutdown events through `remove_session`; late install completion checks the editor identity and liveness before assigning a kernel. `setup_editor_session_actions` records typed handlers and `dispatch_action` applies the Jupyter-enabled guard.

Mutable store and runtime parameters are exclusive borrows. Snapshots are immutable borrows, and kernel specifications, background jobs, strings and execution payloads are moved or explicitly cloned. Behavior tests cover selection rules, injected languages, session replacement, execution, actions, setup detection, and installation success/failure. Native editor subscriptions and live kernels require the application adapters.
