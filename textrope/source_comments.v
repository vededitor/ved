// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger from pinned crates/rope/src/rope.rs.
module textrope

// Rust rope.rs:35
// /// Checks that `index`-th byte is the first byte in a UTF-8 code point

// Rust rope.rs:36
// /// sequence or the end of the string.

// Rust rope.rs:37
// ///

// Rust rope.rs:38
// /// The start and end of the string (when `index == self.len()`) are

// Rust rope.rs:39
// /// considered to be boundaries.

// Rust rope.rs:40
// ///

// Rust rope.rs:41
// /// Returns `false` if `index` is greater than `self.len()`.

// Rust rope.rs:141
// // This would be more efficient with a forward advance after the first, but it's fine.

// Rust rope.rs:180
// // We accommodate for NUM_CHUNKS chunks of size MAX_BASE

// Rust rope.rs:181
// // but given the chunk boundary can land within a character

// Rust rope.rs:182
// // we need to accommodate for the worst case where every chunk gets cut short by up to 4 bytes

// Rust rope.rs:186
// // 16 is enough as otherwise we will hit the branch above

// Rust rope.rs:204
// /// A copy of `push` specialized for working with large quantities of text.

// Rust rope.rs:206
// // To avoid frequent reallocs when loading large swaths of file contents,

// Rust rope.rs:207
// // we estimate worst-case `new_chunks` capacity;

// Rust rope.rs:208
// // Chunk is a fixed-capacity buffer. If a character falls on

// Rust rope.rs:209
// // chunk boundary, we push it off to the following chunk (thus leaving a small bit of capacity unfilled in current chunk).

// Rust rope.rs:210
// // Worst-case chunk count when loading a file is then a case where every chunk ends up with that unused capacity.

// Rust rope.rs:211
// // Since we're working with UTF-8, each character is at most 4 bytes wide. It follows then that the worst case is where

// Rust rope.rs:212
// // a chunk ends with 3 bytes of a 4-byte character. These 3 bytes end up being stored in the following chunk, thus wasting

// Rust rope.rs:213
// // 3 bytes of storage in current chunk.

// Rust rope.rs:214
// // For example, a 1024-byte string can occupy between 32 (full ASCII, 1024/32) and 36 (full 4-byte UTF-8, 1024 / 29 rounded up) chunks.

// Rust rope.rs:217
// // We also round up the capacity up by one, for a good measure; we *really* don't want to realloc here, as we assume that the # of characters

// Rust rope.rs:218
// // we're working with there is large.

// Rust rope.rs:301
// // Ensure all chunks except maybe the last one are not underflowing.

// Rust rope.rs:302
// // Allow some wiggle room for multibyte characters at chunk boundaries.

// Rust rope.rs:787
// /// A slice of text up to 128 bytes in size

// Rust rope.rs:789
// /// Bitmap of character locations in text. LSB ordered

// Rust rope.rs:791
// /// Bitmap of tab locations in text. LSB ordered

// Rust rope.rs:793
// /// Bitmap of newlines location in text. LSB ordered

// Rust rope.rs:868
// /// Moves this cursor to the start of the next line in the rope.

// Rust rope.rs:869
// ///

// Rust rope.rs:870
// /// This method advances the cursor to the beginning of the next line.

// Rust rope.rs:871
// /// If the cursor is already at the end of the rope, this method does nothing.

// Rust rope.rs:872
// /// Reversed chunks iterators are not currently supported and will panic.

// Rust rope.rs:873
// ///

// Rust rope.rs:874
// /// Returns `true` if the cursor was successfully moved to the next line start,

// Rust rope.rs:875
// /// or `false` if the cursor was already at the end of the rope.

// Rust rope.rs:910
// /// Move this cursor to the preceding position in the rope that starts a new line.

// Rust rope.rs:911
// /// Reversed chunks iterators are not currently supported and will panic.

// Rust rope.rs:912
// ///

// Rust rope.rs:913
// /// If this cursor is not on the start of a line, it will be moved to the start of

// Rust rope.rs:914
// /// its current line. Otherwise it will be moved to the start of the previous line.

// Rust rope.rs:915
// /// It updates the cursor's position and returns true if a previous line was found,

// Rust rope.rs:916
// /// or false if the cursor was already at the start of the rope.

// Rust rope.rs:969
// /// Unlike `peek`, this can return bytes starting or ending inside a UTF-8 character.

// Rust rope.rs:970
// /// The initial offset passed to `new` must still be a character boundary.

// Rust rope.rs:996
// /// Returns bitmaps that represent character positions and tab positions

// Rust rope.rs:1002
// // Shift the tabs to align with our slice window

// Rust rope.rs:1063
// /// text, chars bitmap, tabs bitmap

// Rust rope.rs:1278
// /// Summary of a string of text.

// Rust rope.rs:1281
// /// Length in bytes.

// Rust rope.rs:1283
// /// Length in UTF-8.

// Rust rope.rs:1285
// /// Length in UTF-16 code units

// Rust rope.rs:1287
// /// A point representing the number of lines and the length of the last line.

// Rust rope.rs:1288
// ///

// Rust rope.rs:1289
// /// In other words, it marks the point after the last byte in the text, (if

// Rust rope.rs:1290
// /// EOF was a character, this would be its position).

// Rust rope.rs:1292
// /// How many `char`s are in the first line

// Rust rope.rs:1294
// /// How many `char`s are in the last line

// Rust rope.rs:1296
// /// How many UTF-16 code units are in the last line

// Rust rope.rs:1298
// /// The row idx of the longest row

// Rust rope.rs:1300
// /// How many `char`s are in the longest row

// Rust rope.rs:1581
// /// A pair of text dimensions in which only the first dimension is used for comparison,

// Rust rope.rs:1582
// /// but both dimensions are updated during addition and subtraction.
