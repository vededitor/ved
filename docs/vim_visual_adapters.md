# Vim visual translation (rank 155)

Source: [visual.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/vim/src/visual.rs), production lines 1–945. All **15** production function bodies, including the registration function and every action closure, are translated. All **58** source comment lines are preserved in source_comments.v with original line references and also adapted beside the logic. The inline test module beginning at line 946 is excluded by the ranked-list policy. vim_visual_upstream.json maps every function and comment.

The translation covers all 20 registered actions; visual/line/block toggles; selection restoration from local marks; count and forced-motion consumption; syntax selection; inclusive visual motion and reversal; rectangular selection over wrapped lines with horizontal goals; object and paragraph adjustment; line insertion; other-end commands; delete/yank newline boundaries and cursor restoration; grapheme-count-based replacement with left-biased anchors; occurrence selection; and forward/backward match expansion with operator handling.

## Ownership and missing dependencies

Build with the latest unmodified upstream V and `-ownership`. Vim and Editor own their mutable state and selection arrays. Native snapshots/layout objects retain actual Arc owners. References to snapshots, text layout and host contracts borrow their owners; no borrowed temporary escapes. Selection/point/goal/operator values are scalar aggregates and remain copyable. `visual_replace` consumes `arc.Arc[string]`, matching Rust's Arc<str>; callers clone it when sharing. Native resources use Drop and release callbacks.

The Host supplies typed placeholders for functions in other modules: native text/display coordinate projection, Unicode grapheme counting, motion and object primitives, editor effects and selection normalization, transactions, clipboard/register operations, marks, search bars and action registration. Unimplemented native operations report their exact missing API through panic or error, rather than returning successful fake results. The model selection/clip/count fields allow the translated source-local control flow to run with a concrete host.

Host.select must synchronously update Editor.selections, including native ordering and normalization. Editing/deletion/search callbacks must update selections and the snapshot before returning; subsequent coordinate queries request a fresh snapshot. DisplayPoint and Point remain separate types, and native Anchor IDs are never treated as offsets. LaidOutLine owners must retain the native layout used by closest_index. A Mover stores a static callback and scalar context, borrowing layout/host per call; it cannot retain a stack reference.

The registered native action callback should call Vim.dispatch while holding the native mutable entity borrow. switch_mode, marks, clipboard, search and motion/object operations belong to other Rust modules and intentionally remain explicit host contracts. The transaction begin/end callbacks wrap all source edits and cursor fixes in their original order.

## Focused validation

Seven authored behavior tests exercise inclusive reversal, wrapped rectangular rows, row-aware reversal, visual-line yank boundaries, final-line delete/column restoration, grapheme replacement and stable anchors, and direction-dependent count/clip policy. The replacement test also checks Arc alias ownership after consumption. Batch checks additionally compile all production declarations and reject actual Vim/CodeLensLine use-after-move and Arc view escape probes. Executed outcomes belong in the batch validation report; this guide does not claim a passing build before the run.
