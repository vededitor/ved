// SPDX-License-Identifier: Apache-2.0
module boundstree

// Source comment audit: every production comment token is retained below.
// Executable translations explain ownership and adapter differences in place.

// Rust source line 9
/// Maximum children per internal node (R-tree style branching factor).
// Rust source line 10
/// Higher values = shorter tree = fewer cache misses, but more work per node.
// Rust source line 13
/// A spatial tree optimized for finding maximum ordering among intersecting bounds.
// Rust source line 14
///
// Rust source line 15
/// This is an R-tree variant specifically designed for the use case of assigning
// Rust source line 16
/// z-order to overlapping UI elements. Each bounds has an ordering and a kind;
// Rust source line 17
/// bounds sharing an ordering are drawn in the order of their kinds. Key
// Rust source line 18
/// optimizations:
// Rust source line 19
/// - Tracks the leaf with global max key for O(1) fast-path queries
// Rust source line 20
/// - Uses higher branching factor (4) for lower tree height
// Rust source line 21
/// - Aggressive pruning during search based on max_key metadata
// Rust source line 27
/// All nodes stored contiguously for cache efficiency.
// Rust source line 29
/// Index of the root node, if any.
// Rust source line 31
/// Index of the leaf with the highest key (for fast-path lookups).
// Rust source line 33
/// Reusable stack for tree traversal during insertion.
// Rust source line 35
/// Reusable stack for search operations.
// Rust source line 39
/// A node in the bounds tree.
// Rust source line 45
/// Bounding box containing this node and all descendants.
// Rust source line 47
/// Maximum key in this subtree.
// Rust source line 49
/// Node-specific data.
// Rust source line 53
/// Bounds stored as corners.
// Rust source line 54
///
// Rust source line 55
/// Storing a union as an origin and size would round its far corner, which
// Rust source line 56
/// could then fall short of a child's. The corners are also not reordered for
// Rust source line 57
/// negative sizes, so `intersects` agrees with [`Bounds::intersects`] for every
// Rust source line 58
/// input.
// Rust source line 101
/// A bounds with an unordered coordinate (such as an `f32` NaN) never intersects
// Rust source line 102
/// anything, so unions skip such coordinates rather than letting them spread into
// Rust source line 103
/// the bounds of every ancestor.
// Rust source line 132
/// The ordering of a bounds, then its kind, which orders the bounds that share
// Rust source line 133
/// an ordering.
// Rust source line 142
/// Leaf node containing actual bounds data.
// Rust source line 144
/// Internal node with children.
// Rust source line 146
/// Indices of child nodes (2 to MAX_CHILDREN).
// Rust source line 151
/// Fixed-size array for child indices, avoiding heap allocation.
// Rust source line 154
// Keeps an invariant where the max key child is always at the end
// Rust source line 193
/// Clears all nodes from the tree.
// Rust source line 202
/// Inserts bounds of the given kind into the tree and returns its assigned
// Rust source line 203
/// ordering.
// Rust source line 204
///
// Rust source line 205
/// The ordering is one greater than the maximum ordering of any existing
// Rust source line 206
/// bounds that intersect with the new bounds. The new bounds share that
// Rust source line 207
/// maximum ordering instead if every intersecting bounds there has a kind
// Rust source line 208
/// of at most `max_shared_kind`, since those are drawn first.
// Rust source line 223
// Insert the new leaf
// Rust source line 226
// Update max_leaf tracking
// Rust source line 236
/// Finds the maximum key among all bounds that intersect with the query.
// Rust source line 240
// Fast path: check if the max-key leaf intersects
// Rust source line 248
// Slow path: search the tree
// Rust source line 252
// `None` compares below every key.
// Rust source line 256
// SAFETY: `node` is guaranteed to be valid as the `nodes` stack is unmodified in this function
// Rust source line 257
// and the `search_stack` only contains pointers from this function call.
// Rust source line 260
// Pruning: skip if this subtree can't improve our result
// Rust source line 265
// Spatial pruning: skip if bounds don't intersect
// Rust source line 275
// Children are maintained with highest max_key at the end.
// Rust source line 276
// Push in forward order to highest (last) is popped first.
// Rust source line 292
/// Inserts a leaf node with the given bounds and key.
// Rust source line 293
/// Returns the index of the new leaf.
// Rust source line 303
// Tree is empty, new leaf becomes root
// Rust source line 308
// If root is a leaf, create internal node with both
// Rust source line 314
// Max end invariant
// Rust source line 333
// Descend to find the best internal node to insert into
// Rust source line 345
// Find the best child to descend into
// Rust source line 361
// Check if best child is a leaf or internal
// Rust source line 363
// Best child is a leaf. Check if current node has room for another child.
// Rust source line 365
// Add new leaf directly to this node
// Rust source line 370
// Swap new leaf only if it has the highest max_key
// Rust source line 381
// Node is full, create new internal with [best_leaf, new_leaf]
// Rust source line 386
// Max end invariant
// Rust source line 405
// Replace the leaf with the new internal in parent
// Rust source line 412
// If new internal has highest max_key, swap it to the end
// Rust source line 413
// to maintain sorting invariant
// Rust source line 421
// Best child is internal, continue descent
// Rust source line 426
// Propagate bounds and max_key updates up the tree
// Rust source line 435
// Swap updated child to end (skip first iteration since the invariant is already handled by previous cases)
