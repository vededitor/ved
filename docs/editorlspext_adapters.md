# Editor LSP extension adapters (rank 963)

The port translates all three production functions from the pinned
`crates/editor/src/lsp_ext.rs`. The inline Rust test module is outside the
production inventory; the V suite exercises selection lookup at buffer ends,
deduplication, language filtering, task grouping, missing environments, failed
requests, position filtering and the outer 200 ms timeout.

## Ownership and execution

`find_specific_language_server_in_selection` borrows the selection snapshot and
language filter. It consumes the server-name string and returns retained
`Arc[Language]` and `Arc[Buffer]` owners. Duplicate buffers are excluded before
language lookup, matching the source's `HashSet::insert` order.

`lsp_tasks` borrows the source list, obtains retained buffer handles before
starting its timed body, then moves each handle into the request. Each runnable
and resolved task has one owner. Results group by server ID and language name;
the original map does not promise group order. Runnable order within a group is
preserved, and unresolved tasks are skipped.

The generic host is the boundary for live editor/project entities, worktree and
environment lookup, task IDs, language-server requests, task resolution, logging
and UI2 scheduling. `MissingHost` supplies typed disconnected placeholders so
all paths can compile. It does not claim a live editor or connected LSP server.

Every operation that can suspend receives the same absolute deadline. The native
UI2 host must cancel or wake the operation at that deadline; the translated body
also checks elapsed time and discards partial results. The synchronous test host
advances a deterministic monotonic clock to exercise this behavior. There is no
blocking network implementation or Rust GPUI dependency in this module.

The owning return values and imported Arc move-rejection fixtures are checked
with `v -ownership`. Compilation and focused tests do not establish attachment to
the full desktop application.
