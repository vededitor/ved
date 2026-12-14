// Zed crates/collections/src/vecmap.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module vecmap

// A collection that provides a map interface but is backed by vectors.
//
// This is suitable for small key-value stores where the item count is not
// large enough to overcome the overhead of a more complex algorithm.
// If this meets your use cases, then VecMap should be a drop-in
// replacement for std::collections::HashMap or crate::HashMap. Note
// that we are adding APIs on an as-needed basis. If the API you need is not
// present yet, please add it!
//
// Because it uses vectors as a backing store, the map also iterates over items
// in insertion order, like crate::IndexMap.
//
// This struct uses a struct-of-arrays (SoA) representation which tends to be
// more cache efficient and promotes autovectorization when using simple key or
// value types.
pub struct VecMap[K, V] {
mut:
	keys []K
	values []V
}

pub fn new[K, V]() VecMap[K, V] { return VecMap[K, V]{} }
pub fn (m &VecMap[K, V]) len() int { return m.keys.len }

// The Rust iterator lends both array elements. Scoped callbacks avoid
// returning two aliases into a potentially relocated V array.
pub fn (m &VecMap[K, V]) iter(visit fn (&K, &V)) {
	for i in 0 .. m.keys.len { visit(&m.keys[i], &m.values[i]) }
}
pub fn (m &VecMap[K, V]) find(key &K) ?int {
	for i in 0 .. m.keys.len {
		if m.keys[i] == *key { return i }
	}
	return none
}

// V entry access is scoped to a mutable map borrow; key and value owners
// move only on vacant insertion. The index identifies the entry.
pub fn (mut m VecMap[K, V]) or_insert_with_key(key K, default_value fn (&K) V) int {
	if i := m.find(&key) { return i }
	m.values << default_value(&key)
	m.keys << key
	return m.values.len - 1
}
pub fn (mut m VecMap[K, V]) or_insert_with(key K, default_value fn () V) int {
	if i := m.find(&key) { return i }
	m.values << default_value()
	m.keys << key
	return m.values.len - 1
}
pub fn (mut m VecMap[K, V]) or_insert(key K, value V) int {
	if i := m.find(&key) { return i }
	m.values << value
	m.keys << key
	return m.values.len - 1
}
pub fn (mut m VecMap[K, V]) or_insert_default(key K) int {
	if i := m.find(&key) { return i }
	m.values << V{}
	m.keys << key
	return m.values.len - 1
}

// Like Self::entry but takes its key by reference instead of by value.
//
// This can be helpful if you have a key where cloning is expensive, as we
// can avoid cloning the key until a value is inserted under that entry.
pub fn (mut m VecMap[K, V]) entry_ref(key &K, clone_key fn (&K) K, default_value fn (&K) V) int {
	if i := m.find(key) { return i }
	m.values << default_value(key)
	m.keys << clone_key(key)
	return m.values.len - 1
}
pub fn (m &'a VecMap[K, V]) key['a](index int) &'a K {
	return &m.keys[index]
}
pub fn (mut m VecMap[K, V]) update(index int, update_value fn (mut V)) {
	update_value(mut m.values[index])
}
