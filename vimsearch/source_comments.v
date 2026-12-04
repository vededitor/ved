// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

// Exact production Rust comment ledger; adjacent translated logic retains the
// explanatory comments as well. Inline test-module comments are excluded.

// Rust source line 19
/// Moves to the next search match.

// Rust source line 32
/// Moves to the previous search match.

// Rust source line 45
/// Searches for the word under the cursor without moving.

// Rust source line 58
/// Searches for the word under the cursor without moving (backwards).

// Rust source line 71
/// Initiates a search operation with the specified parameters.

// Rust source line 82
/// Executes a find command to search for patterns in the buffer.

// Rust source line 91
/// Executes a search and replace command within the specified range.

// Rust source line 112
/// Submits the current search query.

// Rust source line 114
/// Moves to the next search match.

// Rust source line 116
/// Moves to the previous search match.

// Rust source line 296
// hook into the existing to clear out any vim search state on cmd+f or edit -> find.

// Rust source line 298
// Preserve the current mode when resetting search state

// Rust source line 354
// If the active editor has changed during a search, don't panic.

// Rust source line 465
// A selection, such as a visual one, is used as the query

// Rust source line 466
// as is.

// Rust source line 467
// Returning `None` leaves that to the search bar's

// Rust source line 468
// `query_suggestion` further down.

// Rust source line 473
// Like vim, search for the first word at or after the cursor

// Rust source line 474
// on its line, falling back to the first run of punctuation

// Rust source line 475
// when no word follows. The scan only locates the first

// Rust source line 476
// character of that run, `surrounding_word` then expands it

// Rust source line 477
// in both directions.

// Rust source line 478
//

// Rust source line 479
// The offsets stored are the ones right after the character

// Rust source line 480
// rather than before it because, at a boundary,

// Rust source line 481
// `surrounding_word` picks the higher kind of its two

// Rust source line 482
// neighbors, so from the start of `(` in `function_call(` it

// Rust source line 483
// would return `function_call` instead of `(`.

// Rust source line 493
// A word always wins over punctuation, so the scan

// Rust source line 494
// can stop at the first one. Punctuation can't stop

// Rust source line 495
// it, since a word may still follow.

// Rust source line 510
// When the run starts to the right of the cursor, vim jumps

// Rust source line 511
// past that occurrence instead of to it.

// Rust source line 512
// As such, we move the cursor onto it first as that makes the

// Rust source line 513
// search treat it as the current match and we avoid scrolling

// Rust source line 514
// as the search will deal with that already.

// Rust source line 697
// Fallback: no explicit i/I flags and smartcase disabled;

// Rust source line 698
// use global editor.search.case_sensitive.

// Rust source line 705
// gdefault inverts the behavior of the 'g' flag.

// Rust source line 753
// Disable the `ONE_MATCH_PER_LINE` search option when finished, as

// Rust source line 754
// this is not properly supported outside of vim mode, and

// Rust source line 755
// not disabling it makes the "Replace All Matches" button

// Rust source line 756
// actually replace only the first match on each line.

// Rust source line 766
// convert a vim query into something more usable by zed.

// Rust source line 767
// we don't attempt to fully convert between the two regex syntaxes,

// Rust source line 768
// but we do flip \( and \) to ( and ) (and vice-versa) in the pattern,

// Rust source line 769
// convert \+, \{ and \} to +, { and } in the pattern,

// Rust source line 770
// convert \0..\9 to $0..$9 in the replacement so that common idioms work,

// Rust source line 771
// and escape literal `$` to `$$` in the replacement so vim's literal `$`

// Rust source line 772
// is not interpreted as a Rust regex capture-group reference.

// Rust source line 785
// 0 - parsing search

// Rust source line 786
// 1 - parsing replacement

// Rust source line 787
// 2 - parsing flags

// Rust source line 796
// Second '$' escapes by fallthrough

// Rust source line 798
// Vim's default regex syntax escapes grouping and repetition operators,

// Rust source line 799
// while Zed's regex syntax uses them unescaped.

// Rust source line 818
// escape unescaped parens

// Rust source line 822
// '$' is not special in the replacement clause,

// Rust source line 823
// so we also escape here.
