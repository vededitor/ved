// SPDX-License-Identifier: GPL-3.0-or-later
// Production comment ledger for pinned Zed split_commit.rs.
module splitcommit

// Rust source line 1
// `ep split-commit` implementation.

// Rust source line 2
//

// Rust source line 3
// This command generates a single evaluation example JSON object from a

// Rust source line 4
// chronologically-ordered unified diff (a "commit").

// Rust source line 5
//

// Rust source line 6
// TODO: Port Python code to generate chronologically-ordered commits

// Rust source line 13
// Find the largest valid UTF-8 char boundary at or before `index` in `s`.

// Rust source line 20
// Find the nearest valid character boundary at or before index

// Rust source line 44
// A commit has no split point matching the requested kind. This is an

// Rust source line 45
// expected outcome when filtering by kind, so such commits are skipped

// Rust source line 46
// rather than treated as failures.

// Rust source line 60
// `ep split-commit` CLI args.

// Rust source line 63
// Split point (float 0.0-1.0 for fraction, integer for index, or one of: fim, same-file-near, same-file-far, cross-file; append :<index-or-fraction> to validate a specific split)

// Rust source line 67
// Random seed for reproducibility

// Rust source line 71
// Pretty-print JSON output

// Rust source line 75
// Number of samples to generate per commit (samples random split points)

// Rust source line 80
// Input format for annotated commits (JSON Lines).

// Rust source line 84
// Repository path (e.g., "repos/zed")

// Rust source line 86
// Repository URL (e.g., "https://github.com/zed-industries/zed")

// Rust source line 88
// Commit SHA

// Rust source line 90
// Chronologically reordered commit diff

// Rust source line 92
// Original commit diff

// Rust source line 94
// Whether diff stats match between original and reordered

// Rust source line 98
// Cursor position in a file.

// Rust source line 113
// Represents a split commit with source and target patches.

// Rust source line 120
// Split point specification for evaluation generation.

// Rust source line 158
// Fraction of total edits (0.0 to 1.0)

// Rust source line 160
// Absolute index

// Rust source line 162
// Random split point matching the requested kind.

// Rust source line 164
// Explicit split point that must match the requested kind.

// Rust source line 397
// Cheap necessary condition for a split to be classifiable as `kind`,

// Rust source line 398
// computed from the full patch without generating the split.

// Rust source line 399
//

// Rust source line 400
// The cursor ends up either at the first target edit (or, via

// Rust source line 401
// `imitate_human_edits`, on its line), or at the last source edit. So the

// Rust source line 402
// edits adjacent to the split bound what classifications are reachable.

// Rust source line 403
// Line numbers here are in full-patch coordinates, which can drift slightly

// Rust source line 404
// from split-patch coordinates, so this is a heuristic pre-filter; the final

// Rust source line 405
// classification is always verified on the generated split.

// Rust source line 466
// Entry point for the `ep split-commit` subcommand.

// Rust source line 467
//

// Rust source line 468
// This runs synchronously and outputs JSON Lines (one output per input line).

// Rust source line 513
// Generate multiple samples if num_samples is set

// Rust source line 561
// Only add unique samples (different split points may produce same result)

// Rust source line 639
// Main function to generate an evaluation example from an ordered commit.

// Rust source line 640
//

// Rust source line 641
// # Arguments

// Rust source line 642
// * `commit` - Chronologically ordered unified diff of the commit

// Rust source line 643
// * `repository_url` - URL of the repository

// Rust source line 644
// * `commit_hash` - Hash of the commit

// Rust source line 645
// * `split_point` - Point at which the commit will be split (None for random)

// Rust source line 646
// * `seed` - Optional seed for randomness

// Rust source line 647
// * `sample_num` - Optional sample number for generating unique names

// Rust source line 666
// Parse and normalize the commit

// Rust source line 669
// Filter header to only keep lines starting with "//"

// Rust source line 681
// Compute the split point

// Rust source line 721
// Get cursor excerpt

// Rust source line 729
// Where the source patch is empty, there's not enough info to make a

// Rust source line 730
// meaningful prediction

// Rust source line 768
// Split an ordered commit into source and target commits.

// Rust source line 769
//

// Rust source line 770
// # Arguments

// Rust source line 771
// * `commit` - Ordered commit string

// Rust source line 772
// * `split_pos` - Position to split the commit (number of edited lines)

// Rust source line 773
//

// Rust source line 774
// # Returns

// Rust source line 775
// A tuple of (source_diff, target_diff)

// Rust source line 788
// Strip last group header from the source (lines starting with "//" at the end)

// Rust source line 849
// Calculate the weight for a split byte offset in `text`.

// Rust source line 850
//

