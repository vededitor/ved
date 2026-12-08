// vtest vflags: -ownership
module sumtreecursor

struct Context implements Copy {}

struct Summary implements Copy {
	width    int
	count    int
	matching bool
}

fn clone_item(item &string) string { return item.clone() }

fn clone_summary(summary &Summary) Summary { return *summary }

fn zero_summary(_ &Context) Summary { return Summary{} }

fn add_summary(left &Summary, right &Summary, _ &Context) Summary {
	return Summary{left.width + right.width, left.count + right.count, left.matching || right.matching}
}

fn zero_dimension(_ &Context) int { return 0 }

fn clone_dimension(value &int) int { return *value }

fn add_dimension(value &int, summary &Summary, _ &Context) int { return *value + summary.width }

fn add_count(value &int, summary &Summary, _ &Context) int { return *value + summary.count }

fn operations() CursorOperations[string, Summary, Context] {
	return CursorOperations[string, Summary, Context]{clone_item, clone_summary, zero_summary, add_summary}
}

fn dimension() Dimension[Summary, Context, int] {
	return Dimension[Summary, Context, int]{zero_dimension, clone_dimension, add_dimension}
}

fn count_dimension() Dimension[Summary, Context, int] {
	return Dimension[Summary, Context, int]{zero_dimension, clone_dimension, add_count}
}

fn target(goal int) Target[Context, int] {
	return Target[Context, int]{ compare: fn [goal] (value &int, _ &Context) int {
		return if goal < *value {
			-1
		} else if goal > *value {
			1
		} else {
			0
		}
	} }
}

fn fixture_tree() Tree[string, Summary] {
	ops := operations()
	cx := Context{}
	left := leaf[string, Summary, Context](['ab'.to_owned(), 'cde'.to_owned()], [
		Summary{2, 1, true},
		Summary{3, 1, false},
	], &ops, &cx)
	right := leaf[string, Summary, Context](['zero'.to_owned(), 'f'.to_owned(), 'gh'.to_owned()], [
		Summary{0, 1, true},
		Summary{1, 1, true},
		Summary{2, 1, false},
	], &ops, &cx)
	return branch[string, Summary, Context]([left, right], &ops, &cx)
}

fn item_text['a, 'b](cursor &TreeCursor['a, 'b, string, Summary, Context, int]) string {
	if item := cursor.item() { return item.clone() }
	return '<none>'
}

fn format_int(value &int) string { return value.str() }

fn test_seek_bias_zero_width_items_and_positions() {
	tree := fixture_tree()
	cx := Context{}
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	assert !cursor.did_seek()
	two := target(2)
	assert cursor.seek(&two, .left)
	assert item_text(&cursor) == 'ab' && *cursor.start() == 0 && cursor.end() == 2
	assert cursor.seek(&two, .right)
	assert item_text(&cursor) == 'cde' && *cursor.start() == 2
	four := target(4)
	assert !cursor.seek_forward(&four, .right) && item_text(&cursor) == 'cde'
	five := target(5)
	assert cursor.seek(&five, .left) && item_text(&cursor) == 'cde'
	assert cursor.seek(&five, .right) && item_text(&cursor) == 'f' && *cursor.start() == 5
	assert cursor.debug(format_int).contains('did_seek: true')
	mut cloned := TreeCursor{ tree: &tree, cx: &cx, ops: cursor.ops, dimension: cursor.dimension }
	cloned.clone_from(&cursor)
	assert item_text(&cloned) == 'f'
	assert cursor.stack[0].index() == 1
}

fn test_bidirectional_navigation_and_cross_leaf_peeking() {
	tree := fixture_tree()
	cx := Context{}
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	cursor.next()
	assert item_text(&cursor) == 'ab'
	if item := cursor.next_item() {
		assert *item == 'cde'
	} else {
		assert false
	}
	cursor.next()
	if item := cursor.next_item() {
		assert *item == 'zero'
	} else {
		assert false
	}
	cursor.next()
	assert item_text(&cursor) == 'zero' && *cursor.start() == 5
	if item := cursor.prev_item() {
		assert *item == 'cde'
	} else {
		assert false
	}
	cursor.next()
	cursor.prev()
	assert item_text(&cursor) == 'zero'
	cursor.prev()
	assert item_text(&cursor) == 'cde' && *cursor.start() == 2
	cursor.prev()
	cursor.prev()
	assert item_text(&cursor) == '<none>' && *cursor.start() == 0
	if first := cursor.next_item() {
		assert *first == 'ab'
	} else {
		assert false
	}
	cursor.next()
	assert item_text(&cursor) == 'ab'
	end := end_target[Context, int]()
	cursor.seek(&end, .right)
	assert item_text(&cursor) == '<none>' && *cursor.start() == 8
	if last := cursor.prev_item() {
		assert *last == 'gh'
	} else {
		assert false
	}
	cursor.prev()
	assert item_text(&cursor) == 'gh' && *cursor.start() == 6
}

