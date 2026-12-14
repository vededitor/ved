// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

// text.rs:L51:C001
// /// The maximum length of a single insertion operation.

// text.rs:L52:C002
// /// Fragments larger than this will be split into multiple smaller

// text.rs:L53:C003
// /// fragments. This allows us to use relative `u32` offsets instead of `usize`,

// text.rs:L54:C004
// /// reducing memory usage.

// text.rs:L87:C005
// /// Returns Err if `id` is outside of BufferId domain.

// text.rs:L93:C006
// /// Increments this buffer id, returning the old value.

// text.rs:L94:C007
// /// So that's a post-increment operator in disguise.

// text.rs:L164:C008
// // Inline the lamports to allow the replica ids to share the same alignment

// text.rs:L165:C009
// // saving 4 bytes space edit_id: clock::Lamport,

// text.rs:L168:C010
// // insertion_id: clock::Lamport,

// text.rs:L225:C011
// // Don't group transactions in tests unless we opt in, because it's a footgun.

// text.rs:L357:C012
// /// Differs from `push_transaction` in that it does not clear the redo

// text.rs:L358:C013
// /// stack. Intended to be used to create a parent transaction to merge

// text.rs:L359:C014
// /// potential child transactions into.

// text.rs:L360:C015
// ///

// text.rs:L361:C016
// /// The caller is responsible for removing it from the undo history using

// text.rs:L362:C017
// /// `forget_transaction` if no edits are merged into it. Otherwise, if edits

// text.rs:L363:C018
// /// are merged into this transaction, the caller is responsible for ensuring

// text.rs:L364:C019
// /// the redo stack is cleared. The easiest way to ensure the redo stack is

// text.rs:L365:C020
// /// cleared is to create transactions with the usual `start_transaction` and

// text.rs:L366:C021
// /// `end_transaction` methods and merging the resulting transactions into

// text.rs:L367:C022
// /// the transaction created by this method

// text.rs:L639:C023
// /// Stores information about the indentation of a line (tabs and spaces).

// text.rs:L677:C024
// /// Constructs a new `LineIndent` which only contains spaces.

// text.rs:L686:C025
// /// Constructs a new `LineIndent` which only contains tabs.

// text.rs:L695:C026
// /// Indicates whether the line is empty.

// text.rs:L700:C027
// /// Indicates whether the line is blank (contains only whitespace).

// text.rs:L705:C028
// /// Returns the number of indentation characters (tabs or spaces).

// text.rs:L710:C029
// /// Returns the number of indentation characters (tabs or spaces), taking tab size into account.

// text.rs:L988:C030
// // If the current fragment ends before this range, then jump ahead to the first fragment

// text.rs:L989:C031
// // that extends past the start of this range, reusing any intervening fragments.

// text.rs:L991:C032
// // If the current fragment has been partially consumed, then consume the rest of it

// text.rs:L992:C033
// // and advance to the next fragment before slicing.

// text.rs:L1013:C034
// // If we are at the end of a non-concurrent fragment, advance to the next one.

// text.rs:L1027:C035
// // Skip over insertions that are concurrent to this edit, but have a higher lamport

// text.rs:L1028:C036
// // timestamp.

// text.rs:L1041:C037
// // Preserve any portion of the current fragment that precedes this range.

// text.rs:L1054:C038
// // Insert the new text before any existing fragments within the range.

// text.rs:L1081:C039
// // Advance through every fragment that intersects this range, marking the intersecting

// text.rs:L1082:C040
// // portions as deleted.

// text.rs:L1122:C041
// // If the current fragment has been partially consumed, then consume the rest of it

// text.rs:L1123:C042
// // and advance to the next fragment before slicing.

// text.rs:L1156:C043
// // Get all of the insertion slices changed by the given edits.

// text.rs:L1189:C044
// // Get all of the fragments corresponding to these insertion slices.

// text.rs:L1451:C045
// /// Differs from `push_transaction` in that it does not clear the redo stack.

// text.rs:L1452:C046
// /// The caller responsible for

// text.rs:L1453:C047
// /// Differs from `push_transaction` in that it does not clear the redo

// text.rs:L1454:C048
// /// stack. Intended to be used to create a parent transaction to merge

// text.rs:L1455:C049
// /// potential child transactions into.

