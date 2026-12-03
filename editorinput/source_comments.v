// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments.
module editorinput

// input.rs:L109:C001
// // note, ideally we'd clip the tail to the closest writeable region towards the head

// input.rs:L115:C002
// // Determine if the inserted text matches the opening or closing

// input.rs:L116:C003
// // bracket of any of this language's bracket pairs.

// input.rs:L122:C004
// // `text` can be empty when a user is using IME (e.g. Chinese Wubi Simplified)

// input.rs:L123:C005
// //  and they are removing the character that triggered IME popup.

// input.rs:L148:C006
// // take first bracket pair matching end, but don't break in case a later bracket

// input.rs:L149:C007
// // pair matches start

// input.rs:L168:C008
// // If the inserted text is a suffix of an opening bracket and the

// input.rs:L169:C009
// // selection is preceded by the rest of the opening bracket, then

// input.rs:L170:C010
// // insert the closing bracket.

// input.rs:L268:C011
// // If the selection is followed by an auto-inserted closing bracket,

// input.rs:L269:C012
// // then don't insert that closing bracket again; just move the selection

// input.rs:L270:C013
// // past the closing bracket.

// input.rs:L289:C014
// // Otherwise, when `always_treat_brackets_as_autoclosed` is set to `true

// input.rs:L290:C015
// // and the inserted text is a closing bracket and the selection is followed

// input.rs:L291:C016
// // by the closing bracket then move the selection past the closing bracket.

// input.rs:L297:C017
// // If an opening bracket is 1 character long and is typed while

// input.rs:L298:C018
// // text is selected, then surround that text with the bracket pair.

// input.rs:L338:C019
// // Remove shortcode from buffer

// input.rs:L351:C020
// // Insert emoji

// input.rs:L363:C021
// // If not handling any auto-close operation, then just replace the selected

// input.rs:L364:C022
// // text with the given input and move the selection to the end of the

// input.rs:L365:C023
// // newly inserted text.

// input.rs:L367:C024
// // After edits the right bias would shift those anchor to the next visible fragment

// input.rs:L368:C025
// // but we want to resolve to the previous one

// input.rs:L511:C026
// // Reuse the post-edit snapshot captured in `map` above; the buffer

// input.rs:L512:C027
// // is not mutated between there and here (only selections move), so a

// input.rs:L513:C028
// // fresh `buffer().snapshot(cx)` would be redundant.

// input.rs:L722:C029
// // Extend the edit to the beginning of the line

// input.rs:L723:C030
// // to clear auto-indent whitespace that would

// input.rs:L724:C031
// // otherwise remain as trailing whitespace. This

// input.rs:L725:C032
// // applies to blank lines and lines where only

// input.rs:L726:C033
// // indentation remains before the cursor.

// input.rs:L956:C034
// /// Collects linked edits for the current selections, pairing each linked

// input.rs:L957:C035
// /// range with `text`.

// input.rs:L974:C036
// /// Deletes the content covered by the current selections and applies

// input.rs:L975:C037
// /// linked edits.

// input.rs:L1256:C038
// // Collect full lines spanning the selection as the search region

// input.rs:L1276:C039
// // Find rightmost /* at or before the selection end

// input.rs:L1283:C040
// // Find the first */ after that /*

// input.rs:L1291:C041
// // Case 1: /* ... */ surrounds the selection

// input.rs:L1296:C042
// // Case 2: selection contains /* ... */ (only whitespace padding)

// input.rs:L1327:C043
// // Also remove the space after /* and before */

// input.rs:L1449:C044
// // If this line currently begins with the line comment prefix, then record

// input.rs:L1450:C045
// // the range containing the prefix.

// input.rs:L1456:C046
// // Include any whitespace that matches the comment prefix.

// input.rs:L1494:C047
// // If this line currently begins with the line comment prefix, then record

// input.rs:L1495:C048
// // the range containing the prefix.

// input.rs:L1504:C049
// // TODO: Handle selections that cross excerpts

// input.rs:L1519:C050
// // If multiple selections contain a given row, avoid processing that

// input.rs:L1520:C051
// // row more than once.

// input.rs:L1537:C052
// // If the language has line comments, toggle those.

// input.rs:L1540:C053
// // If ignore_indent is set, trim spaces from the right side of all full_comment_prefixes

// input.rs:L1582:C054
// // Blank rows are left out of the tally. They never carry a marker,

// input.rs:L1583:C055
// // so counting them would make a commented block that contains one

// input.rs:L1584:C056
// // look uncommented, and it could then never be uncommented. VS Code

// input.rs:L1585:C057
// // and IntelliJ exclude them here for the same reason.

// input.rs:L1586:C058
// // Without this, commenting a block with an empty line in between,

// input.rs:L1587:C059
// // and then changing the action parameter of

// input.rs:L1588:C060
// // ToggleComments with `comment_empty_lines: true` would add comment to the block,

