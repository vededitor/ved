// SPDX-License-Identifier: GPL-3.0-or-later
module ropechunk

// Exact production comments; translated explanations appear beside the V logic.
// Rust source line 18
/// If bit[i] is set, then the character at index i is the start of a UTF-8 character in the
// Rust source line 19
/// text.
// Rust source line 21
/// The number of set bits is the number of UTF-16 code units it would take to represent the
// Rust source line 22
/// text.
// Rust source line 23
///
// Rust source line 24
/// Bit[i] is set if text[i] is the start of a UTF-8 character. If the character would
// Rust source line 25
/// take two UTF-16 code units, then bit[i+1] is also set. (Rust chars never take more
// Rust source line 26
/// than two UTF-16 code units.)
// Rust source line 28
/// If bit[i] is set, then the character at index i is an ascii newline.
// Rust source line 30
/// If bit[i] is set, then the character at index i is an ascii tab.
// Rust source line 79
// b >= 240 when we are at the first byte of the 4 byte encoded
// Rust source line 80
// utf-8 code point (U+010000 or greater) it means that it would
// Rust source line 81
// be encoded as two 16-bit code units in utf-16
// Rust source line 333
/// Get length in bytes
// Rust source line 339
/// Get length in UTF-16 code units
// Rust source line 345
/// Get point representing number of lines and length of last line
// Rust source line 353
/// Get number of chars in first line
// Rust source line 359
/// Get number of chars in last line
// Rust source line 365
/// Get number of UTF-16 code units in last line
// Rust source line 371
/// Get the longest row in the chunk and its length in characters.
// Rust source line 372
/// Calculate the total number of characters in the chunk along the way.
// Rust source line 708
// Since tabs are 1 byte the tab offset is the same as the byte offset
// Rust source line 713
// Remove the tab we've just seen
// Rust source line 720
/// Finds the n-th bit that is set to 1.
// Rust source line 746
// find the character
// Rust source line 748
// `char_start` must be less than len and a char boundary
// Rust source line 770
// find the character
// Rust source line 772
// `char_start` must be less than len and a char boundary
// Rust source line 788
// Parallel bit count intermediates
// Rust source line 794
// Branchless select
