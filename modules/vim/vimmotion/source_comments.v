// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module vimmotion

// Complete indexed source-comment ledger; adapted explanations also accompany logic.

// motion.rs:L163:C001
// // we don't have a good way to run a search synchronously, so

// motion.rs:L164:C002
// // we handle search motions by running the search async and then

// motion.rs:L165:C003
// // calling back into motion with this

// motion.rs:L183:C004
// /// Moves to the start of the next word.

// motion.rs:L192:C005
// /// Moves to the end of the next word.

// motion.rs:L201:C006
// /// Moves to the start of the previous word.

// motion.rs:L210:C007
// /// Moves to the end of the previous word.

// motion.rs:L219:C008
// /// Moves to the start of the next subword.

// motion.rs:L228:C009
// /// Moves to the end of the next subword.

// motion.rs:L237:C010
// /// Moves to the start of the previous subword.

// motion.rs:L246:C011
// /// Moves to the end of the previous subword.

// motion.rs:L255:C012
// /// Moves cursor up by the specified number of lines.

// motion.rs:L264:C013
// /// Moves cursor down by the specified number of lines.

// motion.rs:L273:C014
// /// Moves to the first non-whitespace character on the current line.

// motion.rs:L282:C015
// /// Moves to the matching bracket or delimiter.

// motion.rs:L288:C016
// /// Whether to include quote characters (`'`, `"`, `` ` ``) when searching

// motion.rs:L289:C017
// /// for matching pairs. When `false`, only brackets and parentheses are

// motion.rs:L290:C018
// /// matched, which aligns with Neovim's default `%` behavior.

// motion.rs:L294:C019
// /// Moves to the end of the current line.

// motion.rs:L303:C020
// /// Moves to the start of the current line.

// motion.rs:L312:C021
// /// Moves to the middle of the current line.

// motion.rs:L321:C022
// /// Finds the next unmatched bracket or delimiter.

// motion.rs:L330:C023
// /// Finds the previous unmatched bracket or delimiter.

// motion.rs:L342:C024
// /// Moves cursor left one character.

// motion.rs:L344:C025
// /// Moves cursor left one character, wrapping to previous line.

// motion.rs:L347:C026
// /// Moves cursor right one character.

// motion.rs:L349:C027
// /// Moves cursor right one character, wrapping to next line.

// motion.rs:L352:C028
// /// Selects the current line.

// motion.rs:L354:C029
// /// Moves to the start of the next sentence.

// motion.rs:L356:C030
// /// Moves to the start of the previous sentence.

// motion.rs:L358:C031
// /// Moves to the start of the paragraph.

// motion.rs:L360:C032
// /// Moves to the end of the paragraph.

// motion.rs:L362:C033
// /// Moves to the start of the document.

// motion.rs:L364:C034
// /// Moves to the end of the document.

// motion.rs:L366:C035
// /// Goes to a percentage position in the file.

// motion.rs:L368:C036
// /// Moves to the start of the next line.

// motion.rs:L370:C037
// /// Moves to the start of the previous line.

// motion.rs:L372:C038
// /// Moves to the start of a line downward.

// motion.rs:L374:C039
// /// Moves to the end of a line downward.

// motion.rs:L376:C040
// /// Goes to a specific column number.

// motion.rs:L378:C041
// /// Repeats the last character find.

// motion.rs:L380:C042
// /// Repeats the last character find in reverse.

// motion.rs:L382:C043
// /// Moves to the top of the window.

// motion.rs:L384:C044
// /// Moves to the middle of the window.

// motion.rs:L386:C045
// /// Moves to the bottom of the window.

// motion.rs:L388:C046
// /// Moves to the start of the next section.

// motion.rs:L390:C047
// /// Moves to the end of the next section.

// motion.rs:L392:C048
// /// Moves to the start of the previous section.

// motion.rs:L394:C049
// /// Moves to the end of the previous section.

// motion.rs:L396:C050
// /// Moves to the start of the next method.

// motion.rs:L398:C051
// /// Moves to the end of the next method.

// motion.rs:L400:C052
// /// Moves to the start of the previous method.

// motion.rs:L402:C053
// /// Moves to the end of the previous method.

// motion.rs:L404:C054
// /// Moves to the next comment.

// motion.rs:L406:C055
// /// Moves to the previous comment.

