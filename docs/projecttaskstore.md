# Project task store

Translated rank 722, `crates/project/src/task_store.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port implements local/remote/no-op stores, RPC handler validation and local
versus awaited remote buffer resolution, runnable capture merging, context request
serialization, baseline/language precedence, local private-variable sweeping,
remote reply validation, visible-directory worktree filtering, inventory borrows,
sharing/unsharing, and whitespace/empty settings normalization.

GPUI entities and Rust `Arc` values use actual `sync.arc.Arc` shared owners; weak
buffer-store references use `sync.arc.Weak` and must successfully upgrade. Captured
variables and locations move into `ContextTask`, a pending operation consumed by
`run_task`. `ContextOutcome` retains the distinction between an error and a
successful absent result. This explicit pending-task boundary is where the missing
GPUI scheduler attaches; tests drive it deterministically. Unused local/remote
variant handles have independent inert placeholder allocations, never null owners.

`task_inventory` returns an explicitly lifetime-bound borrowed shared handle.
`TaskSettingsLocation['a]` borrows its path using `&'a string`. Small integer anchors
are copyable. Only external value snapshots with source-equivalent independent
storage expose cloning. Map assembly makes independent mutable copies where V
requires them; public task ownership remains move-only.

`ContextHost` supplies typed placeholders for RPC registration/requests, inventory,
environment collection, basic/language providers, runnable capture queries and
GPUI scheduling. Buffer/worktree snapshots model only the fields this source file
reads; platform services are not presented as integrated implementations.

Behavior checks cover local merge precedence and sweeping, remote override order
and reply filtering, settings normalization, shared-owner release, worktree
visibility, and request validation. Ownership controls exercise consumed locations,
shared-owner reuse and borrowed settings paths.

## Observed compiler limit

Unmodified V revision `6e6cd114a0c0e26da3b296a75299bcf7b47a3fef`
rejects returning the local path reference through `settings.path`, and rejects
consumed-location reuse. It accepts an additional probe that returns the entire
borrowed settings aggregate from a function with an unconstrained explicit lifetime.
That accepted probe is preserved in
`projecttaskstore/compiler_limitations/generic_settings_escape.v.txt`; it is not
counted as an ownership rejection or a successful safety proof. The port retains
explicit lifetimes and an `Owned` marker (the Rust enum does not implement Copy),
without patching the compiler or weakening the enforced checks.
