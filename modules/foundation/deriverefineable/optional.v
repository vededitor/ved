// SPDX-License-Identifier: Apache-2.0
module deriverefineable

import json2

// Rust Option<T> is lowered to a zero-or-one owning container. This also
// supports Option<Option<T>>, which cannot be spelled as a nested V option,
// and exposes actual borrowed storage instead of a heap-promoted Option copy.
pub struct Optional[T] implements IClone {
mut:
	values []T
}

pub fn some[T](value T) Optional[T] { return Optional[T]{ values: [value] } }

pub fn absent[T]() Optional[T] { return Optional[T]{} }

pub fn (value &Optional[T]) is_some() bool { return value.values.len != 0 }

pub fn (value &Optional[T]) is_none() bool { return value.values.len == 0 }

pub fn (value &'a Optional[T]) get['a]() ?&'a T {
	if value.values.len > 0 { return &value.values[0] }
	return none
}

pub fn (mut value Optional[T]) take() ?T {
	if value.values.len > 0 { return value.values.pop() }
	return none
}

pub fn (mut value Optional[T]) set(next T) {
	value.values.clear()
	value.values << next
}

pub fn (value &Optional[T]) clone() Optional[T] {
	if value.values.len == 0 { return Optional[T]{} }
	return some(clone_value(&value.values[0]))
}

pub fn clone_value[T](value &T) T {
	$if T is $int || T is $float || T is bool || T is rune || T is $enum {
		return *value
	} $else {
		return value.clone()
	}
}

pub fn (value &Optional[T]) equals(other &Optional[T]) bool {
	if value.values.len != other.values.len { return false }
	if value.values.len == 0 { return true }
	return value.values[0] == other.values[0]
}

pub fn (value &Optional[T]) str() string {
	if value.values.len == 0 { return 'None' }
	return 'Some(${value.values[0]})'
}

pub fn (value &Optional[T]) to_json() string {
	if value.values.len == 0 { return 'null' }
	return json2.encode(value.values[0])
}
