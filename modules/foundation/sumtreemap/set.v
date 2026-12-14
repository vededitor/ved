// SPDX-License-Identifier: Apache-2.0
module sumtreemap

pub struct TreeSet[K] implements Drop {
mut:
	table TreeMap[K, bool] @[required]
}

pub fn (mut set TreeSet[K]) drop() {
	set.table.drop()
}

pub struct SetIterator['a, K] {
mut:
	inner MapIterator['a, K, bool]
}

pub fn new_set[K]() TreeSet[K] { return TreeSet[K]{table: new_map[K, bool]()} }
pub fn set_from_ordered_entries[K](keys []K) TreeSet[K] {
	mut entries := []MapEntry[K, bool]{cap: keys.len}
	for key in keys { entries << MapEntry[K, bool]{key: clone_value(&key), value: true} }
	return TreeSet[K]{table: from_ordered_entries(entries)}
}
pub fn (set &TreeSet[K]) clone() TreeSet[K] { return TreeSet[K]{table: set.table.clone()} }
pub fn (set &TreeSet[K]) is_empty() bool { return set.table.is_empty() }
pub fn (mut set TreeSet[K]) insert(key K) { set.table.insert(key, true) }
pub fn (mut set TreeSet[K]) remove(key &K) bool { return set.table.remove(key) != none }
pub fn (mut set TreeSet[K]) extend(keys []K) { for key in keys { set.insert(clone_value(&key)) } }
pub fn (set &TreeSet[K]) contains(key &K) bool { return set.table.contains_key(key) }
pub fn (set &'a TreeSet[K]) iter['a]() SetIterator['a, K] { return SetIterator['a, K]{inner: set.table.iter()} }
pub fn (set &'a TreeSet[K]) iter_from['a](key &K) SetIterator['a, K] { return SetIterator['a, K]{inner: set.table.iter_from(key)} }
pub fn (mut iterator SetIterator['a, K]) next['a]() ?&'a K {
	entry := iterator.inner.next() or { return none }
	return entry.key
}