// motion.rs:L408:C056
// /// Moves to the previous line with lesser indentation.

// motion.rs:L410:C057
// /// Moves to the previous line with greater indentation.

// motion.rs:L412:C058
// /// Moves to the previous line with the same indentation.

// motion.rs:L414:C059
// /// Moves to the next line with lesser indentation.

// motion.rs:L416:C060
// /// Moves to the next line with greater indentation.

// motion.rs:L418:C061
// /// Moves to the next line with the same indentation.

// motion.rs:L758:C062
// // Motion handling is specified here:

// motion.rs:L759:C063
// // https://github.com/vim/vim/blob/master/runtime/doc/motion.txt

// motion.rs:L1067:C064
// // t f

// motion.rs:L1077:C065
// // T F

// motion.rs:L1103:C066
// // ; -- repeat the last find done with t, f, T, F

// motion.rs:L1173:C067
// // , -- repeat the last find done with t, f, T, F, s, S, in opposite direction

// motion.rs:L1254:C068
// // There will be only one selection, as

// motion.rs:L1255:C069
// // Search::SelectNextMatch selects a single match.

// motion.rs:L1334:C070
// // Get the range value after self is applied to the specified selection.

// motion.rs:L1396:C071
// // Another special case: When using the "w" motion in combination with an

// motion.rs:L1397:C072
// // operator and the last word moved over is at the end of a line, the end of

// motion.rs:L1398:C073
// // that word becomes the end of the operated text, not the first word in the

// motion.rs:L1399:C074
// // next line.

// motion.rs:L1407:C075
// // a bit of a hack, we need `cw` on a blank line to not delete the newline,

// motion.rs:L1408:C076
// // but dw on a blank line should. The `Linewise` returned from this method

// motion.rs:L1409:C077
// // causes the `d` operator to include the trailing newline.

// motion.rs:L1428:C078
// // https://github.com/neovim/neovim/blob/ee143aaf65a0e662c42c636aa4a959682858b3e7/src/nvim/ops.c#L6178-L6203

// motion.rs:L1430:C079
// // If the motion is exclusive and the end of the motion is in column 1, the

// motion.rs:L1431:C080
// // end of the motion is moved to the end of the previous line and the motion

// motion.rs:L1432:C081
// // becomes inclusive. Example: "}" moves to the first line after a paragraph,

// motion.rs:L1433:C082
// // but "d}" will not include that line.

// motion.rs:L1434:C083
// //

// motion.rs:L1435:C084
// // If the motion is exclusive, the end of the motion is in column 1 and the

// motion.rs:L1436:C085
// // start of the motion was at or before the first non-blank in the line, the

// motion.rs:L1437:C086
// // motion becomes linewise.  Example: If a paragraph begins with some blanks

// motion.rs:L1438:C087
// // and you do "d}" while standing on the first non-blank, all the lines of

// motion.rs:L1439:C088
// // the paragraph are deleted, including the blanks.

// motion.rs:L1449:C089
// // Special case: When using the "}" motion, it's possible

// motion.rs:L1450:C090
// // that there's no blank lines after the paragraph the

// motion.rs:L1451:C091
// // cursor is currently on.

// motion.rs:L1452:C092
// // In this situation the `end_point.column` value will be

// motion.rs:L1453:C093
// // greater than 0, so the selection doesn't actually end on

// motion.rs:L1454:C094
// // the first character of a blank line. In that case, we'll

// motion.rs:L1455:C095
// // want to move one column to the right, to actually include

// motion.rs:L1456:C096
// // all characters of the last non-blank line.

// motion.rs:L1471:C097
// // Expands a selection using self for an operator

// motion.rs:L1608:C098
// // When navigating vertically in vim mode with inlay hints present,

// motion.rs:L1609:C099
// // we need to handle the case where clipping moves us to a different row.

// motion.rs:L1610:C100
// // This can happen when moving down (Bias::Right) and hitting an inlay hint.

// motion.rs:L1611:C101
// // Re-clip with opposite bias to stay on the intended line.

// motion.rs:L1612:C102
// //

// motion.rs:L1613:C103
// // See: https://github.com/zed-industries/zed/issues/29134

// motion.rs:L1699:C104
// // Prevents skipping repeated empty lines

