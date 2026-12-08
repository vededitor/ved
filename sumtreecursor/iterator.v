// SPDX-License-Identifier: GPL-3.0-or-later
module sumtreecursor

struct IterEntry['a, T, S] {
	tree &'a Tree[T, S]
mut:
	index int
}

pub struct TreeIter['a, T, S] implements Owned, Drop {
pub:
	tree &'a Tree[T, S] @[required]
mut:
	stack []IterEntry['a, T, S]
}

pub struct SizeHint {
pub:
	lower int
	upper ?int
}

pub fn (mut iterator TreeIter['a, T, S]) initialize['a]() { iterator.stack.clear() }

@[markused]
pub fn (mut iterator TreeIter['a, T, S]) drop['a]() { drop_owned(iterator.stack) }

fn (mut iterator TreeIter['a, T, S]) push['a](tree &'a Tree[T, S]) {
	assert iterator.stack.len < 16
	iterator.stack << IterEntry['a, T, S]{tree, 0}
}

pub fn (mut iterator TreeIter['a, T, S]) next['a]() ?&'a T {
	mut descend := false
	if iterator.stack.len == 0 {
		iterator.push(iterator.tree)
		descend = true
	}
	for iterator.stack.len > 0 {
		slot := iterator.stack.len - 1
		if !descend { iterator.stack[slot].index++ }
		entry := &iterator.stack[slot]
		node := entry.tree.node()
		if node.leaf {
			if entry.index < node.items.len { return &node.items[entry.index] }
		} else if entry.index < node.children.len {
			iterator.push(&node.children[entry.index])
			descend = true
			continue
		}
		drop_owned(iterator.stack.pop())
		descend = false
	}
	return none
}

pub fn (mut iterator TreeIter['a, T, S]) last['a]() ?&'a T {
	iterator.stack.clear()
	return iterator.tree.last()
}

pub fn (iterator &TreeIter['a, T, S]) size_hint['a]() SizeHint {
	if iterator.stack.len > 0 {
		entry := &iterator.stack[iterator.stack.len - 1]
		return SizeHint{entry.tree.node().summaries.len - entry.index, none}
	}
	return SizeHint{iterator.tree.node().summaries.len, none}
}

pub struct FilteredTreeCursor['a, 'b, T, S, C, D] implements Owned {
pub:
	predicate fn (&S) bool @[required]
pub mut:
	cursor TreeCursor['a, 'b, T, S, C, D] @[required]
}

pub fn (mut filtered FilteredTreeCursor['a, 'b, T, S, C, D]) initialize['a, 'b]() {
	filtered.cursor.initialize()
}

pub fn (filtered &'c FilteredTreeCursor['a, 'b, T, S, C, D]) start['a, 'b, 'c]() &'c D {
	return filtered.cursor.start()
}

pub fn (filtered &FilteredTreeCursor['a, 'b, T, S, C, D]) end['a, 'b]() D {
	return filtered.cursor.end()
}

pub fn (filtered &FilteredTreeCursor['a, 'b, T, S, C, D]) item['a, 'b]() ?&'a T {
	return filtered.cursor.item()
}

pub fn (filtered &FilteredTreeCursor['a, 'b, T, S, C, D]) item_summary['a, 'b]() ?&'a S {
	return filtered.cursor.item_summary()
}

pub fn (mut filtered FilteredTreeCursor['a, 'b, T, S, C, D]) next['a, 'b]() {
	filtered.cursor.search_forward(filtered.predicate)
}

pub fn (mut filtered FilteredTreeCursor['a, 'b, T, S, C, D]) prev['a, 'b]() {
	filtered.cursor.search_backward(filtered.predicate)
}

pub fn (mut filtered FilteredTreeCursor['a, 'b, T, S, C, D]) iter_next['a, 'b]() ?&'a T {
	if !filtered.cursor.did_seek() { filtered.next() }
	value := filtered.item() or { return none }
	filtered.cursor.search_forward(filtered.predicate)
	return value
}
