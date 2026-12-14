# Directory listing translation

Rank 343 translates all six production functions and all 37 production comment
tokens of `crates/agent/src/tools/list_directory_tool.rs` at Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Inline tests are outside production
scope. The original comments remain in the source archive, with decision comments
also beside their translated logic. Historical validation is preserved separately.

## Preserved behavior

The four root shortcuts filter absent and non-directory roots, preserve worktree
order and join without an extra newline. Global skill resolution precedes ordinary
project resolution; its result lists folders and files separately and sorts each.
Worktree listings preserve snapshot iteration order and exclude grandchildren.
Their global and worktree settings are captured at the listed directory once,
then applied to each child. Child-specific settings overrides are not reloaded.

Preauthorization validation obtains the worktree, checks global exclusion then
privacy, checks worktree exclusion then privacy, and finally validates the
snapshot entry. A missing entry or non-directory never reaches authorization.
Symlink authorization preserves its pending/error boundary. After authorization,
the output helper reacquires the worktree, directory-scoped settings and snapshot,
matching the source's fresh listing. Output headings, whitespace and errors match
the source. Markdown titles retain the exact sibling formatter's Unicode
whitespace/backtick handling and Apache-2.0 attribution.

## Ownership and native boundaries

`ListDirectoryTool` owns a native project entity; callers share the tool through
`sync.arc.Arc`. `run` creates an owned `Task` without receiving input or starting
I/O. The task retains the project, tool-input receiver and event stream while its
`poll` method advances through input, global resolution/listing, canonical roots
and authorization. No borrowed host reference crosses a pending boundary.

`Host.begin` consumes a typed native request; its returned native lease owns the
request captures until completion or cancellation. `Host.poll` borrows that lease.
The required `InputSource` owns its receiver and cancels pending receives on
Drop. Completion, failure, explicit cancellation and task destruction release
requests, receiver, project and event stream. Scoped native worktree, settings and
snapshot owners have explicit cleanup guards, including every early return.
`first_native`, `native_at`, `first_path` and `first_snapshot` use named lifetimes
for borrows into their owning arrays. Error strings are cloned before retaining
failure state, preserving the independently returned error owner.

`Host` is the missing GPUI/project/filesystem/settings/permission binding. It must
provide complete platform-rendered display paths and source-equivalent project
path/canonicalization/global-skill operations. Settings owners represent the
immutable settings selected at the requested directory. These required interfaces
have no fake native-success implementation.

## Verification

Eleven behavior groups cover root/global/project paths, sorting versus snapshot
order, all four ordered settings failures, invalid worktrees/entries, captured
settings scopes, symlink suspension/denial, fresh postauthorization snapshots,
input errors, native cancellation and exact output/title formatting. Native Weak
expiry and release counts prove receiver, project, event stream, request,
worktree, settings and snapshot lifetimes. Three exact-line negative fixtures
reject moved input/tasks and escaping native storage; an imported positive
control exercises sharing, immutable borrows and owned cancellation. The batch9
validator runs production, normal behavior, ASAN/UBSAN and ownership controls
with the latest unmodified upstream compiler.
