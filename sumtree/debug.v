module sumtree

pub fn (tree &SumTree[T, S, C, K]) debug(item_fmt fn (&T) string, summary_fmt fn (&S) string) string {
	return 'SumTree(${tree.root.get().debug(item_fmt, summary_fmt)})'
}

pub fn (node &Node[T, S, C, K]) debug(item_fmt fn (&T) string, summary_fmt fn (&S) string) string {
	mut summaries := []string{cap: node.summaries.len}
	for i in 0 .. node.summaries.len { summaries << summary_fmt(&node.summaries[i]) }
	if node.leaf {
		mut values := []string{cap: node.values.len}
		for i in 0 .. node.values.len { values << item_fmt(&node.values[i]) }
		return 'Leaf { summary: ${summary_fmt(&node.total)}, items: [${values.join(', ')}], item_summaries: [${summaries.join(', ')}] }'
	}
	mut children := []string{cap: node.children.len}
	for i in 0 .. node.children.len { children << node.children[i].debug(item_fmt, summary_fmt) }
	return 'Internal { height: ${node.level}, summary: ${summary_fmt(&node.total)}, child_summaries: [${summaries.join(', ')}], child_trees: [${children.join(', ')}] }'
}