// motion.rs:L1825:C105
// // This works even though find_preceding_boundary is called for every character in the line containing

// motion.rs:L1826:C106
// // cursor because the newline is checked only once.

// motion.rs:L1889:C107
// /// Checks if there's a subword boundary start between `left` and `right` characters.

// motion.rs:L1890:C108
// /// This detects transitions like `_b` (separator to non-separator) or `aB` (lowercase to uppercase).

// motion.rs:L1896:C109
// /// Checks if there's a subword boundary end between `left` and `right` characters.

// motion.rs:L1897:C110
// /// This detects transitions like `a_` (non-separator to separator) or `aB` (lowercase to uppercase).

// motion.rs:L1927:C111
// // Prevents skipping repeated empty lines

// motion.rs:L1952:C112
// // This works even though find_preceding_boundary is called for every character in the line containing

// motion.rs:L1953:C113
// // cursor because the newline is checked only once.

// motion.rs:L1970:C114
// // Prevents skipping repeated empty lines

// motion.rs:L2065:C115
// // NOTE: depending on clip_at_line_end we may already be one char back from the end.

// motion.rs:L2238:C116
// /// Returns a position of the start of the current paragraph for vim motions,

// motion.rs:L2239:C117
// /// where a paragraph is defined as a run of non-empty lines. Lines containing

// motion.rs:L2240:C118
// /// only whitespace are not considered empty and do not act as paragraph

// motion.rs:L2241:C119
// /// boundaries.

// motion.rs:L2269:C120
// /// Returns a position of the end of the current paragraph for vim motions,

// motion.rs:L2270:C121
// /// where a paragraph is defined as a run of non-empty lines. Lines containing

// motion.rs:L2271:C122
// /// only whitespace are not considered empty and do not act as paragraph

// motion.rs:L2272:C123
// /// boundaries.

// motion.rs:L2310:C124
// // given the offset after a ., !, or ? find the start of the next sentence.

// motion.rs:L2311:C125
// // if this is not a sentence boundary, returns None.

// motion.rs:L2508:C126
// // Skip leading whitespace

// motion.rs:L2513:C127
// // Check what directive starts the next line

// motion.rs:L2547:C128
// // Skip leading whitespace

// motion.rs:L2552:C129
// // Check what directive starts this line

// motion.rs:L2561:C130
// // empty line

// motion.rs:L2607:C131
// // https://github.com/vim/vim/blob/1d87e11a1ef201b26ed87585fba70182ad0c468a/runtime/doc/motion.txt#L1200

// motion.rs:L2613:C132
// // Ensure the range is contained by the current line.

// motion.rs:L2617:C133
// // Only widen to EOF when the cursor is actually at EOF.

// motion.rs:L2618:C134
// // This avoids expanding a blank current line into start..EOF.

// motion.rs:L2643:C135
// // The filter receives buffer-local ranges, not multibuffer offsets.

// motion.rs:L2662:C136
// // Attempt to find the smallest enclosing bracket range that also contains

// motion.rs:L2663:C137
// // the offset, which only happens if the cursor is currently in a bracket.

// motion.rs:L2768:C138
// // Go to {count} percentage in the file, on the first

// motion.rs:L2769:C139
// // non-blank in the line linewise.  To compute the new

// motion.rs:L2770:C140
// // line number this formula is used:

// motion.rs:L2771:C141
// // ({count} * number-of-lines + 99) / 100

// motion.rs:L2772:C142
// //

// motion.rs:L2773:C143
// // https://neovim.io/doc/user/motion.html#N%25

// motion.rs:L2791:C144
// // https://github.com/vim/vim/blob/1d87e11a1ef201b26ed87585fba70182ad0c468a/runtime/doc/motion.txt#L1245

// motion.rs:L2832:C145
// // https://github.com/vim/vim/blob/1d87e11a1ef201b26ed87585fba70182ad0c468a/runtime/doc/motion.txt#L1239

// motion.rs:L2944:C146
// /// Returns true if one char is equal to the other or its uppercase variant (if smartcase is true).

// motion.rs:L3275:C147
// // we set a max start depth here because we want a section to only be "top level"

// motion.rs:L3276:C148
// // similar to vim's default of '{' in the first column.

// motion.rs:L3277:C149
// // (and without it, ]] at the start of editor.rs is -very- slow)
