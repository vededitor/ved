// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source-comment ledger for the pinned Rust production ranges.
module hashedregions

// Rust source line 1
//! Hashed Regions (V0609HashedRegions): a variant of the Smart Regions

// Rust source line 2
//! multi-region format where marker tags are identified by a short

// Rust source line 3
//! content-derived hash (e.g. `<|marker_b1f8|>`) instead of a sequence

// Rust source line 4
//! number.

// Rust source line 5
//!

// Rust source line 6
//! Hashed identifiers are self-describing: a tag can be mapped back to its

// Rust source line 7
//! location without reproducing the exact rendering order of the prompt, so

// Rust source line 8
//! markers can be placed across *all* prompt context, and budget-based

// Rust source line 9
//! truncation of related files doesn't shift the addressing of the remaining

// Rust source line 10
//! markers. All context, including the current file, lives in related files:

// Rust source line 11
//! context retrieval includes the current file via `ContextSource::CurrentFile`,

// Rust source line 12
//! so the cursor file is expected to be one of the related files. Inputs that

// Rust source line 13
//! weren't run through current-file retrieval can be normalized with

// Rust source line 14
//! [`ensure_cursor_file_excerpt`] before rendering or parsing.

// Rust source line 29
/// Number of base64 characters in a marker tag identifier.

// Rust source line 39
/// Marker tags assigned to one contiguous snippet of context.

// Rust source line 44
/// `(tag id, byte offset within the snippet text)`, sorted by offset.

// Rust source line 45
/// The first marker is at offset 0 and the last at `text.len()`.

// Rust source line 49
/// Assign hashed marker tags to every related-file excerpt of `input`.

// Rust source line 50
///

// Rust source line 51
/// The assignment is deterministic and independent of any later budget-based

// Rust source line 52
/// truncation, so the same table can be rebuilt when parsing model output.

// Rust source line 103
// The final marker has no following block; hash the preceding

// Rust source line 104
// one. This collides with the previous marker's tag by

// Rust source line 105
// construction, which `unique_tag_id` resolves by reseeding.

// Rust source line 127
/// FNV-1a, with the seed folded in ahead of the content.

// Rust source line 149
/// Write `text` into `output`, inserting marker tags at the given offsets.

// Rust source line 150
/// When `cursor` is provided, its marker string is inserted at the given byte

// Rust source line 151
/// offset within `text`.

// Rust source line 186
/// Extract a marker-bounded span from a model-output codeblock.

// Rust source line 187
///

// Rust source line 188
/// Returns `(start tag id, end tag id, content)` where `content` is the text

// Rust source line 189
/// between the first and last marker tags, with any intermediate marker tags

// Rust source line 190
/// stripped.

// Rust source line 314
/// Ensure the cursor file is represented by a related-file excerpt that covers

// Rust source line 315
/// the cursor, synthesizing one from `cursor_excerpt` when it isn't.

// Rust source line 316
///

// Rust source line 317
/// All hashed-region context — including the current file — is addressed

// Rust source line 318
/// through `related_files` (see module docs), so a prompt built from a

// Rust source line 319
/// `Zeta2PromptInput` whose `related_files` don't cover the cursor cannot be

// Rust source line 320
/// rendered or parsed. Inputs produced by current-file context retrieval

// Rust source line 321
/// (`ContextSource::CurrentFile`) are already covered and left untouched; this

// Rust source line 322
/// normalizes the rest (e.g. raw settled-data samples, or any caller that

// Rust source line 323
/// didn't run current-file retrieval) from the `cursor_excerpt` the input

// Rust source line 324
/// already carries, so the format is usable without re-running context

// Rust source line 325
/// collection.

// Rust source line 326
///

// Rust source line 327
/// When synthesis is needed, any pre-existing excerpts of the cursor file are

// Rust source line 328
/// **replaced** by the synthesized window: the renderer emits excerpts verbatim

// Rust source line 329
/// without coalescing, so keeping overlapping fragments would duplicate lines

// Rust source line 330
/// with conflicting markers. Other related files are left untouched.

// Rust source line 331
///

// Rust source line 332
/// Returns whether the cursor file is covered after the call (already, or via

// Rust source line 333
/// the synthesized excerpt). Returns `false` only when coverage couldn't be

// Rust source line 334
/// established — e.g. a missing `excerpt_start_row` or an empty

// Rust source line 335
/// `cursor_excerpt` — in which case the input is left unchanged.

// Rust source line 377
// Confirm the synthesized excerpt actually covers the cursor (guards against

// Rust source line 378
// a cursor offset that lies outside the excerpt text).

// Rust source line 487
/// Encode a single marker-bounded edit block for one snippet, given its old and

// Rust source line 488
/// new text. The returned block starts and ends with a marker tag and does

// Rust source line 489
/// **not** include the output end marker; callers concatenate blocks and append

// Rust source line 490
/// [`V0615_END_MARKER`] once after the last block.

// Rust source line 560
/// Parse student model output (raw marker spans, no markdown code fences) into

// Rust source line 561
/// a unified patch.

// Rust source line 562
///

// Rust source line 563
/// The output is a run of marker tags with no fences, so blocks are delimited by

// Rust source line 564
/// pairing tags two at a time: `(1, 2), (3, 4), ...`. This matches the encoder,