// text.rs:L1456:C050
// ///

// text.rs:L1457:C051
// /// The caller is responsible for removing it from the undo history using

// text.rs:L1458:C052
// /// `forget_transaction` if no edits are merged into it. Otherwise, if edits

// text.rs:L1459:C053
// /// are merged into this transaction, the caller is responsible for ensuring

// text.rs:L1460:C054
// /// the redo stack is cleared. The easiest way to ensure the redo stack is

// text.rs:L1461:C055
// /// cleared is to create transactions with the usual `start_transaction` and

// text.rs:L1462:C056
// /// `end_transaction` methods and merging the resulting transactions into

// text.rs:L1463:C057
// /// the transaction created by this method

// text.rs:L1489:C058
// // get fragment ranges

// text.rs:L1509:C059
// // combine adjacent ranges

// text.rs:L1526:C060
// // convert to the desired text dimension.

// text.rs:L1743:C061
// // Ensure every fragment is ordered by locator in the fragment tree and corresponds

// text.rs:L1744:C062
// // to an insertion fragment in the insertions tree.

// text.rs:L2316:C063
// /// A function to convert character offsets from e.g. user's `go.mod:22:33` input into byte-offset Point columns.

// text.rs:L2369:C064
// /// Returns the line indents in the given row range, exclusive of end row, in reversed order.

// text.rs:L2387:C065
// // Move the cursor to the start of the last line if it's not empty.

// text.rs:L2497:C066
// // TODO verbose debug because we are seeing is_max return false unexpectedly,

// text.rs:L2498:C067
// // remove this once that is understood and fixed

// text.rs:L2516:C068
// // The cursor's start locator belongs to the preceding fragment.

// text.rs:L2651:C069
// /// Returns an anchor range for the given input position range that is anchored to the text in the range.

// text.rs:L2656:C070
// /// Returns an anchor range for the given input position range that is anchored to the text before and after.

// text.rs:L2661:C071
// /// Returns an anchor for the given input position that is anchored to the text before the position.

// text.rs:L2666:C072
// /// Returns an anchor for the given input position that is anchored to the text after the position.

// text.rs:L2694:C073
// // We got a bad offset, likely out of bounds

// text.rs:L2870:C074
// /// Converts the given sequence of offsets into their corresponding offsets

// text.rs:L2871:C075
// /// at a prior version of this buffer.

// text.rs:L2901:C076
// /// Visually annotates a position or range with the `Debug` representation of a value. The

// text.rs:L2902:C077
// /// callsite of this function is used as a key - previous annotations will be removed.

// text.rs:L2913:C078
// /// Visually annotates a position or range with the `Debug` representation of a value. Previous

// text.rs:L2914:C079
// /// debug annotations with the same key will be removed. The key is also used to determine the

// text.rs:L2915:C080
// /// annotation's color.

// text.rs:L2934:C081
// /// A chunk of fragments accumulated by [`FragmentBuilder`]. `Tree` chunks are

// text.rs:L2935:C082
// /// subtrees sliced off the previous fragment tree and are kept intact so they

// text.rs:L2936:C083
// /// continue to share nodes with it; `Loose` chunks batch individually pushed

// text.rs:L2937:C084
// /// fragments so they can be turned into a subtree in one shot.

// text.rs:L2972:C085
// // Appending a `Tree` chunk only touches the right spine and grafts the

// text.rs:L2973:C086
// // subtree by cloning `Arc`s, so the untouched regions stay shared with

// text.rs:L2974:C087
// // the previous fragment tree. `Loose` runs (newly inserted or rewritten

// text.rs:L2975:C088
// // fragments) are built in one pass, parallelizing the large ones.

// text.rs:L3437:C089
// /// Turns this point into the next offset in the buffer that comes after this, respecting utf8 boundaries.

// text.rs:L3443:C090
// /// Turns this point into the previous offset in the buffer that comes before this, respecting utf8 boundaries.

// text.rs:L3691:C091
// /// Converts `text` to use this line ending.

// text.rs:L3692:C092
// ///

// text.rs:L3693:C093
// /// Detects the existing line ending of `text` first; if it already matches

// text.rs:L3694:C094
// /// `self`, the string is returned unchanged. Mixed line endings are not

// text.rs:L3695:C095
// /// supported: detection is based on the first newline found.
