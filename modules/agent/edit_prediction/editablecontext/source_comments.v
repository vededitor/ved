// SPDX-License-Identifier: GPL-3.0-or-later
module editablecontext

// Original production comments retained by source line.
// Rust line 19
/// This module contains collectors for editable context:
// Rust line 20
/// excerpts or full files that are likely to be edited.
// Rust line 27
/// How far excerpt boundaries may be nudged to land on a natural block
// Rust line 28
/// boundary, mirroring `zeta_prompt::multi_region`'s marker placement.
// Rust line 30
/// Maximum number of rows between two excerpts of the same buffer that get
// Rust line 31
/// bridged into one contiguous excerpt instead of rendering an elision
// Rust line 32
/// marker between them.
// Rust line 43
/// A file known (from expected patches) to be edited next, used by the
// Rust line 44
/// oracle context sources when generating training data.
// Rust line 48
/// 0-based, end-exclusive row ranges of the expected edit hunks.
// Rust line 49
/// Only used by `ContextSource::OracleSnippet`.
// Rust line 103
// Collected before bm25 so that, under a related-files byte budget, the
// Rust line 104
// small snippets containing the expected edits are never trimmed away in
// Rust line 105
// favor of bm25 excerpts.
// Rust line 512
// Empty hunk row ranges (pure insertions) still cover one row.
// Rust line 517
// `end_row` is exclusive while snapping operates on the last
// Rust line 518
// included row.
// Rust line 541
/// Deterministic pseudo-random padding, so that the expected edit is not
// Rust line 542
/// always centered in the snippet (a student model could otherwise learn the
// Rust line 543
/// excerpt center as a position prior), while keeping context retrieval
// Rust line 544
/// reproducible across runs.
// Rust line 709
/// Nudge an excerpt's first row forward (up to `BOUNDARY_SNAP_LINE_COUNT`
// Rust line 710
/// lines, never past `core_row`) so the excerpt starts at a natural block
// Rust line 711
/// boundary: preferably a good block start right after blank line(s), or
// Rust line 712
/// failing that any good block start. Mirrors the marker placement
// Rust line 713
/// heuristics of `zeta_prompt::multi_region`.
// Rust line 740
/// Nudge an excerpt's last row backward (up to `BOUNDARY_SNAP_LINE_COUNT`
// Rust line 741
/// lines, never before `core_row`) so the excerpt ends at the last non-blank
// Rust line 742
/// line before a blank line or at the end of the file.
// Rust line 848
/// Split overlapping ranges into disjoint segments instead of merging them
// Rust line 849
/// into one range. Each segment keeps the minimum order and highest-priority
// Rust line 850
/// source among the ranges covering it, and adjacent segments with equal
// Rust line 851
/// order are coalesced. This preserves priority granularity: a small
// Rust line 852
/// high-priority snippet inside a large low-priority range remains its own
// Rust line 853
/// excerpt, so byte-budget selection can retain it even when the surrounding
// Rust line 854
/// range doesn't fit. The resulting segments are disjoint and sorted by
// Rust line 855
/// position.
// Rust line 856
///
// Rust line 857
/// Ranges separated by at most `BRIDGED_GAP_LINE_COUNT` rows are bridged:
// Rust line 858
/// the small gap is attached to the preceding segment so the excerpts render
// Rust line 859
/// as one contiguous block instead of being separated by an elision marker.
// Rust line 910
// The segment is attributed to the lowest-order covering range
// Rust line 911
// (breaking ties by source priority), so that its source label is
// Rust line 912
// consistent with the order that drives budget selection.
// Rust line 927
// A bridged gap between two nearby ranges: no range covers it, so
// Rust line 928
// attach it to the preceding segment to form contiguous output.
// Rust line 956
/// Context ranges always cover whole lines: their ends sit either at a line
// Rust line 957
/// start (column 0) or at the end of a line's content. Cutting a segment at
// Rust line 958
/// the end of a line's content would attribute the trailing newline to the
// Rust line 959
/// next segment, so nudge such ends forward to the next line start.
