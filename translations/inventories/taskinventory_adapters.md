# Project task inventory

This module translates rank 291, `crates/project/src/task_inventory.rs`, at
Zed `1ee5d079e0c70319134f3579db345be210b808bb`: all 41 production functions and
59 comments in lines 1–1157. Exact source identities, signature lines and targets
are in `taskinventory_translation.json`.

## Translated behavior

The inventory retains global and worktree task/debug settings, scheduled task
and scenario histories, context preference and worktree scoping, current task
resolution, re-resolution, label/context deduplication, source specificity and
symbol-variable preference, tag/hook selection, source updates, and base context
variables. Worktree `.zed` sources suppress `.vscode` sources until the `.zed`
entry is removed. Global settings retain empty entries while worktree settings
remove them. Task history limits remove the oldest entry; the scenario limit
preserves the source's different `pop_front` behavior after prepending.

Re-resolution keeps the historical task when its display label changes. Context
selection prefers the active item, then its matching worktree, and only task
resolution (not context lookup) falls back to a default context. Unrelated
worktree item variables do not leak into a worktree task. Previously used and
newly resolved tasks share the same label-to-ID deduplication set. Comparator
order is LRU score, source preference, reverse variable count with symbol bonus,
imported numeric-prefix ordering, label, then the local enum's derived ordering.

Task-file parsing rejects malformed arrays without mutating settings, logs and
skips individually malformed definitions, skips unknown-variable templates,
publishes the remaining valid templates, then returns accumulated validation
errors. History is retained only for unchanged templates from the updated source.
Scenario updates replace matching definitions in history and remove definitions
that disappeared from the previous global/worktree scenario set. Unrelated
history entries remain intact.

Base context production chooses the last containing symbol and its last name
range, uses one-based row/column, preserves nonblank selected text verbatim, and
projects worktree-relative paths, local filenames/stems/parents, original git
worktree and language. Imported native snapshots preserve the source's distinction
between lossy path display and optional UTF-8 filename/stem/parent projections.

## Native placeholders and asynchronous work

`Host` is the required imported-module interface. It supplies full native task
resolution, template equality/unknown variables, JSON-with-comments parsing,
serde-compatible definition decoding, buffer/language/settings access, associated
task futures, debugger locators, native context snapshots, numeric-prefix
comparison, and debug formatting of imported values. It never supplies successful
fallback implementations. Native payload owners on templates, resolved tasks,
contexts and locations preserve fields outside this file's projections. Real
adapters must populate those owners and compare/resolve complete native values.

Local task source ordering, settings/history logic and resolution orchestration
are V code. `InventoryFor[T]` stores unique path/worktree entries in an array
instead of native hash tables; enumeration remains unspecified within each
source kind as in the Rust source. Native path bytes retain path identity;
`abs_path` is its display projection. Relative directories are canonical Unix
relative paths. The enum's local ordering is explicit.

`ListTasksWork`, `LabelWork`, `ResolveTasksWork` and `DebugScenariosWork` are
consuming future bodies. Constructors capture source settings/history and start
associated native tasks in the application context; their `run` methods execute
on the native background executor, suspend through required native await calls,
and return the source's result shape. The integration layer schedules these
concrete work items where GPUI returns `Task` and owns their cancellation. Native
associated-task handles and locators remain alive in the work item. This module
does not itself create a GUI scheduler or run a debugger.

`new_inventory` initializes the complete local inventory and delegates only its
GPUI Entity wrapping to `Host.new_inventory`. Basic providers own the actual
worktree/git entity handles; contexts and location getters use borrowed references
with explicit apostrophe lifetimes. Native resources use `sync.arc.Arc` and
`Weak`, and scenario shared task contexts retain shared identity. Source Rust
clone sites are represented by `IClone` or Arc clones. Consuming future bodies
cannot be reused after execution.

## Validation

Focused tests cover context preference/scoping and stale fallback, `.zed`
overrides, partial settings success and parse failure, deduplication, deletion,
source-local history invalidation, comparator priority, scenario replacement,
and base variable extraction. Ownership fixtures reject consumed contexts and
moved template arrays; the imported positive control checks repeated borrows,
shared counts, final native destruction and Weak expiry.

Validation uses unmodified latest V 0.5.3
`c3eb07b214707c70793bfcede8198059c8bb599b`, `-ownership -gc none`, and an all
production declarations build with `-no-skip-unused`. Exact results are recorded
by the batch7 focused validator.

Final focused gate passed for all declarations, 41 source functions, 59 comment
tokens and 10 behavior groups. Worktree source paths retain shared `Arc[RelPath]`
owners. The borrowed-context escape fixture rejects a reference returned from a
local `TaskContexts`; move fixtures cover contexts and template ownership. All ten
behavior groups also passed GCC AddressSanitizer with
`detect_leaks=0:abort_on_error=1` on the same unmodified compiler.
