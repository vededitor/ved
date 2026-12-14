# Agent tool picker ownership port

All 17 production functions in rank 860 are translated; the source has no
production comments. Built-in and MCP picker constructors preserve the
uniform/list distinction and embedded rendering. Typed native callbacks provide
picker creation, focus, dismissal, and settings-file scheduling.

The source constructors are `builtin_delegate_shared` and
`mcp_delegate_shared`. The former consumes the existing `Arc[string]` name
owners, preserving both allocation identity and input order. The latter borrows
`SharedRegistryServer` records and retains each original shared server-ID
allocation in its header and tool items. Registry tool-name keys are copied
into new shared names as in the source. The `builtin_delegate` and
`mcp_delegate` string-based conveniences allocate shared inputs and forward to
these canonical implementations. Allocation-identity and weak-expiry tests
cover the original owners through matching and delegate destruction.

The current ownership checker rejects repeatedly moving `Arc` elements out of
an array with `pop`. The canonical built-in constructor therefore retains each
existing Arc handle and explicitly releases the consumed input vector at return.
This creates no replacement string or Arc allocation, preserves order, and
leaves exactly one owner per item, as checked by the allocation/count tests.

The background matcher is split into an owned `MatchTask.compute` request and
`ToolPickerDelegate.apply_matches`, the two phases the GPUI executor schedules.
The task retains the immutable item collection and query, while its picker
target stays weak. Applying a completed result checks that target and clamps
the current selection. Matching remains a case-sensitive substring search;
groups sort with the built-in group first and server IDs in ascending order,
while tool order within each group stays unchanged. Server headings appear only
for groups with matching tools and cannot be selected.

Confirmation updates the local profile first, then gives the native writer an
owned `SettingsWrite` retaining the filesystem and a snapshot of defaults.
`SettingsWrite.apply` implements the complete settings mutation: insert missing
agent/profile containers, preserve existing profile content, initialize a new
profile with all captured defaults, and set the selected built-in or server
tool flag. The model-selection dependency is retained as a lossless opaque
encoded value, since this source only clones it. Missing write adapters report
an error; local changes remain, as in the source's asynchronous write behavior.

The source intentionally uses different missing-value defaults when rendering
and confirming an MCP tool: rendering uses `enable_all_context_servers`, while
confirmation inserts a false explicit entry before toggling it. Both branches
are preserved and tested. Rendering retains every source header/list-item
spacing, selection, border, and check-icon condition.

Native resources and background captures use Arc/Weak and explicit drops.
Tests cover filtering/order, live-index clamping, settings insertion and
preservation, toggling, expired targets, dismissal cleanup, task cancellation,
filesystem lifetimes, native picker construction/focus, and retained rendering.
