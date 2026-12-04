// SPDX-License-Identifier: GPL-3.0-or-later
module filecontent

// Exact source-comment ledger. Adapted comments are beside translated logic.
// Rust line 1
//! Classifies file contents as text or binary and decodes text of any
// Rust line 2
//! supported encoding into UTF-8, both whole and as a stream.
// Rust line 11
/// Number of leading bytes that [`analyze_byte_content`] inspects.
// Rust line 16
/// Text produced by [`decode_text`], with what is needed to write it back via [`encode_text`].
// Rust line 18
/// The decoded UTF-8 text.
// Rust line 20
/// The encoding the bytes were decoded from.
// Rust line 22
/// Whether the bytes started with a byte order mark.
// Rust line 43
/// Inspects the start of a file.
// Rust line 44
/// Returns the BOM encoding, if any, and otherwise the [`ByteContent`] classification of the prefix.
// Rust line 52
/// Decodes a whole file into UTF-8, detecting its encoding.
// Rust line 53
/// Fails when the bytes are classified as [`ByteContent::Binary`].
// Rust line 111
/// Inverse of [`decode_text`]: encodes UTF-8 text into `encoding`, prepending a BOM when asked.
// Rust line 117
// encoding_rs follows the WHATWG standard and encodes UTF-16 labels as UTF-8.
// Rust line 147
/// A [`Read`] adapter that transcodes its source into UTF-8 block by block, with bounded memory.
// Rust line 210
/// Verdict of [`analyze_byte_content`] on a file prefix.
// Rust line 213
/// UTF-16 little-endian text without a BOM.
// Rust line 215
/// UTF-16 big-endian text without a BOM.
// Rust line 217
/// Not text; the file must not be decoded or searched.
// Rust line 219
/// Text in UTF-8 or some yet unknown encoding.
// Rust line 224
/// The encoding this classification pins down, if any.
// Rust line 234
/// Classifies the first [`FILE_ANALYSIS_BYTES`] of a file.
// Rust line 235
///
// Rust line 236
/// Heuristic check using null byte distribution plus a generic text-likeness
// Rust line 237
/// heuristic. This prefers UTF-16 when many bytes are NUL and otherwise
// Rust line 238
/// distinguishes between text-like and binary-like content.
// Rust line 283
// UTF-16BE ASCII: [0x00, char] — nulls at even positions (high byte first)
// Rust line 284
// UTF-16LE ASCII: [char, 0x00] — nulls at odd positions (low byte first)
// Rust line 344
// PDF
// Rust line 345
// GIF87a
// Rust line 346
// GIF89a
// Rust line 347
// MP3 with ID3v2 tag
// Rust line 348
// Doom IWAD archive
// Rust line 349
// OGG (Vorbis, Opus, FLAC)
// Rust line 350
// ZIP local header
// Rust line 351
// ZIP end of central directory
// Rust line 352
// ZIP spanning/splitting
// Rust line 353
// Doom PWAD archive
// Rust line 354
// WAV, AVI, WebP
// Rust line 355
// FLAC
// Rust line 356
// PNG
// Rust line 357
// JPEG
// Rust line 358
// MP3 frame sync (MPEG2 Layer3)
// Rust line 359
// MP3 frame sync (MPEG2 Layer3)
// Rust line 360
// MP3 frame sync (MPEG1 Layer3)
// Rust line 361
// MP3 frame sync (MPEG1 Layer3)
// Rust line 365
// JPEG XL container
// Rust line 366
// JPEG 2000
// Rust line 367
// Windows ICO
// Rust line 368
// Windows CUR
// Rust line 369
// TrueType font
// Rust line 370
// WebAssembly
// Rust line 371
// LZ4 frame
// Rust line 372
// Matroska, WebM
// Rust line 373
// gzip
// Rust line 374
// 7-Zip
// Rust line 375
// Photoshop PSD
// Rust line 376
// DirectDraw Surface
// Rust line 377
// TIFF little-endian
// Rust line 378
// FBX binary
// Rust line 379
// TIFF big-endian
// Rust line 380
// Microsoft Cabinet
// Rust line 381
// OpenType font with CFF outlines
// Rust line 382
// RAR
// Rust line 383
// SQLite database
// Rust line 384
// Binary glTF 1
// Rust line 385
// Binary glTF 2
// Rust line 386
// ELF
// Rust line 387
// HDF5
// Rust line 388
// NumPy array
// Rust line 391
// gettext MO big-endian
// Rust line 392
// pcap big-endian
// Rust line 393
// KTX texture
// Rust line 395
// OLE2 compound file (legacy MS Office)
// Rust line 396
// pcap little-endian
// Rust line 397
// gettext MO little-endian
// Rust line 398
// xz
// Rust line 420
// Null byte skew alone is not enough to identify UTF-16 -- binary formats with
// Rust line 421
// small 16-bit values (like PCM audio) produce the same pattern. Decode the
// Rust line 422
// bytes as UTF-16 and reject if too many code units land in control character
// Rust line 423
// ranges or form unpaired surrogates, which real text almost never contains.
// Rust line 438
// C0/C1 control characters and non-characters
// Rust line 452
// Lone low surrogate without a preceding high surrogate
// Rust line 465
// Real UTF-16 text has near-zero control characters; binary data with
// Rust line 466
// small 16-bit values typically exceeds 5%. 2% provides a safe margin.
// Rust line 469
// Binary formats that interleave short ASCII fragments with small
// Rust line 470
// length/type fields (e.g. game asset formats) can dodge the control
// Rust line 471
// character check above while barely containing any real words: their
// Rust line 472
// code units land on ASCII punctuation and Latin-1 symbol values rather
// Rust line 473
// than letters, digits, or spaces. Real text is overwhelmingly made of
// Rust line 474
// word characters, so require a minimum share of them. Code units above
// Rust line 475
// the Latin-1 range (and surrogate pairs) also count as word-like so
// Rust line 476
// that scripts such as Cyrillic or Greek, whose letters are non-ASCII,
// Rust line 477
// are still recognized -- tag bytes paired with a zero byte can never
// Rust line 478
// land there.
