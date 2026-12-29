module sumtree

pub fn (mut tree SumTree[T, S, C, K]) append(other SumTree[T, S, C, K], cx &C) {
	mut right := other
	defer { drop_owned(right) }
	if tree.is_empty() {
		tree.root = right.root.clone()
		return
	}
	if right.is_empty() { return }
	if tree.height() < right.height() {
		if left := append_large(tree.clone(), mut right, cx) {
			joined := from_child_trees(left, right.clone(), cx)
			tree.root = joined.root.clone()
			drop_owned(joined)
		} else {
			tree.root = right.root.clone()
		}
	} else if split := tree.push_tree_recursive(right.clone(), cx) {
		joined := from_child_trees(tree.clone(), split, cx)
		tree.root = joined.root.clone()
		drop_owned(joined)
	}
}

fn (mut tree SumTree[T, S, C, K]) push_tree_recursive(other SumTree[T, S, C, K], cx &C) ?SumTree[T, S, C, K] {
	defer { drop_owned(other) }
	tree.make_unique()
	mut node := unsafe { tree.root.get() }
	other_node := other.root.get()
	if !node.leaf {
		node.total = tree.ops.add_summary(&node.total, &other_node.total, cx)
		delta := node.level - other_node.level
		mut to_append := []SumTree[T, S, C, K]{}
		mut to_summarize := []S{}
		defer {
			drop_owned(to_append)
			drop_owned(to_summarize)
		}
		if delta == 0 {
			to_append = clone_trees(&other_node.children, 0, other_node.children.len)
			to_summarize = clone_summaries(&other_node.summaries, 0, other_node.summaries.len, &tree.ops)
		} else if delta == 1 && !other_node.is_underflowing() {
			to_summarize << tree.ops.clone_summary(&other_node.total)
			to_append << other.clone()
		} else {
			ix := node.children.len - 1
			if split := node.children[ix].push_tree_recursive(other.clone(), cx) {
				to_summarize << tree.ops.clone_summary(split.summary())
				to_append << split
			}
			node.summaries[ix] = tree.ops.clone_summary(node.children[ix].summary())
		}
		count := node.children.len + to_append.len
		if count > node_capacity {
			mut all_trees := clone_trees(&node.children, 0, node.children.len)
			defer { drop_owned(all_trees) }
			for i in 0 .. to_append.len { all_trees << to_append[i].clone() }
			mut all_summaries := clone_summaries(&node.summaries, 0, node.summaries.len, &tree.ops)
			defer { drop_owned(all_summaries) }
			for i in 0 .. to_summarize.len {
				all_summaries << tree.ops.clone_summary(&to_summarize[i])
			}
			midpoint := (count + count % 2) / 2
			left_trees := clone_trees(&all_trees, 0, midpoint)
			right_trees := clone_trees(&all_trees, midpoint, count)
			left_summaries := clone_summaries(&all_summaries, 0, midpoint, &tree.ops)
			right_summaries := clone_summaries(&all_summaries, midpoint, count, &tree.ops)
			node.total = sum(&left_summaries, &tree.ops, cx)
			node.children = left_trees
			node.summaries = left_summaries
			return SumTree[T, S, C, K]{ ops: tree.ops, root: new_strong(Node[T, S, C, K]{ leaf: false, level: node.level, total: sum(&right_summaries, &tree.ops, cx), summaries: right_summaries, children: right_trees }) }
		}
		for i in 0 .. to_append.len { node.children << to_append[i].clone() }
		for i in 0 .. to_summarize.len {
			node.summaries << tree.ops.clone_summary(&to_summarize[i])
		}
		return none
	}
	count := node.values.len + other_node.values.len
	if count > node_capacity {
		mut all_items := clone_values(&node.values, 0, node.values.len, &tree.ops)
		defer { drop_owned(all_items) }
		for i in 0 .. other_node.values.len {
			all_items << tree.ops.clone_item(&other_node.values[i])
		}
		mut all_summaries := clone_summaries(&node.summaries, 0, node.summaries.len, &tree.ops)
		defer { drop_owned(all_summaries) }
		for i in 0 .. other_node.summaries.len {
			all_summaries << tree.ops.clone_summary(&other_node.summaries[i])
		}
		midpoint := (count + count % 2) / 2
		left_items := clone_values(&all_items, 0, midpoint, &tree.ops)
		right_items := clone_values(&all_items, midpoint, count, &tree.ops)
		left_summaries := clone_summaries(&all_summaries, 0, midpoint, &tree.ops)
		right_summaries := clone_summaries(&all_summaries, midpoint, count, &tree.ops)
		node.values = left_items
		node.summaries = left_summaries
		node.total = sum(&node.summaries, &tree.ops, cx)
		return SumTree[T, S, C, K]{ ops: tree.ops, root: new_strong(Node[T, S, C, K]{ total: sum(&right_summaries, &tree.ops, cx), values: right_items, summaries: right_summaries }) }
	}
	node.total = tree.ops.add_summary(&node.total, &other_node.total, cx)
	for i in 0 .. other_node.values.len {
		node.values << tree.ops.clone_item(&other_node.values[i])
	}
	for i in 0 .. other_node.summaries.len {
		node.summaries << tree.ops.clone_summary(&other_node.summaries[i])
	}
	return none
}

