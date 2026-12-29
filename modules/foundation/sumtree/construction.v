module sumtree

pub fn unwrap_oob(fits bool) {
	if !fits { panic('item should fit into fixed size ArrayVec') }
}

pub fn sum[T, S, C, K](values &[]S, ops &Operations[T, S, C, K], cx &C) S {
	mut total := ops.zero_summary(cx)
	for i in 0 .. values.len { total = ops.add_summary(&total, &(*values)[i], cx) }
	return total
}

pub fn node_sizes(count int) []int {
	assert count >= 0
	nodes := (count + node_capacity - 1) / node_capacity
	mut result := []int{cap: nodes}
	for i in 0 .. nodes { result << count / nodes + int(i < count % nodes) }
	return result
}

fn clone_values[T, S, C, K](values &[]T, first int, last int, ops &Operations[T, S, C, K]) []T {
	mut result := []T{cap: last - first}
	for i in first .. last { result << ops.clone_item(&(*values)[i]) }
	return result
}

fn clone_summaries[T, S, C, K](values &[]S, first int, last int, ops &Operations[T, S, C, K]) []S {
	mut result := []S{cap: last - first}
	for i in first .. last { result << ops.clone_summary(&(*values)[i]) }
	return result
}

fn clone_trees[T, S, C, K](values &[]SumTree[T, S, C, K], first int, last int) []SumTree[T, S, C, K] {
	mut result := []SumTree[T, S, C, K]{cap: last - first}
	for i in first .. last { result << (*values)[i].clone() }
	return result
}

fn leaf_node[T, S, C, K](ops Operations[T, S, C, K], values []T, first_summary bool, cx &C) SumTree[T, S, C, K] {
	unwrap_oob(values.len <= node_capacity)
	mut summaries := []S{cap: values.len}
	for i in 0 .. values.len { summaries << ops.item_summary(&values[i], cx) }
	mut total := if first_summary && summaries.len > 0 {
		ops.clone_summary(&summaries[0])
	} else {
		ops.zero_summary(cx)
	}
	start := if first_summary && summaries.len > 0 { 1 } else { 0 }
	for i in start .. summaries.len { total = ops.add_summary(&total, &summaries[i], cx) }
	return SumTree[T, S, C, K]{ root: new_strong(Node[T, S, C, K]{ total: total, values: values, summaries: summaries }), ops: ops }
}

fn internal_node[T, S, C, K](ops Operations[T, S, C, K], children []SumTree[T, S, C, K], height u8, first_summary bool, cx &C) SumTree[T, S, C, K] {
	unwrap_oob(children.len <= node_capacity)
	mut summaries := []S{cap: children.len}
	for i in 0 .. children.len { summaries << ops.clone_summary(children[i].summary()) }
	mut total := if first_summary && summaries.len > 0 {
		ops.clone_summary(&summaries[0])
	} else {
		ops.zero_summary(cx)
	}
	start := if first_summary && summaries.len > 0 { 1 } else { 0 }
	for i in start .. summaries.len { total = ops.add_summary(&total, &summaries[i], cx) }
	return SumTree[T, S, C, K]{ root: new_strong(Node[T, S, C, K]{ leaf: false, level: height, total: total, summaries: summaries, children: children }), ops: ops }
}

pub fn from_item[T, S, C, K](ops Operations[T, S, C, K], item T, cx &C) SumTree[T, S, C, K] {
	mut tree := new_tree(ops, cx)
	tree.push(item, cx)
	return tree
}

// Transfer the last element of a reversed input to its destination.
fn move_last[T](mut chunk []T, mut nodes []T) {
	chunk << nodes.pop()
}

pub fn from_iter[T, S, C, K](ops Operations[T, S, C, K], items []T, cx &C) SumTree[T, S, C, K] {
	mut input := items
	// A reverse/pop cursor moves each owned item exactly once in original order.
	input.reverse_in_place()
	mut nodes := []SumTree[T, S, C, K]{}
	for input.len > 0 {
		mut chunk := []T{cap: node_capacity}
		for chunk.len < node_capacity && input.len > 0 { chunk << input.pop() }
		nodes << leaf_node(ops, chunk, true, cx)
	}
	mut height := u8(0)
	for nodes.len > 1 {
		height++
		nodes.reverse_in_place()
		mut parents := []SumTree[T, S, C, K]{}
		for nodes.len > 0 {
			mut chunk := []SumTree[T, S, C, K]{cap: node_capacity}
			for chunk.len < node_capacity && nodes.len > 0 { move_last(mut chunk, mut nodes) }
			parents << internal_node(ops, chunk, height, false, cx)
		}
		nodes = parents
	}
	if nodes.len == 0 { return new_tree(ops, cx) }
	assert nodes.len == 1
	return nodes.pop()
}

// The rayon executor is an imported scheduling boundary. This compiling
// fallback runs the same indexed chunk jobs in order; no summary, grouping or
// tree operation is delegated. A native parallel scheduler may run the pure
// leaf/internal jobs concurrently without changing their order or ownership.
pub fn from_par_iter[T, S, C, K](ops Operations[T, S, C, K], items []T, cx &C) SumTree[T, S, C, K] {
	mut input := items
	input.reverse_in_place()
	mut nodes := []SumTree[T, S, C, K]{}
	for input.len > 0 {
		mut chunk := []T{cap: node_capacity}
		for chunk.len < node_capacity && input.len > 0 { chunk << input.pop() }
		nodes << leaf_node(ops, chunk, true, cx)
	}
	mut height := u8(0)
	for nodes.len > 1 {
		height++
		nodes.reverse_in_place()
		mut parents := []SumTree[T, S, C, K]{}
		for nodes.len > 0 {
			mut chunk := []SumTree[T, S, C, K]{cap: node_capacity}
			for chunk.len < node_capacity && nodes.len > 0 { move_last(mut chunk, mut nodes) }
			parents << internal_node(ops, chunk, height, true, cx)
		}
		nodes = parents
	}
	if nodes.len == 0 { return new_tree(ops, cx) }
	assert nodes.len == 1
	return nodes.pop()
}

pub fn default_tree[T, S, C, K](ops Operations[T, S, C, K], cx &C) SumTree[T, S, C, K] {
	return new_tree(ops, cx)
}

pub fn (mut tree SumTree[T, S, C, K]) extend(items []T, cx &C) {
	tree.append(from_iter(tree.ops, items, cx), cx)
}

pub fn (mut tree SumTree[T, S, C, K]) par_extend(items []T, cx &C) {
	tree.append(from_par_iter(tree.ops, items, cx), cx)
}

pub fn (mut tree SumTree[T, S, C, K]) push(item T, cx &C) {
	tree.append(leaf_node(tree.ops, [item], true, cx), cx)
}

fn from_child_trees[T, S, C, K](left SumTree[T, S, C, K], right SumTree[T, S, C, K], cx &C) SumTree[T, S, C, K] {
	level := left.height() + 1
	ops := left.ops
	return internal_node(ops, [left, right], level, false, cx)
}

fn group_children[T, S, C, K](ops Operations[T, S, C, K], children []SumTree[T, S, C, K], height u8, cx &C) []SumTree[T, S, C, K] {
	sizes := node_sizes(children.len)
	mut input := children
	input.reverse_in_place()
	mut result := []SumTree[T, S, C, K]{cap: sizes.len}
	for size in sizes {
		mut chunk := []SumTree[T, S, C, K]{cap: size}
		for _ in 0 .. size { move_last(mut chunk, mut input) }
		result << internal_node(ops, chunk, height, false, cx)
	}
	return result
}
