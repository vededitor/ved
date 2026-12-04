// SPDX-License-Identifier: GPL-3.0-or-later
module pathkey

// Exact source production comments, with executable explanations in place.
// Rust source line 20
// Used by the derived PartialOrd & Ord
// Rust source line 80
/// Sets excerpts, returns `true` if at least one new excerpt was added.
// Rust source line 81
///
// Rust source line 82
/// Any existing excerpts for this buffer or this path will be replaced by the provided ranges.
// Rust source line 102
/// Like [`Self::set_excerpts_for_path`], but expands the provided ranges to cover any overlapping existing excerpts
// Rust source line 103
/// for the same buffer and path.
// Rust source line 104
///
// Rust source line 105
/// Existing excerpts that do not overlap any of the provided ranges are discarded.
// Rust source line 322
/// Sets excerpts, returns `true` if at least one new excerpt was added.
// Rust source line 404
// handle the case where the path key used to be associated
// Rust source line 405
// with a different buffer by removing its excerpts.
// Rust source line 507
// remove old excerpt
// Rust source line 516
// insert new excerpt
// Rust source line 544
// remove any further trailing excerpts
// Rust source line 548
// if we removed the previous last excerpt, remove the trailing newline from the new last excerpt
