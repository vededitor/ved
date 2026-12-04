// SPDX-License-Identifier: GPL-3.0-or-later
module streamingfuzzymatcher

// Indexed upstream commentary; V logic preserves these contracts.

// streaming_fuzzy_matcher.rs:7
// // Two matches are enough to prove ambiguity, so stop scanning early; exact

// streaming_fuzzy_matcher.rs:8
// // matches are byte-identical and can't be ranked.

// streaming_fuzzy_matcher.rs:11
// /// A streaming fuzzy matcher that can process text chunks incrementally

// streaming_fuzzy_matcher.rs:12
// /// and return the best match found so far at each step.

// streaming_fuzzy_matcher.rs:21
// /// Collected on the first fuzzy pass, which a query that matches exactly

// streaming_fuzzy_matcher.rs:22
// /// before completing a line never reaches.

// streaming_fuzzy_matcher.rs:26
// /// A match candidate: the matched byte range plus the 0-based

// streaming_fuzzy_matcher.rs:27
// /// `(query_row, buffer_row)` line pairs the search aligned to produce it.

// streaming_fuzzy_matcher.rs:55
// /// Returns the query lines.

// streaming_fuzzy_matcher.rs:60
// /// Push a new chunk of text and get the best match found so far.

// streaming_fuzzy_matcher.rs:61
// ///

// streaming_fuzzy_matcher.rs:62
// /// This method accumulates text chunks and processes complete lines.

// streaming_fuzzy_matcher.rs:63
// /// Partial lines are buffered internally until a newline is received.

// streaming_fuzzy_matcher.rs:64
// ///

// streaming_fuzzy_matcher.rs:65
// /// # Returns

// streaming_fuzzy_matcher.rs:66
// ///

// streaming_fuzzy_matcher.rs:67
// /// Returns `Some(range)` if a match has been found with the accumulated

// streaming_fuzzy_matcher.rs:68
// /// query so far, or `None` if no suitable match exists yet.

// streaming_fuzzy_matcher.rs:70
// // Add the chunk to our incomplete line buffer

// streaming_fuzzy_matcher.rs:78
// // Split into lines and add to query_lines

// streaming_fuzzy_matcher.rs:96
// /// Finish processing and return the final best match(es).

// streaming_fuzzy_matcher.rs:97
// ///

// streaming_fuzzy_matcher.rs:98
// /// This processes any remaining incomplete line before returning the final

// streaming_fuzzy_matcher.rs:99
// /// match result.

// streaming_fuzzy_matcher.rs:120
// // Process any remaining incomplete line

// streaming_fuzzy_matcher.rs:130
// // Record the line and its alignment so that `query_lines`

// streaming_fuzzy_matcher.rs:131
// // and `line_pairs` stay in sync with the lines covered by

// streaming_fuzzy_matcher.rs:132
// // the returned range.

// streaming_fuzzy_matcher.rs:173
// // Process only the new query lines

// streaming_fuzzy_matcher.rs:217
// // Find all matches with the best cost

// streaming_fuzzy_matcher.rs:233
// // Find ranges for the matches

// streaming_fuzzy_matcher.rs:278
// /// Return the best match with starting position close enough to line_hint.

// streaming_fuzzy_matcher.rs:280
// // Allow line hint to be off by that many lines.

// streaming_fuzzy_matcher.rs:281
// // Higher values increase probability of applying edits to a wrong place,

// streaming_fuzzy_matcher.rs:282
// // Lower values increase edits failures and overall conversation length.

// streaming_fuzzy_matcher.rs:294
// // Multiple ambiguous matches

// streaming_fuzzy_matcher.rs:316
// // Aho-Corasick's overlapping search requires a contiguous haystack, while its

// streaming_fuzzy_matcher.rs:317
// // streaming search skips overlapping matches. KMP detects overlapping ambiguity

// streaming_fuzzy_matcher.rs:318
// // while scanning rope chunks without copying the buffer.

// streaming_fuzzy_matcher.rs:372
// /// The trimmed text of every buffer line, collected once so that each query

// streaming_fuzzy_matcher.rs:373
// /// line is compared against it without walking the rope again.

// streaming_fuzzy_matcher.rs:401
// /// A trimmed query line, prepared for comparison against many buffer lines.

// streaming_fuzzy_matcher.rs:404
// /// For each ASCII byte, a bitmap `word_count` words long of the positions

// streaming_fuzzy_matcher.rs:405
// /// in `text` that hold it. Empty when `text` is empty or isn't ASCII.

// streaming_fuzzy_matcher.rs:442
// // Rounding up keeps the lower bound returned by the early exit from

// streaming_fuzzy_matcher.rs:443
// // passing for a pair whose distance doesn't, since `1. - THRESHOLD`

// streaming_fuzzy_matcher.rs:444
// // isn't exact in binary.

// streaming_fuzzy_matcher.rs:450
// /// Computes the Levenshtein distance from a non-empty ASCII `text` to an

// streaming_fuzzy_matcher.rs:451
// /// ASCII `other` with Myers' bit-vector algorithm in Hyyrö's block

// streaming_fuzzy_matcher.rs:452
// /// formulation. One step per byte of `other` advances a whole column of

// streaming_fuzzy_matcher.rs:453
// /// the distance matrix, 64 rows per word, by tracking only the +1/-1

// streaming_fuzzy_matcher.rs:454
// /// differences between adjacent cells.

// streaming_fuzzy_matcher.rs:455
// ///

// streaming_fuzzy_matcher.rs:456
// /// Each remaining byte lowers the distance by at most one, so this stops

// streaming_fuzzy_matcher.rs:457
// /// and returns a lower bound once the result must exceed `max_distance`.
