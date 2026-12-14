// SPDX-License-Identifier: GPL-3.0-or-later
module sumtreecursor

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) search_forward['a, 'b](predicate fn (&S) bool) {
	mut descend := false
	if cursor.stack.len == 0 {
		if !cursor.at_end {
			cursor.push(cursor.tree, 0, cursor.dimension.zero(cursor.cx))
			descend = true
		}
		cursor.sought = true
	}
	for cursor.stack.len > 0 {
		slot := cursor.stack.len - 1
		tree := cursor.stack[slot].tree
		node := tree.node()
		if !node.leaf {
			if !descend {
				cursor.stack[slot].child_index++
				cursor.stack[slot].position = cursor.dimension.clone_value(&cursor.positions[0])
			}
			for cursor.stack[slot].child_index < node.summaries.len {
				i := cursor.stack[slot].child_index
				if predicate(&node.summaries[i]) { break }
				cursor.stack[slot].child_index++
				cursor.stack[slot].position = cursor.dimension.add(&cursor.stack[slot].position, &node.summaries[i], cursor.cx)
				cursor.positions[0] = cursor.dimension.add(&cursor.positions[0], &node.summaries[i], cursor.cx)
			}
			i := cursor.stack[slot].child_index
			if i < node.children.len {
				cursor.push(&node.children[i], 0, cursor.dimension.clone_value(&cursor.positions[0]))
				descend = true
				continue
			}
		} else {
			if !descend {
				i := cursor.stack[slot].child_index
				cursor.stack[slot].child_index++
				cursor.stack[slot].position = cursor.dimension.add(&cursor.stack[slot].position, &node.summaries[i], cursor.cx)
				cursor.positions[0] = cursor.dimension.add(&cursor.positions[0], &node.summaries[i], cursor.cx)
			}
			for cursor.stack[slot].child_index < node.summaries.len {
				i := cursor.stack[slot].child_index
				if predicate(&node.summaries[i]) { return }
				cursor.stack[slot].child_index++
				cursor.stack[slot].position = cursor.dimension.add(&cursor.stack[slot].position, &node.summaries[i], cursor.cx)
				cursor.positions[0] = cursor.dimension.add(&cursor.positions[0], &node.summaries[i], cursor.cx)
			}
		}
		drop_owned(cursor.stack.pop())
		descend = false
	}
	cursor.at_end = cursor.stack.len == 0
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) search_backward['a, 'b](predicate fn (&S) bool) {
	if !cursor.sought {
		cursor.sought = true
		cursor.at_end = true
	}
	if cursor.at_end {
		cursor.positions[0] = cursor.dimension.zero(cursor.cx)
		cursor.at_end = cursor.tree.is_empty()
		if !cursor.tree.is_empty() {
			position := cursor.dimension.add(&cursor.positions[0], cursor.tree.summary(), cursor.cx)
			cursor.push(cursor.tree, cursor.tree.node().summaries.len, position)
		}
	}
	mut descending := false
	for cursor.stack.len > 0 {
		slot := cursor.stack.len - 1
		cursor.positions[0] = if slot > 0 {
			cursor.dimension.clone_value(&cursor.stack[slot - 1].position)
		} else {
			cursor.dimension.zero(cursor.cx)
		}
		if !descending {
			if cursor.stack[slot].child_index == 0 {
				drop_owned(cursor.stack.pop())
				continue
			}
			cursor.stack[slot].child_index--
		}
		node := cursor.stack[slot].tree.node()
		i := cursor.stack[slot].child_index
		for before in 0 .. i {
			cursor.positions[0] = cursor.dimension.add(&cursor.positions[0], &node.summaries[before], cursor.cx)
		}
		cursor.stack[slot].position = cursor.dimension.clone_value(&cursor.positions[0])
		descending = predicate(&node.summaries[i])
		if !node.leaf {
			if descending {
				child := &node.children[i]
				cursor.push(child, child.node().summaries.len - 1, cursor.dimension.zero(cursor.cx))
			}
		} else if descending {
			break
		}
	}
}

