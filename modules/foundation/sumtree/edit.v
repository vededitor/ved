module sumtree

pub enum EditKind {
	insert
	remove
}

pub struct Edit[T, K] {
pub:
	kind EditKind
	// Exactly one active owned element; inactive payloads own nothing.
	values []T
	keys   []K
}

pub fn insert_edit[T, K](item T) Edit[T, K] { return Edit[T, K]{ kind: .insert, values: [item] } }

pub fn remove_edit[T, K](key K) Edit[T, K] { return Edit[T, K]{ kind: .remove, keys: [key] } }

pub fn (edit &Edit[T, K]) key[S, C](ops &Operations[T, S, C, K]) K {
	return if edit.kind == .insert {
		ops.item_key(&edit.values[0])
	} else {
		ops.clone_key(&edit.keys[0])
	}
}

struct KeyTarget[K] implements Owned {
	key     K
	compare fn (&K, &K) int @[required]
}

fn compare_key_target[C, K](target &KeyTarget[K], position &K, _ &C) int {
	return target.compare(&target.key, position)
}

fn key_target[T, S, C, K](ops Operations[T, S, C, K], key K) SeekTarget[C, K] {
	return new_seek_target[C, K, KeyTarget[K]](KeyTarget[K]{ key: key, compare: ops.compare_key }, compare_key_target[C, K])
}

fn key_dimension[T, S, C, K](ops Operations[T, S, C, K]) DimensionOps[S, C, K] {
	return DimensionOps[S, C, K]{ zero: ops.zero_key, clone_value: ops.clone_key, add: ops.add_key }
}

pub fn (tree &'a SumTree[T, S, C, K]) get['a](key &K, cx &C) ?&'a T {
	target := key_target(tree.ops, tree.ops.clone_key(key))
	found := tree.find_exact(key_dimension(tree.ops), target, .left, cx)
	defer {
		drop_owned(found)
		drop_owned(target)
	}
	return found.item
}

pub fn (mut tree SumTree[T, S, C, K]) insert_or_replace(item T, cx &C) ?T {
	mut removed := tree.insert_sorted([item], cx)
	if removed.len == 0 { return none }
	return removed.pop()
}

pub fn (mut tree SumTree[T, S, C, K]) remove(key &K, cx &C) ?T {
	replacement, removed := remove_from_tree(&tree, key, cx)
	tree.root = replacement.root.clone()
	drop_owned(replacement)
	return removed
}

fn remove_from_tree[T, S, C, K](tree &SumTree[T, S, C, K], key &K, cx &C) (SumTree[T, S, C, K], ?T) {
	mut cursor := tree.cursor(key_dimension(tree.ops), cx)
	target := key_target(tree.ops, tree.ops.clone_key(key))
	mut next := cursor.slice(&target, .left)
	drop_owned(target)
	mut removed := ?T(none)
	if item := cursor.item() {
		item_key := tree.ops.item_key(item)
		if tree.ops.compare_key(&item_key, key) == 0 {
			removed = tree.ops.clone_item(item)
			cursor.next()
		}
		drop_owned(item_key)
	}
	next.append(cursor.suffix(), cx)
	drop_owned(cursor)
	return next, removed
}

// In-place quicksort matches Rust's unstable-key ordering contract. Swaps move
// each edit's active payload, preserving a single owner of every inserted item.
fn sort_edits[T, S, C, K](mut edits []Edit[T, K], ops &Operations[T, S, C, K], low int, high int) {
	if low >= high { return }
	pivot := edits[(low + high) / 2].key(ops)
	defer { drop_owned(pivot) }
	mut left := low
	mut right := high
	for left <= right {
		for left <= high {
			key := edits[left].key(ops)
			comparison := ops.compare_key(&key, &pivot)
			drop_owned(key)
			if comparison >= 0 { break }
			left++
		}
		for right >= low {
			key := edits[right].key(ops)
			comparison := ops.compare_key(&key, &pivot)
			drop_owned(key)
			if comparison <= 0 { break }
			right--
		}
		if left <= right {
			swap_edits(mut edits, left, right)
			left++
			right--
		}
	}
	if low < right { sort_edits(mut edits, ops, low, right) }
	if left < high { sort_edits(mut edits, ops, left, high) }
}

