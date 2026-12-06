module sumtreemap

const key8 = 8

const key4 = 4

const key3 = 3

const key2 = 2

const key1 = 1

fn keys(table &TreeMap[int, string]) []int {
	mut result := []int{}
	mut iterator := table.iter()
	for {
		entry := iterator.next() or { break }
		result << *entry.key
	}
	return result
}

fn test_ordered_map_insert_replace_remove_and_range() {
	mut table := new_map[int, string]()
	assert table.is_empty()
	table.insert(3, 'c'.to_owned())
	table.insert(1, 'a'.to_owned())
	table.insert(2, 'b'.to_owned())
	assert keys(&table) == [1, 2, 3]
	assert *(table.get(key2) or { panic('missing') }) == 'b'
	assert table.insert_or_replace(2, 'B') or { panic('missing replaced') } == 'b'
	assert table.remove(key8) == none
	assert table.remove(key2) or { panic('missing removed') } == 'B'
	table.extend([MapEntry[int, string]{2, 'b'}, MapEntry[int, string]{4, 'd'}])
	table.remove_range(key2, key4)
	assert keys(&table) == [1, 4]
	table.clear()
	assert table.is_empty()
}

fn test_snapshots_and_owned_insert_tree() {
	mut table := from_ordered_entries([MapEntry[int, string]{1, 'a'}, MapEntry[int, string]{2, 'b'}])
	snapshot := table.clone()
	table.insert(1, 'changed')
	assert *(snapshot.get(key1) or { panic('missing snapshot') }) == 'a'
	other := from_ordered_entries([MapEntry[int, string]{3, 'c'}, MapEntry[int, string]{4, 'd'}])
	table.insert_tree(other)
	assert keys(&table) == [1, 2, 3, 4]
	assert table.str() == '{1: changed, 2: b, 3: c, 4: d}'
}

fn test_closest_iteration_values_and_update() {
	mut table := from_ordered_entries([MapEntry[int, string]{2, 'b'}, MapEntry[int, string]{4, 'd'}])
	assert table.closest(key1) == none
	assert *(table.closest(key3) or { panic('missing closest') }).key == 2
	assert *(table.closest(key4) or { panic('missing exact') }).key == 4
	assert *(table.first() or { panic('missing first') }).key == 2
	assert *(table.last() or { panic('missing last') }).key == 4
	{
		mut iterator := table.iter_from(key3)
		assert *(iterator.next() or { panic('missing iterator') }).key == 4
		assert iterator.next() == none
		mut values := table.values()
		assert *(values.next() or { panic('missing value') }) == 'b'
	}
	assert table.update[int, string, int](key2, fn (mut value string) int { value += '!'; return value.len }) or { panic('missing update') } == 2
	assert *(table.get(key2) or { panic('missing') }) == 'b!'
	table.retain(fn (key &int, value &string) bool { return *key == 2 && *value == 'b!' })
	assert keys(&table) == [2]
}

fn test_seek_targets_and_summaries() {
	mut table := from_ordered_entries([MapEntry[int, string]{1, 'a'}, MapEntry[int, string]{2, 'b'}, MapEntry[int, string]{3, 'c'}])
	start := seek_target[int](fn (key &int) int { return compare_key(key2, key) })
	end := seek_target[int](fn (key &int) int { return compare_key(key3, key) })
	table.remove_range_targets(&start, &end)
	assert keys(&table) == [1, 3]
	entry := MapEntry[int, string]{5, 'e'}
	summary := entry.summary()
	mut zero := zero_key[int]()
	zero.add_summary(&summary)
	mut reference := zero_key_ref[int]()
	reference.add_summary(&zero)
	assert reference.cmp(&reference) == 0
	assert start.cmp(&reference) < 0
}

fn test_set_ordering_and_snapshot() {
	mut set := new_set[int]()
	assert set.is_empty()
	set.extend([3, 1, 2, 2])
	assert set.contains(key2)
	copy := set.clone()
	assert set.remove(key2)
	assert !set.remove(key2)
	assert copy.contains(key2)
	mut iterator := set.iter()
	assert *(iterator.next() or { panic('missing first') }) == 1
	assert *(iterator.next() or { panic('missing last') }) == 3
	assert iterator.next() == none
	ordered := set_from_ordered_entries([1, 2, 3])
	mut tail := ordered.iter_from(key2)
	assert *(tail.next() or { panic('missing tail') }) == 2
}
