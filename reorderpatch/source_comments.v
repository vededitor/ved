// SPDX-License-Identifier: GPL-3.0-or-later
module reorderpatch

// Indexed source comments; implementation translates the described operations to V.

// reorder_patch.rs:5
// /// Reorder selected groups of edits (additions & deletions) into a new patch.

// reorder_patch.rs:6
// ///

// reorder_patch.rs:7
// /// Intuition:

// reorder_patch.rs:8
// /// Think of the original patch as a timeline of atomic edit indices (0..N),

// reorder_patch.rs:9
// /// where one edit is one deleted or inserted line.

// reorder_patch.rs:10
// /// This function recombines these edits into a new patch which can be thought

// reorder_patch.rs:11
// /// of as a sequence of patches.

// reorder_patch.rs:12
// ///

// reorder_patch.rs:13
// /// You provide `edits_order` describing logical chunks (e.g., "write a feature",

// reorder_patch.rs:14
// /// "refactor", "add tests"). For each group the function:

// reorder_patch.rs:15
// ///  1. Extracts those edits

// reorder_patch.rs:16
// ///  2. Appends them to the output patch

// reorder_patch.rs:17
// ///  3. Removes them from an internal remainder so subsequent original indices

// reorder_patch.rs:18
// ///     still point to the right (yet-to-be-extracted) edits.

// reorder_patch.rs:19
// ///

// reorder_patch.rs:20
// /// The returned `Patch` contains only the edits you listed, emitted group by

// reorder_patch.rs:21
// /// group. The leftover remainder is discarded.

// reorder_patch.rs:22
// ///

// reorder_patch.rs:23
// /// Parameters:

// reorder_patch.rs:24
// /// * `patch` - Source patch

// reorder_patch.rs:25
// /// * `edits_order` - Vector of sets of original (0-based) edit indexes

// reorder_patch.rs:26
// ///

// reorder_patch.rs:27
// /// Returns:

// reorder_patch.rs:28
// /// * A new `Patch` containing the grouped edits in the requested order.

// reorder_patch.rs:29
// ///

// reorder_patch.rs:30
// /// Example:

// reorder_patch.rs:31
// /// ```rust

// reorder_patch.rs:32
// /// use std::collections::BTreeSet;

// reorder_patch.rs:33
// /// use reorder_patch::{Patch, reorder_edits};

// reorder_patch.rs:34
// ///

// reorder_patch.rs:35
// /// // Edits (indexes): 0:-old, 1:+new, 2:-old2, 3:+new2, 4:+added

// reorder_patch.rs:36
// /// let diff = "\

// reorder_patch.rs:37
// /// --- a/a.txt

// reorder_patch.rs:38
// /// +++ b/a.txt

// reorder_patch.rs:39
// /// @@ -1,3 +1,3 @@

// reorder_patch.rs:40
// ///  one

// reorder_patch.rs:41
// /// -old

// reorder_patch.rs:42
// /// +new

// reorder_patch.rs:43
// ///  end

// reorder_patch.rs:44
// /// @@ -5,3 +5,4 @@

// reorder_patch.rs:45
// ///  tail

// reorder_patch.rs:46
// /// -old2

// reorder_patch.rs:47
// /// +new2

// reorder_patch.rs:48
// /// +added

// reorder_patch.rs:49
// ///  fin

// reorder_patch.rs:50
// /// ";

// reorder_patch.rs:51
// /// let patch = Patch::parse_unified_diff(diff);

// reorder_patch.rs:52
// ///

// reorder_patch.rs:53
// /// // First take the part of the second hunk's edits (2),

// reorder_patch.rs:54
// /// // then the first hunk (0,1), then the rest of the second hunk (3,4)

// reorder_patch.rs:55
// /// let order = vec![BTreeSet::from([2]), BTreeSet::from([0, 1]), BTreeSet::from([3, 4])];

// reorder_patch.rs:56
// /// let reordered = reorder_edits(&patch, order);

// reorder_patch.rs:57
// /// println!("{}", reordered.to_string());

// reorder_patch.rs:58
// /// ```

// reorder_patch.rs:67
// // Indexes in `edits_order` will shift as we apply edits.

// reorder_patch.rs:68
// // This structure maps the original index to the actual index.

// reorder_patch.rs:74
// // Skip duplicated indexes that were already processed

// reorder_patch.rs:77
// // skip duplicated indexes

// reorder_patch.rs:96
// // Update indexes_map to reflect applied edits. For example:

// reorder_patch.rs:97
// //

// reorder_patch.rs:98
// // Original_index | Removed?  | Mapped_value

// reorder_patch.rs:99
// //       0        | false     | 0

// reorder_patch.rs:100
// //       1        | true      | None

// reorder_patch.rs:101
// //       2        | true      | None

// reorder_patch.rs:102
// //       3        | false     | 1

// reorder_patch.rs:117
// /// Split a patch into (extracted, remainder) based on a set of edit indexes.

// reorder_patch.rs:118
// /// The first returned patch contains only the chosen edits; the second contains

// reorder_patch.rs:119
// /// everything else with those edits applied (converted into context).

