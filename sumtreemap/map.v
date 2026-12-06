// SPDX-License-Identifier: Apache-2.0
module sumtreemap

import sync.arc

/// A cheaply-cloneable ordered map based on a [SumTree](crate::SumTree).
// The sibling SumTree adapter is an immutable sorted vector. Arc preserves
// cheap snapshots; writes rebuild independent storage in key order.
pub struct TreeMap[K, V] implements Drop {
mut:
	storage arc.Arc[StorageOwner] @[required]
}

pub fn (mut table TreeMap[K, V]) drop() {
	table.storage.drop()
}

// A concrete owner keeps cleanup reachable for nested generic key/value types.
// The typed allocation and release function are created together below.
struct StorageOwner implements Drop {
mut:
	pointer voidptr
	release fn (voidptr) @[required]
}

fn (mut owner StorageOwner) drop() {
	if !isnil(owner.pointer) {
		owner.release(owner.pointer)
		owner.pointer = unsafe { nil }
	}
}

@[heap]
struct MapStorage[K, V] {
mut:
	entries []MapEntry[K, V]
}

fn release_storage[K, V](pointer voidptr) {
	mut storage := unsafe { &MapStorage[K, V](pointer) }
	for storage.entries.len > 0 {
		release_entry[K, V](storage.entries.pop())
	}
	unsafe {
		storage.entries.free()
		free(storage)
	}
}

fn new_storage[K, V](entries []MapEntry[K, V]) arc.Arc[StorageOwner] {
	storage := &MapStorage[K, V]{entries: entries}
	return arc.new(StorageOwner{pointer: storage, release: release_storage[K, V]})
}

fn (table &'a TreeMap[K, V]) data['a]() &'a MapStorage[K, V] {
	// Only new_storage[K, V] creates this private owner, and its Arc keeps the
	// concrete payload alive for this borrowed receiver's lifetime.
	return unsafe { &MapStorage[K, V](table.storage.get().pointer) }
}

interface ValueDestructor {
mut:
	drop()
}

pub struct MapEntry[K, V] implements Drop {
pub mut:
	key K
	value V
mut:
	released bool
}

fn release_entry[K, V](entry MapEntry[K, V]) {
	mut owned := entry
	owned.drop()
}

pub fn (mut entry MapEntry[K, V]) drop() {
	if entry.released { return }
	entry.released = true
	$if K is ValueDestructor { entry.key.drop() }
	$else { drop_owned(entry.key) }
	$if V is ValueDestructor { entry.value.drop() }
	$else { drop_owned(entry.value) }
}

pub struct MapEntryRef['a, K, V] {
pub:
	key &'a K
	value &'a V
}

pub struct MapIterator['a, K, V] {
	table &'a TreeMap[K, V]
mut:
	index int
}

pub struct ValueIterator['a, K, V] {
mut:
	inner MapIterator['a, K, V]
}

fn clone_value[T](value &T) T {
	$if T is string { return value.clone() }
	$else $if T is $array { return value.clone() }
	$else $if T is $map { return value.clone() }
	$else $if T is $struct { return value.clone() }
	$else { return *value }
}

pub fn (entry &MapEntry[K, V]) clone() MapEntry[K, V] {
	return MapEntry[K, V]{key: clone_value(&entry.key), value: clone_value(&entry.value)}
}

pub fn new_map[K, V]() TreeMap[K, V] {
	return TreeMap[K, V]{storage: new_storage[K, V]([]MapEntry[K, V]{})}
}

pub fn from_ordered_entries[K, V](entries []MapEntry[K, V]) TreeMap[K, V] {
	return TreeMap[K, V]{storage: new_storage[K, V](entries)}
}

pub fn (table &TreeMap[K, V]) clone() TreeMap[K, V] { return TreeMap[K, V]{storage: table.storage.clone()} }

pub fn (table &TreeMap[K, V]) is_empty() bool { return table.data().entries.len == 0 }

fn (table &TreeMap[K, V]) lower_bound(key &K) int {
	mut low := 0
	mut high := table.data().entries.len
	for low < high {
		mid := low + (high - low) / 2
		if table.data().entries[mid].key < *key { low = mid + 1 } else { high = mid }
	}
	return low
}

pub fn (table &TreeMap[K, V]) contains_key(key &K) bool {
	index := table.lower_bound(key)
	return index < table.data().entries.len && table.data().entries[index].key == *key
}

pub fn (table &'a TreeMap[K, V]) get['a](key &K) ?&'a V {
	index := table.lower_bound(key)
	if index >= table.data().entries.len || table.data().entries[index].key != *key { return none }
	return &table.data().entries[index].value
}

