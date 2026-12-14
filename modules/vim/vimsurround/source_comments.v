// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comment tokens from the pinned Rust production source.
module vimsurround

// Rust source line 13
/// A char-based surround pair definition.
// Rust source line 14
/// Single source of truth for all supported surround pairs.
// Rust source line 51
/// All supported surround pairs - single source of truth.
// Rust source line 63
/// Bracket-only pairs for AnyBrackets matching.
// Rust source line 71
/// Quote-only pairs for AnyQuotes matching.
// Rust source line 124
// The Motion::CurrentLine operation will contain the newline of the current line and leading/trailing whitespace
// Rust source line 189
// only legitimate surrounds can be removed
// Rust source line 214
// If the current parenthesis object is single-line,
// Rust source line 215
// then we need to filter whether it is the current line or not
// Rust source line 224
// This is a bit cumbersome, and it is written to deal with some special cases, as shown below
// Rust source line 225
// hello«ˇ  "hello in a word"  »again.
// Rust source line 226
// Sometimes the expand_selection will not be matched at both ends, and there will be extra spaces
// Rust source line 227
// In order to be able to accurately match and replace in this case, some cumbersome methods are used
// Rust source line 295
// A single space should be added if the new surround is a
// Rust source line 296
// bracket and not a quote (pair.start != pair.end) and if
// Rust source line 297
// the bracket used is the opening bracket.
// Rust source line 301
// Space should be preserved if either the surrounding
// Rust source line 302
// characters being updated are quotes
// Rust source line 303
// (will_replace_pair.start == will_replace_pair.end) or if
// Rust source line 304
// the bracket used in the command is not an opening
// Rust source line 305
// bracket.
// Rust source line 312
// Collect (open_offset, close_offset) pairs to replace from the
// Rust source line 313
// pre-computed anchors stored during check_and_move_to_valid_bracket_pair.
// Rust source line 333
// skip the bracket itself
// Rust source line 391
/// **Only intended for use by the `cs` (change surrounds) operator.**
// Rust source line 392
///
// Rust source line 393
/// For each cursor, checks whether it is surrounded by a valid bracket pair for the given
// Rust source line 394
/// object. Moves each cursor to the opening bracket of its found pair, and returns a
// Rust source line 395
/// `Vec<Option<(Anchor, Anchor)>>` with one entry per selection containing the pre-computed
// Rust source line 396
/// open and close bracket positions.
// Rust source line 397
///
// Rust source line 398
/// Storing these anchors avoids re-running the bracket search from the moved cursor position,
// Rust source line 399
/// which can misidentify the opening bracket for symmetric quote characters when the same
// Rust source line 400
/// character appears earlier on the line (e.g. `I'm 'good'`).
// Rust source line 401
///
// Rust source line 402
/// Returns an empty `Vec` if no valid pair was found for any cursor.
// Rust source line 493
// If we're dealing with `AnyBrackets`, which can map to multiple bracket
// Rust source line 494
// pairs, we'll need to first determine which `BracketPair` to target.
// Rust source line 495
// As such, we keep track of the smallest range size, so that in cases
// Rust source line 496
// like `({ name: "John" })` if the cursor is inside the curly brackets,
// Rust source line 497
// we target the curly brackets instead of the parentheses.
// Rust source line 504
// Even if there's multiple cursors, we'll simply rely on the first one
// Rust source line 505
// to understand what bracket pair to map to. I believe we could, if
// Rust source line 506
// worth it, go one step above and have a `BracketPair` per selection, so
// Rust source line 507
// that `AnyBracket` could work in situations where the transformation
// Rust source line 508
// below could be done.
// Rust source line 509
//
// Rust source line 510
// ```
// Rust source line 511
// (< name:ˇ'Zed' >)
// Rust source line 512
// <[ name:ˇ'DeltaDB' ]>
// Rust source line 513
// ```
// Rust source line 514
//
// Rust source line 515
// After using `csb{`:
// Rust source line 516
//
// Rust source line 517
// ```
// Rust source line 518
// (ˇ{ name:'Zed' })
// Rust source line 519
// <ˇ{ name:'DeltaDB' }>
// Rust source line 520
// ```
// Rust source line 557
// For now, only primary selection is used to select the bracket/quote pair. It might be weird
// Rust source line 558
// if multi-select resulted in different quote kinds being replaced for different selections.
// Rust source line 559
// any_pair uses the same logic, so this should be consistent across {Any,Mini}{Quotes,Brackets}
// Rust source line 572
/// Convert an Object to its corresponding SurroundPair.
// Rust source line 605
/// Resolve a character (including Vim aliases) to its surround pair.
// Rust source line 606
/// Returns None for 'm' (match nearest) or unknown chars.
// Rust source line 619
/// Get a BracketPair for the given string, with fallback for unknown chars.
// Rust source line 620
/// For vim surround operations that accept any character as a surround.
// Rust source line 635
/// Resolve a character to its surround pair using Helix semantics (no Vim aliases).
// Rust source line 636
/// Returns None only for 'm' (match nearest). Unknown chars map to symmetric pairs.
// Rust source line 644
/// Get a BracketPair for the given string in Helix mode (literal, symmetric fallback).
