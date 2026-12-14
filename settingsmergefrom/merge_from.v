// Port of crates/settings_content/src/merge_from.rs (rank 1314).
module settingsmergefrom

// Trait for recursively merging settings structures.
//
// When Zed starts it loads settings from default.json to initialize
// everything. These may be further refined by loading the user's settings,
// and any settings profiles; and then further refined by loading any
// local project settings.
//
// The default behaviour of merging is:
// * For objects with named keys (maps, structs, etc.), the values are merged deeply
//   (so if the default settings has languages.JSON.prettier.allowed = true, and the user's settings has
//    languages.JSON.tab_size = 4; the merged settings file will have both settings).
// * For options, a none value is ignored, but present values are merged recursively.
// * For other types (including arrays), a merge overwrites the current value.
//
// If you want to break the rules you can (e.g. ExtendingVec, or SaturatingBool).
// V uses typed merge/copy callbacks to express the same-type contract.

// Merge from a source of the same type.
pub fn merge_overwrite[T](source &T, clone_value fn (&T) T) T {
	return clone_value(source)
}

// Merge from an optional source of the same type.
pub fn merge_from_option[T](current T, source ?T, merge fn (T, &T) T) T {
	if value := source {
		return merge(current, &value)
	}
	return current
}

pub fn merge_option[T](current ?T, source ?T, clone_value fn (&T) T, merge fn (T, &T) T) ?T {
	if incoming := source {
		if existing := current {
			return merge(existing, &incoming)
		}
		return clone_value(&incoming)
	}
	return current
}

pub fn merge_array[T](source &[]T, clone_value fn (&T) T) []T {
	mut result := []T{cap: source.len}
	for i in 0 .. source.len {
		result << clone_value(&source[i])
	}
	return result
}

// A boxed value delegates to the merge operation of its payload.
pub fn merge_box[T](current T, source &T, merge fn (T, &T) T) T {
	return merge(current, source)
}

// Implementations for collections that extend/merge their contents.
// Ordered entries preserve insertion order for IndexMap; hash maps may
// ignore ordering, and sorted maps may sort by their key comparator.
pub struct Entry[K, V] {
pub:
	key K
	value V
}

pub fn merge_entries[K, V](current []Entry[K, V], source &[]Entry[K, V], equal fn (&K, &K) bool, clone_key fn (&K) K, clone_value fn (&V) V, merge fn (V, &V) V) []Entry[K, V] {
	mut result := current
	for i in 0 .. source.len {
		mut index := -1
		for j in 0 .. result.len {
			if equal(&result[j].key, &source[i].key) {
				index = j
				break
			}
		}
		if index >= 0 {
			// The callback receives an independent owned value.
			key := clone_key(&result[index].key)
			value := clone_value(&result[index].value)
			result[index] = Entry[K, V]{key: key, value: merge(value, &source[i].value)}
		} else {
			result << Entry[K, V]{key: clone_key(&source[i].key), value: clone_value(&source[i].value)}
		}
	}
	return result
}

pub fn merge_set[T](current []T, source &[]T, equal fn (&T, &T) bool, clone_value fn (&T) T) []T {
	mut result := current
	for i in 0 .. source.len {
		mut found := false
		for j in 0 .. result.len {
			if equal(&result[j], &source[i]) {
				found = true
				break
			}
		}
		if !found {
			result << clone_value(&source[i])
		}
	}
	return result
}

// JSON values are represented as an owned tree; scalar and array nodes are
// replaced, while object nodes merge recursively. Scalars preserve their
// JSON representation, including null and number precision.
pub enum JsonKind {
	scalar
	array
	object
}

pub struct JsonValue {
pub:
	kind JsonKind
	scalar string
	array []JsonValue
	object map[string]JsonValue
}

pub fn (v &JsonValue) clone() JsonValue {
	mut children := []JsonValue{cap: v.array.len}
	for i in 0 .. v.array.len {
		children << v.array[i].clone()
	}
	mut fields := map[string]JsonValue{}
	for key, value in v.object {
		fields[key.clone()] = value.clone()
	}
	return JsonValue{kind: v.kind, scalar: v.scalar.clone(), array: children, object: fields}
}

pub fn merge_json(current &JsonValue, source &JsonValue) JsonValue {
	if current.kind != .object || source.kind != .object {
		return source.clone()
	}
	mut fields := map[string]JsonValue{}
	for key, value in current.object {
		fields[key.clone()] = value.clone()
	}
	for key, value in source.object {
		if existing := fields[key] {
			fields[key.clone()] = merge_json(&existing, &value)
		} else {
			fields[key.clone()] = value.clone()
		}
	}
	return JsonValue{kind: .object, object: fields}
}
