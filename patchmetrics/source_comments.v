// SPDX-License-Identifier: GPL-3.0-or-later
module patchmetrics

// Indexed source comments; owned rune arrays replace Vec<char>.

// patch_metrics.rs:13
// /// Context characters needed on each side of a change to capture all affected n-grams

// patch_metrics.rs:86
// /// Preserve whitespace as-is

// patch_metrics.rs:90
// /// Ignore all whitespace differences

// patch_metrics.rs:94
// /// Collapse whitespace into single spaces

// patch_metrics.rs:115
// /// Computes delta-chrF metrics that compare two sets of edits.

// patch_metrics.rs:116
// ///

// patch_metrics.rs:117
// /// This metric works by:

// patch_metrics.rs:118
// /// 1. Computing n-gram count differences (deltas) between original→expected and original→actual

// patch_metrics.rs:119
// /// 2. Comparing these deltas to measure how well actual edits match expected edits

// patch_metrics.rs:120
// ///

// patch_metrics.rs:121
// /// Returns a score from 0.0 to 100.0, where 100.0 means the actual edits perfectly match

// patch_metrics.rs:122
// /// the expected edits.

// patch_metrics.rs:138
// // Find the changed regions between original→expected and original→actual

// patch_metrics.rs:139
// // We only need to compute n-grams on these regions (plus context for boundary n-grams)

// patch_metrics.rs:190
// /// Reference implementation of delta-chrF metrics (original, non-optimized version).

// patch_metrics.rs:191
// /// Used for testing that the optimized version produces identical results.

// patch_metrics.rs:250
// /// Filter whitespace from a string and return as Vec<char>

// patch_metrics.rs:259
// /// Collapse whitespace into single spaces.

// patch_metrics.rs:260
// /// Newlines and spaces are collapsed separately.

// patch_metrics.rs:283
// /// Extract only the changed regions between two texts, with context for n-gram boundaries.

// patch_metrics.rs:284
// ///

// patch_metrics.rs:285
// /// Returns (original_affected_region, modified_affected_region) as Vec<char>.

// patch_metrics.rs:286
// ///

// patch_metrics.rs:287
// /// The key insight: when computing n-gram delta between two nearly-identical texts,

// patch_metrics.rs:288
// /// n-grams from unchanged regions cancel out. We only need to process:

// patch_metrics.rs:289
// /// 1. The changed content itself

// patch_metrics.rs:290
// /// 2. CONTEXT_CHARS (n-1) characters before and after, to capture boundary-crossing n-grams

// patch_metrics.rs:292
// // Find longest common prefix

// patch_metrics.rs:299
// // Find longest common suffix (that doesn't overlap with prefix)

// patch_metrics.rs:312
// // Calculate the changed region boundaries

// patch_metrics.rs:318
// // If there's no actual change, return empty regions

// patch_metrics.rs:323
// // Expand to include context for n-gram boundaries

// patch_metrics.rs:335
// /// Count n-grams directly from a char slice (avoids String allocation for the full text)

// patch_metrics.rs:386
// /// Convert negative counts to special deletion tokens.

// patch_metrics.rs:387
// /// For example, if expected delta is {"foo": -1} and actual delta is {"bar": -1},

// patch_metrics.rs:388
// /// we convert it to {"¬foo": +1} and {"¬bar": +1}. This way _not_ deleting "foo"

// patch_metrics.rs:389
// /// will result in a false negative, and mistakenly deleting "bar" will result in a false positive.

// patch_metrics.rs:435
// /// Extracts changed lines from a unified diff string.

// patch_metrics.rs:436
// /// Returns a bag (multiset) of lines that were added (+) or removed (-).

// patch_metrics.rs:437
// /// The +/- prefix is included in the line to distinguish additions from deletions.

// patch_metrics.rs:442
// // Skip file headers (--- and +++)

// patch_metrics.rs:446
// // Skip hunk headers (@@)

// patch_metrics.rs:450
// // Skip diff header lines (diff --git, index, etc.)

// patch_metrics.rs:454
// // Include added and removed lines (with their prefix)

// patch_metrics.rs:463
// /// Computes exact lines match metrics between expected and actual patches.

// patch_metrics.rs:464
// /// Treats changed lines as a bag (multiset) - order is discarded but count matters.

// patch_metrics.rs:465
// /// Returns ClassificationMetrics with TP/FP/FN counts.

// patch_metrics.rs:472
// /// Returns whether the patch contains any isolated whitespace-only changes.

// patch_metrics.rs:473
// ///

// patch_metrics.rs:474
// /// A whitespace-only change is an added or deleted line whose content is empty or

// patch_metrics.rs:475
// /// contains only whitespace. It is "isolated" when it is not adjacent to any

// patch_metrics.rs:476
// /// substantive (non-whitespace) change within the same contiguous change group.

// patch_metrics.rs:518
// // Look backward for a non-whitespace change before hitting a context line

// patch_metrics.rs:530
// // Look forward for a non-whitespace change before hitting a context line

// patch_metrics.rs:545
// /// A simple proxy for whether the prediction respects editable region.

// patch_metrics.rs:547
// // A typical sign of a wrong editable region: a bunch of lines deletion

// patch_metrics.rs:548
// // at the beginning or end of the patch.

// patch_metrics.rs:573
// /// Counts the number of inserted and deleted tokens in a unified diff patch.

// patch_metrics.rs:574
// ///

// patch_metrics.rs:575
// /// Tokens are words and whitespace sequences (as defined by `word_diff::tokenize`).

// patch_metrics.rs:576
// /// Within each hunk, the old (`-`) and new (`+`) lines are compared at the token level

// patch_metrics.rs:577
// /// using an LCS-based diff, so modified lines only count the actually changed tokens

// patch_metrics.rs:578
// /// rather than the entire line.

// patch_metrics.rs:689
// /// Reconstruct old and new text from a unified diff.

// patch_metrics.rs:690
// ///

// patch_metrics.rs:691
// /// Context and deletion lines form the old text; context and addition

// patch_metrics.rs:692
// /// lines form the new text. Returns `(old_text, new_text)`.