// Rust source line 565
/// which emits exactly two tags per block and no intermediate tags. Any

// Rust source line 566
/// unpaired trailing tag is ignored.

// Rust source line 582
/// A cursor position resolved while turning marker-span edits into a patch.

// Rust source line 585
/// Byte offset of the cursor within `new_text`.

// Rust source line 587
/// Full new text of the edited snippet, after applying all of its edits.

// Rust source line 589
/// Original text of the edited snippet.

// Rust source line 591
/// 0-based row where the snippet starts in its file.

// Rust source line 595
/// One marker-bounded edit resolved against a parse snippet.

// Rust source line 603
/// Split raw model output into marker-bounded spans by pairing marker tags two

// Rust source line 604
/// at a time. Returns `(start_id, end_id, raw_new_span)` per pair, where

// Rust source line 605
/// `raw_new_span` may still contain the cursor marker.

// Rust source line 625
/// Find every marker tag in `text`, in order, as `(id, tag_start, tag_end)`.

// Rust source line 643
/// Resolve a list of marker spans into per-snippet edits and assemble a unified

// Rust source line 644
/// patch.

// Rust source line 645
///

// Rust source line 646
/// `spans` is a list of `(start_id, end_id, raw_new_span)` where `raw_new_span`

// Rust source line 647
/// may still contain `cursor_marker`. This is shared by the student parser

// Rust source line 648
/// (which pairs raw marker tags) and the teacher parser (which extracts spans

// Rust source line 649
/// from markdown code fences). Edits that overlap an already-accepted edit in

// Rust source line 650
/// the same snippet are skipped (lenient). The cursor marker is honored in

// Rust source line 651
/// every region that contains it; the returned [`HashRegionCursor`] reports the

// Rust source line 652
/// first such position.

// Rust source line 715
// `cursor_in_span` was located in `raw_new_span` before the trailing

// Rust source line 716
// newline normalization above, which can drop a byte. Clamp it to the

// Rust source line 717
// finalized replacement so the offset never points past `new_span`

// Rust source line 718
// (downstream cursor mapping byte-slices `new_text` by this offset).

// Rust source line 731
/// Apply resolved edits to their snippets and emit one diff section per edited

// Rust source line 732
/// snippet, in the order snippets first appear in the edit sequence.

// Rust source line 756
// Lenient overlap handling: keep edits in line order, dropping any whose

// Rust source line 757
// range starts before the previous accepted edit ended.

// Rust source line 814
/// Detects a span replacement that ends in a pure deletion of the span's tail,

// Rust source line 815
/// the signature of a model that stopped writing before reaching its end

// Rust source line 816
/// marker.

// Rust source line 817
///

// Rust source line 818
/// Returns the deleted tail if the line diff between `old_span` and `new_span`

// Rust source line 819
/// ends with a deletion-only group that reaches the last line of `old_span` and

// Rust source line 820
/// drops more than `MAX_TRAILING_DELETED_LINES` non-blank lines.

// Rust source line 833
// A verbatim prefix is checked at the byte level so that a replacement

// Rust source line 834
// stopping mid-line is caught too; the line diff below would see that as a

// Rust source line 835
// trailing replace group rather than a pure deletion.

// Rust source line 840
// With zero context lines, hunks contain only `-` and `+` lines, and within

// Rust source line 841
// a hunk deletions precede insertions, so a diff whose final line is a

// Rust source line 842
// deletion ends with a deletion-only group.

// Rust source line 857
// The trailing `-` run is preceded by its hunk header exactly when the hunk

// Rust source line 858
// is deletion-only (a replacement group would interpose `+` lines).

// Rust source line 867
// Only flag deletions that reach the end of the span; a deletion in the

// Rust source line 868
// middle is followed by reproduced context, so the model demonstrably kept

// Rust source line 869
// writing past it.

// Rust source line 877
/// Encode an expected unified patch into the training output for a student.

// Rust source line 878
///

// Rust source line 879
/// Emits **one marker-bounded block per diff hunk**, in patch order (which

// Rust source line 880
/// preserves the teacher's cross-file ordering), with no markdown code fences,

// Rust source line 881
/// terminated by a single [`V0615_END_MARKER`]. Blocks are separated by a

// Rust source line 882
/// newline; the parser re-pairs marker tags two at a time, so the separator is

// Rust source line 883
/// not significant.

// Rust source line 884
///

// Rust source line 885
/// Reachability is per hunk: a hunk whose file is absent from the prompt

// Rust source line 886
/// context, or whose location can't be resolved within its snippet, is skipped.

// Rust source line 887
/// If at least one hunk is reachable, the remaining hunks are still encoded

// Rust source line 888
/// (partial edit). If no hunk is reachable, the output is `NO_EDITS`.

// Rust source line 914
// A hunk whose file isn't in the prompt context is unreachable; skip it

// Rust source line 915
// and keep any other reachable hunks (partial edit).

// Rust source line 931
// A hunk whose location can't be pinned down within the snippet is

// Rust source line 932
// unreachable; skip it.

// Rust source line 946
// The cursor marker is placed in every region whose span contains it.

// Rust source line 947
// The extracted `cursor_offset` is hunk-relative, so map it through each

// Rust source line 948
// hunk's offset; `encode_from_old_and_new` inserts it only when it lands

// Rust source line 949
// within that block's span.
