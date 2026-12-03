# Prompt completion provider: ownership and integration

This is the production translation of rank 81 in `top 200.txt`,
`crates/agent_ui/src/completion_provider.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production prefix ends at
line 2843; the inline test module is excluded under the ranking policy.
The translation records all **75 function bodies, four delegate declarations,
87 comments, 40 macro invocations, 107 closures, 14 derives and seven separate
async blocks**. Original comments are retained in an indexed V ledger; adapted
comments also appear beside their V implementations.

## Executable production behavior

`parse_prompt`, `parse_slash_command` and `parse_mention` operate on UTF-8 byte
ranges while classifying Unicode whitespace as Rust does. They preserve the
rightmost valid boundary, slash/mention precedence, supported-mode checks,
argument extraction, trailing whitespace and original source-range calculation.
The slash parser retains the upstream `rfind(char predicate) + 1` byte convention,
including its end position for a final non-ASCII character; native anchor
construction must use the same BufferSnapshot clipping behavior as Zed.

The enums expose the original keywords, labels and icons. Slash matching
captures commands, skills and local actions after notifying the delegate of an
invocation. Candidates are searched by their names; display-origin suffixes are
excluded from `CodeLabel.filter_range`. Stable grouping brings the section of
the most relevant member forward and preserves member order. Headers remain
visible until the user types a command argument. Native `compact` retains its
special icon, required arguments prevent command submission, Compose never
submits, and local feedback commands insert empty text before their deferred UI
action runs.

Mention searches preserve the file, symbol, thread, skill, fetch and mixed-mode
branches. Recent navigation filtering excludes existing file mentions before
taking four candidates, then excludes missing worktrees. Up to two unmentioned
sessions follow, ordered by update time and restricted to unarchived native Zed
sessions. Empty titles use `New Agent Thread`. The currently active titled
thread is added to the exclusion set. Non-visible project worktrees remain
available for history-prefix lookup; only visible worktrees affect root-name
inclusion and file-search candidate construction.

Symbol matching keeps visible unignored project entries ahead of external or
ignored entries, uses the final `::` query segment, enforces the combined 100
match limit, and sorts each partition by descending `OrderedFloat` score and
filter text. NaNs sort above ordinary scores, all NaNs compare equally, and
positive/negative zero compare equally. Mixed mention ranking follows Rust's
partial score comparison, leaving incomparable pairs tied.

Completion construction retains path/root naming, filename/directory label
budgets, source highlights, symbol line numbers, URL normalization fallback,
skill warnings, diagnostics combinations and branch-diff labels. Editor
selection extraction deduplicates current-line cursors, excludes rows covered
by nonempty selections, skips empty underlying ranges and ranges spanning
multiple buffers, and retains native anchor bias. Terminal placeholders exclude
their trailing spaces from creases and use Rust-compatible line counts.

## Resumable work and callback ownership

`SearchTask` and `CompletionTask` are owning, non-cloneable continuations. Call
`poll()` until it returns `.ready`; a second poll after completion is an error.
The continuation stores all data needed across a pending native future. Its
`NativeTask` owns the external future and calls `release_task` once, with
`cancel=true` only when dropped while unfinished. The shared cancellation flag
uses `sync.arc.Atomic[bool]`; file/symbol/skill/session searches retain clones,
while entry and branch-keyword fuzzy searches have independent flags as in Rust.
Fuzzy entry work starts after file-search completion. Branch lookup may start
alongside file work and is only awaited when its keyword is relevant.

`Confirm` is a repeatable shared callback represented by a real
`sync.arc.Arc[Confirmation]`. Each call to `invoke()` creates a fresh owning
`Deferred` record and transfers it into `NativeApi.defer`. The queue must later
**consume** that record through `Deferred.run` or `run_deferred`. Both calls take
ownership; the negative fixture verifies that invoking the same Deferred twice
is rejected by `v -ownership`. Callback data remains retained while queued,
and dropping a queued record cancels that invocation without running it.

General mention confirmation upgrades the weak editor and mention-set handles
at deferred execution time, queries the delegate's current image capability,
and delegates the sibling mention insertion. Selection confirmation retains
its captured buffer leases/ranges. Terminal confirmation resolves the current
editor snapshot for every item, creates and folds the crease, then inserts the
text mention; a missing crease ID is logged and the loop continues.

## Native leases and weak entity identity

`Host`, `Handle`, `Delegate` and `Confirm` use actual `sync.arc` shared owners.
`Handle` adopts exactly one already-retained native strong owner. Cloning a
Handle shares that owner; the last V copy calls the native release operation
once. `adopt_generation` supplies the full identity `(id, generation)`.
Immutable string/data records clone their own storage; this is an independent
V copy where Rust uses immutable shared string storage.

A `WeakHandle` owns a **native weak token**, never a strong native entity lease.
`downgrade_handle` must retain that token, including its identity/generation.
`upgrade_handle` must atomically validate the token and retain a native strong
owner before returning its `NativeIdentity`, or return `none` if dead. V then
adopts that owner. Cloning a WeakHandle shares its weak-token Arc, and its last
copy releases the native weak token. This permits a weak handle to upgrade
after all V strong wrappers have disappeared if the application still owns
the entity; it also prevents a reused numeric ID from resurrecting a different
entity. The behavior tests exercise both cases. `same_handle` compares host,
kind, ID and generation, so separately adopted leases for the same native
entity still compare equal.

Empty default handles use private inert Arc payloads. They represent absent
variant fields only; no native resource is released for ID/token zero.
`NativeApi.release*` callbacks are placeholders until a native host is installed.
A host that adopts a real resource must install its matching release callbacks.

## Required dependency contracts

The source's external functions are isolated in `NativeApi` and `DelegateApi`.
The default native operations return descriptive missing-adapter errors;
external ownership-release hooks have no-op placeholders, and the default
required command-confirmation hook reports a missing implementation. Delegate
methods whose Rust trait supplies empty/no-op defaults retain those defaults.
A native implementation is required for a working editor integration.

| Dependency | Contract |
| --- | --- |
| Workspace/editor snapshots | `workspace_snapshot` returns an owned current snapshot: native focus flags, active editor/terminal leases, terminal-panel state, visible worktrees, all project worktrees for `worktree_for_id` lookups, navigation history, an active thread only when its title exists, project lease and diagnostic summary. Snapshot worktree entries preserve their source order. |
| Buffer/selection mapping | `buffer_line_prefix` returns the first line of `text_for_range(line_start..position)` and its byte offset/column. `buffer_anchor_at`, `buffer_location`, `buffer_line_range` and `anchor_offset` implement versioned native mapping and before/after bias; `buffer_line_range` returns after-start/before-end anchors. `adjusted_selections` uses the editor's display snapshot. |
| Fuzzy primitives | `start_strings` implements external `fuzzy::match_strings` with the supplied case/smart flags, maximum and cancellation owner. `start_paths` implements `match_path_sets`, retaining/copying candidate snapshots, relative path and cancellation owner. Poll functions return `.pending` until the actual operation finishes. |
| Symbols | `start_symbols` owns a native `Project.symbols` request. `poll_symbols` supplies full Symbol records and current native `entry_for_path` existence/ignored information. The partition decision and all filtering/ordering remain V code. |
| Session metadata | `sessions` returns all native ThreadMetadata entries, or an empty list when the global store is absent. Filtering, title fallback and sorting remain V code. |
| Branch lookup | `start_branch(..., true)` asks the active repository for its refreshed default branch; zero denotes an absent repository. `poll_branch` returns a present branch, an absent result, an error, or pending. |
| Mentions and URL primitives | `mention_link`, `mention_uri`, `mention_name` and `mention_icon` are the sibling MentionUri implementation. `parse_url` must perform strict native URL parsing; V retries with `https://` after the initial parse fails. `icon_path` maps the fixed logical IconName (for example `compact`) to its native asset path. Native icon results are paths, not display labels. Icon colors retain all four Hsla floating-point components. |
| UI deferral | `defer` takes ownership of Deferred and enqueues it on the correct foreground/window event queue after the completion insertion. Its queue must consume or drop each record exactly once. |
| Selection/terminal confirmation | `confirm_selections` implements the external MentionSet operation. `anchor_in_excerpt` returns the current source anchor offset; `anchor_after` constructs current multi-buffer anchors. `insert_fold_crease` calls the sibling crease builder, inserts and folds the crease, and returns the first crease ID or absence. `insert_terminal_mention` inserts an already-ready text mention with no tracked buffers or extra context. |
| Mention confirmation | `confirm_mention` runs the sibling `confirm_mention_completion` and detaches its native task. It must retain/copy its borrowed arguments before they escape the call. |

All borrowed callback arguments are valid only for that call. Native callbacks
that start asynchronous work must retain their own strong leases or make
independent copies before returning. Every `start_*` success must be paired
with `release_task` even when the future completed with an error.

## Validation

The module was compiled with the unmodified V compiler at revision `746c313`
in `-ownership -W -gc none -cc gcc -nocache -no-parallel -enable-globals
-no-skip-unused -shared` mode. The same ownership mode runs seven targeted
behavior tests covering Unicode parsing, group relevance, labels, independent
native weak lifetime/generation, native task pending/cancellation, symbol
partition ordering, non-visible worktree history, deferred command execution,
diagnostics, editor selection deduplication and terminal ranges/counts.

`scripts/check_completion_provider_ownership.py` checks eight negative fixtures
at their exact intended diagnostic lines: host, handle, provider, task,
completion and deferred moves, moving a borrowed skill, and returning an Arc
borrow after its owner leaves scope. Its positive control verifies shared
owners, explicit independent clones and a borrowed parser input. Both scripts
reject double-free, AddressSanitizer and runtime-error diagnostics even when a
process happens to return zero. Parent integration also performs the combined
source audit and shared build.
