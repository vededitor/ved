// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

import sync.arc

// Rust Box has one owner. The one-element allocation breaks recursive layouts;
// cloning copies the payload, and pop transfers it without an aliased owner.
pub struct Box[T] implements Drop {
mut:
	values []T
}

pub fn boxed[T](value T) Box[T] { return Box[T]{ values: [value] } }

pub fn (owner &'a Box[T]) as_ref['a, T]() &'a T {
	assert owner.values.len == 1
	return &owner.values[0]
}

pub fn (mut owner Box[T]) as_mut[T]() &T {
	assert owner.values.len == 1
	return &owner.values[0]
}

pub fn (owner &Box[T]) clone[T]() Box[T] { return Box[T]{ values: owner.values.clone() } }

pub fn (owner Box[T]) into_value[T]() T {
	mut moved := owner
	return moved.values.pop()
}

@[markused]
pub fn (mut owner Box[T]) drop[T]() { owner.values = []T{} }

pub struct SharedTextStorage implements Drop {
pub mut:
	text string
}

@[markused]
pub fn (mut value SharedTextStorage) drop() { value.text = '' }

pub struct SharedString implements Drop {
mut:
	storage arc.Arc[SharedTextStorage] @[required]
}

pub fn shared_string(text string) SharedString {
	return SharedString{ storage: arc.new(SharedTextStorage{ text: text }) }
}

pub fn (value &SharedString) clone() SharedString {
	return SharedString{ storage: value.storage.clone() }
}

pub fn (value &'a SharedString) as_ref['a]() &'a string { return &value.storage.get().text }

pub fn (value &SharedString) strong_count() u64 { return value.storage.strong_count() }

pub fn (value &SharedString) weak() arc.Weak[SharedTextStorage] { return value.storage.downgrade() }

pub fn (value &SharedString) == (other &SharedString) bool {
	return *value.as_ref() == *other.as_ref()
}

@[markused]
pub fn (mut value SharedString) drop() { value.storage.drop() }

// The wrapper keeps each Arc in its map slot and performs explicit shared
// clones. It has the same key replacement and union behavior as HashMap.
pub struct SharedStringMap implements Drop {
pub mut:
	values map[string]SharedString
}

pub fn (mut value SharedStringMap) insert(key string, text SharedString) {
	value.values[key] = text
}

pub fn (value &SharedStringMap) clone() SharedStringMap {
	mut result := SharedStringMap{}
	for key, text in &value.values { result.insert(key.clone(), text.clone()) }
	return result
}

pub fn (mut value SharedStringMap) merge_from(other &SharedStringMap) {
	for key, text in &other.values { value.insert(key.clone(), text.clone()) }
}

@[markused]
pub fn (mut value SharedStringMap) drop() { value.values = map[string]SharedString{} }

pub struct ExtendingVec[T] implements IClone, Drop {
pub mut:
	values []T
}

pub fn extending_vec[T](values []T) ExtendingVec[T] { return ExtendingVec[T]{ values: values } }

pub fn (value ExtendingVec[T]) into_values[T]() []T {
	mut owner := value
	mut result := []T{}
	for owner.values.len > 0 { result << owner.values.pop() }
	result.reverse_in_place()
	return result
}

pub fn (mut value ExtendingVec[T]) merge_from[T](other &ExtendingVec[T]) {
	value.values << other.values.clone()
}

@[markused]
pub fn (mut value ExtendingVec[T]) drop[T]() { value.values = []T{} }

pub const splicing_rest = '...'

pub struct SplicingVec implements IClone {
pub mut:
	values []string
}

pub fn splicing_vec(values []string) SplicingVec { return SplicingVec{ values: values } }

pub fn (mut value SplicingVec) merge_from(other &SplicingVec) {
	mut output := []string{}
	for entry in &other.values {
		if *entry == splicing_rest {
			for inherited in &value.values {
				if *inherited !in output { output << inherited.clone() }
			}
		} else if *entry !in output {
			output << entry.clone()
		}
	}
	value.values = output
}

pub struct ExtendingSet[T] implements IClone {
pub mut:
	values []T
}

pub fn extending_set[T](values []T) ExtendingSet[T] {
	mut incoming := values
	incoming.reverse_in_place()
	mut result := ExtendingSet[T]{}
	for incoming.len > 0 {
		entry := incoming.pop()
		if entry in result.values { drop_owned(entry) } else { result.values << entry }
	}
	return result
}

pub fn (mut value ExtendingSet[T]) merge_from[T](other &ExtendingSet[T]) {
	mut incoming := other.values.clone()
	incoming.reverse_in_place()
	for incoming.len > 0 {
		entry := incoming.pop()
		if entry in value.values { drop_owned(entry) } else { value.values << entry }
	}
}

pub fn (value ExtendingSet[T]) == (other ExtendingSet[T]) bool {
	if value.values.len != other.values.len { return false }
	for entry in &value.values { if *entry !in other.values { return false } }
	return true
}
