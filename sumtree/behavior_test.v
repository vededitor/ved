module sumtree

fn int_clone(x &int) int { return *x }

fn int_eq(a &int, b &int) bool { return *a == *b }

fn int_summary(x &int, cx &int) int { return *x + *cx }

fn int_zero(_ &int) int { return 0 }

fn int_add(x &int, y &int, _ &int) int { return *x + *y }

fn int_cmp(a &int, b &int) int {
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn int_ops() Operations[int, int, int, int] {
	return Operations[int, int, int, int]{ clone_item: int_clone, clone_summary: int_clone, equal_item: int_eq, item_summary: int_summary, zero_summary: int_zero, add_summary: int_add, item_key: int_clone, clone_key: int_clone, compare_key: int_cmp, zero_key: int_zero, add_key: int_add }
}

fn test_root_clone_borrows_and_copy_on_write() {
	cx := 0
	mut a := new_tree(int_ops(), &cx)
	b := a.clone()
	assert a.shares_root(&b)
	a.make_unique()
	assert !a.shares_root(&b)
	assert *a.summary() == 0
	assert a.is_empty()
}

fn double_value(x &int) int { return *x * 2 }

fn test_construction_append_borrowed_lookups_and_edge_updates() {
	cx := 0
	mut a := from_iter(int_ops(), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], &cx)
	b := a.clone()
	a.push(14, &cx)
	assert b.items(&cx) == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]
	assert a.items(&cx).len == 14
	a.update_first(double_value, &cx)
	a.update_last(double_value, &cx)
	assert *(a.first() or { panic('empty') }) == 2
	assert *(a.last() or { panic('empty') }) == 28
	assert *a.summary() == 120
	dim := DimensionOps[int, int, int]{ zero: int_zero, clone_value: int_clone, add: int_add }
	target := target_at(6)
	found := b.find(dim, target, .left, &cx)
	assert found.start == 3 && found.end == 6
	assert *(found.item or { panic('missing') }) == 3
}

fn last_key_value(_ &int, y &int, _ &int) int { return *y }

fn keyed_ops() Operations[int, int, int, int] {
	return Operations[int, int, int, int]{ clone_item: int_clone, clone_summary: int_clone, equal_item: int_eq, item_summary: int_summary, zero_summary: int_zero, add_summary: last_key_value, item_key: int_clone, clone_key: int_clone, compare_key: int_cmp, zero_key: int_zero, add_key: last_key_value }
}

fn test_sorted_insert_remove_and_repeated_edit_keys() {
	cx := 0
	mut keyed := from_iter(keyed_ops(), [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25], &cx)
	snapshot := keyed.clone()
	removed := keyed.insert_sorted([2, 3, 4, 24, 26], &cx)
	assert removed == [3]
	assert keyed.items(&cx) == [1, 2, 3, 4, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 24, 25, 26]
	assert snapshot.items(&cx) == [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25]
	key := 13
	assert *(keyed.get(&key, &cx) or { panic('not found') }) == key
	assert (keyed.remove(&key, &cx) or { panic('not removed') }) == key
	assert keyed.get(&key, &cx) == none
	mut edits := []Edit[int, int]{}
	edits << remove_edit[int, int](7)
	edits << insert_edit[int, int](6)
	edits << insert_edit[int, int](8)
	assert keyed.edit(edits, &cx) == [7]
	assert keyed.items(&cx) == [1, 2, 3, 4, 5, 6, 8, 9, 11, 15, 17, 19, 21, 23, 24, 25, 26]
}

fn test_append_all_height_directions_and_balancing() {
	cx := 0
	for left_count in [0, 1, 5, 6, 11, 12, 13, 30, 144, 199] {
		for right_count in [0, 1, 5, 6, 11, 12, 13, 30, 144, 199] {
			mut left_values := []int{}
			mut right_values := []int{}
			mut expected := []int{}
			for i in 0 .. left_count {
				left_values << i
				expected << i
			}
			for i in 0 .. right_count {
				right_values << 1000 + i
				expected << 1000 + i
			}
			mut left := from_iter(int_ops(), left_values, &cx)
			right := from_par_iter(int_ops(), right_values, &cx)
			left.append(right, &cx)
			actual := left.items(&cx)
			assert actual == expected
			drop_owned(actual)
			drop_owned(left)
			drop_owned(expected)
		}
	}
}

__global (
	sumtree_drops int
)

struct Ticket implements Drop {
	id int
}

