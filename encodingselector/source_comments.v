// SPDX-License-Identifier: GPL-3.0-or-later
module encodingselector

// Original production comments from the pinned Rust source. Adapted explanations
// accompany the corresponding V logic; this ledger preserves exact provenance.

// Rust source line 21
/// Toggles the encoding selector modal.

// Rust source line 161
// Unicode

// Rust source line 165
// Japanese

// Rust source line 169
// Chinese

// Rust source line 173
// Korean

// Rust source line 175
// Windows / Single Byte Series

// Rust source line 176
// Western (ISO-8859-1 unified)

// Rust source line 177
// Central European

// Rust source line 178
// Cyrillic

// Rust source line 179
// Greek

// Rust source line 180
// Turkish (ISO-8859-9 unified)

// Rust source line 181
// Hebrew

// Rust source line 182
// Arabic

// Rust source line 183
// Baltic

// Rust source line 184
// Vietnamese

// Rust source line 185
// Thai

// Rust source line 186
// ISO-8859 Series (others)

// Rust source line 194
// Logical Hebrew

// Rust source line 200
// Cyrillic / Legacy Misc

// Rust source line 206
// NOTE: The following encodings are intentionally excluded from the list:

// Rust source line 207
//

// Rust source line 208
// 1. encoding_rs::REPLACEMENT

// Rust source line 209
//    Used internally for decoding errors. Not suitable for user selection.

// Rust source line 210
//

// Rust source line 211
// 2. encoding_rs::X_USER_DEFINED

// Rust source line 212
//    Used for binary data emulation (legacy web behavior). Not for general text editing.