// Returns whether we found the item you were seeking for.
pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) seek['a, 'b](target &Target[C, D], bias Bias) bool {
	cursor.reset()
	return cursor.seek_forward(target, bias)
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) seek_forward['a, 'b](target &Target[C, D], bias Bias) bool {
	mut aggregate := new_aggregate[T, S, C, D](.skip, cursor.ops, cursor.dimension, cursor.cx)
	found := cursor.seek_internal(target, bias, mut aggregate)
	drop_owned(aggregate)
	return found
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) slice['a, 'b](target &Target[C, D], bias Bias) Tree[T, S] {
	mut aggregate := new_aggregate[T, S, C, D](.slice, cursor.ops, cursor.dimension, cursor.cx)
	cursor.seek_internal(target, bias, mut aggregate)
	return finish_slice[T, S, C, D](aggregate, cursor.cx)
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) suffix['a, 'b]() Tree[T, S] {
	target := end_target[C, D]()
	return cursor.slice(&target, .right)
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) summary['a, 'b, O](target &Target[C, D], bias Bias, dimension Dimension[S, C, O]) O {
	mut aggregate := new_aggregate[T, S, C, O](.summary, cursor.ops, dimension, cursor.cx)
	cursor.seek_internal(target, bias, mut aggregate)
	return take_summary[T, S, C, O](aggregate)
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) seek_internal['a, 'b, O](target &Target[C, D], bias Bias, mut aggregate Aggregate[T, S, C, O]) bool {
	assert target.cmp(&cursor.positions[0], cursor.cx) >= 0, 'cannot seek backward'
	if !cursor.sought {
		cursor.sought = true
		cursor.push(cursor.tree, 0, cursor.dimension.zero(cursor.cx))
	}
	mut ascending := false
	for cursor.stack.len > 0 {
		slot := cursor.stack.len - 1
		node := cursor.stack[slot].tree.node()
		if !node.leaf {
			if ascending {
				cursor.stack[slot].child_index++
				cursor.stack[slot].position = cursor.dimension.clone_value(&cursor.positions[0])
			}
			mut descended := false
			for cursor.stack[slot].child_index < node.children.len {
				i := cursor.stack[slot].child_index
				child_end := cursor.dimension.add(&cursor.positions[0], &node.summaries[i], cursor.cx)
				comparison := target.cmp(&child_end, cursor.cx)
				if comparison > 0 || (comparison == 0 && bias == .right) {
					cursor.positions[0] = child_end
					aggregate.push_tree(&node.children[i], &node.summaries[i], cursor.cx)
					cursor.stack[slot].child_index++
					cursor.stack[slot].position = cursor.dimension.clone_value(&cursor.positions[0])
				} else {
					drop_owned(child_end)
					cursor.push(&node.children[i], 0, cursor.dimension.clone_value(&cursor.positions[0]))
					ascending = false
					descended = true
					break
				}
			}
			if descended { continue }
		} else {
			aggregate.begin_leaf()
			mut stopped := false
			for cursor.stack[slot].child_index < node.items.len {
				i := cursor.stack[slot].child_index
				child_end := cursor.dimension.add(&cursor.positions[0], &node.summaries[i], cursor.cx)
				comparison := target.cmp(&child_end, cursor.cx)
				if comparison > 0 || (comparison == 0 && bias == .right) {
					cursor.positions[0] = child_end
					aggregate.push_item(&node.items[i], &node.summaries[i], cursor.cx)
					cursor.stack[slot].child_index++
				} else {
					drop_owned(child_end)
					stopped = true
					break
				}
			}
			aggregate.end_leaf(cursor.cx)
			if stopped { break }
		}
		drop_owned(cursor.stack.pop())
		ascending = true
	}
	cursor.at_end = cursor.stack.len == 0
	mut endpoint := cursor.dimension.clone_value(&cursor.positions[0])
	if bias == .left {
		if item_summary := cursor.item_summary() {
			endpoint = cursor.dimension.add(&endpoint, item_summary, cursor.cx)
		}
	}
	found := target.cmp(&endpoint, cursor.cx) == 0
	drop_owned(endpoint)
	return found
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) iter_next['a, 'b]() ?&'a T {
	if !cursor.sought { cursor.next() }
	value := cursor.item() or { return none }
	cursor.next()
	return value
}