@[markused]
fn (mut _ Ticket) drop() { sumtree_drops++ }

struct Entry implements IClone {
	key    string
	value  string
	ticket Strong[Ticket]
}

fn (entry &Entry) clone() Entry {
	return Entry{ key: entry.key.clone(), value: entry.value.clone(), ticket: entry.ticket.clone() }
}

struct KeySummary implements IClone {
	last  string
	count int
}

fn (s &KeySummary) clone() KeySummary { return KeySummary{ last: s.last.clone(), count: s.count } }

struct KeyContext {
	multiplier int = 1
}

fn entry_clone(e &Entry) Entry { return e.clone() }

fn summary_clone(s &KeySummary) KeySummary { return s.clone() }

fn entry_eq(a &Entry, b &Entry) bool { return a.key == b.key && a.value == b.value }

fn entry_summary(e &Entry, cx &KeyContext) KeySummary {
	return KeySummary{ last: e.key.clone(), count: cx.multiplier }
}

fn summary_zero(_ &KeyContext) KeySummary { return KeySummary{ last: ''.to_owned() } }

fn summary_add(a &KeySummary, b &KeySummary, _ &KeyContext) KeySummary {
	return KeySummary{ last: if b.count > 0 { b.last.clone() } else { a.last.clone() }, count: a.count + b.count }
}

fn entry_key(e &Entry) string { return e.key.clone() }

fn key_clone(k &string) string { return k.clone() }

