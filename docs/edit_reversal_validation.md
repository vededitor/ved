# Edit prediction reversal metrics translation

Source: `crates/edit_prediction_metrics/src/reversal.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. All 26 production functions and 13 source comments are inventoried and mapped.

## Behavior and ownership

The translation retains the two-stage line/token diff flow, character-level normalization, hunk parsing and excerpt filtering, recent-event/path filtering, strict-to-lenient application fallback, UTF-8 character overlap counts, and two-row LCS recurrence. The row buffers retain separate ownership; swapping their scalar indices replaces Rust's buffer swap.

Replacement text and edit-history events use actual `sync.arc.Arc`. Character-diff replacement slices and history-event views use explicit named lifetimes. Local immutable inputs are borrowed, returned strings/edits/hunks own their storage, and retained input edits are explicitly cloned into independently owned outputs.

## Validation

Latest unmodified upstream V `0.5.2 94e0969`, source `94e0969dbedad6922644123ceaf18ee55919e719`, built with `scripts/update_v.sh`.

- `V_COMPILER -ownership -W -gc none -no-parallel -no-skip-unused -shared -o build/editreversal.so editreversal` passed.
- Seven focused tests compiled and ran under `-ownership -W -gc none -no-parallel`: header parsing/overflow and reversal roundtrip, excerpt hunk filtering and cumulative offsets, Unicode LCS/reversal counts, extension/reduction/mixed normalization, history byte-offset adjustment and token-diff thresholds, end-to-end overlap and borrowed character slices, lenient fallback and latest-event/path filtering (including excerpts and predicted-event exclusion).

Missing imara Histogram diff/token source, crate tokenizer, and udiff application remain explicit injected dependency hooks; the default hooks fail rather than inventing success. Test adapters use independent LCS token diff on unambiguous fixtures and a strict minimal unified-diff applier. These tests verify the translated local logic, not parity of the external Histogram library. The standalone path adapter follows Unix `Path::components`; native Windows prefix semantics require platform integration.
