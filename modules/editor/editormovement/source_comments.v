// SPDX-License-Identifier: GPL-3.0-or-later
// Complete original production comment corpus; adjacent annotations supplement it.
module editormovement

// Rust source line 1
// //! Movement module contains helper functions for calculating intended position

// Rust source line 2
// //! in editor given a given motion (e.g. it handles converting a "move left" command into coordinates in editor). It is exposed mostly for use by vim crate.

// Rust source line 17
// /// Defines search strategy for items in `movement` module.

// Rust source line 18
// /// `FindRange::SingeLine` only looks for a match on a single line at a time, whereas

// Rust source line 19
// /// `FindRange::MultiLine` keeps going until the end of a string.

// Rust source line 26
// /// TextLayoutDetails encompasses everything we need to move vertically

// Rust source line 27
// /// taking into account variable width characters.

// Rust source line 37
// /// Returns a column to the left of the current point, wrapping

// Rust source line 38
// /// to the previous line if that point is at the start of line.

// Rust source line 49
// /// Returns a column to the left of the current point, doing nothing if

// Rust source line 50
// /// that point is already at the start of line.

// Rust source line 55
// // If the current sofr_wrap mode is used, the column corresponding to the display is 0,

// Rust source line 56
// //  which does not necessarily mean that the actual beginning of a paragraph

// Rust source line 64
// /// Returns a column to the right of the current point, wrapping

// Rust source line 65
// /// to the next line if that point is at the end of line.

// Rust source line 76
// /// Returns a column to the right of the current point, not performing any wrapping

// Rust source line 77
// /// if that point is already at the end of line.

// Rust source line 83
// /// Returns a display point for the preceding displayed line (which might be a soft-wrapped line).

// Rust source line 101
// /// Returns a display point for the next displayed line (which might be a soft-wrapped line).

// Rust source line 192
// /// Returns a position of the start of line.

// Rust source line 193
// ///

// Rust source line 194
// /// It's always going to be the start of a logical line.

// Rust source line 195
// /// If you want to stop at last indented position or soft boundaries,

// Rust source line 196
// /// use [`indented_line_beginning`] instead.

// Rust source line 201
// /// Returns the last indented position or the start of a given line.

// Rust source line 202
// ///

// Rust source line 203
// /// If `stop_at_soft_boundaries` is true, the returned [`DisplayPoint`] is that of a

// Rust source line 204
// /// displayed line (e.g. if there's soft wrap it's gonna be returned),

// Rust source line 205
// /// otherwise it's always going to be a start of a logical line.

// Rust source line 233
// /// Returns a position of the end of line.

// Rust source line 234
// ///

// Rust source line 235
// /// If `stop_at_soft_boundaries` is true, the returned position is that of the

// Rust source line 236
// /// displayed line (e.g. it could actually be in the middle of a text line if that line is soft-wrapped).

// Rust source line 237
// /// Otherwise it's always going to be the end of a logical line.

// Rust source line 254
// /// Returns a position of the previous word boundary, where a word character is defined as either

// Rust source line 255
// /// uppercase letter, lowercase letter, '_' character or language-specific word character (like '-' in CSS).

// Rust source line 282
// /// Returns a position of the previous word boundary, where a word character is defined as either

// Rust source line 283
// /// uppercase letter, lowercase letter, '_' character, language-specific word character (like '-' in CSS) or newline.

// Rust source line 295
// /// Text movements are too greedy, making deletions too greedy too.

// Rust source line 296
// /// Makes deletions more ergonomic by potentially reducing the deletion range based on its text contents:

// Rust source line 297
// /// * whitespace sequences with length >= 2 stop the deletion after removal (despite movement jumping over the word behind the whitespaces)

// Rust source line 298
// /// * brackets stop the deletion after removal (despite movement currently not accounting for these and jumping over)

// Rust source line 397
// /// Returns a position of the previous subword boundary, where a subword is defined as a run of

// Rust source line 398
// /// word characters of the same "subkind" - where subcharacter kinds are '_' character,

// Rust source line 399
// /// lowerspace characters and uppercase characters.

// Rust source line 409
// /// Returns a position of the previous subword boundary, where a subword is defined as a run of

// Rust source line 410
// /// word characters of the same "subkind" - where subcharacter kinds are '_' character,

// Rust source line 411
// /// lowerspace characters and uppercase characters or newline.

// Rust source line 433
// /// Returns a position of the next word boundary, where a word character is defined as either

// Rust source line 434
// /// uppercase letter, lowercase letter, '_' character or language-specific word character (like '-' in CSS).

// Rust source line 460
// /// Returns a position of the next word boundary, where a word character is defined as either

// Rust source line 461
// /// uppercase letter, lowercase letter, '_' character, language-specific word character (like '-' in CSS) or newline.

// Rust source line 478
// /// Returns a position of the next subword boundary, where a subword is defined as a run of

// Rust source line 479
// /// word characters of the same "subkind" - where subcharacter kinds are '_' character,

// Rust source line 480
// /// lowerspace characters and uppercase characters.

// Rust source line 490
// /// Returns a position of the next subword boundary, where a subword is defined as a run of

// Rust source line 491
// /// word characters of the same "subkind" - where subcharacter kinds are '_' character,

