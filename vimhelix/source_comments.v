// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module vimhelix

// Indexed original source comments; adapted explanations accompany the V logic.

// helix.rs:L35:C001
// /// Yanks the current selection or character if no selection.

// helix.rs:L37:C002
// /// Inserts at the beginning of the selection.

// helix.rs:L39:C003
// /// Appends at the end of the selection.

// helix.rs:L41:C004
// /// Inserts at the end of the current Helix cursor line.

// helix.rs:L43:C005
// /// Goes to the location of the last modification.

// helix.rs:L45:C006
// /// Goes to the line specified by the count.

// helix.rs:L47:C007
// /// Select entire line or multiple lines, extending downwards.

// helix.rs:L49:C008
// /// Select all matches of a given pattern within the current selection.

// helix.rs:L51:C009
// /// Removes all but the one selection that was created last.

// helix.rs:L52:C010
// /// `Newest` can eventually be `Primary`.

// helix.rs:L54:C011
// /// Copies all selections below.

// helix.rs:L56:C012
// /// Copies all selections above.

// helix.rs:L58:C013
// /// Delete the selection and enter edit mode.

// helix.rs:L60:C014
// /// Delete the selection and enter edit mode, without yanking the selection.

// helix.rs:L62:C015
// /// Replace the selection with the contents of the default register (`R`).

// helix.rs:L64:C016
// /// Activate Helix-style word jump labels.

// helix.rs:L66:C017
// /// Select the next match for the current search query.

// helix.rs:L68:C018
// /// Select the previous match for the current search query.

// helix.rs:L70:C019
// /// Trim leading and trailing whitespace from each selection.

// helix.rs:L71:C020
// /// Originally-empty selections (cursors) are dropped before trimming.

// helix.rs:L130:C021
// /// Returns column 0 of the document's first line, imitating `gg` in Helix.

// helix.rs:L131:C022
// ///

// helix.rs:L132:C023
// /// With a count, Helix treats it as a (1-based) line number, so a count of `n`

// helix.rs:L133:C024
// /// targets buffer row `n - 1`, clamped to the last line.

// helix.rs:L142:C025
// /// Returns column 0 of the document's last line, imitating `ge` in Helix.

// helix.rs:L143:C026
// ///

// helix.rs:L144:C027
// /// Helix ignores any count for `ge`, so it is not taken here.

// helix.rs:L179:C028
// // our motions assume the current character is after the cursor,

// helix.rs:L180:C029
// // but in (forward) visual mode the current character is just

// helix.rs:L181:C030
// // before the end of the selection.

// helix.rs:L191:C031
// // EndOfLine positions after the last character, but in

// helix.rs:L192:C032
// // helix visual mode we want the selection to end ON the

// helix.rs:L193:C033
// // last character. Adjust left here so the subsequent

// helix.rs:L194:C034
// // right-expansion (below) includes the last char without

// helix.rs:L195:C035
// // spilling into the newline.

// helix.rs:L208:C036
// // Going to next word start is special cased

// helix.rs:L209:C037
// // since Vim differs from Helix in that motion

// helix.rs:L210:C038
// // Vim: `w` goes to the first character of a word

// helix.rs:L211:C039
// // Helix: `w` goes to the character before a word

// helix.rs:L243:C040
// // ensure the current character is included in the selection.

// helix.rs:L250:C041
// // vim always ensures the anchor character stays selected.

// helix.rs:L251:C042
// // if our selection has reversed, we need to move the opposite end

// helix.rs:L252:C043
// // to ensure the anchor is still selected.

// helix.rs:L263:C044
// /// Updates all selections based on where the cursors are.

// helix.rs:L269:C045
// // the start of the cursor

// helix.rs:L336:C046
// // The original cursor was one character wide,

// helix.rs:L337:C047
// // but the search starts from the left side of it,

// helix.rs:L338:C048
// // so to include that space the selection must end one character to the right.

// helix.rs:L415:C049
// /// When `reversed` is true (used with `helix_find_range_backward`), the

// helix.rs:L416:C050
// /// `left` and `right` characters are yielded in reverse text order, so the

// helix.rs:L417:C051
// /// camelCase transition check must be flipped accordingly.

// helix.rs:L440:C052
// /// When `reversed` is true (used with `helix_find_range_backward`), the

// helix.rs:L441:C053
// /// `left` and `right` characters are yielded in reverse text order, so the

// helix.rs:L442:C054
// /// camelCase transition check must be flipped accordingly.

// helix.rs:L489:C055
// // The subword motions implementation is based off of the same

// helix.rs:L490:C056
// // commands present in Helix itself, namely:

// helix.rs:L491:C057
// //

// helix.rs:L492:C058
// // * `move_next_sub_word_start`

// helix.rs:L493:C059
// // * `move_next_sub_word_end`

// helix.rs:L494:C060
// // * `move_prev_sub_word_start`

// helix.rs:L495:C061
// // * `move_prev_sub_word_end`

