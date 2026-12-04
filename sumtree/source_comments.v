// SPDX-License-Identifier: GPL-3.0-or-later
module sumtree

// Original production comments from pinned Rust; runtime explanations sit next
// to the translated V algorithms. Rust references below identify source APIs.

// Rust sum_tree.rs:20
// Helper for when we cannot use ArrayVec::<T>::push().unwrap() as T doesn't impl Debug
// Rust sum_tree.rs:31
/// An item that can be stored in a [`SumTree`]
// Rust sum_tree.rs:32
///
// Rust sum_tree.rs:33
/// Must be summarized by a type that implements [`Summary`]
// Rust sum_tree.rs:40
/// An [`Item`] whose summary has a specific key that can be used to identify it
// Rust sum_tree.rs:47
/// A type that describes the Sum of all [`Item`]s in a subtree of the [`SumTree`]
// Rust sum_tree.rs:48
///
// Rust sum_tree.rs:49
/// Each Summary type can have multiple [`Dimension`]s that it measures,
// Rust sum_tree.rs:50
/// which can be used to navigate the tree
// Rust sum_tree.rs:77
/// Catch-all implementation for when you need something that implements [`Summary`] without a specific type.
// Rust sum_tree.rs:78
/// We implement it on a `NoSummary` instead of re-using `()`, as that avoids blanket impl collisions with `impl<T: Summary> Dimension for T`
// Rust sum_tree.rs:79
/// (as we also need unit type to be a fill-in dimension)
// Rust sum_tree.rs:88
/// Each [`Summary`] type can have more than one [`Dimension`] type that it measures.
// Rust sum_tree.rs:89
///
// Rust sum_tree.rs:90
/// You can use dimensions to seek to a specific location in the [`SumTree`]
// Rust sum_tree.rs:91
///
// Rust sum_tree.rs:92
/// # Example:
// Rust sum_tree.rs:93
/// Zed's rope has a `TextSummary` type that summarizes lines, characters, and bytes.
// Rust sum_tree.rs:94
/// Each of these are different dimensions we may want to seek to
// Rust sum_tree.rs:167
/// Bias is used to settle ambiguities when determining positions in an ordered sequence.
// Rust sum_tree.rs:168
///
// Rust sum_tree.rs:169
/// The primary use case is for text, where Bias influences
// Rust sum_tree.rs:170
/// which character an offset or anchor is associated with.
// Rust sum_tree.rs:171
///
// Rust sum_tree.rs:172
/// # Examples
// Rust sum_tree.rs:173
/// Given the buffer `AˇBCD`:
// Rust sum_tree.rs:174
/// - The offset of the cursor is 1
// Rust sum_tree.rs:175
/// - [Bias::Left] would attach the cursor to the character `A`
// Rust sum_tree.rs:176
/// - [Bias::Right] would attach the cursor to the character `B`
// Rust sum_tree.rs:177
///
// Rust sum_tree.rs:178
/// Given the buffer `A«BCˇ»D`:
// Rust sum_tree.rs:179
/// - The offset of the cursor is 3, and the selection is from 1 to 3
// Rust sum_tree.rs:180
/// - The left anchor of the selection has [Bias::Right], attaching it to the character `B`
// Rust sum_tree.rs:181
/// - The right anchor of the selection has [Bias::Left], attaching it to the character `C`
// Rust sum_tree.rs:182
///
// Rust sum_tree.rs:183
/// Given the buffer `{ˇ<...>`, where `<...>` is a folded region:
// Rust sum_tree.rs:184
/// - The display offset of the cursor is 1, but the offset in the buffer is determined by the bias
// Rust sum_tree.rs:185
/// - [Bias::Left] would attach the cursor to the character `{`, with a buffer offset of 1
// Rust sum_tree.rs:186
/// - [Bias::Right] would attach the cursor to the first character of the folded region,
// Rust sum_tree.rs:187
///   and the buffer offset would be the offset of the first character of the folded region
// Rust sum_tree.rs:190
/// Attach to the character on the left
// Rust sum_tree.rs:193
/// Attach to the character on the right
// Rust sum_tree.rs:206
/// A B+ tree in which each leaf node contains `Item`s of type `T` and a `Summary`s for each `Item`.
// Rust sum_tree.rs:207
/// Each internal node contains a `Summary` of the items in its subtree.
// Rust sum_tree.rs:208
///
// Rust sum_tree.rs:209
/// The maximum number of items per node is `TREE_BASE * 2`.
// Rust sum_tree.rs:210
///
// Rust sum_tree.rs:211
/// Any [`Dimension`] supported by the [`Summary`] type can be used to seek to a specific location in the tree.
// Rust sum_tree.rs:234
/// Useful in cases where the item type has a non-trivial context type, but the zero value of the summary type doesn't depend on that context.
// Rust sum_tree.rs:395
/// A more efficient version of `Cursor::new()` + `Cursor::seek()` + `Cursor::item()`.
// Rust sum_tree.rs:396
///
// Rust sum_tree.rs:397
/// Only returns the item that exactly has the target match.
// Rust sum_tree.rs:423
/// A more efficient version of `Cursor::new()` + `Cursor::seek()` + `Cursor::item()`
// Rust sum_tree.rs:508
/// A more efficient version of `Cursor::new()` + `Cursor::seek()` + `Cursor::item()`
// Rust sum_tree.rs:606
/// Note: If the summary type requires a non `()` context, then the filter cursor
// Rust sum_tree.rs:607
/// that is returned cannot be used with Rust's iterators.
// Rust sum_tree.rs:918
// appends the `large` tree to a `small` tree, assumes small.height() <= large.height()
// Rust sum_tree.rs:981
// Merge two nodes into `large`.
// Rust sum_tree.rs:982
//
// Rust sum_tree.rs:983
// `large` will contain the contents of `small` followed by its own data.
// Rust sum_tree.rs:984
// If the combined data exceed the node capacity, returns a new node that
// Rust sum_tree.rs:985
// holds the first half of the merged items and `large` is left with the
// Rust sum_tree.rs:986
// second half
// Rust sum_tree.rs:987
//
// Rust sum_tree.rs:988
// The nodes must be on the same height
// Rust sum_tree.rs:989
// It only makes sense to call this when `small` is underflowing
// Rust sum_tree.rs:1196
// A repeated key can replace items in more than one leaf, which only the slicing below
// Rust sum_tree.rs:1197
// handles.
// Rust sum_tree.rs:1251
/// Inserts `items`, which are in key order with distinct keys, and returns the items they
// Rust sum_tree.rs:1252
/// replace. Changes the tree in place, cloning only the nodes that other trees share.
// Rust sum_tree.rs:1276
/// Inserts the leading `items` with keys up to `bound` into this subtree, which starts at
// Rust sum_tree.rs:1277
/// `position`. Returns the siblings that the subtree splits off, in order.
// Rust sum_tree.rs:1303
// Keys past the end of the tree go to the last child.
// Rust sum_tree.rs:1380
/// Groups nodes of one height under the fewest parents of the given height.
// Rust sum_tree.rs:1550
/// Returns the sizes of the fewest nodes that hold `count` children, spread evenly so that none
// Rust sum_tree.rs:1551
/// underflows.
