// SPDX-License-Identifier: Apache-2.0
module linelayout

// Exact upstream production comments, with their pinned Rust source locations.

// Source line 18
/// A laid out and styled line of text

// Source line 21
/// The font size for this line

// Source line 23
/// The width of the line

// Source line 25
/// The ascent of the line

// Source line 27
/// The descent of the line

// Source line 29
/// The shaped runs that make up this line

// Source line 31
/// The length of the line in utf-8 bytes

// Source line 35
/// A run of text that has been shaped .

// Source line 38
/// The font id for this run

// Source line 40
/// The glyphs that make up this run

// Source line 44
/// A single glyph, ready to paint.

// Source line 47
/// The ID for this glyph, as determined by the text system.

// Source line 50
/// The position of this glyph in its containing line.

// Source line 53
/// The index of this glyph in the original text.

// Source line 56
/// Whether this glyph is an emoji

// Source line 61
/// The index for the character at the given x coordinate

// Source line 77
/// closest_index_for_x returns the character boundary closest to the given x coordinate

// Source line 78
/// (e.g. to handle aligning up/down arrow keys)

// Source line 108
/// The x position of the character at the given index

// Source line 120
/// The corresponding Font at the given index

// Source line 132
/// Split this layout at a byte index, returning `(prefix, suffix)`.

// Source line 133
///

// Source line 134
/// - `prefix` contains glyphs for bytes `[0, byte_index)` with original positions.

// Source line 135
///   Its width equals the x-advance up to the split point.

// Source line 136
/// - `suffix` contains glyphs for bytes `[byte_index, len)` with positions

// Source line 137
///   shifted left so the first glyph starts at x=0, and byte indices rebased to 0.

// Source line 138
/// - `font_size`, `ascent`, and `descent` are copied to both halves.

// Source line 142
// Partition glyph runs. A single run may contribute glyphs to both halves.

// Source line 210
// Shaping can combine characters across a line break opportunity, so we ignore those

// Source line 211
// break opportunities that would separate them.

// Source line 252
// Detect transitions between line-break segments rather than matching glyph

// Source line 253
// indices directly, to accommodate RTL text. Workaround for the lack of complete

// Source line 254
// UAX #9 support.

// Source line 273
// When used line_clamp, we should limit the number of lines.

// Source line 295
/// A line of text that has been wrapped to fit a given width

// Source line 298
/// The line layout, pre-wrapping.

// Source line 301
/// The boundaries at which the line was wrapped

// Source line 304
/// The width of the line, if it was wrapped

// Source line 308
/// A boundary at which a line was wrapped

// Source line 311
/// The index in the run just before the line was wrapped

// Source line 313
/// The index of the glyph just before the line was wrapped

// Source line 318
/// The length of the underlying text, in utf8 bytes.

// Source line 323
/// The width of this line, in pixels, whether or not it was wrapped.

// Source line 330
/// The size of the whole wrapped text, for the given line_height.

// Source line 331
/// can span multiple lines if there are multiple wrap boundaries.

// Source line 339
/// The ascent of a line in this layout

// Source line 344
/// The descent of a line in this layout

// Source line 349
/// The wrap boundaries in this layout

// Source line 354
/// The font size of this layout

// Source line 359
/// The runs in this layout, sans wrapping

// Source line 364
/// The index corresponding to a given position in this layout for the given line height.

// Source line 365
///

// Source line 366
/// See also [`Self::closest_index_for_position`].

// Source line 375
/// The closest index to a given position in this layout for the given line height.

// Source line 376
///

// Source line 377
/// Closest means the character boundary closest to the given position.

// Source line 378
///

// Source line 379
/// See also [`LineLayout::closest_index_for_x`].

// Source line 437
// The shaper can place a trailing zero-width wrap boundary glyph slightly past

// Source line 438
// the line's width, so the row can extend past where `index_for_x` has glyphs.

// Source line 446
/// Returns the pixel position for the given byte index.

// Source line 477
/// Moves the layouts in `unused` that are held outside the cache into `cache`, and drops

// Source line 478
/// the rest. The two never share a key, so only the smaller map's entries are moved.

// Source line 494
/// Advances when [`TextSystem::add_fonts`] successfully changes the font database.

// Source line 496
/// Records the generation represented by both frame caches.

// Source line 603
// Text that kept its measurement isn't shaped again, so the layouts it holds must

// Source line 604
// stay cached. Wrapped lines go first, since they hold their unwrapped lines.

// Source line 774
// Combining marks (e.g. Thai vowel signs, Arabic diacritics) are shaped by

// Source line 775
// HarfBuzz at the same x position as their base character. The force-width

// Source line 776
// loop must not advance the cell counter for these zero-advance glyphs,

// Source line 777
// otherwise they get displaced into the next cell. We detect them by checking

// Source line 778
// whether shaped x has advanced by at least half a cell beyond the last base.

// Source line 781
// NEG_INFINITY ensures the first glyph is always classified as a base.

// Source line 804
/// A run of text with a single font.