// appends the `large` tree to a `small` tree, assumes small.height() <= large.height()
fn append_large[T, S, C, K](small SumTree[T, S, C, K], mut large SumTree[T, S, C, K], cx &C) ?SumTree[T, S, C, K] {
	defer { drop_owned(small) }
	if small.height() == large.height() {
		if !small.root.get().is_underflowing() { return small.clone() }
		return merge_into_right(small.clone(), mut large, cx)
	}
	assert small.height() < large.height()
	large.make_unique()
	mut node := unsafe { large.root.get() }
	assert !node.leaf
	node.total = large.ops.add_summary(small.summary(), &node.total, cx)
	result := append_large(small.clone(), mut node.children[0], cx)
	node.summaries[0] = large.ops.clone_summary(node.children[0].summary())
	if split := result {
		if node.children.len < node_capacity {
			node.summaries.insert(0, large.ops.clone_summary(split.summary()))
			node.children.insert(0, split)
			return none
		}
		mut new_summaries := []S{cap: tree_base + 1}
		new_summaries << large.ops.clone_summary(split.summary())
		for i in 0 .. tree_base { new_summaries << large.ops.clone_summary(&node.summaries[i]) }
		mut new_children := []SumTree[T, S, C, K]{cap: tree_base + 1}
		new_children << split
		for i in 0 .. tree_base { new_children << node.children[i].clone() }
		node.summaries = clone_summaries(&node.summaries, tree_base, node.summaries.len, &large.ops)
		node.children = clone_trees(&node.children, tree_base, node.children.len)
		node.total = sum(&node.summaries, &large.ops, cx)
		return SumTree[T, S, C, K]{ ops: large.ops, root: new_strong(Node[T, S, C, K]{ leaf: false, level: node.level, total: sum(&new_summaries, &large.ops, cx), summaries: new_summaries, children: new_children }) }
	}
	return none
}

// Merge two nodes into `large`.
//
// `large` will contain the contents of `small` followed by its own data.
// If the combined data exceed the node capacity, returns a new node that
// holds the first half of the merged items and `large` is left with the
// second half
//
// The nodes must be on the same height
// It only makes sense to call this when `small` is underflowing
fn merge_into_right[T, S, C, K](small SumTree[T, S, C, K], mut large SumTree[T, S, C, K], cx &C) ?SumTree[T, S, C, K] {
	defer { drop_owned(small) }
	assert small.height() == large.height()
	large.make_unique()
	mut right := unsafe { large.root.get() }
	left := small.root.get()
	assert left.leaf == right.leaf
	count := if left.leaf {
		left.values.len + right.values.len
	} else {
		left.children.len + right.children.len
	}
	mut summaries := clone_summaries(&left.summaries, 0, left.summaries.len, &large.ops)
	for i in 0 .. right.summaries.len { summaries << large.ops.clone_summary(&right.summaries[i]) }
	if right.leaf {
		mut values := clone_values(&left.values, 0, left.values.len, &large.ops)
		for i in 0 .. right.values.len { values << large.ops.clone_item(&right.values[i]) }
		if count <= node_capacity {
			right.values = values
			right.summaries = summaries
			right.total = large.ops.add_summary(&left.total, &right.total, cx)
			return none
		}
		midpoint := (count + 1) / 2
		mut right_values := []T{cap: count - midpoint}
		for values.len > midpoint { move_last(mut right_values, mut values) }
		right_values.reverse_in_place()
		right.values = right_values
		left_values := values
		left_summaries := clone_summaries(&summaries, 0, midpoint, &large.ops)
		right.summaries = clone_summaries(&summaries, midpoint, count, &large.ops)
		drop_owned(summaries)
		right.total = sum(&right.summaries, &large.ops, cx)
		return SumTree[T, S, C, K]{ ops: large.ops, root: new_strong(Node[T, S, C, K]{ total: sum(&left_summaries, &large.ops, cx), values: left_values, summaries: left_summaries }) }
	}
	mut children := clone_trees(&left.children, 0, left.children.len)
	for i in 0 .. right.children.len { children << right.children[i].clone() }
	if count <= node_capacity {
		right.children = children
		right.summaries = summaries
		right.total = large.ops.add_summary(&left.total, &right.total, cx)
		return none
	}
	midpoint := (count + 1) / 2
	defer {
		drop_owned(children)
		drop_owned(summaries)
	}
	left_children := clone_trees(&children, 0, midpoint)
	right.children = clone_trees(&children, midpoint, count)
	left_summaries := clone_summaries(&summaries, 0, midpoint, &large.ops)
	right.summaries = clone_summaries(&summaries, midpoint, count, &large.ops)
	right.total = sum(&right.summaries, &large.ops, cx)
	return SumTree[T, S, C, K]{ ops: large.ops, root: new_strong(Node[T, S, C, K]{ leaf: false, level: right.level, total: sum(&left_summaries, &large.ops, cx), summaries: left_summaries, children: left_children }) }
}

pub fn (node &Node[T, S, C, K]) is_leaf() bool { return node.leaf }

pub fn (node &Node[T, S, C, K]) height() u8 { return node.level }

pub fn (node &'a Node[T, S, C, K]) summary['a]() &'a S { return &node.total }

pub fn (node &'a Node[T, S, C, K]) child_summaries['a]() &'a []S { return &node.summaries }

pub fn (node &'a Node[T, S, C, K]) child_trees['a]() &'a []SumTree[T, S, C, K] {
	if node.leaf { panic('Leaf nodes have no child trees') }
	return &node.children
}

pub fn (node &'a Node[T, S, C, K]) items['a]() &'a []T {
	if !node.leaf { panic('Internal nodes have no items') }
	return &node.values
}

pub fn (node &Node[T, S, C, K]) is_underflowing() bool {
	return if node.leaf { node.values.len < tree_base } else { node.children.len < tree_base }
}
