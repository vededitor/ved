// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

// Source comments from pinned syntax_map.rs, indexed by original source line.

// Source line 46
// // Dropping deep treesitter Trees can be quite slow due to deallocating lots of memory.

// Source line 47
// // To avoid blocking the main thread, we offload the drop operation to a background thread.

// Source line 59
// // This does allocate a new Arc, but it's cheap and avoids blocking the main thread without needing to use an `Option` or `MaybeUninit`.

// Source line 65
// // Deliberately bogus anchors, doesn't matter in this context

// Source line 238
// /// A layer of syntax highlighting, corresponding to a single syntax

// Source line 239
// /// tree in a particular language.

// Source line 242
// /// The language for this layer.

// Source line 250
// /// A layer of syntax highlighting. Like [SyntaxLayer], but holding

// Source line 251
// /// owned data instead of references.

// Source line 254
// /// The language for this layer.

// Source line 328
// /// Identifies a set of injection matches that should share a single syntax layer.

// Source line 331
// /// Every match of an `injection.combined` pattern for a given language shares one

// Source line 332
// /// layer spanning the whole parent layer.

// Source line 334
// /// Every match whose `@injection.host` capture resolves to the same node shares one

// Source line 335
// /// layer spanning that node. This keeps interpolated strings such as Python

// Source line 336
// /// f-strings, which produce one match per string fragment, in a single layer.

// Source line 447
// // Preserve any layers at this depth that precede the first edit.

// Source line 458
// // If this layer follows all of the edits, then preserve it and any

// Source line 459
// // subsequent layers at this same depth.

// Source line 477
// // Ignore edits that end before the start of this layer, and don't consider them

// Source line 478
// // for any subsequent layers at this same depth.

// Source line 493
// // Ignore any edits that follow this layer.

// Source line 498
// // Apply any edits that intersect this layer to the layer's syntax tree.

// Source line 916
// // Handle invalidation and reactivation of injections on comment update

// Source line 961
// // Layers built from more than one included range don't cover their

// Source line 962
// // whole span, so record the sub-ranges to let callers tell which

// Source line 963
// // offsets actually belong to this layer.

// Source line 1193
// /// Whether the language of any parsed layer has wrap characters.

// Source line 1227
// // TODO - add a Tree-sitter API to remove the need for this.

// Source line 1362
// // TODO - add a Tree-sitter API to remove the need for this.

// Source line 1460
// // pub fn set_byte_range(&mut self, range: Range<usize>) {

// Source line 1461
// //     for layer in &mut self.layers {

// Source line 1462
// //         layer.matches.set_byte_range(range.clone());

// Source line 1463
// //         layer.advance();

// Source line 1464
// //     }

// Source line 1465
// //     self.layers.sort_unstable_by_key(|layer| layer.sort_key());

// Source line 1466
// //     self.active_layer_count = self

// Source line 1467
// //         .layers

// Source line 1468
// //         .iter()

// Source line 1469
// //         .position(|layer| !layer.has_next)

// Source line 1470
// //         .unwrap_or(self.layers.len());

// Source line 1471
// // }

// Source line 1641
// // Tree-sitter can request bytes inside a UTF-8 character.

// Source line 1678
// // Ensure that a `ParseStep` is created for every combined injection language, even

// Source line 1679
// // if there currently no matches for that injection.

// Source line 1710
// // Avoid duplicate matches if two changed ranges intersect the same injection.

// Source line 1739
// // Enable paths ending in a language extension to represent a language name: e.g. "foo/bar/baz.rs"

// Source line 1802
// // Overlapping changed ranges can yield the same match more than once, and

// Source line 1803
// // `set_included_ranges` rejects overlapping ranges.

// Source line 1830
// /// Updates the given list of included `ranges`, removing any ranges that intersect

// Source line 1831
// /// `removed_ranges`, and inserting the given `new_ranges`.

// Source line 1832
// ///

// Source line 1833
// /// Returns a new vector of ranges, and the range of the vector that was changed,

// Source line 1834
// /// from the previous `ranges` vector.

// Source line 1887
// // If there are empty ranges, then there may be multiple ranges with the same

// Source line 1888
// // start or end. Expand the splice to include any adjacent ranges that touch

// Source line 1889
// // the changed range.

// Source line 1926
// /// Ensure there are newline ranges in between content range that appear on

// Source line 1927
// /// different lines. For performance, only iterate through the given range of

// Source line 1928
// /// indices. All of the ranges in the array are relative to a given start byte

// Source line 1929
// /// and point.

// Source line 1975
// /// Returns the root syntax node for this layer.

// Source line 1983
// /// Returns an owned version of this layer.

// Source line 1992
// /// Returns the root node for this layer.
