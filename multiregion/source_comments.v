// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comment ledger for pinned Rust multi_region.rs; executable V comments are adapted inline.
module multiregion

// Rust source line 52
// split('\n') on "abc\n" yields ["abc", ""] — drop the phantom trailing

// Rust source line 53
// empty element when the text ends with '\n'.

// Rust source line 60
/// Whether a trimmed line is a model-friendly place to start a block: it has

// Rust source line 61
/// content and isn't a structural tail. Exposed for reuse by context

// Rust source line 62
/// retrieval when snapping excerpt boundaries to block boundaries.

// Rust source line 77
/// Starting from line `from`, scan up to `MAX_NUDGE_LINES` forward to find a

// Rust source line 78
/// line with `is_good_start`. Returns `None` if no suitable line is found.

// Rust source line 83
/// Compute byte offsets within `editable_text` where marker boundaries should

// Rust source line 84
/// be placed.

// Rust source line 85
///

// Rust source line 86
/// Returns a sorted `Vec<usize>` that always starts with `0` and ends with

// Rust source line 87
/// `editable_text.len()`. Interior offsets are placed at line boundaries

// Rust source line 88
/// (right after a `\n`), preferring blank-line boundaries when available and

// Rust source line 89
/// respecting `min_block_lines` / `max_block_lines` constraints.

// Rust source line 107
// Blank-line split: non-blank line following blank line(s) with enough

// Rust source line 108
// accumulated lines.

// Rust source line 125
// Hard cap: too many lines without a split.

// Rust source line 147
/// Compute byte offsets within `editable_text` for the V0316/V0317 block sizing rules.

// Rust source line 266
/// Write the editable region content with marker tags, inserting the cursor

// Rust source line 267
/// marker at the given offset within the editable text.

// Rust source line 302
/// Strip any `<|marker_N|>` tags from `text`.

// Rust source line 303
///

// Rust source line 304
/// When a marker tag sits on its own line (followed by `\n`), the trailing

// Rust source line 305
/// newline is also removed so the surrounding lines stay joined naturally.

// Rust source line 328
/// Parse model output that uses the marker format.

// Rust source line 329
///

// Rust source line 330
/// Returns `(start_marker_num, end_marker_num, content_between_markers)`.

// Rust source line 331
/// The leading format-level newline after the start marker is stripped.

// Rust source line 332
/// Trailing newlines are preserved so blank-line endings in the editable

// Rust source line 333
/// region are not lost.

// Rust source line 334
///

// Rust source line 335
/// Any extra intermediate marker tags that the model may have inserted

// Rust source line 336
/// between the first and last markers are stripped from the returned content.

// Rust source line 381
/// Given old editable text and model output with marker span, reconstruct the

// Rust source line 382
/// full new editable region.

// Rust source line 421
/// Compare old and new editable text, find the minimal marker span that covers

// Rust source line 422
/// all changes, and encode the result with marker tags.

// Rust source line 490
/// Extract the full editable region from text that uses marker tags.

// Rust source line 491
///

// Rust source line 492
/// Returns the concatenation of all block contents between the first and last

// Rust source line 493
/// markers, with intermediate marker tags stripped.

// Rust source line 604
/// Map a byte offset from old span coordinates to new span coordinates,

// Rust source line 605
/// using common prefix/suffix within the span for accuracy.

// Rust source line 655
/// Write the editable region content with byte-exact marker tags, inserting the

// Rust source line 656
/// cursor marker at the given offset within the editable text.

// Rust source line 657
///

// Rust source line 658
/// The `tag_for_index` closure maps a boundary index to the marker tag string.

// Rust source line 741
/// Parse byte-exact model output and reconstruct the full new editable region.

// Rust source line 742
///

// Rust source line 743
/// `resolve_boundary` maps a parsed tag value to an absolute byte offset in

// Rust source line 744
/// old_editable, given the marker_offsets. Returns `(start_byte, end_byte)` or

// Rust source line 745
/// an error.

// Rust source line 794
// Validate monotonically increasing with no gaps (best-effort warning)

// Rust source line 891
/// Encode the training target from old and new editable text.

// Rust source line 892
///

// Rust source line 893
/// Shared implementation for V0316, V0317, and V0318. The `tag_for_block_idx`

// Rust source line 894
/// closure maps a block index to the appropriate marker tag string.

// Rust source line 895
/// `no_edit_tag` is the marker tag to repeat when there are no edits.

