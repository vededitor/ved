// SPDX-License-Identifier: GPL-3.0-or-later
module sumtreecursor

pub struct CursorStackEntry['a, T, S, D] implements Owned {
	tree &'a Tree[T, S]
mut:
	child_index int
	position    D
}

pub fn (entry &CursorStackEntry['a, T, S, D]) index['a]() int { return entry.child_index }

pub fn (entry &CursorStackEntry['a, T, S, D]) debug['a](format fn (&D) string) string {
	return 'CursorStackEntry { index: ${entry.child_index}, position: ${format(&entry.position)} }'
}

pub struct TreeCursor['a, 'b, T, S, C, D] implements Owned, Drop {
pub:
	tree      &'a Tree[T, S]            @[required]
	cx        &'b C                     @[required]
	ops       CursorOperations[T, S, C] @[required]
	dimension Dimension[S, C, D]        @[required]
mut:
	stack     []CursorStackEntry['a, T, S, D]
	positions []D
	sought    bool
	at_end    bool
}

// Construct this value with a direct struct literal at the borrowing call site,
// then initialize it. This keeps the tree/context loans visible to upstream V.
pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) initialize['a, 'b]() {
	cursor.stack.clear()
	cursor.positions = [cursor.dimension.zero(cursor.cx)]
	cursor.sought = false
	cursor.at_end = cursor.tree.is_empty()
}

// Copy traversal state into a destination whose tree/context loans were declared
// directly by its caller. Returning a borrowed cursor from a generic factory
// loses source-loan propagation in current upstream V.
pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) clone_from['a, 'b](source &TreeCursor['a, 'b, T, S, C, D]) {
	assert voidptr(cursor.tree) == voidptr(source.tree), 'cursor clone requires the same tree borrow'
	assert voidptr(cursor.cx) == voidptr(source.cx), 'cursor clone requires the same context borrow'
	assert cursor.ops.clone_item == source.ops.clone_item && cursor.ops.clone_summary == source.ops.clone_summary && cursor.ops.zero == source.ops.zero && cursor.ops.add == source.ops.add, 'cursor clone requires the source operation table'
	assert cursor.dimension.zero == source.dimension.zero && cursor.dimension.clone_value == source.dimension.clone_value && cursor.dimension.add == source.dimension.add, 'cursor clone requires the source dimension'
	mut stack := []CursorStackEntry['a, T, S, D]{}
	for i in 0 .. source.stack.len {
		entry := &source.stack[i]
		stack << CursorStackEntry['a, T, S, D]{entry.tree, entry.child_index, source.dimension.clone_value(&entry.position)}
	}
	cursor.stack = stack
	cursor.positions = [source.dimension.clone_value(&source.positions[0])]
	cursor.sought = source.sought
	cursor.at_end = source.at_end
}

pub fn (cursor &TreeCursor['a, 'b, T, S, C, D]) debug['a, 'b](format fn (&D) string) string {
	mut entries := []string{}
	for i in 0 .. cursor.stack.len { entries << cursor.stack[i].debug(format) }
	return 'TreeCursor { tree_leaf: ${cursor.tree.node().leaf}, stack: ${entries}, position: ${format(&cursor.positions[0])}, did_seek: ${cursor.sought}, at_end: ${cursor.at_end} }'
}

fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) push['a, 'b](tree &'a Tree[T, S], index int, position D) {
	assert cursor.stack.len < 16, 'cursor tree depth exceeds 16'
	cursor.stack << CursorStackEntry['a, T, S, D]{tree, index, position}
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) reset['a, 'b]() {
	cursor.sought = false
	cursor.at_end = cursor.tree.is_empty()
	cursor.stack.clear()
	cursor.positions = [cursor.dimension.zero(cursor.cx)]
}

pub fn (cursor &'c TreeCursor['a, 'b, T, S, C, D]) start['a, 'b, 'c]() &'c D {
	return &cursor.positions[0]
}

pub fn (cursor &TreeCursor['a, 'b, T, S, C, D]) end['a, 'b]() D {
	if summary := cursor.item_summary() {
		return cursor.dimension.add(&cursor.positions[0], summary, cursor.cx)
	}
	return cursor.dimension.clone_value(&cursor.positions[0])
}

pub fn (cursor &TreeCursor['a, 'b, T, S, C, D]) assert_did_seek['a, 'b]() {
	assert cursor.sought, 'Must call `seek`, `next` or `prev` before calling this method'
}

pub fn (cursor &TreeCursor['a, 'b, T, S, C, D]) did_seek['a, 'b]() bool { return cursor.sought }

// Item is None, when the list is empty, or this cursor is at the end of the list.
pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) item['a, 'b]() ?&'a T {
	cursor.assert_did_seek()
	if cursor.stack.len == 0 { return none }
	entry := &cursor.stack[cursor.stack.len - 1]
	node := entry.tree.node()
	assert node.leaf
	if entry.child_index >= node.items.len { return none }
	return &node.items[entry.child_index]
}

pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) item_summary['a, 'b]() ?&'a S {
	cursor.assert_did_seek()
	if cursor.stack.len == 0 { return none }
	entry := &cursor.stack[cursor.stack.len - 1]
	node := entry.tree.node()
	assert node.leaf
	if entry.child_index >= node.summaries.len { return none }
	return &node.summaries[entry.child_index]
}

pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) next_leaf['a, 'b]() ?&'a Tree[T, S] {
	for i := cursor.stack.len - 2; i >= 0; i-- {
		entry := &cursor.stack[i]
		node := entry.tree.node()
		assert !node.leaf
		if entry.child_index < node.children.len - 1 {
			return node.children[entry.child_index + 1].leftmost_leaf()
		}
	}
	return none
}

pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) prev_leaf['a, 'b]() ?&'a Tree[T, S] {
	for i := cursor.stack.len - 2; i >= 0; i-- {
		entry := &cursor.stack[i]
		node := entry.tree.node()
		assert !node.leaf
		if entry.child_index != 0 { return node.children[entry.child_index - 1].rightmost_leaf() }
	}
	return none
}

pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) next_item['a, 'b]() ?&'a T {
	cursor.assert_did_seek()
	if cursor.stack.len == 0 {
		if cursor.at_end { return none }
		return cursor.tree.first()
	}
	entry := &cursor.stack[cursor.stack.len - 1]
	node := entry.tree.node()
	if entry.child_index == node.items.len - 1 {
		if next := cursor.next_leaf() { return next.first() }
		return none
	}
	if entry.child_index + 1 >= node.items.len { return none }
	return &node.items[entry.child_index + 1]
}

pub fn (cursor &'a TreeCursor['a, 'b, T, S, C, D]) prev_item['a, 'b]() ?&'a T {
	cursor.assert_did_seek()
	if cursor.stack.len == 0 {
		if cursor.at_end { return cursor.tree.last() }
		return none
	}
	entry := &cursor.stack[cursor.stack.len - 1]
	if entry.child_index == 0 {
		if previous := cursor.prev_leaf() { return previous.last() }
		return none
	}
	return &entry.tree.node().items[entry.child_index - 1]
}

fn accept[S](_ &S) bool { return true }

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) next['a, 'b]() {
	cursor.search_forward(accept[S])
}

pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) prev['a, 'b]() {
	cursor.search_backward(accept[S])
}

@[markused]
pub fn (mut cursor TreeCursor['a, 'b, T, S, C, D]) drop['a, 'b]() {
	drop_owned(cursor.stack)
	drop_owned(cursor.positions)
}
