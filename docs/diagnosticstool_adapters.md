# Diagnostics tool translation (rank 967)

All seven production functions are translated. The tool reports primary
error/warning diagnostics for a file, or nonempty per-file counts for the
project. It performs one refresh attempt, falls back to cached diagnostics on
a buffer-pull failure, reports freshness, skips missing worktrees, and preserves
input/path/open errors. Titles use the existing `utilmarkdown` implementation.

`ProjectAdapter` is the missing Project/LspStore/BufferSnapshot bridge. The UI2
application supplies its executor and live project adapter. `TaskResult[T]`
and channels make the asynchronous boundary concrete and compilable. The
`with_cancellation` select races the pending task against cancellation; native
task errors are separate from cancellation, so a pull error whose message
happens to equal the cancellation text still falls back to cached results.
`run_from_input` preserves failure propagation from the initial ToolInput
receive before diagnostics starts.

The tool owns an `arc.Arc[ProjectHandle]` and clones that shared owner for each
run. Inputs and snapshots own their strings/arrays. Project operations borrow
their path/buffer arguments; the adapter itself is borrowed mutably for updates.
There is no Rust UI dependency. The portable layer does not supply a live LSP
connection; native requests are delegated through the typed adapter.

Tests cover file and project paths, severity filtering, primary-group selection,
one-based lines, stale fallback without retry, pending-operation cancellation,
Markdown titles and all propagated-error stages. All 44 production comments
are preserved in the exact source map.
