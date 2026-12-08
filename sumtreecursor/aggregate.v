// SPDX-License-Identifier: GPL-3.0-or-later
module sumtreecursor

// Rust's three SeekAggregate implementations share one explicit tagged
// accumulator. The skip variant intentionally has no effects.
enum AggregateKind {
	skip
	slice
	summary
}

struct Aggregate[T, S, C, D] implements Owned {
	kind      AggregateKind
	ops       CursorOperations[T, S, C]
	dimension Dimension[S, C, D]
mut:
	parts          []Tree[T, S]
	leaf_items     []T
	leaf_summaries []S
	leaf_summary   S
	output         D
}

fn new_aggregate[T, S, C, D](kind AggregateKind, ops CursorOperations[T, S, C], dimension Dimension[S, C, D], cx &C) Aggregate[T, S, C, D] {
	return Aggregate[T, S, C, D]{ kind: kind, ops: ops, dimension: dimension, leaf_summary: ops.zero(cx), output: dimension.zero(cx) }
}

fn (mut aggregate Aggregate[T, S, C, D]) begin_leaf() {}

fn (mut aggregate Aggregate[T, S, C, D]) end_leaf(cx &C) {
	if aggregate.kind != .slice { return }
	if aggregate.leaf_items.len > 0 {
		mut items := []T{}
		mut summaries := []S{}
		for aggregate.leaf_items.len > 0 { items << aggregate.leaf_items.pop_left() }
		for aggregate.leaf_summaries.len > 0 { summaries << aggregate.leaf_summaries.pop_left() }
		aggregate.parts << leaf[T, S, C](items, summaries, &aggregate.ops, cx)
	}
	aggregate.leaf_summary = aggregate.ops.zero(cx)
}

fn (mut aggregate Aggregate[T, S, C, D]) push_item(item &T, summary &S, cx &C) {
	match aggregate.kind {
		.skip {}
		.slice {
			assert aggregate.leaf_items.len < 12
			aggregate.leaf_items << aggregate.ops.clone_item(item)
			aggregate.leaf_summaries << aggregate.ops.clone_summary(summary)
			aggregate.leaf_summary = aggregate.ops.add(&aggregate.leaf_summary, summary, cx)
		}
		.summary { aggregate.output = aggregate.dimension.add(&aggregate.output, summary, cx) }
	}
}

fn (mut aggregate Aggregate[T, S, C, D]) push_tree(tree &Tree[T, S], summary &S, cx &C) {
	match aggregate.kind {
		.skip {}
		.slice { aggregate.parts << tree.clone() }
		.summary { aggregate.output = aggregate.dimension.add(&aggregate.output, summary, cx) }
	}
}

fn (aggregate &Aggregate[T, S, C, D]) finish(cx &C) Tree[T, S] {
	mut parts := []Tree[T, S]{}
	for i in 0 .. aggregate.parts.len { parts << aggregate.parts[i].clone() }
	return join_trees[T, S, C](parts, &aggregate.ops, cx)
}

fn finish_slice[T, S, C, D](aggregate Aggregate[T, S, C, D], cx &C) Tree[T, S] {
	result := aggregate.finish(cx)
	drop_owned(aggregate)
	return result
}

fn take_summary[T, S, C, D](aggregate Aggregate[T, S, C, D]) D { return aggregate.output }