// Rust source line 851
// Higher weights indicate more natural pause points (e.g., after punctuation,

// Rust source line 852
// at identifier boundaries). Lower weights indicate less natural points

// Rust source line 853
// (e.g., mid-identifier).

// Rust source line 864
// High weight: natural pause points (end of statement/argument, opening brackets)

// Rust source line 869
// High weight: closing brackets (finished a group)

// Rust source line 874
// Medium weight: operators and method chains

// Rust source line 882
// Check if we're at the end of an identifier (word char followed by non-word char)

// Rust source line 887
// End of identifier - high weight

// Rust source line 891
// Whitespace is a natural pause

// Rust source line 896
// Mid-identifier: low weight (rare autocomplete scenarios)

// Rust source line 901
// Default medium-low weight

// Rust source line 905
// Select a weighted random index from a list of weights.

// Rust source line 906
//

// Rust source line 907
// Returns an index based on the weights, using the provided seed for

// Rust source line 908
// deterministic selection.

// Rust source line 917
// Fallback to uniform selection if all weights are zero

// Rust source line 921
// Use seed to select a value in [0, total_weight)

// Rust source line 932
// Fallback to last index

// Rust source line 1004
// Calculate similarity ratio between two strings (0-100).

// Rust source line 1030
// Imitate human edits by introducing partial line edits.

// Rust source line 1031
//

// Rust source line 1032
// This function simulates how a human might incrementally type code,

// Rust source line 1033
// rather than making complete line replacements.

// Rust source line 1048
// Try to locate the first edit in target

// Rust source line 1072
// Check if this is a replacement (deletion followed by insertion on the same line)

// Rust source line 1073
// or a pure insertion (no corresponding deletion in source)

// Rust source line 1080
// If source has an edit at the same line but it's not a replacement (i.e., it's an addition),

// Rust source line 1081
// we shouldn't process this as a pure insertion either

// Rust source line 1092
// Pure insertion: source line is empty

// Rust source line 1096
// Don't process if source and target are the same

// Rust source line 1101
// Tokenize both lines

// Rust source line 1105
// Use similar to get diff operations

// Rust source line 1179
// Handle replace as delete + insert

// Rust source line 1184
// Split within this replace operation

// Rust source line 1239
// Calculate cursor position

// Rust source line 1247
// Add remainder of source if similar enough to target remainder

// Rust source line 1275
// Build new source patch with the intermediate line

// Rust source line 1278
// For replacements, insert after the deletion line

// Rust source line 1288
// For pure insertions, insert after the last edit in source patch

// Rust source line 1289
// This imitates human typing - the intermediate content is what the user is currently typing

// Rust source line 1293
// Insert after the last edit in source

// Rust source line 1302
// Source patch is empty or has incompatible hunk structure, create a new hunk based on target

// Rust source line 1305
// Replace the full addition with the partial one

// Rust source line 1313
// Skip other additions from target

// Rust source line 1321
// Copy header from target if source doesn't have one

// Rust source line 1329
// Build new target patch with the intermediate line as deletion

// Rust source line 1346
// Locate the end of the last edit in a patch.

// Rust source line 1364
// Locate the beginning of the first edit in a patch.

// Rust source line 1394
// Sample cursor position according to the following rules:

// Rust source line 1395
// 1. 80% chance of cursor being at the end of the source patch

// Rust source line 1396
// 2. 20% chance of cursor being at the beginning of the target patch

// Rust source line 1397
// 3. 20% chance of adding a jitter offset

// Rust source line 1402
// End of history

// Rust source line 1406
// Beginning of target

// Rust source line 1410
// Randomly pick a cursor position

// Rust source line 1418
// Possible add jitter

// Rust source line 1437
// Get cursor excerpt from the patches.

// Rust source line 1438
//

// Rust source line 1439
// This extracts the lines around the cursor position with a cursor marker.

// Rust source line 1448
// Search in the last hunk of source patch

// Rust source line 1462
// If hunk only has deletions (file deletion), include deletion lines

// Rust source line 1478
// Search in target patch if not found

// Rust source line 1481
// Search all hunks for the cursor file, not just the first edit's hunk

// Rust source line 1485
// First try to collect deletions and context (what exists before edits)

// Rust source line 1494
// If hunk only has additions (no deletions/context), include all lines

// Rust source line 1495
// This handles cases like adding to an empty file or section

// Rust source line 1515
// Also search source patch hunks if still not found (for fallback cursor case)

// Rust source line 1528
// If hunk only has deletions, include deletion lines

// Rust source line 1551
// Add cursor marker

// Rust source line 1556
// Ensure we split at a valid UTF-8 character boundary

// Rust source line 1560
// Find the nearest valid character boundary