fn key_compare(a &string, b &string) int {
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn key_zero(_ &KeyContext) string { return ''.to_owned() }

fn key_add(_ &string, s &KeySummary, _ &KeyContext) string { return s.last.clone() }

fn entry_ops() Operations[Entry, KeySummary, KeyContext, string] {
	return Operations[Entry, KeySummary, KeyContext, string]{ clone_item: entry_clone, clone_summary: summary_clone, equal_item: entry_eq, item_summary: entry_summary, zero_summary: summary_zero, add_summary: summary_add, item_key: entry_key, clone_key: key_clone, compare_key: key_compare, zero_key: key_zero, add_key: key_add }
}

fn owned_entry(id int) Entry {
	return Entry{ key: '${id:04}', value: 'entry ${id}', ticket: new_strong(Ticket{ id: id }) }
}

fn entry_update(e &Entry) Entry {
	return Entry{ key: e.key.clone(), value: e.value + ' updated', ticket: e.ticket.clone() }
}

fn test_owned_generic_items_keys_summaries_and_exact_release() {
	sumtree_drops = 0
	cx := KeyContext{}
	mut incoming := []Entry{}
	for i in 0 .. 40 { incoming << owned_entry(i * 2) }
	mut tree := from_iter(entry_ops(), incoming, &cx)
	snapshot := tree.clone()
	mut additions := []Entry{}
	for i in 0 .. 20 { additions << owned_entry(i * 2 + 1) }
	replaced := tree.insert_sorted(additions, &cx)
	assert replaced.len == 0
	drop_owned(replaced)
	tree.update_first(entry_update, &cx)
	tree.update_last(entry_update, &cx)
	needle := '0010'.to_owned()
	{
		found := tree.get(&needle, &cx) or { panic('missing string key') }
		assert found.value == 'entry 10'
	}
	removed := tree.remove(&needle, &cx) or { panic('remove string key') }
	assert removed.key == '0010'
	drop_owned(removed)
	mut edits := []Edit[Entry, string]{}
	edits << remove_edit[Entry, string]('0012'.to_owned())
	edits << insert_edit[Entry, string](owned_entry(81))
	edits << insert_edit[Entry, string](owned_entry(83))
	removed_edits := tree.edit(edits, &cx)
	assert removed_edits.len == 1
	drop_owned(removed_edits)
	assert snapshot.summary().count == 40
	assert tree.summary().count == 60
	assert sumtree_drops == 0
	drop_owned(tree)
	assert sumtree_drops == 22
	assert snapshot.summary().count == 40
	drop_owned(snapshot)
	assert sumtree_drops == 62
}

fn int_target_compare(value &int, position &int, _ &int) int { return int_cmp(value, position) }

fn target_at(value int) SeekTarget[int, int] {
	return new_seek_target[int, int, int](value, int_target_compare)
}

fn test_lookup_bias_exact_predecessor_and_cross_leaf_boundaries() {
	cx := 0
	dim := DimensionOps[int, int, int]{ zero: int_zero, clone_value: int_clone, add: int_add }
	zero_lengths := from_iter(int_ops(), [2, 0, 3], &cx)
	left := zero_lengths.find(dim, target_at(2), .left, &cx)
	right := zero_lengths.find_with_prev(dim, target_at(2), .right, &cx)
	exact := zero_lengths.find_exact(dim, target_at(2), .right, &cx)
	assert *(left.item or { panic('left') }) == 2
	assert *(right.item or { panic('right') }) == 3
	assert *(right.previous or { panic('previous') }) == 0
	assert *(exact.item or { panic('exact') }) == 2
	assert right.start == 2 && right.end == 5
	assert zero_lengths.find(dim, target_at(5), .right, &cx).item == none
	many := from_iter(int_ops(), []int{len: 30, init: 1}, &cx)
	for position in [0, 1, 11, 12, 13, 24, 29, 30, 31] {
		for bias in [Bias.left, Bias.right] {
			found := many.find_with_prev(dim, target_at(position), bias, &cx)
			if position > 30 || (position == 30 && bias == .right) {
				assert found.item == none && found.start == 30 && found.end == 30
			} else {
				start := if bias == .left && position > 0 { position - 1 } else { position }
				assert found.start == start && found.end == start + 1
				assert *(found.item or { panic('missing cross-leaf item') }) == 1
				if start == 0 {
					assert found.previous == none
				} else {
					assert *(found.previous or { panic('previous') }) == 1
				}
			}
		}
	}
}

fn assert_shape(tree &SumTree[int, int, int, int], cx &int) {
	node := tree.root.get()
	assert node.summaries.len <= node_capacity
	if node.leaf {
		assert node.level == 0 && node.values.len == node.summaries.len
	} else {
		assert node.children.len > 0 && node.children.len == node.summaries.len
		for i in 0 .. node.children.len {
			assert node.children[i].height() + 1 == node.level
			assert node.summaries[i] == *node.children[i].summary()
			assert_shape(&node.children[i], cx)
		}
	}
	assert node.total == sum(&node.summaries, &tree.ops, cx)
}

fn test_duplicate_key_edits_span_leaves() {
	cx := 0
	mut initial := []int{len: 20, init: 1}
	for i in 2 .. 22 { initial << i }
	mut duplicates := from_iter(keyed_ops(), initial, &cx)
	old := duplicates.clone()
	removed := duplicates.edit([insert_edit[int, int](1), insert_edit[int, int](1),
		remove_edit[int, int](21)], &cx)
	assert removed == [1, 1, 21]
	assert duplicates.len() == 39
	assert old.len() == 40
	assert_shape(&duplicates, &cx)
	one := 1
	assert (duplicates.remove(&one, &cx) or { panic('remove duplicate') }) == 1
	assert duplicates.len() == 38
	assert (duplicates.insert_or_replace(15, &cx) or { panic('replace') }) == 15
}

fn test_persistent_edits_against_sorted_reference() {
	cx := 0
	mut tree := new_tree(keyed_ops(), &cx)
	mut reference := []int{}
	mut state := u64(7)
	for step in 0 .. 180 {
		state = state * u64(6364136223846793005) + 1
		key := int((state >> 32) % 96)
		snapshot := tree.clone()
		previous := reference.clone()
		if step % 3 != 0 {
			found := key in reference
			removed := tree.insert_or_replace(key, &cx)
			assert (removed != none) == found
			if !found {
				reference << key
				reference.sort()
			}
		} else {
			index := reference.index(key)
			removed := tree.remove(&key, &cx)
			assert (removed != none) == (index >= 0)
			if index >= 0 { reference.delete(index) }
		}
		actual := tree.items(&cx)
		before := snapshot.items(&cx)
		assert actual == reference
		assert before == previous
		assert_shape(&tree, &cx)
		drop_owned(actual)
		drop_owned(before)
		drop_owned(previous)
		drop_owned(snapshot)
	}
}

fn scalar_zero() int { return 0 }

fn scalar_add(a &int, b &int) int { return *a + *b }

fn int_format(value &int) string { return (*value).str() }

fn test_dimension_contracts_and_all_constructors() {
	cx := 0
	ops := int_ops()
	less := ContextLessOperations[int]{ zero: scalar_zero, add: scalar_add }
	value := 7
	assert contextless_zero[int, int](&less, &cx) == 0
	assert contextless_add(&less, &value, &value, &cx) == 14
	assert less.zero_summary() == 0 && less.add_summary(&value, &value) == 14
	assert ops.zero(&cx) == 0 && ops.summary_of(&value, &cx) == 7 && ops.key_of(&value) == 7
	assert ops.with_summary(&value, &value, &cx) == 14
	zero := no_summary_zero()
	_ = zero.add_summary(&zero)
	_ = zero.clone()
	unit := unit_zero(&cx)
	_ = unit_add(&unit, &value, &cx)
	dim := summary_dimension(ops)
	assert dim.zero_dimension(&cx) == 0
	assert dim.from_summary(&value, &cx) == 7
	assert dim.add_summary(&value, &value, &cx) == 14
	assert dim.with_added_summary(7, &value, &cx) == 14
	triple := dimensions_zero(dim, dim, dim, &cx)
	added := dimensions_add(&triple, &value, dim, dim, dim, &cx)
	assert added.first == 7 && added.second == 7 && added.third == 7
	target := target_at(7)
	assert dimensions_cmp(&target, &added, &cx) == 0
	assert target.cmp(&value, &cx) == 0
	assert ordered_cmp(&value, &value, int_cmp, &cx) == 0
	assert Bias.left.invert() == .right && Bias.right.invert() == .left
	assert node_sizes(0) == []int{}
	assert node_sizes(25) == [9, 8, 8]
	mut single := from_item(ops, 3, &cx)
	assert single.len() == 1
	single.extend([4, 5], &cx)
	single.par_extend([6, 7], &cx)
	assert single.items(&cx) == [3, 4, 5, 6, 7]
	assert single.debug(int_format, int_format).contains('item_summaries: [3, 4, 5, 6, 7]')
	assert single.root.get().is_leaf()
	assert single.root.get().height() == 0
	assert single.root.get().child_summaries().len == 5
	assert single.root.get().items().len == 5
	assert *single.root.get().summary() == 25
	assert *(single.last_summary() or { panic('summary') }) == 7
	custom := from_summary(ops, 17)
	assert custom.is_empty() && *custom.summary() == 17
	empty := default_tree(ops, &cx)
	assert empty.first() == none && empty.last() == none && empty.last_summary() == none
	assert !empty.eq(&single)
}

fn test_borrowed_cursor_slices_filter_and_iterator() {
	cx := 0
	mut values := []int{}
	for i in 1 .. 31 { values << i }
	tree := from_iter(keyed_ops(), values, &cx)
	mut cursor := tree.cursor(key_dimension(tree.ops), &cx)
	cursor.seek(target_at(16), .left)
	assert *(cursor.item() or { panic('cursor') }) == 16
	slice := cursor.slice(target_at(24), .left)
	assert slice.items(&cx) == [16, 17, 18, 19, 20, 21, 22, 23]
	suffix := cursor.suffix()
	assert suffix.items(&cx) == [24, 25, 26, 27, 28, 29, 30]
	mut filtered := tree.filter(fn (summary &int) bool { return *summary >= 20 }, &cx)
	mut actual := []int{}
	for {
		value := filtered.next() or { break }
		actual << *value
	}
	assert actual == [20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30]
	assert tree.eq(&tree)
	assert tree.root.get().child_trees().len == 3
}

fn test_generic_strong_owner_clone_and_final_release() {
	sumtree_drops = 0
	owner := new_strong(Ticket{ id: 123 })
	second := owner.clone()
	assert owner.strong_count() == 2
	assert strong_ptr_eq(&owner, &second)
	drop_owned(second)
	assert owner.strong_count() == 1 && sumtree_drops == 0
	drop_owned(owner)
	assert sumtree_drops == 1
}

__global (
	sumtree_allocations int
)

fn tracked_item(id int) Strong[sumtree.Ticket] {
	sumtree_allocations++
	return new_strong(Ticket{ id: id })
}

fn tracked_clone(value &Strong[sumtree.Ticket]) Strong[sumtree.Ticket] { return value.clone() }

fn tracked_summary(value &Strong[sumtree.Ticket], _ &int) Strong[sumtree.Ticket] {
	return value.clone()
}

fn tracked_zero(_ &int) Strong[sumtree.Ticket] { return tracked_item(0) }

fn tracked_last(_ &Strong[sumtree.Ticket], value &Strong[sumtree.Ticket], _ &int) Strong[sumtree.Ticket] {
	return value.clone()
}

fn tracked_equal(a &Strong[sumtree.Ticket], b &Strong[sumtree.Ticket]) bool {
	return a.get().id == b.get().id
}

fn tracked_compare(a &Strong[sumtree.Ticket], b &Strong[sumtree.Ticket]) int {
	left := a.get().id
	right := b.get().id
	return int_cmp(&left, &right)
}

fn tracked_ops() Operations[Strong[sumtree.Ticket], Strong[sumtree.Ticket], int, Strong[sumtree.Ticket]] {
	return Operations[Strong[sumtree.Ticket], Strong[sumtree.Ticket], int, Strong[sumtree.Ticket]]{ clone_item: tracked_clone, clone_summary: tracked_clone, equal_item: tracked_equal, item_summary: tracked_summary, zero_summary: tracked_zero, add_summary: tracked_last, item_key: tracked_clone, clone_key: tracked_clone, compare_key: tracked_compare, zero_key: tracked_zero, add_key: tracked_last }
}

fn test_owned_summary_key_dimension_and_lookup_temporaries_release() {
	sumtree_drops = 0
	sumtree_allocations = 0
	cx := 0
	mut tree := from_iter(tracked_ops(), [tracked_item(2), tracked_item(4), tracked_item(6)], &cx)
	key := tracked_item(4)
	{
		value := tree.get(&key, &cx) or { panic('tracked get') }
		assert value.get().id == 4
	}
	mut replaced := tree.insert_sorted([tracked_item(3), tracked_item(6)], &cx)
	assert replaced.len == 1
	drop_owned(replaced)
	removed := tree.remove(&key, &cx) or { panic('tracked remove') }
	drop_owned(removed)
	value := tree.extent(summary_dimension(tree.ops), &cx)
	assert value.get().id == 6
	drop_owned(value)
	drop_owned(key)
	drop_owned(tree)
	assert sumtree_drops == sumtree_allocations
}

fn test_owned_internal_keys_summaries_updates_and_sliced_edits_release() {
	sumtree_drops = 0
	sumtree_allocations = 0
	cx := 0
	mut source := []Strong[sumtree.Ticket]{}
	for i in 1 .. 97 { source << tracked_item(i * 2) }
	mut tree := from_iter(tracked_ops(), source, &cx)
	snapshot := tree.clone()
	mut inserted := []Strong[sumtree.Ticket]{}
	for i in 1 .. 102 { inserted << tracked_item(i) }
	replaced := tree.insert_sorted(inserted, &cx)
	assert replaced.len == 50
	drop_owned(replaced)
	key := tracked_item(150)
	assert (tree.get(&key, &cx) or { panic('internal lookup') }).get().id == 150
	removed := tree.remove(&key, &cx) or { panic('internal removal') }
	drop_owned(removed)
	drop_owned(key)
	tree.update_first(tracked_clone, &cx)
	tree.update_last(tracked_clone, &cx)
	edits := [
		remove_edit[Strong[sumtree.Ticket], Strong[sumtree.Ticket]](tracked_item(4)),
		insert_edit[Strong[sumtree.Ticket], Strong[sumtree.Ticket]](tracked_item(400)),
		insert_edit[Strong[sumtree.Ticket], Strong[sumtree.Ticket]](tracked_item(6)),
	]
	removed_edits := tree.edit(edits, &cx)
	assert removed_edits.len == 2
	drop_owned(removed_edits)
	assert (tree.last() or { panic('last') }).get().id == 400
	assert snapshot.len() == 96
	value := tree.extent(summary_dimension(tree.ops), &cx)
	drop_owned(value)
	drop_owned(tree)
	drop_owned(snapshot)
	assert sumtree_drops == sumtree_allocations
}

fn scoped_owned_tree_and_target() {
	cx := 0
	tree := from_iter(tracked_ops(), [tracked_item(9), tracked_item(12)], &cx)
	assert tree.len() == 2
	target := new_seek_target[int, Strong[sumtree.Ticket], Strong[sumtree.Ticket]](tracked_item(9), tracked_target_compare)
	assert target.cmp(tree.summary(), &cx) < 0
}

fn tracked_target_compare(value &Strong[sumtree.Ticket], position &Strong[sumtree.Ticket], _ &int) int {
	return tracked_compare(value, position)
}

fn test_scope_drop_releases_generic_tree_and_owned_target_state() {
	sumtree_drops = 0
	sumtree_allocations = 0
	scoped_owned_tree_and_target()
	assert sumtree_drops == sumtree_allocations
}
