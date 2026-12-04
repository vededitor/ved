module sumtree

// Rust's associated Item::Summary, Summary::Context and KeyedItem::Key are
// explicit type parameters. The operation table carries their implementations;
// all data and node ownership remains in the generic tree, not an adapter.
pub struct Operations[T, S, C, K] {
pub:
	clone_item    fn (&T) T         @[required]
	clone_summary fn (&S) S         @[required]
	equal_item    fn (&T, &T) bool  @[required]
	item_summary  fn (&T, &C) S     @[required]
	zero_summary  fn (&C) S         @[required]
	add_summary   fn (&S, &S, &C) S @[required]
	item_key      fn (&T) K         @[required]
	clone_key     fn (&K) K         @[required]
	compare_key   fn (&K, &K) int   @[required]
	zero_key      fn (&C) K         @[required]
	add_key       fn (&K, &S, &C) K @[required]
}

pub struct DimensionOps[S, C, D] {
pub:
	zero        fn (&C) D         @[required]
	clone_value fn (&D) D         @[required]
	add         fn (&D, &S, &C) D @[required]
}

pub struct SeekTarget[C, D] implements Owned {
	slot    ArcSlot
	compare fn (voidptr, &D, &C) int @[required]
}

pub enum Bias {
	left
	right
}

pub fn (b Bias) invert() Bias { return if b == .left { .right } else { .left } }

pub const tree_base = 6
pub const node_capacity = 2 * tree_base

pub struct SumTree[T, S, C, K] implements IClone, Owned {
mut:
	root Strong[sumtree.Node[T, S, C, K]]
pub:
	ops Operations[T, S, C, K]
}

// The two Rust node variants use one tagged storage record, so arrays always
// have a single owner and recursive destruction uses V's generated cleanup.
pub struct Node[T, S, C, K] implements Owned {
mut:
	level     u8
	leaf      bool = true
	total     S
	values    []T
	summaries []S
	children  []SumTree[T, S, C, K]
}

pub fn (tree &SumTree[T, S, C, K]) clone() SumTree[T, S, C, K] {
	return SumTree[T, S, C, K]{ root: tree.root.clone(), ops: tree.ops }
}

pub fn new_tree[T, S, C, K](ops Operations[T, S, C, K], cx &C) SumTree[T, S, C, K] {
	return from_summary[T, S, C, K](ops, ops.zero_summary(cx))
}

pub fn from_summary[T, S, C, K](ops Operations[T, S, C, K], total S) SumTree[T, S, C, K] {
	return SumTree[T, S, C, K]{ root: new_strong(Node[T, S, C, K]{ total: total }), ops: ops }
}

pub fn (tree &'a SumTree[T, S, C, K]) summary['a]() &'a S {
	return &tree.root.get().total
}

fn clone_node[T, S, C, K](node &Node[T, S, C, K], ops &Operations[T, S, C, K]) Node[T, S, C, K] {
	mut values := []T{cap: node.values.len}
	for i in 0 .. node.values.len { values << ops.clone_item(&node.values[i]) }
	mut summaries := []S{cap: node.summaries.len}
	for i in 0 .. node.summaries.len { summaries << ops.clone_summary(&node.summaries[i]) }
	mut children := []SumTree[T, S, C, K]{cap: node.children.len}
	for i in 0 .. node.children.len { children << node.children[i].clone() }
	return Node[T, S, C, K]{ level: node.level, leaf: node.leaf, total: ops.clone_summary(&node.total), values: values, summaries: summaries, children: children }
}

// Arc::make_mut: a mutable tree loan excludes outstanding node loans. Nodes
// never expose Weak handles. Only a unique allocation is cast mutable; shared
// nodes are cloned first, preserving copy-on-write snapshots and child sharing.
fn (mut tree SumTree[T, S, C, K]) make_unique() {
	if tree.root.strong_count() != 1 {
		tree.root = new_strong(clone_node(tree.root.get(), &tree.ops))
	}
}

pub fn (tree &SumTree[T, S, C, K]) is_empty() bool {
	node := tree.root.get()
	return node.leaf && node.values.len == 0
}

pub fn (tree &SumTree[T, S, C, K]) height() u8 { return tree.root.get().level }

pub fn (tree &SumTree[T, S, C, K]) shares_root(other &SumTree[T, S, C, K]) bool {
	return strong_ptr_eq(&tree.root, &other.root)
}