pub fn (mut table TreeMap[K, V]) insert(key K, value V) {
	previous := table.insert_or_replace(key, value)
	drop_owned(previous)
}

pub fn (mut table TreeMap[K, V]) insert_or_replace(key K, value V) ?V {
	index := table.lower_bound(&key)
	exists := index < table.data().entries.len && table.data().entries[index].key == key
	old := if exists { ?V(clone_value(&table.data().entries[index].value)) } else { none }
	mut entries := []MapEntry[K, V]{cap: table.data().entries.len + 1}
	for i in 0..index { entries << table.data().entries[i].clone() }
	entries << MapEntry[K, V]{key: key, value: value}
	start := index + if exists { 1 } else { 0 }
	for i in start..table.data().entries.len { entries << table.data().entries[i].clone() }
	table.storage = new_storage[K, V](entries)
	return old
}

pub fn (mut table TreeMap[K, V]) extend(entries []MapEntry[K, V]) {
	for entry in entries { table.insert(clone_value(&entry.key), clone_value(&entry.value)) }
}

pub fn (mut table TreeMap[K, V]) clear() { table.storage = new_storage[K, V]([]MapEntry[K, V]{}) }

pub fn (mut table TreeMap[K, V]) remove(key &K) ?V {
	index := table.lower_bound(key)
	if index >= table.data().entries.len || table.data().entries[index].key != *key { return none }
	removed := clone_value(&table.data().entries[index].value)
	mut entries := []MapEntry[K, V]{cap: table.data().entries.len - 1}
	for i in 0..table.data().entries.len {
		if i != index { entries << table.data().entries[i].clone() }
	}
	table.storage = new_storage[K, V](entries)
	return removed
}

pub fn (mut table TreeMap[K, V]) remove_range(start &K, end &K) {
	mut entries := []MapEntry[K, V]{}
	for i in 0..table.data().entries.len {
		key := &table.data().entries[i].key
		if *key < *start || *key >= *end { entries << table.data().entries[i].clone() }
	}
	table.storage = new_storage[K, V](entries)
}

pub fn (mut table TreeMap[K, V]) remove_range_targets(start &MapSeekTarget[K], end &MapSeekTarget[K]) {
	mut entries := []MapEntry[K, V]{}
	for i in 0..table.data().entries.len {
		key := &table.data().entries[i].key
		if start.cmp_cursor(key) > 0 || end.cmp_cursor(key) <= 0 { entries << table.data().entries[i].clone() }
	}
	table.storage = new_storage[K, V](entries)
}

/// Returns the key-value pair with the greatest key less than or equal to the given key.
pub fn (table &'a TreeMap[K, V]) closest['a](key &K) ?MapEntryRef['a, K, V] {
	mut index := table.lower_bound(key)
	if index == table.data().entries.len || table.data().entries[index].key > *key { index-- }
	if index < 0 { return none }
	return table.entry_at(index)
}

fn (table &'a TreeMap[K, V]) entry_at['a](index int) MapEntryRef['a, K, V] {
	return MapEntryRef['a, K, V]{key: &table.data().entries[index].key, value: &table.data().entries[index].value}
}

pub fn (table &'a TreeMap[K, V]) iter_from['a](key &K) MapIterator['a, K, V] {
	return MapIterator['a, K, V]{table: table, index: table.lower_bound(key)}
}

pub fn (mut table TreeMap[K, V]) update[K, V, R](key &K, change fn (mut V) R) ?R {
	index := table.lower_bound(key)
	if index >= table.data().entries.len || table.data().entries[index].key != *key { return none }
	mut entries := []MapEntry[K, V]{cap: table.data().entries.len}
	for i in 0..table.data().entries.len { entries << table.data().entries[i].clone() }
	result := change(mut entries[index].value)
	table.storage = new_storage[K, V](entries)
	return result
}

pub fn (mut table TreeMap[K, V]) retain(predicate fn (&K, &V) bool) {
	mut entries := []MapEntry[K, V]{}
	for i in 0..table.data().entries.len {
		if predicate(&table.data().entries[i].key, &table.data().entries[i].value) { entries << table.data().entries[i].clone() }
	}
	table.storage = new_storage[K, V](entries)
}

pub fn (table &'a TreeMap[K, V]) iter['a]() MapIterator['a, K, V] { return MapIterator['a, K, V]{table: table} }

pub fn (table &'a TreeMap[K, V]) values['a]() ValueIterator['a, K, V] { return ValueIterator['a, K, V]{inner: table.iter()} }

