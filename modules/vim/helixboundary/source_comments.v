module helixboundary

// Pinned production comments and their Rust locations.

// Rust line 14
// /// Text objects (after helix definition) that can easily be

// Rust line 15
// /// found by reading a buffer and comparing two neighboring chars

// Rust line 16
// /// until a start / end is found

// Rust line 18
// /// The next start since `from` (inclusive).

// Rust line 19
// /// If outer is true it is the start of "a" object (m a) rather than "inner" object (m i).

// Rust line 21
// /// The next end since `from` (inclusive).

// Rust line 22
// /// If outer is true it is the end of "a" object (m a) rather than "inner" object (m i).

// Rust line 24
// /// The previous start since `from` (inclusive).

// Rust line 25
// /// If outer is true it is the start of "a" object (m a) rather than "inner" object (m i).

// Rust line 27
// /// The previous end since `from` (inclusive).

// Rust line 28
// /// If outer is true it is the end of "a" object (m a) rather than "inner" object (m i).

// Rust line 31
// /// Whether the range inside the object can be zero characters wide.

// Rust line 32
// /// If so, the trait assumes that these ranges can't be directly adjacent to each other.

// Rust line 34
// /// Whether the "ma" can exceed the "mi" range on both sides at the same time

// Rust line 36
// /// Whether the outer range of an object could overlap with the outer range of the neighboring

// Rust line 37
// /// object. If so, they can't be nested.

// Rust line 48
// /// Switches from an "mi" range to an "ma" one.

// Rust line 49
// /// Assumes the inner range is valid.

// Rust line 74
// /// Switches from an "ma" range to an "mi" one.

// Rust line 75
// /// Assumes the inner range is valid.

// Rust line 92
// /// The next end since `start` (inclusive) on the same nesting level.

// Rust line 121
// /// The previous start since `end` (inclusive) on the same nesting level.

// Rust line 196
// // If the objects can be directly next to each other an object end the

// Rust line 197
// // cursor (relative_to) end would not count for close_at_end, so the search

// Rust line 198
// // needs to start one character to the left.

// Rust line 255
// // The cursor could be inside the outer range, but not the inner range.

// Rust line 256
// // Whether that should count as found.

// Rust line 263
// // max_end is not yet the outer end

// Rust line 266
// // max_end is the outer end, but the final result should have the inner end

// Rust line 278
// /// A textobject whose boundaries can easily be found between two chars

// Rust line 303
// /// The closest surrounding pair of any type, like Helix's `m` text object.

// Rust line 304
// /// The current pair is matched via the language's bracket queries; only

// Rust line 305
// /// `next_range`/`previous_range` scan the text, since "the next pair" is not

// Rust line 306
// /// an enclosing-brackets question.

// Rust line 345
// /// A textobject whose start and end can be found from an easy-to-find

// Rust line 346
// /// boundary between two chars by following a simple path from there

// Rust line 435
// // Resolving the language scope walks the syntax tree, so doing it

// Rust line 436
// // per scanned character makes long scans visibly slow.

// Rust line 502
// /// When between two chars that form an easy-to-find identifier boundary,

// Rust line 503
// /// what's the way to get to the actual start of the object, if any

// Rust line 541
// /// When between two chars that form an easy-to-find identifier boundary,

// Rust line 542
// /// what's the way to get to the actual end of the object, if any

// Rust line 575
// /// When between two chars that form an easy-to-find identifier boundary,

// Rust line 576
// /// what's the way to get to the actual end of the object, if any

// Rust line 592
// /// When between two chars that form an easy-to-find identifier boundary,

// Rust line 593
// /// what's the way to get to the actual end of the object, if any

// Rust line 610
// // The boundary can be on the other side of `from` than the identifier, so the search needs to go both ways.

// Rust line 611
// // Also, the distance (and direction) between identifier and boundary could vary, so a few ones need to be

// Rust line 612
// // compared, even if one boundary was already found on the right side of `from`.

// Rust line 685
// /// Returns the first boundary after or at `from` in text direction.

// Rust line 686
// /// The start and end of the file are the chars `'\0'`.

// Rust line 702
// /// Returns some information about it (of type `T`) as soon as

// Rust line 703
// /// there is a boundary after or at `from` in text direction

// Rust line 704
// /// The start and end of the file are the chars `'\0'`.

// Rust line 727
// /// Returns the first boundary after or at `from` in text direction.

// Rust line 728
// /// The start and end of the file are the chars `'\0'`.

// Rust line 744
// /// Returns some information about it (of type `T`) as soon as

// Rust line 745
// /// there is a boundary before or at `from` in opposite text direction

// Rust line 746
// /// The start and end of the file are the chars `'\0'`.
