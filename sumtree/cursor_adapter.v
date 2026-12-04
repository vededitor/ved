module sumtree

// cursor.rs is a separate Rust source. These typed, borrowing V cursors are the
// compiling adapter for its Iter/Cursor/FilterCursor operations used here.
// Full subtrees in slices are shared; an iterator never owns or copies an item.
pub struct ItemRef['a, T, S] {
pub:
	value   &'a T
	summary &'a S
}

pub struct Iter['a, T, S] {
mut:
	entries []ItemRef['a, T, S]
	index   int
}

fn (tree &'a SumTree[T, S, C, K]) collect_refs['a](mut result []ItemRef['a, T, S]) {
	node := tree.root.get()
	if node.leaf {
		for i in 0 .. node.values.len {
			result << ItemRef['a, T, S]{ value: &node.values[i], summary: &node.summaries[i] }
		}
	} else {
		for i in 0 .. node.children.len { node.children[i].collect_refs(mut result) }
	}
}

pub fn (tree &'a SumTree[T, S, C, K]) iter['a]() Iter['a, T, S] {
	mut entries := []ItemRef['a, T, S]{}
	tree.collect_refs(mut entries)
	return Iter['a, T, S]{ entries: entries }
}

pub fn (mut iter Iter['a, T, S]) next['a]() ?&'a T {
	if iter.index >= iter.entries.len { return none }
	value := iter.entries[iter.index].value
	iter.index++
	return value
}

pub fn (tree &SumTree[T, S, C, K]) items(_ &C) []T {
	mut iterator := tree.iter()
	mut result := []T{cap: iterator.entries.len}
	for {
		value := iterator.next() or { break }
		result << tree.ops.clone_item(value)
	}
	return result
}

pub fn (tree &SumTree[T, S, C, K]) eq(other &SumTree[T, S, C, K]) bool {
	mut left := tree.iter()
	mut right := other.iter()
	for {
		value := left.next() or { return right.next() == none }
		other_value := right.next() or { return false }
		if !tree.ops.equal_item(value, other_value) { return false }
	}
	return true
}

pub struct Cursor['a, T, S, C, K, D] {
	tree      &'a SumTree[T, S, C, K]
	cx        &'a C
	dimension DimensionOps[S, C, D]
mut:
	entries  []ItemRef['a, T, S]
	index    int = -1
	position D
}

pub fn (tree &'a SumTree[T, S, C, K]) cursor['a, D](dimension DimensionOps[S, C, D], cx &'a C) Cursor['a, T, S, C, K, D] {
	mut entries := []ItemRef['a, T, S]{}
	tree.collect_refs(mut entries)
	return Cursor['a, T, S, C, K, D]{ tree: tree, cx: cx, dimension: dimension, entries: entries, position: dimension.zero(cx) }
}

pub fn (cursor &'a Cursor['a, T, S, C, K, D]) item['a]() ?&'a T {
	if cursor.index < 0 || cursor.index >= cursor.entries.len { return none }
	return cursor.entries[cursor.index].value
}

pub fn (mut cursor Cursor['a, T, S, C, K, D]) next['a]() {
	if cursor.index >= 0 && cursor.index < cursor.entries.len {
		cursor.position = cursor.dimension.add(&cursor.position, cursor.entries[cursor.index].summary, cursor.cx)
	}
	if cursor.index < cursor.entries.len { cursor.index++ }
}

pub fn (mut cursor Cursor['a, T, S, C, K, D]) seek['a](target &SeekTarget[C, D], bias Bias) {
	cursor.index = 0
	cursor.position = cursor.dimension.zero(cursor.cx)
	cursor.seek_forward(target, bias)
}

fn (mut cursor Cursor['a, T, S, C, K, D]) seek_forward['a](target &SeekTarget[C, D], bias Bias) {
	if cursor.index < 0 { cursor.index = 0 }
	for cursor.index < cursor.entries.len {
		end := cursor.dimension.add(&cursor.position, cursor.entries[cursor.index].summary, cursor.cx)
		comparison := target.cmp(&end, cursor.cx)
		if comparison < 0 || (comparison == 0 && bias == .left) {
			drop_owned(end)
			return
		}
		cursor.position = end
		cursor.index++
	}
}

pub fn (mut cursor Cursor['a, T, S, C, K, D]) slice['a](target &SeekTarget[C, D], bias Bias) SumTree[T, S, C, K] {
	first := if cursor.index < 0 { 0 } else { cursor.index }
	cursor.seek_forward(target, bias)
	return cursor.tree.slice_indices(first, cursor.index, cursor.cx)
}

pub fn (cursor &Cursor['a, T, S, C, K, D]) suffix['a]() SumTree[T, S, C, K] {
	first := if cursor.index < 0 { 0 } else { cursor.index }
	return cursor.tree.slice_indices(first, cursor.entries.len, cursor.cx)
}

pub fn (tree &SumTree[T, S, C, K]) len() int {
	node := tree.root.get()
	if node.leaf { return node.values.len }
	mut total := 0
	for i in 0 .. node.children.len { total += node.children[i].len() }
	return total
}

fn (tree &SumTree[T, S, C, K]) slice_indices(first int, last int, cx &C) SumTree[T, S, C, K] {
	assert first >= 0 && first <= last && last <= tree.len()
	if first == 0 && last == tree.len() { return tree.clone() }
	if first == last { return new_tree(tree.ops, cx) }
	node := tree.root.get()
	if node.leaf {
		return leaf_node(tree.ops, clone_values(&node.values, first, last, &tree.ops), false, cx)
	}
	mut result := new_tree(tree.ops, cx)
	mut offset := 0
	for i in 0 .. node.children.len {
		count := node.children[i].len()
		if last > offset && first < offset + count {
			start := if first > offset { first - offset } else { 0 }
			end := if last < offset + count { last - offset } else { count }
			result.append(node.children[i].slice_indices(start, end, cx), cx)
		}
		offset += count
		if offset >= last { break }
	}
	return result
}

pub fn (tree &'a SumTree[T, S, C, K]) filter['a](filter_node fn (&S) bool, _ &C) Iter['a, T, S] {
	mut entries := []ItemRef['a, T, S]{}
	tree.collect_filtered(filter_node, mut entries)
	return Iter['a, T, S]{ entries: entries }
}

fn (tree &'a SumTree[T, S, C, K]) collect_filtered['a](filter_node fn (&S) bool, mut entries []ItemRef['a, T, S]) {
	node := tree.root.get()
	if !filter_node(&node.total) { return }
	if node.leaf {
		for i in 0 .. node.values.len {
			if filter_node(&node.summaries[i]) {
				entries << ItemRef['a, T, S]{ value: &node.values[i], summary: &node.summaries[i] }
			}
		}
	} else {
		for i in 0 .. node.children.len {
			node.children[i].collect_filtered(filter_node, mut entries)
		}
	}
}
