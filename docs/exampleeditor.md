# Example editor translation

This module translates `crates/gpui/examples/view_example/example_editor.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 704). Its translation map records all 37 production functions and the original production comments.

## Shared text and Unicode

`SharedText` is an Arc-backed mutable text allocation with a mutex and weak editor observers. Clones share the allocation. External writes immediately clamp each editor's byte cursor to the text length and a UTF-8 character boundary, then notify that editor. Observers do not strongly retain editors and are removed when an editor's final owner is released.

Movement and deletion use Unicode grapheme boundaries. UTF-16 conversion counts supplementary scalar values as two code units, rounds offsets inside a scalar forward to its ending boundary, and clamps offsets beyond the text to its end. This preserves the source algorithm. Composition marking and range/point geometry return `none`, matching the Rust implementation.

The module uses upstream V's `string.graphemes()`. The inspected compiler's `vlib/builtin/grapheme.v` states that its tables derive from Unicode 13.0.0. Tests cover combining marks, a multi-person ZWJ emoji, and CRLF. Rust's `unicode-segmentation` tables are not vendored here; these tests do not establish identical segmentation for characters or rules added after V's table version.

## Ownership and lifecycle

Editor clones retain the same state; `value()` returns a receiver-bound borrow with an explicit apostrophe lifetime. Focus and blink callbacks use `arc.Weak`. Blink timers repeat every 500 milliseconds, and a generation invalidates callbacks from replaced or cancelled timers.

Custom `Drop` implementations explicitly release every retained native resource and owner. The last editor owner removes the text observer, cancels its timer, unsubscribes both focus callbacks, releases its focus/runtime/text owners, and destroys its mutex. Separately retained focus handles keep the native focus lease alive until their last clone is released. Temporary callback upgrades and the consumed action installer also release their strong owners explicitly.

`standard_actions` consumes its installer and transfers six editor owners to Left, Right, Home, End, Backspace, and Delete handlers. These handlers outlive the original editor variable. Renderer and native input captures retain editor clones. Prepaint state owns shaped lines and an optional cursor quad, which paint consumes once.

## Native integration boundaries

`UiRuntime` supplies GPUI focus allocation, subscriptions, timers, notifications, and focus queries. The adapter must serialize editor callbacks on its UI executor and must not invoke a timer callback synchronously while cancelling that callback's task.

`RenderHost` supplies native layout, glyph shaping, styles, line height, painting, and input integration. `Metrics.x_for_index` supplies a glyph position for a UTF-8 byte index. The translated renderer locally handles line splitting, placeholders and color, rem-to-pixel conversion, cursor placement, focus/visibility decisions, input capture, and paint order. These are typed integration placeholders, not a running GPUI window or native text backend.

## Validation

Nine behavior groups cover Unicode conversion and graphemes; immediate shared-text observation; movement, deletion, and newlines; all six retained action handlers; IME methods; focus and blink callbacks, stale generations, task replacement, and resource cleanup; and renderer layout, shaping, placeholder and cursor choices, paint consumption, and retained input ownership.

The UI fake stores weak callbacks in an Arc trace. A separate render trace stores strong input captures, avoiding a test-owned reference cycle. Resource counts verify timer cancellation, subscription removal, focus release, and destruction after the final editor owner is released.

Ownership fixtures reject use of an editor consumed by `standard_actions` and escape of the reference returned by `value()`. A positive fixture verifies shared editor/text clones after the original editor is dropped. The focused batch validator compiles every production declaration and records the actual unmodified compiler, behavior results, ownership diagnostics, and ASan/UBSan outcomes.
