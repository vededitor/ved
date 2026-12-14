// SPDX-License-Identifier: GPL-3.0-or-later
module commitview

// Production-comment ledger; behavior and primary comments are translated in the module.

// Rust source line 187
/// The zero-based stash index when displaying a stash instead of a regular

// Rust source line 188
/// commit.

// Rust source line 190
/// Restricts the displayed diff to this repository-relative file path.

// Rust source line 191
/// When absent, all files in the commit are displayed.

// Rust source line 193
/// Loads this repository-relative file first, places the cursor at its

// Rust source line 194
/// first excerpt, and reveals its header at the top of the viewport.

// Rust source line 195
/// Other files remain visible in their normal order, subject to

// Rust source line 196
/// `file_filter`.

// Rust source line 197
/// If the file is absent from the displayed diff, normal loading is

// Rust source line 198
/// unchanged.

// Rust source line 248
// Filter to specific file if requested

// Rust source line 363
// A view filtered to a single file is opened to look at that file, so keep it expanded.

// Rust source line 369
// In case there's a file we should scroll to, i.e.,

// Rust source line 370
// `CommitViewOptions::reveal_file` is set, we'll append that file

// Rust source line 371
// first and immediately set the scroll anchor to its buffer

// Rust source line 372
// header.

// Rust source line 387
// We'll only want to collapse the target file if it is a

// Rust source line 388
// binary file, otherwise we'll always want it expanded,

// Rust source line 389
// regardless of the `CommitView` settings.

// Rust source line 397
// Establish the scroll anchor before inserting files that may

// Rust source line 398
// end up being sorted before it.

// Rust source line 571
// Batch the insertion of excerpts and yield between batches, to avoid

// Rust source line 572
// blocking the main thread when a single file has many hunks.

// Rust source line 610
/// Positions the file's header at the top of the viewport and places the cursor

// Rust source line 611
/// at the start of its first excerpt, without adding a navigation history entry.

// Rust source line 612
///

// Rust source line 613
/// The buffer must be the first file inserted into the view, with its header

// Rust source line 614
/// within the initial header-height display rows. Call this before appending

// Rust source line 615
/// other files so the scroll anchor preserves its position as they are inserted.

// Rust source line 627
// Since we're guaranteed that the file we're

// Rust source line 628
// dealing with is the first one for which excerpts

// Rust source line 629
// are added, we can constrain our search range to

// Rust source line 630
// simply

// Rust source line 631
// `DisplayRow(0)..DisplayRow(header_height)`, as

// Rust source line 632
// the block should always be found within that.

// Rust source line 655
// The excerpt's anchor points to its first text line, below the file header.

// Rust source line 656
// Scrolling to that anchor alone would leave the header above the viewport.

// Rust source line 657
//

// Rust source line 658
// As such, we use the difference between the header and text display rows as an

// Rust source line 659
// offset so the viewport starts at the header while following the text anchor

// Rust source line 660
// as other files might be inserted before it.
