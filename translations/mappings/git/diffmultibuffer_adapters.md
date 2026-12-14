# Diff multibuffer translation

`diffmultibuffer` translates all 38 production functions and all 43 comment
tokens in `crates/git_ui/src/diff_multibuffer.rs`, Rust revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The two test-support excerpt-path
helpers are also implemented; they are excluded from the production function
count. The manifest records exact source lines, blob, and V symbols.

## Source-local behavior

The V module owns construction and configuration order, all event handlers,
settings-change comparisons, pending navigation, focus transitions, selection
and cursor fallback, delegated stage/restore actions, subscription creation,
conflict-versus-hunk excerpt ranges, fold decisions, refresh ordering and
concurrency, removal of stale paths/subscriptions, rendering, and path keys.

Path keys depend only on repository path, status, and settings. Conflict,
tracked, and new groups retain source prefixes 1, 2, and 3. Name sorting uses
`filename/full/path`; tree sorting prefixes directory components with NUL.
`PathKey.cmp` uses the underlying Rust `RelPath` ordering, which ranks `/` below
all other bytes, so ordinary byte-string ordering cannot change excerpt order.
The host passes normalized, Unicode repository paths, matching `RepoPath` and
`RelPath` upstream. Synthetic paths are validated before use, with the original
path retained on failure. FileStatus preserves the source's separate index
and worktree status codes, including deletion followed by a worktree addition.

The refresh continuation first prepares a sorted list and removes obsolete
excerpts. Each load is lazy: `Host.poll_load` starts it on first poll. At most
16 ordered slots are active. Later completed results remain in their slots
while an earlier load is pending. Every delivered result, including an error,
passes through an explicit `yield_now`/`poll_yield` boundary before being
applied. This preserves first-file latency, order, and foreground fairness.
Errors from individual loads are logged and processing continues; a failed
window update or final missing view is a task error. Empty error text is still
an error because the native load result uses an option, not an empty-string
sentinel. Fold IDs are applied once after all entries. A still-loading list
retains pending navigation for the next refresh.

Pending navigation is compared through a borrowed view helper. Registering a
different path, or successfully scrolling to the matching path, does not consume
the optional target; only the source's completed-refresh and diff-base-change
branches clear it. This matters when the requested file arrives after other
ordered loads.

## Ownership and asynchronous boundaries

Native GPUI entities, subscription tokens, lazy futures, and executor tasks use
the shared `lsplogstore.Entity` reference-counted lease. Owned structs, arrays,
strings, fingerprints, render plans, and continuations move under V
`-ownership`. Native handle clones share ownership; immutable string clones
have independent owned storage. A buffer subscription owns the captured
display/main buffers, diff, optional conflict set, and path values. It keeps a
weak view. The settings observer has no strong view target, preventing a
subscription cycle.

`Work` owns its weak view, lazy load handles, pending loaded buffers, yield
task, and fold list. A completed native load handle is explicitly released;
`Work` and `LoadedBuffer` have destructors to release remaining native leases
when cancelled or consumed. UI upgrades are released at the end of their
borrow scope, including pending polls and callbacks, so a completed poll
cannot keep a closed view alive. The behavior tests check real weak expiry
for both loads and view callbacks.

The current upstream compiler can omit destruction of owned branch locals and
some optional-return inputs. Registration therefore gives each loaded result a
named owning scope with explicit, idempotent native release, then borrows it for
the registration algorithm. The same owning scope consumes a yielded load even
when its weak view is gone or mismatched, and dirty-buffer suppression releases
its unused input. Refresh iterates subscription entries by reference,
avoiding copied subscription owners in a map loop. Preparation explicitly
releases repository and snapshot guards and any unpolled loads when no repository
exists. Tests assert actual Weak expiry on these paths, in addition to sanitizer
execution; leak-disabled ASAN alone cannot prove native resource cancellation.

`branch_diff`, `multibuffer`, and `editor` return explicit lifetime-bound V
borrows. The foreign application-borrowed diff base is represented by an owned
`DiffBaseView` read guard; `get['a]()` borrows its immutable value. The native
host must acquire the value and guard lease in one read. The render plan owns
its child editor/focus leases and the close button's captured focus handle;
`close_clicked` focuses that handle before dispatching CloseActiveItem.

## Missing external modules

`Host` gives typed boundaries to GPUI, SplittableEditor, MultiBuffer,
Repository, DiffBufferList, BufferDiff, ConflictSet, settings, GitPanel,
workspace Item delegation, and executor primitives. `Adapter` compiles but
panics by method name if an unlinked operation is invoked. These methods are
external operations in the original Rust source; they do not replace local
algorithms. The host must:

- Keep each callback binding alive until its native subscription is released,
  and cancel a spawned `Work` when its returned task handle is released.
- Keep buffer loads lazy, return one owned loaded buffer or an error exactly
  once, and schedule a later poll after the yield boundary.
- Run display-map/selection mutation on the UI thread. Selection, stage,
  restore, fold, save/reload, and Item operations target the right editor unless
  the API explicitly requests the focused editor.
- Use whole-buffer diff and conflict ranges in `diff_ranges` and
  `conflict_ranges`; `update_excerpts` is the native merge/update operation and
  returns whether any excerpt was newly added.
- Preserve delegated staging behavior, including saving dirty buffers first;
  that behavior belongs to the editor's existing delegated staging method.

The behavior suite covers the constructor, settings and branch events,
navigation, focus and real paths across split sides, cursor-only toolbar
actions, conflict precedence, dirty refresh suppression, ordered 20-file
loading with a 16-slot cap, yield barriers, stale removal, empty load errors,
window failure, weak cancellation, rendering, and Item proxies. The focused
batch8 gate also checks exact-line ownership rejections, an imported positive
control, and ASAN/UBSAN execution.