fn test_slice_preserves_whole_subtrees_and_clones_partial_leaves() {
	tree := fixture_tree()
	cx := Context{}
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	five := target(5)
	part := cursor.slice(&five, .right)
	assert part.summary().width == 5 && part.summary().count == 3
	assert part.node().children[0].shares_root(&tree.node().children[0])
	if last := part.node().children[1].first() {
		assert *last == 'zero'
	} else {
		assert false
	}
	mut it := TreeIter{ tree: &part }
	it.initialize()
	mut collected := []string{}
	for { if item := it.next() { collected << item.clone() } else { break } }
	assert collected == ['ab', 'cde', 'zero']
	suffix := cursor.suffix()
	assert suffix.summary().width == 3 && suffix.summary().count == 2
	if first := suffix.first() {
		assert *first == 'f'
	} else {
		assert false
	}
	assert !suffix.shares_root(&tree.node().children[1])
}

fn test_summary_can_use_another_dimension_and_forward_seek() {
	tree := fixture_tree()
	cx := Context{}
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	five := target(5)
	assert cursor.summary(&five, .right, count_dimension()) == 3
	assert *cursor.start() == 5 && item_text(&cursor) == 'f'
	end := end_target[Context, int]()
	assert cursor.summary(&end, .right, count_dimension()) == 2
}

fn test_filter_skips_nonmatching_subtrees_in_both_directions() {
	tree := fixture_tree()
	cx := Context{}
	mut filtered := FilteredTreeCursor[string, Summary, Context, int]{ cursor: TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }, predicate: fn (summary &Summary) bool {
		return summary.matching
	} }
	filtered.initialize()
	mut result := []string{}
	for { if item := filtered.iter_next() { result << item.clone() } else { break } }
	assert result == ['ab', 'zero', 'f'] && *filtered.start() == 8
	filtered.prev()
	if item := filtered.item() {
		assert *item == 'f'
	} else {
		assert false
	}
	assert filtered.end() == 6
	if summary := filtered.item_summary() {
		assert summary.matching
	} else {
		assert false
	}
	filtered.prev()
	if item := filtered.item() {
		assert *item == 'zero'
	} else {
		assert false
	}
	filtered.prev()
	if item := filtered.item() {
		assert *item == 'ab'
	} else {
		assert false
	}
}

fn test_iterator_size_hint_last_restart_and_cursor_iterator() {
	tree := fixture_tree()
	cx := Context{}
	mut it := TreeIter{ tree: &tree }
	it.initialize()
	assert it.size_hint().lower == 2
	if item := it.next() {
		assert *item == 'ab'
	} else {
		assert false
	}
	assert it.size_hint().lower == 2
	if item := it.last() {
		assert *item == 'gh'
	} else {
		assert false
	}
	if item := it.next() {
		assert *item == 'ab'
	} else {
		assert false
	}
	for { if _ := it.next() {} else { break } }
	if item := it.next() {
		assert *item == 'ab'
	} else {
		assert false
	}
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	mut count := 0
	for { if _ := cursor.iter_next() { count++ } else { break } }
	assert count == 5 && *cursor.start() == 8
}

fn test_empty_tree_and_end_target() {
	ops := operations()
	cx := Context{}
	tree := empty_tree[string, Summary, Context](&ops, &cx)
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: operations(), dimension: dimension() }
	cursor.initialize()
	cursor.next()
	assert item_text(&cursor) == '<none>' && cursor.end() == 0
	cursor.prev()
	assert item_text(&cursor) == '<none>'
	zero := target(0)
	assert cursor.seek(&zero, .right)
	suffix := cursor.suffix()
	assert suffix.is_empty()
	mut it := TreeIter{ tree: &tree }
	it.initialize()
	assert it.size_hint().lower == 0
	if _ := it.next() {
		assert false
	}
	if _ := it.last() {
		assert false
	}
	end := new_end()
	value := 0
	assert end.cmp(&value, &cx) == 1 && end.str() == 'End'
}

struct OwnedItem implements Drop {
	text     string
	released chan int
}

fn (mut item OwnedItem) drop() { item.released <- item.text.len }

fn clone_owned_item(item &OwnedItem) OwnedItem {
	return OwnedItem{item.text.clone(), item.released}
}

fn exercise_owned_tree(released chan int) {
	cx := Context{}
	ops := CursorOperations[OwnedItem, Summary, Context]{clone_owned_item, clone_summary, zero_summary, add_summary}
	tree := leaf[OwnedItem, Summary, Context]([OwnedItem{'a'.to_owned(), released},
		OwnedItem{'bc'.to_owned(), released}], [Summary{1, 1, true}, Summary{2, 1, true}], &ops, &cx)
	shared := tree.clone()
	assert tree.shares_root(&shared)
	mut cursor := TreeCursor{ tree: &tree, cx: &cx, ops: ops, dimension: dimension() }
	cursor.initialize()
	one := target(1)
	selected := cursor.slice(&one, .right)
	assert selected.summary().count == 1
	if item := selected.first() {
		assert item.text == 'a'
	} else {
		assert false
	}
}

fn test_shared_nodes_and_partial_items_release_exactly_once() {
	released := chan int{cap: 20}
	exercise_owned_tree(released)
	mut values := []int{}
	for {
		select {
			value := <-released {
				values << value
			}
			else {
				break
			}
		}
	}
	values.sort()
	assert values == [1, 1, 2]
}