pub fn (mut tree SumTree[T, S, C, K]) edit(edits []Edit[T, K], cx &C) []T {
	mut ordered := edits
	if ordered.len == 0 { return []T{} }
	sort_edits(mut ordered, &tree.ops, 0, ordered.len - 1)
	if tree.is_empty() {
		mut items := []T{}
		ordered.reverse_in_place()
		for ordered.len > 0 {
			mut edit := ordered.pop()
			if edit.kind == .insert { items << edit.values.pop() }
			drop_owned(edit)
		}
		replacement := from_iter(tree.ops, items, cx)
		tree.root = replacement.root.clone()
		drop_owned(replacement)
		drop_owned(ordered)
		return []T{}
	}
	// A repeated key can replace items in more than one leaf, which only the slicing below
	// handles.
	mut distinct_inserts := true
	for i in 0 .. ordered.len {
		if ordered[i].kind != .insert {
			distinct_inserts = false
			break
		}
		if i > 0 {
			left := ordered[i - 1].key(&tree.ops)
			right := ordered[i].key(&tree.ops)
			comparison := tree.ops.compare_key(&left, &right)
			drop_owned(left)
			drop_owned(right)
			if comparison >= 0 {
				distinct_inserts = false
				break
			}
		}
	}
	if distinct_inserts {
		ordered.reverse_in_place()
		mut items := []T{cap: ordered.len}
		for ordered.len > 0 {
			mut edit := ordered.pop()
			items << edit.values.pop()
			drop_owned(edit)
		}
		drop_owned(ordered)
		return tree.insert_sorted(items, cx)
	}
	replacement, removed := edit_by_slicing(&tree, ordered, cx)
	tree.root = replacement.root.clone()
	drop_owned(replacement)
	return removed
}

fn edit_by_slicing[T, S, C, K](tree &SumTree[T, S, C, K], edits []Edit[T, K], cx &C) (SumTree[T, S, C, K], []T) {
	mut cursor := tree.cursor(key_dimension(tree.ops), cx)
	mut result := new_tree(tree.ops, cx)
	mut buffered := []T{}
	mut removed := []T{}
	initial_target := key_target(tree.ops, tree.ops.zero_key(cx))
	cursor.seek(&initial_target, .left)
	drop_owned(initial_target)
	mut input := edits
	input.reverse_in_place()
	for input.len > 0 {
		mut edit := input.pop()
		new_key := edit.key(&tree.ops)
		if old_item := cursor.item() {
			old_key := tree.ops.item_key(old_item)
			if tree.ops.compare_key(&old_key, &new_key) < 0 {
				// Move the buffered items before requesting the next cursor slice.
				mut batch := []T{cap: buffered.len}
				buffered.reverse_in_place()
				for buffered.len > 0 { batch << buffered.pop() }
				result.extend(batch, cx)
				target := key_target(tree.ops, tree.ops.clone_key(&new_key))
				result.append(cursor.slice(&target, .left), cx)
				drop_owned(target)
			}
			drop_owned(old_key)
		}
		if old_item := cursor.item() {
			old_key := tree.ops.item_key(old_item)
			if tree.ops.compare_key(&old_key, &new_key) == 0 {
				removed << tree.ops.clone_item(old_item)
				cursor.next()
			}
			drop_owned(old_key)
		}
		if edit.kind == .insert { buffered << edit.values.pop() }
		drop_owned(new_key)
		drop_owned(edit)
	}
	result.extend(buffered, cx)
	result.append(cursor.suffix(), cx)
	drop_owned(cursor)
	return result, removed
}

struct KeyItem[T, K] {
	key  K
	item T
}

struct InsertInput[T, K] {
mut:
	values []KeyItem[T, K]
}

// Inserts `items`, which are in key order with distinct keys, and returns the items they
// replace. Changes the tree in place, cloning only the nodes that other trees share.
pub fn (mut tree SumTree[T, S, C, K]) insert_sorted(items []T, cx &C) []T {
	mut source := items
	source.reverse_in_place()
	mut pairs := []KeyItem[T, K]{cap: source.len}
	for source.len > 0 {
		item := source.pop()
		key := tree.ops.item_key(&item)
		pairs << KeyItem[T, K]{ key: key, item: item }
	}
	pairs.reverse_in_place()
	mut input := InsertInput[T, K]{ values: pairs }
	defer { drop_owned(input) }
	mut removed := []T{}
	siblings := tree.insert_recursive(mut input, tree.ops.zero_key(cx), none, mut removed, cx)
	defer { drop_owned(siblings) }
	if siblings.len > 0 {
		mut height := tree.height()
		mut nodes := []SumTree[T, S, C, K]{}
		defer { drop_owned(nodes) }
		nodes << tree.clone()
		for i in 0 .. siblings.len { nodes << siblings[i].clone() }
		for nodes.len > 1 {
			height++
			nodes = group_children(tree.ops, nodes, height, cx)
		}
		if nodes.len > 0 { tree.root = nodes[0].root.clone() }
	}
	return removed
}

struct Split[T, S, C, K] {
	index    int
	siblings []SumTree[T, S, C, K]
}