pub fn (table &'a TreeMap[K, V]) first['a]() ?MapEntryRef['a, K, V] {
	if table.is_empty() { return none }
	return table.entry_at(0)
}

pub fn (table &'a TreeMap[K, V]) last['a]() ?MapEntryRef['a, K, V] {
	if table.is_empty() { return none }
	return table.entry_at(table.data().entries.len - 1)
}

pub fn (mut table TreeMap[K, V]) insert_tree(other TreeMap[K, V]) {
	for entry in other.data().entries { table.insert(clone_value(&entry.key), clone_value(&entry.value)) }
}

pub fn (table &TreeMap[K, V]) str() string {
	mut parts := []string{}
	for entry in table.data().entries { parts << '${entry.key}: ${entry.value}' }
	return '{' + parts.join(', ') + '}'
}

pub fn (mut iterator MapIterator['a, K, V]) next['a]() ?MapEntryRef['a, K, V] {
	if iterator.index >= iterator.table.data().entries.len { return none }
	entry := iterator.table.entry_at(iterator.index)
	iterator.index++
	return entry
}

pub fn (mut iterator ValueIterator['a, K, V]) next['a]() ?&'a V {
	entry := iterator.inner.next() or { return none }
	return entry.value
}

pub struct MapKey[K] {
mut:
	values []K
}

pub struct MapKeyRef['a, K] implements Owned, IClone {
mut:
	value ?&'a K
}

pub struct MapSeekTarget[K] {
	compare fn (&K) int @[required]
}

pub fn seek_target[K](compare fn (&K) int) MapSeekTarget[K] { return MapSeekTarget[K]{compare: compare} }
pub fn (target &MapSeekTarget[K]) cmp_cursor(key &K) int { return target.compare(key) }
pub fn compare_key[K](a &K, b &K) int { return if *a < *b { -1 } else if *a > *b { 1 } else { 0 } }
pub fn (target &MapSeekTarget[K]) cmp(cursor &MapKeyRef['a, K]) int {
	if key := cursor.value { return target.cmp_cursor(key) }
	return 1
}
pub fn new_map_key[K]() MapKey[K] { return MapKey[K]{} }
pub fn new_map_key_ref['a, K]() MapKeyRef['a, K] { return MapKeyRef['a, K]{} }
pub fn (entry &MapEntry[K, V]) key_summary() MapKey[K] { return MapKey[K]{values: [clone_value(&entry.key)]} }
pub fn (entry &MapEntry[K, V]) summary() MapKey[K] { return entry.key_summary() }
pub fn zero_key[K]() MapKey[K] { return new_map_key[K]() }
pub fn zero_key_ref['a, K]() MapKeyRef['a, K] { return new_map_key_ref[K]() }
pub fn (mut key MapKey[K]) add_summary(summary &MapKey[K]) {
	mut values := []K{}
	for value in summary.values { values << clone_value(&value) }
	key.values = values
}
pub fn (mut key MapKeyRef['a, K]) add_summary['a](summary &'a MapKey[K]) {
	key.value = if summary.values.len == 0 { none } else { &summary.values[0] }
}
pub fn (key &MapKeyRef['a, K]) cmp(other &MapKeyRef['b, K]) int {
	if a := key.value {
		if b := other.value { return compare_key(a, b) }
		return 1
	}
	return if other.value == none { 0 } else { -1 }
}

pub fn (key &MapKeyRef['a, K]) clone['a]() MapKeyRef['a, K] {
	return MapKeyRef['a, K]{value: key.value}
}