// reorder_patch.rs:171
// /// Parse a unified diff (git style) string into a `Patch`.

// reorder_patch.rs:238
// /// Drop hunks that contain no additions or deletions.

// reorder_patch.rs:247
// /// Make sure there are no more than `context_lines` lines of context around each change.

// reorder_patch.rs:250
// // Find indices of all changes (additions and deletions)

// reorder_patch.rs:261
// // If there are no changes, clear the hunk (it's all context)

// reorder_patch.rs:269
// // Determine the range to keep

// reorder_patch.rs:276
// // Count lines trimmed from the beginning

// reorder_patch.rs:279
// // Keep only the lines in range + garbage

// reorder_patch.rs:293
// // Update hunk header

// reorder_patch.rs:302
// /// Count total added and removed lines

// reorder_patch.rs:347
// /// Returns true if this hunk represents a file creation (old side is empty).

// reorder_patch.rs:352
// /// Returns true if this hunk represents a file deletion (new side is empty).

// reorder_patch.rs:357
// /// Render the hunk header

// reorder_patch.rs:371
// /// Create a `Hunk` from a raw header line and associated filename.

// reorder_patch.rs:386
// /// Parse hunk headers like `@@ -3,2 +3,2 @@ some garbage"

// reorder_patch.rs:478
// ///

// reorder_patch.rs:479
// /// Removes specified edits from a patch by their indexes and adjusts line numbers accordingly.

// reorder_patch.rs:480
// ///

// reorder_patch.rs:481
// /// This function removes edits (additions and deletions) from the patch as they never were made.

// reorder_patch.rs:482
// /// The resulting patch is adjusted to maintain correctness.

// reorder_patch.rs:483
// ///

// reorder_patch.rs:484
// /// # Arguments

// reorder_patch.rs:485
// ///

// reorder_patch.rs:486
// /// * `patch` - A patch to modify

// reorder_patch.rs:487
// /// * `edit_indexes` - A vector of edit indexes to remove (0-based, counting only additions and deletions)

// reorder_patch.rs:488
// /// ```

// reorder_patch.rs:534
// ///

// reorder_patch.rs:535
// /// Apply specified edits in the patch.

// reorder_patch.rs:536
// ///

// reorder_patch.rs:537
// /// This generates another patch that looks like selected edits are already made

// reorder_patch.rs:538
// /// and became part of the context

// reorder_patch.rs:539
// ///

// reorder_patch.rs:540
// /// See also: `remove_edits()`

// reorder_patch.rs:541
// ///

// reorder_patch.rs:585
// /// Parse an order specification text into groups of edit indexes.

// reorder_patch.rs:586
// /// Supports numbers, ranges (a-b), commas, comments starting with `//`, and blank lines.

// reorder_patch.rs:587
// ///

// reorder_patch.rs:588
// /// # Example spec

// reorder_patch.rs:589
// ///

// reorder_patch.rs:590
// /// // Add new dependency

// reorder_patch.rs:591
// /// 1, 49

// reorder_patch.rs:592
// ///

// reorder_patch.rs:593
// /// // Add new imports and types

// reorder_patch.rs:594
// /// 8-9, 51

// reorder_patch.rs:595
// ///

// reorder_patch.rs:596
// /// // Add new struct and methods

// reorder_patch.rs:597
// /// 10-47

// reorder_patch.rs:598
// ///

// reorder_patch.rs:599
// /// // Update tests

// reorder_patch.rs:600
// /// 48, 50

// reorder_patch.rs:601
// ///

// reorder_patch.rs:608
// // Skip empty lines and comments

// reorder_patch.rs:613
// // Parse the line into a BTreeSet

// reorder_patch.rs:620
// // Handle ranges like "8-9" or "10-47"

// reorder_patch.rs:637
// // Handle single numbers

// reorder_patch.rs:681
// // old  new

// reorder_patch.rs:682
// //  1    1       context

// reorder_patch.rs:683
// //  2    2       context

// reorder_patch.rs:684
// //  3    3      -deleted

// reorder_patch.rs:685
// //  4    3      +insert

// reorder_patch.rs:686
// //  4    4       more context

// reorder_patch.rs:687
// //

// reorder_patch.rs:688
// // old   new

// reorder_patch.rs:689
// //  1     1      context

// reorder_patch.rs:690
// //  2     2      context

// reorder_patch.rs:691
// //  3     3     +inserted

// reorder_patch.rs:692
// //  3     4      more context

// reorder_patch.rs:693
// //

// reorder_patch.rs:694
// // old  new

// reorder_patch.rs:695
// //  1    1      -deleted

// reorder_patch.rs:696
// //

// reorder_patch.rs:697
// // old  new

// reorder_patch.rs:698
// //  1    1       context

// reorder_patch.rs:699
// //  2    2       context

// reorder_patch.rs:700
// //  3    3      -deleted

// reorder_patch.rs:701
// //  4    3       more context

// reorder_patch.rs:728
// // take from end

// reorder_patch.rs:732
// // remove to take ownership

// reorder_patch.rs:734
// //

// reorder_patch.rs:735
// // Helper function to count old and new lines
