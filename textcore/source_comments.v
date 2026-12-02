// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

// All upstream production-scope comments are retained below. The two comments
// in the excluded test-support helper are preserved for source audit fidelity.

// text.rs:51
// /// The maximum length of a single insertion operation.

// text.rs:52
// /// Fragments larger than this will be split into multiple smaller

// text.rs:53
// /// fragments. This allows us to use relative `u32` offsets instead of `usize`,

// text.rs:54
// /// reducing memory usage.

// text.rs:87
// /// Returns Err if `id` is outside of BufferId domain.

// text.rs:93
// /// Increments this buffer id, returning the old value.

// text.rs:94
// /// So that's a post-increment operator in disguise.

// text.rs:164
// // Inline the lamports to allow the replica ids to share the same alignment

// text.rs:165
// // saving 4 bytes space edit_id: clock::Lamport,

// text.rs:168
// // insertion_id: clock::Lamport,

// text.rs:225
// // Don't group transactions in tests unless we opt in, because it's a footgun.

// text.rs:357
// /// Differs from `push_transaction` in that it does not clear the redo

// text.rs:358
// /// stack. Intended to be used to create a parent transaction to merge

// text.rs:359
// /// potential child transactions into.

// text.rs:360
// ///

// text.rs:361
// /// The caller is responsible for removing it from the undo history using

// text.rs:362
// /// `forget_transaction` if no edits are merged into it. Otherwise, if edits

// text.rs:363
// /// are merged into this transaction, the caller is responsible for ensuring

// text.rs:364
// /// the redo stack is cleared. The easiest way to ensure the redo stack is

// text.rs:365
// /// cleared is to create transactions with the usual `start_transaction` and

// text.rs:366
// /// `end_transaction` methods and merging the resulting transactions into

// text.rs:367
// /// the transaction created by this method

// text.rs:639
// /// Stores information about the indentation of a line (tabs and spaces).

// text.rs:677
// /// Constructs a new `LineIndent` which only contains spaces.

// text.rs:686
// /// Constructs a new `LineIndent` which only contains tabs.

// text.rs:695
// /// Indicates whether the line is empty.

// text.rs:700
// /// Indicates whether the line is blank (contains only whitespace).

// text.rs:705
// /// Returns the number of indentation characters (tabs or spaces).

// text.rs:710
// /// Returns the number of indentation characters (tabs or spaces), taking tab size into account.

// text.rs:988
// // If the current fragment ends before this range, then jump ahead to the first fragment

// text.rs:989
// // that extends past the start of this range, reusing any intervening fragments.

// text.rs:991
// // If the current fragment has been partially consumed, then consume the rest of it

// text.rs:992
// // and advance to the next fragment before slicing.

// text.rs:1013
// // If we are at the end of a non-concurrent fragment, advance to the next one.

// text.rs:1027
// // Skip over insertions that are concurrent to this edit, but have a higher lamport

// text.rs:1028
// // timestamp.

// text.rs:1041
// // Preserve any portion of the current fragment that precedes this range.

// text.rs:1054
// // Insert the new text before any existing fragments within the range.

// text.rs:1081
// // Advance through every fragment that intersects this range, marking the intersecting

// text.rs:1082
// // portions as deleted.

// text.rs:1122
// // If the current fragment has been partially consumed, then consume the rest of it

// text.rs:1123
// // and advance to the next fragment before slicing.

// text.rs:1156
// // Get all of the insertion slices changed by the given edits.

// text.rs:1189
// // Get all of the fragments corresponding to these insertion slices.

// text.rs:1451
// /// Differs from `push_transaction` in that it does not clear the redo stack.

// text.rs:1452
// /// The caller responsible for

// text.rs:1453
// /// Differs from `push_transaction` in that it does not clear the redo

// text.rs:1454
// /// stack. Intended to be used to create a parent transaction to merge

// text.rs:1455
// /// potential child transactions into.

// text.rs:1456
// ///

// text.rs:1457
// /// The caller is responsible for removing it from the undo history using

// text.rs:1458
// /// `forget_transaction` if no edits are merged into it. Otherwise, if edits

// text.rs:1459
// /// are merged into this transaction, the caller is responsible for ensuring

// text.rs:1460
// /// the redo stack is cleared. The easiest way to ensure the redo stack is

// text.rs:1461
// /// cleared is to create transactions with the usual `start_transaction` and

// text.rs:1462
// /// `end_transaction` methods and merging the resulting transactions into

// text.rs:1463
// /// the transaction created by this method

// text.rs:1489
// // get fragment ranges

// text.rs:1509
// // combine adjacent ranges

// text.rs:1526
// // convert to the desired text dimension.

// text.rs:1743
// // Ensure every fragment is ordered by locator in the fragment tree and corresponds

// text.rs:1744
// // to an insertion fragment in the insertions tree.

// text.rs:2316
// /// A function to convert character offsets from e.g. user's `go.mod:22:33` input into byte-offset Point columns.

// text.rs:2369
// /// Returns the line indents in the given row range, exclusive of end row, in reversed order.

// text.rs:2387
// // Move the cursor to the start of the last line if it's not empty.

// text.rs:2497
// // TODO verbose debug because we are seeing is_max return false unexpectedly,

// text.rs:2498
// // remove this once that is understood and fixed

// text.rs:2516
// // The cursor's start locator belongs to the preceding fragment.

// text.rs:2651
// /// Returns an anchor range for the given input position range that is anchored to the text in the range.

// text.rs:2656
// /// Returns an anchor range for the given input position range that is anchored to the text before and after.

// text.rs:2661
// /// Returns an anchor for the given input position that is anchored to the text before the position.

// text.rs:2666
// /// Returns an anchor for the given input position that is anchored to the text after the position.

// text.rs:2694
// // We got a bad offset, likely out of bounds

// text.rs:2870
// /// Converts the given sequence of offsets into their corresponding offsets

// text.rs:2871
// /// at a prior version of this buffer.

// text.rs:2901
// /// Visually annotates a position or range with the `Debug` representation of a value. The

// text.rs:2902
// /// callsite of this function is used as a key - previous annotations will be removed.

// text.rs:2913
// /// Visually annotates a position or range with the `Debug` representation of a value. Previous

// text.rs:2914
// /// debug annotations with the same key will be removed. The key is also used to determine the

// text.rs:2915
// /// annotation's color.

// text.rs:2934
// /// A chunk of fragments accumulated by [`FragmentBuilder`]. `Tree` chunks are

// text.rs:2935
// /// subtrees sliced off the previous fragment tree and are kept intact so they

// text.rs:2936
// /// continue to share nodes with it; `Loose` chunks batch individually pushed

// text.rs:2937
// /// fragments so they can be turned into a subtree in one shot.

// text.rs:2972
// // Appending a `Tree` chunk only touches the right spine and grafts the

// text.rs:2973
// // subtree by cloning `Arc`s, so the untouched regions stay shared with

// text.rs:2974
// // the previous fragment tree. `Loose` runs (newly inserted or rewritten

// text.rs:2975
// // fragments) are built in one pass, parallelizing the large ones.

// text.rs:3437
// /// Turns this point into the next offset in the buffer that comes after this, respecting utf8 boundaries.

// text.rs:3443
// /// Turns this point into the previous offset in the buffer that comes before this, respecting utf8 boundaries.

// text.rs:3691
// /// Converts `text` to use this line ending.

// text.rs:3692
// ///

// text.rs:3693
// /// Detects the existing line ending of `text` first; if it already matches

// text.rs:3694
// /// `self`, the string is returned unchanged. Mixed line endings are not

// text.rs:3695
// /// supported: detection is based on the first newline found.
