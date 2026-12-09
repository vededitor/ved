# Diagnostic status item (rank 942)

The port retains every rendering branch, counter icon and color, accessible
pluralized label, first-line diagnostic message, active-diagnostic tooltip,
warning-only deployment switch, next-diagnostic action and hide setting.
Diagnostic selection skips empty ranges and sorts by severity then range length,
retaining the first equally ranked entry. Updates preserve the source's 30 ms
summary debounce and 50 ms diagnostic debounce, including replacement of pending
tasks and reading the current summary at completion.

`Backend` supplies sibling project/editor snapshots, observes the newest cursor,
subscribes to native events, and performs notification/deployment/navigation.
`diagnostics_at_newest_cursor` must return the actual buffer iterator's matching
entries; range intersection is owned by that sibling implementation. A native
executor calls `advance` when a scheduled deadline expires. Deterministic tests
advance the same state machine explicitly; the module does not start a hidden
thread or claim to be connected to the editor event loop.

Workspace and editor references use real `sync.arc.Weak` handles. They cannot
keep closed entities alive. Native subscriptions own an idempotent release hook.
The indicator releases its subscriptions and weak references on destruction;
callers holding it in foreign containers should use the explicit idempotent
`drop` method as shown in the tests. Diagnostic snapshots and render trees are
owned values, and their cloning creates independent storage.

`deploy_project_diagnostics` receives a flag that is true only for warning-only
counts. An integration must set IncludeWarnings only when that flag is true,
then deploy; false does not reset an already enabled setting. Navigation uses
the sibling default severity filter. Clearing the active pane intentionally
does not cancel a previously captured diagnostic task, matching the source.
