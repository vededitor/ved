# LSP locations picker translation

`lsplocations` translates rank 246, `crates/lsp_locations/src/lsp_locations.rs`,
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its source map
covers all 34 production functions and all 47 comments in lines 1–914.

## Local behavior

The module registers five navigation actions and the definition-location
listener, applies full-editor/LSP/dispatch-phase guards, resolves the action
override against the global results setting, and preserves propagation to the
editor's original multibuffer handler. Definition-link results also check
anchor validity, workspace availability, fileless buffers, and distinct result
count before opening a picker.

The query state machines implement the source async bodies. A query that
cannot start or fails stops without an empty-results toast. An empty definition
query can fall back to references after building displayable matches. Empty
fallback results still use the originally invoked kind's message. One distinct
match opens directly; multiple matches open a modal with the actual query
kind. Direct-open tasks remain owned until completion, with failure logging
and cancellation cleanup.

Match construction snapshots each buffer once, drops fileless entries, resolves
anchors, extracts the containing line, trims Rust Unicode whitespace, computes
syntax highlight offsets, and clamps and orders the visible match span.
Stable sorting uses project path then start offset; adjacent equal path/range
records are deduplicated exactly as in the source. Snapshot leases end after
construction; result rows retain their own buffer owners.

The delegate builds headers, selectable rows, and separators, resets selection
to the first match, tracks the widest line number, and exposes preview data.
Confirmation preserves split behavior and consumes a hover-navigation origin
only after upgrading the editor. Fuzzy filtering trims both ends of the query,
retains shared candidates, and restores positional order after scoring. The
pinned fuzzy primitive receives `smart_case=false`, `penalize_length=true`,
the complete candidate limit, and its default cancellation flag.

## Native integration contracts

The required `Host` methods cover imported GPUI, editor, project, immutable
buffer/rope, fuzzy matching, settings, icon, and theme operations. There is no
production host that silently returns successful placeholders.

| Boundary | Required behavior |
| --- | --- |
| `NativeEntity` | Retain the complete native entity/task/subscription and invoke its required final-release callback exactly once. Numeric identity supports native lookup; ownership is the actual Arc. |
| Registration | Keep detached registrations alive. Dispatch navigation through `handle_nav_action`, render callbacks through `render_actions`, definition callbacks through `dispatch_definition_action`, and picker dismissal through `picker_dismissed`. |
| Executor | Own supplied `OpenTask` values, poll on the source context, install wakes for pending operations, and drop on completion/cancellation. Spawn after the initiating callback returns. |
| Query primitives | Start the imported editor operation, return zero or one task, preserve pending/success/error status, and supply independently owned results. A missing query represents the source's absent query/unavailable editor update. |
| Context errors | Preserve imported update/open behavior and error formatting. `log_unavailable` reports failed workspace updates where the source uses `log_err`; other weak-handle exits remain silent. |
| Snapshots | Resolve copied opaque anchors against one immutable snapshot; preserve buffer/anchor identity, byte offsets, line lengths, UTF-8 text, and chunk boundaries. Highlight chunks enable tree-sitter and disable diagnostics. |
| Fuzzy worker | Retain shared candidates for the background operation, use the exact source flags, and preserve scorer membership. Final task release cancels native work. |
| Modal/picker | Own the delegate and preview for the native picker's lifetime. Retain dismissal subscriptions, focus handles, navigation tasks, and origins according to the imported APIs. |
| Rendering | Realize `RowPlan`, `StyledLine`, and `PickerRender` through `NativeRenderer`. Plans retain flex layout, spacing, truncation, icons, labels, selection, line-number sizing/opacity, font settings, syntax highlights, and the bold match overlay. Unspecified style fields use source defaults. |

The theme primitive resolves complete syntax styles; `native_style` retains
fields beyond the explicit background/weight projection. Imported
`combine_highlights` merges them with the local overlay. Directory display
uses the project's native path style.

## Ownership and validation

Entity/Arc references become actual `sync.arc` owners. Editor/workspace and
picker callbacks use Weak captures; candidate slices are Arc-owned and
immutable. Value parameters transfer rows, locations, origins, and tasks.
Clones explicitly retain another owner. Optional native owners use zero-or-one
arrays. Copied anchors/ranges depend on their retained buffer/snapshot owners.

Selected-row and array projections expose apostrophe lifetimes. The delegate
has an explicit, idempotent `Owned, Drop` contract that releases its Arc fields
and owning arrays. Its marked-used destructor remains available to imported
consumers, and the compiler rejects returning a selected row from a local
delegate. Temporary weak upgrades have scoped idempotent drops. Snapshot and
intermediate match arrays have scoped cleanup so returning cloned rows releases
their original owners. No compiler patch or ownership-checker bypass is used.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch6.py --module lsplocations
```

The gate audits exact source identity, functions and comments, compiles every
production declaration with `-ownership -gc none -no-skip-unused`, then runs
behavior and ownership fixtures. The receipt records the compiler revision
and checked file hashes. A connected GPUI application and language server
require the native contracts above.

The final focused gate passed using unmodified V 0.5.2 at revision
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`: all 34 production functions,
47 original comment tokens, every production declaration, 13 behavior groups,
two intended ownership rejections and one imported positive control. All 13
groups also passed AddressSanitizer with `detect_leaks=0:halt_on_error=1`.
Exact native-release and Arc-count assertions cover completion, cancellation,
expired weak handles, subscriptions, modal ownership and pending fuzzy work.
An independent review corrected error-message interpolation to use the string
contents; a regression checks the complete logged query failure. Process-wide
leak scanning is disabled; native lifetime counters remain enabled.
