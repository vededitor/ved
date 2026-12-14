// SPDX-License-Identifier: Apache-2.0
module boundstree

// Translated from crates/gpui/src/bounds_tree.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Compile with -ownership.
// Coordinate values are generic numeric value types; BoundsTree owns all storage.

// Maximum children per internal node (R-tree style branching factor).
// Higher values = shorter tree = fewer cache misses, but more work per node.
pub const max_children = 12

// Bounds is the local value adapter for the external GPUI Bounds<U> type.
pub struct Bounds[U] {
pub:
	x      U
	y      U
	width  U
	height U
}

// PrimitiveKind preserves the ordering supplied by the external scene module.
// Callers pass the scene kind's ordinal; the tree never depends on variant names.
pub type PrimitiveKind = u8

// A spatial tree optimized for finding maximum ordering among intersecting bounds.
//
// This is an R-tree variant specifically designed for assigning z-order to
// overlapping UI elements. Bounds sharing an ordering draw in kind order.
// The global maximum leaf provides an O(1) fast path; max-key metadata prunes
// searches. The source description mentions branching factor 4, while its
// executable MAX_CHILDREN constant is 12, which this translation preserves.
pub struct BoundsTree[U] implements Owned {
mut:
	// All nodes stored contiguously for cache efficiency.
	nodes []Node[U]
	// Index of the root node, if any (-1 represents None).
	root int = -1
	// Index of the leaf with the highest key (for fast-path lookups).
	max_leaf int = -1
	// Reusable stack for tree traversal during insertion.
	insert_path []int
	// Reusable stack for search operations. Indices replace transient NonNull.
	search_stack []int
}

// A node in the bounds tree.
struct Node[U] {
mut:
	// Bounding box containing this node and all descendants.
	bounds NodeBounds[U]
	// Maximum key in this subtree.
	max_key Key
	// Node-specific data. Leaves store their key; internals store children.
	is_leaf  bool
	key      Key
	children NodeChildren
}

// Bounds stored as corners.
//
// Storing a union as origin and size rounds its far corner and can leave a
// child's corner outside it. Do not reorder corners for negative sizes:
// intersects must agree with GPUI Bounds::intersects for every input.
struct NodeBounds[U] {
	min_x U
	min_y U
	max_x U
	max_y U
}

fn node_bounds_from_bounds[U](bounds &Bounds[U]) NodeBounds[U] {
	return NodeBounds[U]{
		min_x: bounds.x
		min_y: bounds.y
		max_x: bounds.x + bounds.width
		max_y: bounds.y + bounds.height
	}
}

fn (bounds &NodeBounds[U]) intersects[U](other &NodeBounds[U]) bool {
	return bounds.min_x < other.max_x && bounds.max_x > other.min_x
		&& bounds.min_y < other.max_y && bounds.max_y > other.min_y
}

fn (bounds &NodeBounds[U]) union[U](other &NodeBounds[U]) NodeBounds[U] {
	return NodeBounds[U]{
		min_x: min_value(bounds.min_x, other.min_x)
		min_y: min_value(bounds.min_y, other.min_y)
		max_x: max_value(bounds.max_x, other.max_x)
		max_y: max_value(bounds.max_y, other.max_y)
	}
}

fn (bounds &NodeBounds[U]) half_perimeter[U]() U {
	return (bounds.max_x - bounds.min_x) + (bounds.max_y - bounds.min_y)
}

// Bounds with unordered coordinates, such as f32 NaN, never intersect anything.
// Unions skip such coordinates so NaNs do not contaminate every ancestor.
fn min_value[U](a U, b U) U {
	if a > b { return b }
	if a == a { return a }
	return b
}

fn max_value[U](a U, b U) U {
	if a < b { return b }
	if a == a { return a }
	return b
}

// The ordering of bounds, then its kind, which orders bounds sharing an ordering.
struct Key {
	ordering u32
	kind     PrimitiveKind
}

fn (key Key) less(other Key) bool {
	return key.ordering < other.ordering
		|| (key.ordering == other.ordering && key.kind < other.kind)
}

fn max_key(a Key, b Key) Key {
	return if a.less(b) { b } else { a }
}

