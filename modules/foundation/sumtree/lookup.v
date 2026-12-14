module sumtree

pub struct Found['a, T, D] {
pub:
	start    D
	end      D
	item     ?&'a T
	previous ?&'a T
}

pub fn (tree &'a SumTree[T, S, C, K]) leftmost_leaf['a]() &'a SumTree[T, S, C, K] {
	node := tree.root.get()
	if node.leaf { return tree }
	return node.children[0].leftmost_leaf()
}

pub fn (tree &'a SumTree[T, S, C, K]) rightmost_leaf['a]() &'a SumTree[T, S, C, K] {
	node := tree.root.get()
	if node.leaf { return tree }
	return node.children[node.children.len - 1].rightmost_leaf()
}

pub fn (tree &'a SumTree[T, S, C, K]) first['a]() ?&'a T {
	leaf := tree.leftmost_leaf().root.get()
	if leaf.values.len == 0 { return none }
	return &leaf.values[0]
}

pub fn (tree &'a SumTree[T, S, C, K]) last['a]() ?&'a T {
	leaf := tree.rightmost_leaf().root.get()
	if leaf.values.len == 0 { return none }
	return &leaf.values[leaf.values.len - 1]
}

pub fn (tree &'a SumTree[T, S, C, K]) last_summary['a]() ?&'a S {
	leaf := tree.rightmost_leaf().root.get()
	if leaf.summaries.len == 0 { return none }
	return &leaf.summaries[leaf.summaries.len - 1]
}

pub fn (tree &SumTree[T, S, C, K]) extent[D](dimension DimensionOps[S, C, D], cx &C) D {
	zero := dimension.zero(cx)
	result := dimension.add(&zero, tree.summary(), cx)
	drop_owned(zero)
	return result
}

pub fn (tree &'a SumTree[T, S, C, K]) find_exact['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, cx &C) Found['a, T, D] {
	return tree.find_impl(dimension, target, bias, true, false, cx)
}

pub fn (tree &'a SumTree[T, S, C, K]) find['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, cx &C) Found['a, T, D] {
	return tree.find_impl(dimension, target, bias, false, false, cx)
}

pub fn (tree &'a SumTree[T, S, C, K]) find_with_prev['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, cx &C) Found['a, T, D] {
	return tree.find_impl(dimension, target, bias, false, true, cx)
}

fn (tree &'a SumTree[T, S, C, K]) find_impl['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, exact bool, with_prev bool, cx &C) Found['a, T, D] {
	end := tree.extent(dimension, cx)
	comparison := target.cmp(&end, cx)
	if comparison > 0 || (comparison == 0 && bias == .right) {
		return Found['a, T, D]{ start: dimension.clone_value(&end), end: end }
	}
	drop_owned(end)
	zero := dimension.zero(cx)
	if with_prev {
		return tree.find_with_prev_iterate(dimension, target, bias, exact, zero, none, cx)
	}
	return tree.find_iterate(dimension, target, bias, exact, false, zero, none, cx)
}

fn (tree &'a SumTree[T, S, C, K]) find_iterate['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, exact bool, with_prev bool, start D, previous ?&'a T, cx &C) Found['a, T, D] {
	node := tree.root.get()
	mut position := start
	mut prev := previous
	if !node.leaf {
		for i in 0 .. node.children.len {
			child_end := dimension.add(&position, &node.summaries[i], cx)
			comparison := target.cmp(&child_end, cx)
			if comparison < 0 || (comparison == 0 && bias == .left) {
				drop_owned(child_end)
				return node.children[i].find_iterate(dimension, target, bias, exact, with_prev, position, prev, cx)
			}
			if with_prev { prev = node.children[i].last() }
			position = child_end
		}
	} else {
		for i in 0 .. node.values.len {
			child_end := dimension.add(&position, &node.summaries[i], cx)
			comparison := target.cmp(&child_end, cx)
			found := if exact {
				comparison == 0
			} else {
				comparison < 0 || (comparison == 0 && bias == .left)
			}
			if found {
				return Found['a, T, D]{ start: position, end: child_end, item: &node.values[i], previous: prev }
			}
			if with_prev { prev = &node.values[i] }
			position = child_end
		}
	}
	return Found['a, T, D]{ start: dimension.clone_value(&position), end: position }
}

// The source has separate normal/previous loops. They share this recursive
// descent; the with_prev flag only changes predecessor tracking, never seeking.
fn (tree &'a SumTree[T, S, C, K]) find_with_prev_iterate['a, D](dimension DimensionOps[S, C, D], target &SeekTarget[C, D], bias Bias, exact bool, start D, previous ?&'a T, cx &C) Found['a, T, D] {
	return tree.find_iterate(dimension, target, bias, exact, true, start, previous, cx)
}

pub fn (mut tree SumTree[T, S, C, K]) update_first(update fn (&T) T, cx &C) {
	updated := tree.update_first_recursive(update, cx)
	drop_owned(updated)
}

pub fn (mut tree SumTree[T, S, C, K]) update_last(update fn (&T) T, cx &C) {
	updated := tree.update_last_recursive(update, cx)
	drop_owned(updated)
}

fn (mut tree SumTree[T, S, C, K]) update_first_recursive(update fn (&T) T, cx &C) ?S {
	return tree.update_edge_recursive(update, true, cx)
}

fn (mut tree SumTree[T, S, C, K]) update_last_recursive(update fn (&T) T, cx &C) ?S {
	return tree.update_edge_recursive(update, false, cx)
}

fn (mut tree SumTree[T, S, C, K]) update_edge_recursive(update fn (&T) T, first bool, cx &C) ?S {
	tree.make_unique()
	mut node := unsafe { tree.root.get() }
	if !node.leaf {
		index := if first { 0 } else { node.children.len - 1 }
		node.summaries[index] = node.children[index].update_edge_recursive(update, first, cx) or { panic('internal tree has an empty child') }
		node.total = sum(&node.summaries, &tree.ops, cx)
		return tree.ops.clone_summary(&node.total)
	}
	if node.values.len == 0 { return none }
	index := if first { 0 } else { node.values.len - 1 }
	node.values[index] = update(&node.values[index])
	node.summaries[index] = tree.ops.item_summary(&node.values[index], cx)
	node.total = sum(&node.summaries, &tree.ops, cx)
	return tree.ops.clone_summary(&node.total)
}