// input.rs:L1589:C061
// // even though it should be uncommented

// input.rs:L1601:C062
// // Remove markers only when at least one row was counted as commented

// input.rs:L1602:C063
// // and none were counted as uncommented.

// input.rs:L1666:C064
// // Adjust selections so that they end before any comment suffixes that

// input.rs:L1667:C065
// // were inserted.

// input.rs:L1743:C066
// // subtracting the offset requires sorting

// input.rs:L1919:C067
// // find offset from the start of current range to current cursor position

// input.rs:L1927:C068
// // Current range has associated linked ranges.

// input.rs:L1982:C069
// /// Replaces the editor's selections with the provided `text`, applying the

// input.rs:L1983:C070
// /// given `autoindent_mode` (`None` will skip autoindentation).

// input.rs:L1984:C071
// ///

// input.rs:L1985:C072
// /// Early returns if the editor is in read-only mode, without applying any

// input.rs:L1986:C073
// /// edits.

// input.rs:L2043:C074
// /// If any empty selections is touching the start of its innermost containing autoclose

// input.rs:L2044:C075
// /// region, expand it to select the brackets.

// input.rs:L2112:C076
// /// Remove any autoclose regions that no longer contain their selection or have invalid anchors in ranges.

// input.rs:L2153:C077
// // Found a possible emoji shortcode in the middle of the buffer

// input.rs:L2159:C078
// // If the previous character is not a whitespace, we are in the middle of a word

// input.rs:L2160:C079
// // and we only want to complete the shortcode if the word is made up of other emojis

// input.rs:L2188:C080
// // Found a possible emoji shortcode at the beginning of the buffer

// input.rs:L2193:C081
// /// Iterate the given selections, and for each one, find the smallest surrounding

// input.rs:L2194:C082
// /// autoclose region. This uses the ordering of the selections and the autoclose

// input.rs:L2195:C083
// /// regions to avoid repeated comparisons.

// input.rs:L2254:C084
// // todo(andrew): open modal to select snippet

// input.rs:L2368:C085
// /// Insert newline with optional additional indent and optional extra blank line

// input.rs:L2374:C086
// /// Clear the current line

// input.rs:L2376:C087
// /// Unindent the current line and add continuation

// input.rs:L2560:C088
// // It is safe to use a column from MultiBufferPoint in context of a single buffer ranges, because we're only ever looking at a single line at a time.

// input.rs:L2647:C089
// /// The indentation a line inserted at `start_point` should start at, which is

// input.rs:L2648:C090
// /// `existing_indent` unless the cursor sits after the closing delimiter of a

// input.rs:L2649:C091
// /// multi-line block comment. See [`language::BufferSnapshot::block_comment_closing_indent`].

// input.rs:L2659:C092
// // Columns agree between the multi-buffer and the underlying buffer for a line

// input.rs:L2660:C093
// // an excerpt shows in full, which is the case we care about. For a partial

// input.rs:L2661:C094
// // first line the column comes out too small and the lookup below declines,

// input.rs:L2662:C095
// // leaving the indent alone.

// input.rs:L2818:C096
// // Prevent the IME menu from appearing when holding down an alphabetic key

// input.rs:L2819:C097
// // while input is disabled.

// input.rs:L2864:C098
// // During IME composition, macOS reports the replacement range

// input.rs:L2865:C099
// // relative to the first marked region (the only one visible via

// input.rs:L2866:C100
// // marked_text_range). The correct targets for replacement are the

// input.rs:L2867:C101
// // marked ranges themselves — one per cursor — so use them directly.

// input.rs:L2870:C102
// // An empty replacement range means "insert at cursor" with no text

// input.rs:L2871:C103
// // to replace. macOS reports the cursor position from its own

// input.rs:L2872:C104
// // (single-cursor) view of the buffer, which diverges from our actual

// input.rs:L2873:C105
// // cursor positions after multi-cursor edits have shifted offsets.

// input.rs:L2874:C106
// // Treating this as range_utf16=None lets each cursor insert in place.

// input.rs:L2877:C107
// // Outside of IME composition (e.g. Accessibility Keyboard word

// input.rs:L2878:C108
// // completion), the range is an absolute document offset for the

// input.rs:L2879:C109
// // newest cursor. Fan it out to all cursors via

// input.rs:L2880:C110
// // selection_replacement_ranges, which applies the delta relative

// input.rs:L2881:C111
// // to the newest selection to every cursor.

// input.rs:L2914:C112
// // Only backspace if at least one range covers actual text. When all

// input.rs:L2915:C113
// // ranges are empty (e.g. a trailing-space insertion from Accessibility

// input.rs:L2916:C114
// // Keyboard sends replacementRange=cursor..cursor), backspace would

// input.rs:L2917:C115
// // incorrectly delete the character just before the cursor.

// input.rs:L3031:C116
// // Disable auto-closing when composing text (i.e. typing a `"` on a Brazilian keyboard)
