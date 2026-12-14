// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

// Exact production-prefix comments; adapted explanations also accompany the V logic.

// block_map.rs:L35:C001
// /// Tracks custom blocks such as diagnostics that should be displayed within buffer.

// block_map.rs:L36:C002
// ///

// block_map.rs:L37:C003
// /// See the [`display_map` module documentation](crate::display_map) for more information.

// block_map.rs:L61:C004
// /// Auxiliary data needed when modifying a BlockMap whose parent DisplayMap has a companion.

// block_map.rs:L104:C005
// /// A zero-indexed point in a text buffer consisting of a row and column

// block_map.rs:L105:C006
// /// adjusted for inserted blocks, wrapped rows, tabs, folds and inlays.

// block_map.rs:L122:C007
// /// Forward-only cursor mapping [`WrapPoint`]s to [`BlockPoint`]s, reusing its

// block_map.rs:L123:C008
// /// tree position across calls. This is the streaming equivalent of

// block_map.rs:L124:C009
// /// [`BlockSnapshot::to_block_point`]; callers must provide non-decreasing wrap

// block_map.rs:L125:C010
// /// points.

// block_map.rs:L132:C011
// /// Resets the cursor to the start so it can seek backward again.

// block_map.rs:L161:C012
// /// Where to place a block.

// block_map.rs:L164:C013
// /// Place the block above the given position.

// block_map.rs:L166:C014
// /// Place the block below the given position.

// block_map.rs:L168:C015
// /// Place the block next the given position.

// block_map.rs:L170:C016
// /// Replace the given range of positions with the block.

// block_map.rs:L284:C017
// // None if the block takes up no space

// block_map.rs:L285:C018
// // (e.g. a horizontal line)

// block_map.rs:L306:C019
// /// Like `Flex` but doesn't use the gutter:

// block_map.rs:L307:C020
// /// - block content scrolls with buffer content

// block_map.rs:L308:C021
// /// - doesn't paint in gutter

// block_map.rs:L371:C022
// /// When `block` is `None`, the transform is isomorphic and passes input

// block_map.rs:L372:C023
// /// wrap rows through as normal text.

// block_map.rs:L760:C024
// // Warning: doesn't sync the block map, use advisedly

// block_map.rs:L786:C025
// // Warning: doesn't sync the block map, use advisedly

// block_map.rs:L800:C026
// // Warning: doesn't sync the block map, use advisedly

// block_map.rs:L818:C027
// // Handle changing the last excerpt if it is empty.

// block_map.rs:L827:C028
// // this is end of file

// block_map.rs:L834:C029
// // Pull in companion edits to ensure we recompute spacers in ranges that have changed in the companion.

// block_map.rs:L872:C030
// // TODO(split-diff) should use trailing_excerpt_update_count for the second case

// block_map.rs:L878:C031
// // Empty edits won't survive Patch::compose, but we still need to make sure

// block_map.rs:L879:C032
// // we recompute spacers when we get them.

// block_map.rs:L937:C033
// // Only preserve transforms that:

// block_map.rs:L938:C034
// // * Strictly precedes this edit

// block_map.rs:L939:C035
// // * Isomorphic transforms that end *at* the start of the edit

// block_map.rs:L940:C036
// // * Below blocks that end at the start of the edit

// block_map.rs:L941:C037
// // However, if we hit a replace block that ends at the start of the edit we want to reconstruct it.

// block_map.rs:L948:C038
// // Preserve the transform (push and next)

// block_map.rs:L952:C039
// // Preserve below blocks at start of edit

// block_map.rs:L963:C040
// // Ensure the edit starts at a transform boundary.

// block_map.rs:L964:C041
// // If the edit starts within an isomorphic transform, preserve its prefix

// block_map.rs:L965:C042
// // If the edit lands within a replacement block, expand the edit to include the start of the replaced input range

// block_map.rs:L966:C043
// // The cursor can sit past the end of the tree when a companion edit

// block_map.rs:L967:C044
// // is anchored at the new end-of-file and maps to `old_start` at the

// block_map.rs:L968:C045
// // very end of the old transforms; in that case there is no transform

// block_map.rs:L969:C046
// // preceding the edit and nothing to preserve.

// block_map.rs:L975:C047
// // Preserve any portion of the old isomorphic transform that precedes this edit.

// block_map.rs:L982:C048
// // We landed within a block that replaces some lines, so we

// block_map.rs:L983:C049
// // extend the edit to start at the beginning of the

// block_map.rs:L984:C050
// // replacement.

// block_map.rs:L991:C051
// // Decide where the edit ends

// block_map.rs:L992:C052
// // * It should end at a transform boundary

// block_map.rs:L993:C053
// // * Coalesce edits that intersect the same transform

// block_map.rs:L999:C054
// // Seek to the transform starting at or after the end of the edit

// block_map.rs:L1003:C055
// // Extend edit to the end of the discarded transform so it is reconstructed in full

// block_map.rs:L1008:C056
// // Combine this edit with any subsequent edits that intersect the same transform.

// block_map.rs:L1026:C057
// // Discard below blocks at the end of the edit. They'll be reconstructed.

// block_map.rs:L1039:C058
// // Find the blocks within this edited region.

// block_map.rs:L1048:C059
// // Move left until we find the index of the first block starting within this edit

// block_map.rs:L1074:C060
// // + 8 is chosen arbitrarily to cover some multibuffer headers

// block_map.rs:L1136:C061
// // For each of these blocks, insert a new isomorphic transform preceding the block,

// block_map.rs:L1137:C062
// // and then insert the block itself.

// block_map.rs:L1185:C063
// // Insert an isomorphic transform after the final block.

// block_map.rs:L1210:C064
// /// Guarantees that `wrap_row_for` is called with points in increasing order.

// block_map.rs:L1342:C065
// // TODO(split-diff) fix companion points being passed in decreasing order

// block_map.rs:L1394:C066
// // Because we calculate spacers based on differences in wrap row

// block_map.rs:L1395:C067
// // counts between the RHS and LHS for corresponding buffer points,

// block_map.rs:L1396:C068
// // we need to calibrate our expectations based on the difference

// block_map.rs:L1397:C069
// // in counts before the start of the edit. This difference in

// block_map.rs:L1398:C070
// // counts should have been balanced already by spacers above this

// block_map.rs:L1399:C071
// // edit, so we only need to insert spacers for when the difference

// block_map.rs:L1400:C072
// // in counts diverges from that baseline value.

// block_map.rs:L1402:C073
// // Case 1: We are inside a hunk/group--take the start of the hunk/group on both sides as the baseline.

// block_map.rs:L1408:C074
// // Case 2: We are not inside a hunk/group--go back by one row to find the baseline.

// block_map.rs:L1413:C075
// // Case 3: We are at the start of the excerpt--no previous row to use as the baseline.

// block_map.rs:L1776:C076
// // Not supported for balancing

// block_map.rs:L1855:C077
// // Insert a matching custom block in the companion (if any)

// block_map.rs:L2634:C078
// /// Go to the next transform

// block_map.rs:L2751:C079
// // Not great for multibyte text because to keep cursor math correct we

// block_map.rs:L2752:C080
// // need to have the same number of chars in the input as output.

// block_map.rs:L2911:C081
// // Not used

// block_map.rs:L2931:C082
// // Count the number of bytes prior to a target point. If the string doesn't contain the target

// block_map.rs:L2932:C083
// // point, return its total extent. Otherwise return the target point itself.