// Fixed-size array for child indices, avoiding heap allocation.
struct NodeChildren {
mut:
	// Keeps an invariant where the max key child is always at the end.
	indices [12]int
	count   u8
}

fn new_node_children() NodeChildren {
	return NodeChildren{}
}

fn (mut children NodeChildren) push(index int) {
	assert int(children.count) < max_children
	children.indices[int(children.count)] = index
	children.count++
}

fn (children &NodeChildren) len() int {
	return int(children.count)
}

// as_slice borrows the initialized prefix. The child owner must outlive it.
fn (children &'a NodeChildren) as_slice['a]() &'a []int {
	return &children.indices[..int(children.count)]
}

fn (mut children NodeChildren) swap(a int, b int) {
	tmp := children.indices[a]
	children.indices[a] = children.indices[b]
	children.indices[b] = tmp
}

// new_bounds_tree implements Rust's Default without sharing array storage.
pub fn new_bounds_tree[U]() BoundsTree[U] {
	return BoundsTree[U]{}
}

// clear clears all nodes from the tree.
pub fn (mut tree BoundsTree[U]) clear[U]() {
	tree.nodes.clear()
	tree.root = -1
	tree.max_leaf = -1
	tree.insert_path.clear()
	tree.search_stack.clear()
}

// insert inserts bounds of the given kind and returns its assigned ordering.
//
// The ordering is one greater than the maximum ordering among intersecting
// bounds. It shares that maximum instead when every intersecting kind at that
// ordering is at most max_shared_kind, since those bounds are drawn first.
pub fn (mut tree BoundsTree[U]) insert[U](new_bounds Bounds[U], kind PrimitiveKind,
	max_shared_kind PrimitiveKind) u32 {
	corners := node_bounds_from_bounds(&new_bounds)
	ordering := if found := tree.find_max_key(&corners) {
		if found.kind <= max_shared_kind { found.ordering } else { found.ordering + 1 }
	} else {
		u32(1)
	}
	key := Key{ ordering: ordering, kind: kind }
	// Insert the new leaf.
	new_leaf := tree.insert_leaf(corners, key)
	// Update max_leaf tracking.
	if tree.max_leaf < 0 || tree.nodes[tree.max_leaf].max_key.less(key) {
		tree.max_leaf = new_leaf
	}
	return ordering
}

// find_max_key finds the maximum key among intersecting bounds.
fn (mut tree BoundsTree[U]) find_max_key[U](query &NodeBounds[U]) ?Key {
	if tree.root < 0 { return none }
	// Fast path: check if the max-key leaf intersects.
	if tree.max_leaf >= 0 && query.intersects(&tree.nodes[tree.max_leaf].bounds) {
		return tree.nodes[tree.max_leaf].max_key
	}
	// Slow path: search the tree.
	tree.search_stack.clear()
	tree.search_stack << tree.root
	// None compares below every key.
	mut max_found := ?Key(none)
	for tree.search_stack.len > 0 {
		index := tree.search_stack.pop()
		// Rust's SAFETY invariant: nodes are unmodified throughout this search,
		// and the stack contains nodes from this call only. Indices preserve
		// that invariant without storing raw pointers or requiring unsafe.
		candidate := tree.nodes[index].max_key
		// Pruning: skip if this subtree cannot improve our result.
		if found := max_found {
			if !found.less(candidate) { continue }
		}
		// Spatial pruning: skip bounds that do not intersect.
		if !query.intersects(&tree.nodes[index].bounds) { continue }
		if tree.nodes[index].is_leaf {
			max_found = tree.nodes[index].key
		} else {
			// Children maintain the highest max_key at the end. Push in
			// forward order so the highest (last) is popped first.
			for pos in 0 .. tree.nodes[index].children.len() {
				child := tree.nodes[index].children.indices[pos]
				if found := max_found {
					if !found.less(tree.nodes[child].max_key) { continue }
				}
				tree.search_stack << child
			}
		}
	}
	return max_found
}