// Rust source line 492
// /// lowerspace characters and uppercase characters or newline.

// Rust source line 516
// /// Returns true if the transition from `left` to `right` is a subword boundary,

// Rust source line 517
// /// such as case changes, underscores, or dashes. Does not include word boundaries like whitespace.

// Rust source line 525
// /// Returns a position of the start of the current paragraph, where a paragraph

// Rust source line 526
// /// is defined as a run of non-blank lines.

// Rust source line 554
// /// Returns a position of the end of the current paragraph, where a paragraph

// Rust source line 555
// /// is defined as a run of non-blank lines.

// Rust source line 583
// /// Returns whether `row` is part of a comment paragraph: a line whose first

// Rust source line 584
// /// non-whitespace character lies within a comment scope and which contains at

// Rust source line 585
// /// least one alphanumeric character.

// Rust source line 586
// ///

// Rust source line 587
// /// This intentionally excludes:

// Rust source line 588
// /// - blank lines and code lines,

// Rust source line 589
// /// - end-of-line comments preceded by code (the first non-whitespace character

// Rust source line 590
// ///   is then code, not a comment),

// Rust source line 591
// /// - "blank"/divider comment lines such as a bare `//` or `// -----` (no

// Rust source line 592
// ///   alphanumeric content), which act as paragraph separators.

// Rust source line 616
// /// Returns the position of the first non-whitespace character of the next or

// Rust source line 617
// /// previous comment paragraph, relative to `from`.

// Rust source line 618
// ///

// Rust source line 619
// /// A comment paragraph is a run of consecutive comment lines (see

// Rust source line 620
// /// [`is_comment_paragraph_line`]); paragraphs are separated by blank lines, code

// Rust source line 621
// /// lines, and blank/divider comment lines. If no such paragraph exists in the

// Rust source line 622
// /// requested direction, `from` is returned unchanged.

// Rust source line 623
// ///

// Rust source line 624
// /// Both directions always move to a *different* paragraph than the one the

// Rust source line 625
// /// caret is in: when the caret is inside a comment paragraph, the entire

// Rust source line 626
// /// current paragraph is skipped, so `Prev` lands on the previous paragraph's

// Rust source line 627
// /// start rather than the current paragraph's own start.

// Rust source line 650
// // If the caret is within a comment paragraph, skip over the whole

// Rust source line 651
// // current paragraph so we land on the *previous* paragraph rather

// Rust source line 652
// // than stopping at the current paragraph's own start.

// Rust source line 759
// /// Scans for a boundary preceding the given start point `from` until a boundary is found,

// Rust source line 760
// /// indicated by the given predicate returning true.

// Rust source line 761
// /// The predicate is called with the character to the left and right of the candidate boundary location.

// Rust source line 762
// /// If FindRange::SingleLine is specified and no boundary is found before the start of the current line, the start of the current line will be returned.

// Rust source line 789
// /// Scans for a boundary preceding the given start point `from` until a boundary is found,

// Rust source line 790
// /// indicated by the given predicate returning true.

// Rust source line 791
// /// The predicate is called with the character to the left and right of the candidate boundary location.

// Rust source line 792
// /// If FindRange::SingleLine is specified and no boundary is found before the start of the current line, the start of the current line will be returned.

// Rust source line 808
// /// Scans for a boundary following the given start point until a boundary is found, indicated by the

// Rust source line 809
// /// given predicate returning true. The predicate is called with the character to the left and right

// Rust source line 810
// /// of the candidate boundary location, and will be called with `\n` characters indicating the start

// Rust source line 811
// /// or end of a line. The function supports optionally returning the point just before the boundary

// Rust source line 812
// /// is found via return_point_before_boundary.

// Rust source line 857
// // Skip newlines

// Rust source line 868
// // Find the boundary

// Rust source line 893
// /// Finds the location of a boundary

// Rust source line 905
// // Skip newlines

// Rust source line 916
// // Find the boundary

// Rust source line 961
// /// Returns an iterator over the characters following a given offset in the [`DisplaySnapshot`].

// Rust source line 962
// /// The returned value also contains a range of the start/end of a returned character in

// Rust source line 963
// /// the [`DisplaySnapshot`]. The offsets are relative to the start of a buffer.

// Rust source line 975
// /// Returns a reverse iterator over the characters following a given offset in the [`DisplaySnapshot`].

// Rust source line 976
// /// The returned value also contains a range of the start/end of a returned character in

// Rust source line 977
// /// the [`DisplaySnapshot`]. The offsets are relative to the start of a buffer.

// Rust source line 991
// /// Returns a list of lines (represented as a [`DisplayPoint`] range) contained

// Rust source line 992
// /// within a passed range.

// Rust source line 993
// ///

// Rust source line 994
// /// The line ranges are **always* going to be in bounds of a requested range, which means that

// Rust source line 995
// /// the first and the last lines might not necessarily represent the

// Rust source line 996
// /// full range of a logical line (as their `.start`/`.end` values are clipped to those of a passed in range).

// Rust source line 1004
// // Loop over all the covered rows until the one containing the range end

// Rust source line 1017
// // Add the final range from the start of the last end to the original range end.
