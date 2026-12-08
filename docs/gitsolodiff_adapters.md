# Solo diff view adapters and ownership

Rank 447 translates all 41 production functions and both source comments in
`crates/git_ui/src/solo_diff_view.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The embedded Rust test module is excluded
from the production inventory and its excerpt behavior is covered by the V tests.

## Entity and task boundary

The `Host` provides missing GPUI workspace/project/repository and SplittableEditor
services. `OpenTask` preserves ready-success, ready-error and pending outcomes.
Pending requests hold strong project/repository/workspace Arcs exactly as the
source asynchronous closure does. The native task adapter executes `run_open`,
awaiting `open_buffer` then `open_uncommitted_diff`, and transfers the resulting
view to the active pane. Reuse is checked before those operations. The host owns
native view state once `add_view_to_active_pane` consumes the translated view.

The constructor builds a headers-disabled multi-buffer plan, configures the RHS
editor as non-serializable, applies the full-file scrollbar setting and jumps to
the next hunk from the origin. All editor adapters whose source operates on
`rhs_editor` must target that RHS; split-style toggling and save/deactivation act
on the SplittableEditor itself. `observe_settings` delivers changes to
`on_settings_changed` while the Drop subscription remains live.

`StageRequest` owns repository/path data and a weak workspace for detached error
notification. The native scheduler executes `run_stage` and notifies errors using
that workspace. The translated error context distinguishes stage and unstage.
Action dispatch focuses the view first and uses the native deferred dispatcher.

## Data and rendering adapters

Buffer/hunk snapshots originate in the external buffer-diff and multi-buffer
modules. `AnchorKind.minimum` and `maximum` represent the original buffer-wide
sentinels, without inventing byte offsets. Hunk ranges are converted to points by
the snapshot adapter. Selection fallback, context-excerpt handling, the five-state
secondary-hunk matrix and staged/unstaged file flags are local code.

Path filename/compaction/display/debug formatting, tab event mapping, file-status
color/icon helpers, project-item enumeration and native save/navigation are
explicit sibling adapters. Dynamic editor type identity retains the original
special case: SoloDiffView resolves to itself, SplittableEditor is deliberately
not exposed through `act_as_type`, and other types delegate to the editor.

Toolbar `Node` trees preserve ordering, separators, icons, tooltips with focus
context, disabled states, diff statistics, full-file toggle and all stage/restore/
commit commands. The native entity callback adapter supplies the live translated
view to `activate_toolbar`; the code checks its identity against the toolbar's
weak target before mutation. A detached/expired toolbar renders Empty. Native
renderer/theme plumbing remains external.

## Ownership and verification

Views own buffer/diff/editor/repository Arcs and a settings subscription, while
workspace and toolbar links are Weak. Native identities must be stable for each
entity lifetime and `item_solo_view` must return the matching Arc identity. Read
APIs borrow; entity return values explicitly clone owners. Tests check the pending
workspace retention, weak toolbar expiry and subscription release.

Seven behavior groups cover reuse and error outcomes, excerpt replacement,
settings changes, the hunk-state matrix, toolbar actions, item/delegation behavior
and resource release. Imported positive and moved-task negative fixtures exercise
ownership mode. Normal and ASAN/UBSAN gates use the current unmodified upstream
compiler; sanitizer leak detection is disabled (`detect_leaks=0`), supplemented by
explicit Arc/Weak lifetime checks.
