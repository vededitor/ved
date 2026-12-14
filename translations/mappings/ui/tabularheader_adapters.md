# Table header and column-filter adapters

Source: `crates/tabular_data_preview/src/renderer/table_header.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 520.

Every production function and comment is translated. The implementation keeps
applied-first sorting, both count/alphabetical policies, natural string order,
null values, the hidden-row header, frozen open-time row order, in-place refresh,
selection rules, counts, all three sort states and every header/filter tooltip.

## Reused implementations

Natural ordering delegates to the existing `utilpaths.natural_sort` port.
Fuzzy search uses the existing `fuzzymatcher.Matcher` implementation from the
same Rust fuzzy crate, with smart-case disabled, length penalties enabled, no
result limit, shared cancellation and final candidate-index ordering. The
`fuzzynucleostrings` module was inspected but belongs to a different matcher
backend, so it is not substituted for this source's fuzzy algorithm.

`buttonlike` supplies shared UI enums and colors. Its current node model cannot
express picker/list slots, popover ownership, gradients and per-side layout
properties. Typed rendered records preserve every required property for a native
GPUI consumer. The control-character stand-ins match the existing private
`uilabel` helper: C0 pictures, newline arrow, DEL picture, and unchanged C1.
The original header string remains separate for copying.

## Ownership and native seams

The table view, candidate array and delegate identity use `arc.Arc`. Search tasks
own their query and share an atomic cancellation flag while keeping only a weak
delegate identity. Completion checks the live owner and current query before
replacing results. An empty-query ready task cannot overwrite the already
rebuilt list. Borrowed natural-order and row/filter views have explicit lifetimes.

Task execution and result application use ordinary owning helpers behind their
public methods. This preserves cleanup of task candidate/cancellation handles
and upgraded delegate identities with the pinned compiler's method cleanup
qualification limitation. No owning handle is left behind after a ready, stale,
foreign or expired completion.

The native table-view facade retains the existing `buttonlike.NativeLease` through
`retained_view_entity`. Its Arc clones keep the real sibling entity alive for
picker and button callbacks; identity-only values remain available for standalone
test engines. The `TableView` rendering facade carries the current sort snapshot
and sends changes to the native engine through `Runtime`.

The `Runtime` interface contains only external table-engine, native focus,
filter/sort application and logging operations. `SearchTask.run` is executable
locally; a native executor may move it to a background worker and resume
`apply_matches` on the foreground context. `FilterButton.open` fetches the engine
snapshot, creates the full delegate and requests focus. Native list/popup drawing
consumes the rendered records and routes confirm, sort and clear actions to their
implemented handlers.

## Verification

Behavior groups exercise natural/count order and applied priority, hidden-row
selection, real fuzzy results, cancellation/stale completions, frozen refresh
order, footer totals, clear/dismiss actions, control-character display versus
copy content, the complete sort cycle and popup focus/failure handling. Owned
search and escaping native-view borrow fixtures are paired with a positive
retained-native-view and borrowed-row control. Compiler and sanitizer outcomes live in the separate batch gate.

Lifetime regressions check the candidate Arc count after each task runs, the
delegate's strong count after accepted and rejected completions, and weak expiry
after the last delegate owner is dropped.
