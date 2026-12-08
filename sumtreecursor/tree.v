// SPDX-License-Identifier: GPL-3.0-or-later
module sumtreecursor

// Associated Rust types become explicit parameters. Clone callbacks return
// independent owners; summary and dimension arguments remain borrowed.
pub struct CursorOperations[T, S, C] {
pub:
	clone_item    fn (&T) T         @[required]
	clone_summary fn (&S) S         @[required]
	zero          fn (&C) S         @[required]
	add           fn (&S, &S, &C) S @[required]
}

pub struct Dimension[S, C, D] {
pub:
	zero        fn (&C) D         @[required]
	clone_value fn (&D) D         @[required]
	add         fn (&D, &S, &C) D @[required]
}

pub struct Target[C, D] {
pub:
	compare fn (&D, &C) int @[required]
}

pub fn (target &Target[C, D]) cmp(value &D, cx &C) int { return target.compare(value, cx) }

pub struct End {}

fn always_greater[C, D](_ &D, _ &C) int { return 1 }

pub fn end_target[C, D]() Target[C, D] { return Target[C, D]{ compare: always_greater[C, D] } }

pub fn new_end() End { return End{} }

pub fn (_ &End) cmp[C, D](_ &D, _ &C) int { return 1 }

pub fn (_ &End) str() string { return 'End' }

pub enum Bias {
	left
	right
}

// Narrow immutable SumTree adapter using the existing real Arc wrapper.
// Whole subtrees are shared; partial leaf values are independently cloned.
@[heap]
pub struct Tree[T, S] {
	root CursorStrong[CursorNode[T, S]] @[required]
}

pub struct CursorNode[T, S] {
pub:
	leaf      bool
	items     []T
	summaries []S
	children  []Tree[T, S]
	total     S
}

pub fn (tree &Tree[T, S]) clone() Tree[T, S] { return Tree[T, S]{tree.root.clone()} }

pub fn (tree &'a Tree[T, S]) node['a]() &'a CursorNode[T, S] { return tree.root.get() }

pub fn (tree &'a Tree[T, S]) summary['a]() &'a S { return &tree.node().total }

pub fn (tree &Tree[T, S]) is_empty() bool { return tree.node().leaf && tree.node().items.len == 0 }

pub fn (tree &Tree[T, S]) shares_root(other &Tree[T, S]) bool {
	return cursor_strong_ptr_eq(&tree.root, &other.root)
}

pub fn leaf[T, S, C](items []T, summaries []S, ops &CursorOperations[T, S, C], cx &C) Tree[T, S] {
	assert items.len == summaries.len && items.len <= 12
	mut total := ops.zero(cx)
	for i in 0 .. summaries.len { total = ops.add(&total, &summaries[i], cx) }
	return Tree[T, S]{new_cursor_strong(CursorNode[T, S]{ leaf: true, items: items, summaries: summaries, total: total })}
}

pub fn branch[T, S, C](children []Tree[T, S], ops &CursorOperations[T, S, C], cx &C) Tree[T, S] {
	assert children.len > 0 && children.len <= 12
	mut total := ops.zero(cx)
	mut summaries := []S{cap: children.len}
	for i in 0 .. children.len {
		summary := children[i].summary()
		total = ops.add(&total, summary, cx)
		summaries << ops.clone_summary(summary)
	}
	return Tree[T, S]{new_cursor_strong(CursorNode[T, S]{ leaf: false, children: children, summaries: summaries, total: total })}
}

pub fn empty_tree[T, S, C](ops &CursorOperations[T, S, C], cx &C) Tree[T, S] {
	return leaf[T, S, C]([]T{}, []S{}, ops, cx)
}

pub fn join_trees[T, S, C](parts []Tree[T, S], ops &CursorOperations[T, S, C], cx &C) Tree[T, S] {
	if parts.len == 0 {
		drop_owned(parts)
		return empty_tree[T, S, C](ops, cx)
	}
	if parts.len == 1 {
		result := parts[0].clone()
		drop_owned(parts)
		return result
	}
	mut level := []Tree[T, S]{}
	for i in 0 .. parts.len { level << parts[i].clone() }
	drop_owned(parts)
	for level.len > 1 {
		mut next := []Tree[T, S]{}
		for start := 0; start < level.len; start += 12 {
			mut children := []Tree[T, S]{}
			last := if start + 12 < level.len { start + 12 } else { level.len }
			for i in start .. last { children << level[i].clone() }
			next << branch[T, S, C](children, ops, cx)
		}
		level = next
	}
	result := level[0].clone()
	drop_owned(level)
	return result
}

pub fn (tree &'a Tree[T, S]) leftmost_leaf['a]() &'a Tree[T, S] {
	if tree.node().leaf { return tree }
	return tree.node().children[0].leftmost_leaf()
}

pub fn (tree &'a Tree[T, S]) rightmost_leaf['a]() &'a Tree[T, S] {
	if tree.node().leaf { return tree }
	return tree.node().children[tree.node().children.len - 1].rightmost_leaf()
}

pub fn (tree &'a Tree[T, S]) first['a]() ?&'a T {
	node := tree.leftmost_leaf().node()
	if node.items.len == 0 { return none }
	return &node.items[0]
}

pub fn (tree &'a Tree[T, S]) last['a]() ?&'a T {
	node := tree.rightmost_leaf().node()
	if node.items.len == 0 { return none }
	return &node.items[node.items.len - 1]
}
