module vimincrement

// Original Rust production comments, with exact source-line attribution.
// Rust line 12
/// Increments the number under the cursor or toggles boolean values.
// Rust line 21
/// Decrements the number under the cursor or toggles boolean values.
// Rust line 217
// Backward scan to find the start of the number, but stop at start_offset.
// Rust line 218
// We track `offset` as the start position of the current character. Initialize
// Rust line 219
// to `next_offset` and decrement at the start of each iteration so that `offset`
// Rust line 220
// always lands on a valid character boundary (not in the middle of a multibyte char).
// Rust line 225
// Search boundaries
// Rust line 230
// vim's ctrl-a/ctrl-x operate on the number at or after the cursor and
// Rust line 231
// do not require it to be whitespace-separated. Stop the backward scan
// Rust line 232
// at a '-' so we keep the number the cursor is on (e.g. `05` in
// Rust line 233
// `2025-05-10`) instead of scanning past the '-' to an earlier number on
// Rust line 234
// the line. vim folds a leading '-' into the number, making it negative.
// Rust line 239
// Avoid the influence of hexadecimal letters
// Rust line 246
// Used to determine if the initial character is a number.
// Rust line 257
// The backward scan breaks on whitespace, including newlines. Without this
// Rust line 258
// skip, the forward scan would start on the newline and immediately break
// Rust line 259
// (since it also breaks on newlines), finding nothing on the current line.
// Rust line 276
// stop at end of selection
// Rust line 296
// vim treats '.' as a separator, not a decimal point: ctrl-a/ctrl-x
// Rust line 297
// act on the whole digit run, not a float. So when the cursor is on
// Rust line 298
// the current number, terminate the match at the dot regardless of
// Rust line 299
// what follows it, so `ˇ1. item` and version strings like `0.8ˇ1.46`
// Rust line 300
// (-> `0.82.46`) both increment the number under the cursor. When the
// Rust line 301
// cursor is past the number (`111.ˇ.2`), `on_number` is false and we
// Rust line 302
// still reset so the forward scan finds the number after the dots.
// Rust line 334
// End of matching
// Rust line 340
// To match the next word
// Rust line 407
// Upper case
// Rust line 410
// Title case
