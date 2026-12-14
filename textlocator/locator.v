// Zed crates/text/src/locator.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module textlocator

// An identifier for a position in a ordered collection.
//
// Allows prepending and appending without needing to renumber existing locators
// using between(lhs, rhs).
//
// The initial location for a collection should be between(min(), max()),
// leaving room for items to be inserted before and after it.
pub struct Locator {
mut:
	parts []u64 = [u64(0)]
}
pub const max_part = u64(0xffffffffffffffff)
pub fn (locator &Locator) clone() Locator {
	// We manually implement clone to avoid the overhead of SmallVec's clone implementation.
	// Using from_slice is faster than clone for SmallVec as we can use our Copy implementation of u64.
	// V stores owned scalar arrays and copies them directly.
	return Locator{parts:locator.parts.clone()}
}
pub fn (mut locator Locator) clone_from(source &Locator) { locator.assign(source) }
pub fn min() Locator {
	// SAFETY: 1 is <= 2 (Rust SmallVec; V uses a dynamic array).
	return Locator{parts:[u64(0)]}
}
pub fn max() Locator {
	// SAFETY: 1 is <= 2 (Rust SmallVec; V uses a dynamic array).
	return Locator{parts:[max_part]}
}
// Retain the sentinel owner for borrows instead of returning an escaping
// reference to a temporary. Callers can share one immutable instance.
pub struct Sentinels {
	minimum Locator
	maximum Locator
}
pub fn sentinels() Sentinels { return Sentinels{minimum:min(),maximum:max()} }
pub fn (s &'a Sentinels) min_ref['a]() &'a Locator { return &s.minimum }
pub fn (s &'a Sentinels) max_ref['a]() &'a Locator { return &s.maximum }
pub fn (mut locator Locator) assign(other &Locator) { locator.parts=other.parts.clone() }
pub fn (locator &Locator) compare(other &Locator) int {
	n:=if locator.parts.len<other.parts.len {locator.parts.len} else {other.parts.len}
	for i in 0 .. n {
		if locator.parts[i]<other.parts[i] { return -1 }
		if locator.parts[i]>other.parts[i] { return 1 }
	}
	return if locator.parts.len<other.parts.len {-1} else if locator.parts.len>other.parts.len {1} else {0}
}
pub fn between(lhs &Locator,rhs &Locator) Locator {
	assert lhs.compare(rhs)<0
	mut location := []u64{}
	mut index := 0
	for {
		left:=if index<lhs.parts.len {lhs.parts[index]} else {u64(0)}
		right:=if index<rhs.parts.len {rhs.parts[index]} else {max_part}
		// This shift is essential! It optimizes for the common case of sequential typing.
		difference:=if right>=left {right-left} else {u64(0)}
		mid:=left+(difference>>48)
		location << mid
		if mid>left { break }
		index++
	}
	return Locator{parts:location}
}
pub fn (locator &Locator) len() int { return locator.parts.len }
pub fn (locator &Locator) is_empty() bool { return locator.len()==0 }
pub fn (locator &Locator) summary() Locator { return locator.clone() }
pub fn (locator &Locator) key() Locator { return locator.clone() }
pub fn zero() Locator { return min() }
pub fn (mut locator Locator) add_summary(summary &Locator) { locator.assign(summary) }
pub fn (locator &Locator) hash() u64 {
	mut value:=u64(14695981039346656037)
	for part in locator.parts { value=(value^part)*u64(1099511628211) }
	return value
}