// insert_leaf inserts a leaf with its bounds and key and returns the new index.
fn (mut tree BoundsTree[U]) insert_leaf[U](bounds NodeBounds[U], key Key) int {
	new_leaf := tree.nodes.len
	tree.nodes << Node[U]{ bounds: bounds, max_key: key, is_leaf: true, key: key }
	if tree.root < 0 {
		// Tree is empty; the new leaf becomes root.
		tree.root = new_leaf
		return new_leaf
	}
	root := tree.root
	// If root is a leaf, create an internal node containing both leaves.
	if tree.nodes[root].is_leaf {
		root_bounds := tree.nodes[root].bounds
		root_key := tree.nodes[root].max_key
		mut children := new_node_children()
		// Max end invariant.
		if root_key.less(key) {
			children.push(root)
			children.push(new_leaf)
		} else {
			children.push(new_leaf)
			children.push(root)
		}
		new_root := tree.nodes.len
		tree.nodes << Node[U]{
			bounds:   root_bounds.union(&bounds)
			max_key:  max_key(root_key, key)
			children: children
		}
		tree.root = new_root
		return new_leaf
	}
	// Descend to find the best internal node to insert into.
	tree.insert_path.clear()
	mut current := root
	for {
		assert !tree.nodes[current].is_leaf
		tree.insert_path << current
		// Find the best child to descend into.
		mut best_child := tree.nodes[current].children.indices[0]
		mut best_pos := 0
		mut best_cost := bounds.union(&tree.nodes[best_child].bounds).half_perimeter()
		for pos in 1 .. tree.nodes[current].children.len() {
			child := tree.nodes[current].children.indices[pos]
			cost := bounds.union(&tree.nodes[child].bounds).half_perimeter()
			if cost < best_cost {
				best_cost = cost
				best_child = child
				best_pos = pos
			}
		}
		// Check whether the best child is a leaf or internal.
		if tree.nodes[best_child].is_leaf {
			// Best child is a leaf; check for room in the current node.
			if tree.nodes[current].children.len() < max_children {
				// Add new leaf directly to this node.
				tree.nodes[current].children.push(new_leaf)
				// Swap new leaf only if it does not have the highest max_key.
				if !tree.nodes[current].max_key.less(key) {
					last := tree.nodes[current].children.len() - 1
					tree.nodes[current].children.swap(last - 1, last)
				}
				tree.nodes[current].bounds = tree.nodes[current].bounds.union(&bounds)
				tree.nodes[current].max_key = max_key(tree.nodes[current].max_key, key)
				break
			} else {
				// Full node: create a new internal with [best_leaf, new_leaf].
				sibling_bounds := tree.nodes[best_child].bounds
				sibling_key := tree.nodes[best_child].max_key
				mut children := new_node_children()
				// Max end invariant.
				if sibling_key.less(key) {
					children.push(best_child)
					children.push(new_leaf)
				} else {
					children.push(new_leaf)
					children.push(best_child)
				}
				new_internal := tree.nodes.len
				new_internal_key := max_key(sibling_key, key)
				tree.nodes << Node[U]{
					bounds:   sibling_bounds.union(&bounds)
					max_key:  new_internal_key
					children: children
				}
				// Replace the leaf with the new internal in its parent.
				tree.nodes[current].children.indices[best_pos] = new_internal
				// If it has the highest max_key, swap it to the end to
				// maintain the sorting invariant.
				if tree.nodes[current].max_key.less(new_internal_key) {
					last := tree.nodes[current].children.len() - 1
					tree.nodes[current].children.swap(best_pos, last)
				}
				break
			}
		} else {
			// Best child is internal; continue descent.
			current = best_child
		}
	}
	// Propagate bounds and max_key updates up the tree.
	mut updated_child := -1
	mut path_pos := tree.insert_path.len
	for path_pos > 0 {
		path_pos--
		index := tree.insert_path[path_pos]
		tree.nodes[index].bounds = tree.nodes[index].bounds.union(&bounds)
		if tree.nodes[index].max_key.less(key) {
			tree.nodes[index].max_key = key
			// Swap updated child to the end. Skip the first iteration,
			// whose invariant was already handled by the cases above.
			if updated_child >= 0 {
				for pos in 0 .. tree.nodes[index].children.len() {
					if tree.nodes[index].children.indices[pos] == updated_child {
						last := tree.nodes[index].children.len() - 1
						if pos != last { tree.nodes[index].children.swap(pos, last) }
						break
					}
				}
			}
		}
		updated_child = index
	}
	return new_leaf
}