// helix.rs:L532:C062
// // In Helix mode, EndOfLine should position cursor ON the last character,

// helix.rs:L533:C063
// // not after it. We therefore need special handling for it.

// helix.rs:L549:C064
// // Move left by one character to position on the last character

// helix.rs:L599:C065
// // The original cursor was one character wide,

// helix.rs:L600:C066
// // but the search started from the left side of it,

// helix.rs:L601:C067
// // so to include that space the selection must end one character to the right.

// helix.rs:L618:C068
// // If no selection, expand to current character (like 'v' does)

// helix.rs:L639:C069
// // Yank the selection(s)

// helix.rs:L649:C070
// // Drop back to normal mode after yanking

// helix.rs:L658:C071
// // In helix normal mode, move cursor to start of selection and collapse

// helix.rs:L765:C072
// /// Helix-specific implementation of `shift-a` that accounts for Helix's

// helix.rs:L766:C073
// /// selection model, where selecting a line with `x` creates a selection

// helix.rs:L767:C074
// /// from column 0 of the current row to column 0 of the next row, so the

// helix.rs:L768:C075
// /// default [`vim::normal::InsertEndOfLine`] would move the cursor to the

// helix.rs:L769:C076
// /// end of the wrong line.

// helix.rs:L793:C077
// /// Replace each selection with the contents of the default

// helix.rs:L794:C078
// /// register (or an explicitly selected register)

// helix.rs:L887:C079
// // Restore selections based on original info

// helix.rs:L949:C080
// // Start always goes to column 0 of the first selected line

// helix.rs:L953:C081
// // Check if cursor is on empty line by checking first character

// helix.rs:L1050:C082
// // All selections were empty or entirely whitespace. Match Helix's

// helix.rs:L1051:C083
// // fallback: `collapse_selection` followed by `keep_primary_selection`.

// helix.rs:L1052:C084
// // Take the newest selection and collapse it to a one-char cursor at

// helix.rs:L1053:C085
// // the head (head - 1 for a forward, non-empty selection; head as-is

// helix.rs:L1054:C086
// // otherwise).

// helix.rs:L1091:C087
// // If the selection starts and ends on a newline, we exclude the last one.

// helix.rs:L1208:C088
// // Vim normal mode treats jump-to-word as a cursor motion, while Helix

// helix.rs:L1209:C089
// // normal mode treats the cursor as a single-character selection.

// helix.rs:L1211:C090
// // Vim visual mode extends like a motion, so the cursor stops at the

// helix.rs:L1212:C091
// // same word boundary as normal mode instead of selecting the word.

// helix.rs:L1275:C092
// // Get the primary cursor position for alternating forward/backward labeling

// helix.rs:L1342:C093
// // First pass: collect all word candidates without assigning labels

// helix.rs:L1351:C094
// // Now assign labels and build UI data

// helix.rs:L1379:C095
// // Monospace fonts: the label always matches the width of the first two characters,

// helix.rs:L1380:C096
// // so no per-word measurement is needed.

// helix.rs:L1381:C097
// // Proportional fonts: a label like "mw" can be wider than a short word like "if",

// helix.rs:L1382:C098
// // so we hide enough of the word (and possibly trailing whitespace) to make room,

// helix.rs:L1383:C099
// // or shift the label left into preceding whitespace.

// helix.rs:L1465:C100
// // Handle word at end of buffer

// helix.rs:L1528:C101
// // word_end is exclusive, so points at the following delimiter should not skip the word.

// helix.rs:L1549:C102
// /// Interleave candidates so forward targets get even label indices (aa, ac, ae...)

// helix.rs:L1550:C103
// /// and backward targets get odd indices (ab, ad, af...), matching Helix's algorithm.

// helix.rs:L1551:C104
// /// This keeps the earliest label assignments close to the cursor in both directions.

// helix.rs:L1628:C105
// /// Fit a jump label over a word in a proportional font.

// helix.rs:L1629:C106
// ///

// helix.rs:L1630:C107
// /// Prefer fitting within the word itself, using available whitespace to the left

// helix.rs:L1631:C108
// /// before consuming trailing whitespace after the word. If the label still cannot

// helix.rs:L1632:C109
// /// fit cleanly, allow a small amount of scaling.

// helix.rs:L1676:C110
// // Jump candidates always contain at least two word characters, and the initial

// helix.rs:L1677:C111
// // scan above always measures through that second character before we read the width.

// helix.rs:L1740:C112
// // Between tokens leave a small gap so the label doesn't touch the previous word;

// helix.rs:L1741:C113
// // for line-leading indentation the full width is safe.

// helix.rs:L1789:C114
// // Keep at least one whitespace character visible so adjacent labels

// helix.rs:L1790:C115
// // remain visually separated.

// helix.rs:L1795:C116
// // Next token is punctuation or end-of-range — safe to hide all whitespace.

// helix.rs:L1822:C117
// /// A word candidate for jump labels, before label assignment.
