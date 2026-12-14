// SPDX-License-Identifier: GPL-3.0-or-later
module agentcontent

import sync.arc
import modules.foundation.utilcore

// An owned Option payload uses zero or one elements. This avoids copying an
// owning payload out of a mutable V option; it still moves and drops exactly once.
pub struct Maybe[T] implements IClone {
mut:
	values []T
}

pub fn some[T](value T) Maybe[T] {
	return Maybe[T]{ values: [value] }
}

pub fn (value &Maybe[T]) is_some[T]() bool {
	return value.values.len == 1
}

pub fn (value &'a Maybe[T]) borrow[T, 'a]() &'a T {
	assert value.values.len == 1
	return &value.values[0]
}

pub fn (mut value Maybe[T]) set[T](replacement T) {
	value.values.clear()
	value.values << replacement
}

pub fn (mut value Maybe[T]) clear[T]() {
	value.values.clear()
}

// Rust Arc<str> retains a real atomically reference-counted allocation. A clone
// shares storage, while from_borrowed makes the owned allocation Rust requires.
pub struct SharedString implements IClone {
pub:
	owner arc.Arc[string] @[required]
}

pub fn shared_string(value string) SharedString {
	return SharedString{ owner: arc.new(value) }
}

pub fn (value &'a SharedString) as_str['a]() &'a string {
	return value.owner.get()
}

pub struct SharedEntry[T] implements IClone {
pub mut:
	key   SharedString
	value T
}

// V maps accept scalar/string keys. The ordered entries retain each Rust
// IndexMap/HashMap Arc key; lookup compares the borrowed text rather than
// replacing the key owner with a display string.
pub struct SharedMap[T] implements IClone {
pub mut:
	entries []SharedEntry[T]
}

pub fn (table &SharedMap[T]) index_of[T](key &string) int {
	for i, entry in &table.entries {
		if *entry.key.as_str() == *key { return i }
	}
	return -1
}

pub fn (mut table SharedMap[T]) insert[T](key SharedString, value T) {
	index := table.index_of(key.as_str())
	if index >= 0 {
		table.entries[index].value = value
	} else {
		table.entries << SharedEntry[T]{ key: key, value: value }
	}
}

pub struct ExtendingVec[T] implements IClone {
pub mut:
	values []T
}

// Imported settings::ExtendingVec appends lower and higher priority layers.
pub fn (mut target ExtendingVec[T]) merge_from[T](source &ExtendingVec[T]) {
	target.values << source.values.clone()
}

// Typed sibling declarations: the settings layer owns these values. Paths
// retain native encoded bytes/code units, including non-UTF-8 paths. Display
// conversion, Serde conversion and Path::starts_with belong to the native host.
pub type PixelSetting = f32

pub enum DockPosition {
	left
	right
	bottom
}

pub struct ModelSpeed implements IClone {
pub:
	native_value string
}

pub struct PathBuf implements IClone, Drop {
pub mut:
	native_bytes []u8
	windows      bool
}

// Explicit native path destruction also makes V track a returned Path borrow
// through a settings aggregate. The borrowed canonical path cannot escape its
// owner, matching Rust's &Path even when it points into the resolved option.
@[markused]
fn (mut value PathBuf) drop() {
	unsafe { value.native_bytes.free() }
}

pub interface PathHost {
	starts_with(path &PathBuf, base &PathBuf) bool
	serialize_path(path &PathBuf) !utilcore.Json
	deserialize_path(value &utilcore.Json) !PathBuf
}

// Imported serde/schemars/settings_macros derives have typed contracts rather
// than fabricated default success. Custom implementations in this source are
// implemented below in V and do not delegate their decisions to this adapter.
pub struct DeriveHost[T] {
pub:
	serialize   fn (&T) !utilcore.Json @[required]
	deserialize fn (&utilcore.Json) !T @[required]
	json_schema fn () utilcore.Json    @[required]
	merge_from  fn (mut T, &T)         @[required]
}

// FnOnce consumes its captured owner even if there is no matching model. A
// one-shot callback moves this record into update_*; the imported closure body
// receives only a scoped borrow of the selected entry.
pub interface NativeCapture {
mut:
	drop()
}

pub struct Capture implements Drop {
mut:
	native []NativeCapture
}

pub fn capture(value NativeCapture) arc.Arc[Capture] {
	return arc.new(Capture{ native: [value] })
}

@[markused]
fn (mut value Capture) drop() {
	for value.native.len > 0 { drop_owned(value.native.pop()) }
	unsafe { value.native.free() }
}

pub struct ModelUpdate implements Drop {
pub mut:
	state arc.Arc[Capture] @[required]
	apply fn (&arc.Arc[Capture], mut LanguageModelSelection) @[required]
}

@[markused]
pub fn (mut value ModelUpdate) drop() {
	value.state.drop()
}
