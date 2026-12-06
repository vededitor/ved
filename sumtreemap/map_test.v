module sumtreemap

import sync.arc

struct DropTracked implements Drop {
	counter arc.Atomic[int]
}

fn (value &DropTracked) clone() DropTracked {
	return DropTracked{counter: value.counter.clone()}
}

fn (mut value DropTracked) drop() {
	value.counter.add(1)
	value.counter.drop()
}

fn isolated_value_weak() arc.Weak[string] {
	owner := arc.new('map value'.to_owned())
	weak := owner.downgrade()
	mut table := new_map[int, arc.Arc[string]]()
	table.insert(1, owner)
	return weak
}

fn test_generic_owners_release_after_scope_and_last_snapshot() {
	weak := isolated_value_weak()
	assert weak.upgrade() == none
	owner := arc.new('retained'.to_owned())
	retained := owner.downgrade()
	mut table := new_map[int, arc.Arc[string]]()
	table.insert(1, owner)
	snapshot := table.clone()
	table.clear()
	{
		alive := retained.upgrade() or { panic('snapshot lost its owner') }
		assert *alive.get() == 'retained'
	}
	drop_owned(snapshot)
	assert retained.upgrade() == none
	replaced_owner := arc.new('replaced'.to_owned())
	replaced := replaced_owner.downgrade()
	table.insert(1, replaced_owner)
	table.insert(1, arc.new('replacement'.to_owned()))
	assert replaced.upgrade() == none
}

fn test_custom_value_cleanup_runs_once() {
	counter := arc.new_atomic[int](0)
	mut table := new_map[int, DropTracked]()
	table.insert(1, DropTracked{counter: counter.clone()})
	drop_owned(table)
	assert counter.load() == 1
}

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
	table.extend([MapEntry[int, string]{key: 2, value: 'b'}, MapEntry[int, string]{key: 4, value: 'd'}])
	table.remove_range(key2, key4)
	assert keys(&table) == [1, 4]
	table.clear()
	assert table.is_empty()
}

fn test_snapshots_and_owned_insert_tree() {
	mut table := from_ordered_entries([MapEntry[int, string]{key: 1, value: 'a'}, MapEntry[int, string]{key: 2, value: 'b'}])
	snapshot := table.clone()
	table.insert(1, 'changed')
	assert *(snapshot.get(key1) or { panic('missing snapshot') }) == 'a'
	other := from_ordered_entries([MapEntry[int, string]{key: 3, value: 'c'}, MapEntry[int, string]{key: 4, value: 'd'}])
	table.insert_tree(other)
	assert keys(&table) == [1, 2, 3, 4]
	assert table.str() == '{1: changed, 2: b, 3: c, 4: d}'
}

fn test_closest_iteration_values_and_update() {
	mut table := from_ordered_entries([MapEntry[int, string]{key: 2, value: 'b'}, MapEntry[int, string]{key: 4, value: 'd'}])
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
	mut table := from_ordered_entries([MapEntry[int, string]{key: 1, value: 'a'}, MapEntry[int, string]{key: 2, value: 'b'}, MapEntry[int, string]{key: 3, value: 'c'}])
	start := seek_target[int](fn (key &int) int { return compare_key(key2, key) })
	end := seek_target[int](fn (key &int) int { return compare_key(key3, key) })
	table.remove_range_targets(&start, &end)
	assert keys(&table) == [1, 3]
	entry := MapEntry[int, string]{key: 5, value: 'e'}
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