// Inserts the leading `items` with keys up to `bound` into this subtree, which starts at
// `position`. Returns the siblings that the subtree splits off, in order.
fn (mut tree SumTree[T, S, C, K]) insert_recursive(mut input InsertInput[T, K], position K, bound ?K, mut removed []T, cx &C) []SumTree[T, S, C, K] {
	defer { drop_owned(bound) }
	tree.make_unique()
	mut node := unsafe { tree.root.get() }
	if node.leaf {
		drop_owned(position)
		mut old_items := []T{cap: node.values.len}
		node.values.reverse_in_place()
		for node.values.len > 0 { old_items << node.values.pop() }
		old_items.reverse_in_place()
		mut merged := []T{}
		for input.values.len > 0 {
			if boundary := bound {
				if tree.ops.compare_key(&input.values[input.values.len - 1].key, &boundary) > 0 {
					break
				}
			}
			pair := input.values.pop()
			for old_items.len > 0 {
				old_key := tree.ops.item_key(&old_items[old_items.len - 1])
				comparison := tree.ops.compare_key(&old_key, &pair.key)
				drop_owned(old_key)
				if comparison >= 0 { break }
				move_last(mut merged, mut old_items)
			}
			if old_items.len > 0 {
				old_key := tree.ops.item_key(&old_items[old_items.len - 1])
				if tree.ops.compare_key(&old_key, &pair.key) == 0 { move_last(mut removed, mut old_items) }
				drop_owned(old_key)
			}
			merged << pair.item
			// The partially moved pair still owns its key.
			drop_owned(pair.key)
		}
		for old_items.len > 0 { move_last(mut merged, mut old_items) }
		if merged.len == 0 { return []SumTree[T, S, C, K]{} }
		sizes := node_sizes(merged.len)
		merged.reverse_in_place()
		mut leaves := []SumTree[T, S, C, K]{cap: sizes.len}
		for size in sizes {
			mut chunk := []T{cap: size}
			for _ in 0 .. size { move_last(mut chunk, mut merged) }
			leaves << leaf_node(tree.ops, chunk, false, cx)
		}
		first := leaves.pop_left()
		tree.root = first.root.clone()
		drop_owned(first)
		return leaves
	}
	mut location := position
	defer { drop_owned(location) }
	mut splits := []Split[T, S, C, K]{}
	defer { drop_owned(splits) }
	for index in 0 .. node.children.len {
		if input.values.len == 0 { break }
		child_end := tree.ops.add_key(&location, &node.summaries[index], cx)
		// Keys past the end of the tree go to the last child.
		mut child_bound := ?K(none)
		if index + 1 == node.children.len {
			if limit := bound { child_bound = tree.ops.clone_key(&limit) }
		} else {
			child_bound = tree.ops.clone_key(&child_end)
		}
		mut within := true
		if limit := child_bound {
			within = tree.ops.compare_key(&input.values[input.values.len - 1].key, &limit) <= 0
		}
		if within {
			siblings := node.children[index].insert_recursive(mut input, tree.ops.clone_key(&location), child_bound, mut removed, cx)
			node.summaries[index] = tree.ops.clone_summary(node.children[index].summary())
			if siblings.len > 0 {
				splits << Split[T, S, C, K]{ index: index, siblings: siblings }
			} else {
				drop_owned(siblings)
			}
		} else {
			drop_owned(child_bound)
		}
		location = child_end
	}
	if splits.len == 0 {
		node.total = sum(&node.summaries, &tree.ops, cx)
		return []SumTree[T, S, C, K]{}
	}
	mut children := []SumTree[T, S, C, K]{}
	mut split_index := 0
	for index in 0 .. node.children.len {
		children << node.children[index].clone()
		if split_index < splits.len && splits[split_index].index == index {
			for j in 0 .. splits[split_index].siblings.len {
				children << splits[split_index].siblings[j].clone()
			}
			split_index++
		}
	}
	mut parents := group_children(tree.ops, children, node.level, cx)
	if parents.len > 0 {
		first := parents.pop_left()
		tree.root = first.root.clone()
		drop_owned(first)
	}
	return parents
}

// V has no public generic array swap. This is a bytewise move of two initialized
// slots, not a copy or destructor call; neither pointer escapes the exclusive
// array loan. The temporary has no independent typed owner.
fn swap_edits[T, K](mut edits []Edit[T, K], left int, right int) {
	if left == right { return }
	assert left >= 0 && right >= 0 && left < edits.len && right < edits.len
	unsafe {
		temp := malloc(int(sizeof(Edit[T, K])))
		vmemcpy(temp, &edits[left], int(sizeof(Edit[T, K])))
		vmemcpy(&edits[left], &edits[right], int(sizeof(Edit[T, K])))
		vmemcpy(&edits[right], temp, int(sizeof(Edit[T, K])))
		free(temp)
	}
}
