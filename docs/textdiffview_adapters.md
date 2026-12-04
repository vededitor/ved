# Text diff view translation

This module translates all 22 production functions and three exact comment tokens in `crates/git_ui/src/text_diff_view.rs`, lines 1–466, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The pinned source blob is `106ff71b2a8642da9664a5a55d97b754ae6653ed`; the source crate declares GPL-3.0-or-later. Inline Rust tests are outside the production scope specified by `top400.txt`. Function identities, continuation targets and comments are recorded in `textdiffview_translation.json`.

## Preserved behavior

`open` uses the newest source selection, expands it to whole lines, preserves an end already at column zero, clamps the final line at the buffer maximum, and uses the entire buffer for an empty selection. It updates source selections only when both endpoints map into the multibuffer. The clipboard buffer begins as a full copy of the source text, receives the source language/registry, replaces only the expanded range and becomes read-only. A missing final newline is added exactly once. Restore operations are enabled before the first diff update.

The open task waits for that update before upgrading its Weak workspace. It then resolves the saved outside anchors against the current source buffer, constructs the translated view and adds it to the active pane with activation and focus enabled. The view's title and tooltip use the source editor's current first disjoint selection after the await, preserving the source's distinction from the newest selection used to choose the replacement. Row and byte-column labels are one-based. Missing file paths use the native multibuffer default title.

Construction preserves read-write multibuffer capability, zero excerpt context, the configured split/unified style, hidden unstaged hunk rendering and initial watch notification on a version mismatch. Only Edited, LanguageChanged and Reparsed source events send watch changes. Item, focus, search, save and navigation operations delegate to the splittable editor as in the source; navigation history specifically goes to its RHS editor. Text and tooltip results clone shared Arc ownership rather than copying their backing text.

`RecalculateTask` implements the 250 ms debounce locally. It polls the timer before the watch receiver, so a simultaneously ready timer wins without consuming the watch event. An inner receive, including a closed receive, restarts the timer because the Rust code ignores that inner result. The V poll yields after restarting; the executor must promptly requeue an immediately ready closed receiver. An outer closed receive ends the task. The two trace messages are preserved exactly. The native watch service remains responsible for the original channel's coalescing and close semantics.

## Ownership and missing native services

`NativeHandle` owns a native identity and its release environment. Its final Arc release invokes the native release callback exactly once, then destroys the callback environment. Implementations declare `Drop` and explicitly release captured owners; indirect destructors should be marked `@[markused]`. Native identities are not copied into substitute objects.

Open, update and recalculate jobs own every value that survives suspension: entities, snapshots, immutable base text, timers and pending operation leases. Cancelling a job destroys those owners. `DiffUpdateTask` retains both snapshots and the base text until the awaited native update completes, then installs the owned result and releases the wait. A detached source subscription retains only a Weak view identity and verifies the native identity before applying an event. No mutable UI or caller-local borrow crosses a suspension.

`Host` supplies typed, required services for the untranslated GPUI, editor, buffer, diff, workspace, watch and timer modules. There are no successful fallback implementations. Snapshot conversion must use native text/anchor semantics. `start_diff_update` must supply the source text snapshot, borrowed base-buffer snapshot and present shared base text to the native diff operation. `poll_diff_update` returns exactly one owning result when ready. A native adapter must retain consumed values and register wakeups for pending operations.

`allocate_view_identity` and `install_view` form the native entity-construction transaction: reserve the real entity identity, call the local translated constructor, then install that value before exposing the entity. `subscribe_source_buffer` binds the consumed weak subscription to this view context. `spawn_recalculate` owns and schedules the consumed V task; destroying its returned task handle must cancel and destroy the task. Native implementations must not retain synchronous borrowed arguments.

## Compiler adaptations and validation

The translation uses the latest unmodified V compiler with `-ownership`. Single-slot owning arrays move optional task/channel results out through `pop`, avoiding partial-field cleanup ambiguity. Strong owners produced by successful Weak upgrades are explicitly dropped: a focused release test exposed missing implicit cleanup of these temporary guards in the current compiler. The unchanged Weak-expiry assertions pass with explicit destruction. The mock scheduler uses the same explicit guard cleanup.

Run the focused gate with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch4.py --module textdiffview
```

The gate checks the exact source blob and function/comment inventory, compiles all production declarations, runs selection/open/debounce/delegation/cancellation tests, requires precise moved-owner compiler errors, and checks native owner release from an importing executable. Native services are observable test adapters; this standalone translation does not supply a linked GPUI application. The final compiler revision and pass counts are recorded in the translation map and batch validation report.
