// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesearchable

import sync.arc

pub struct Match implements Owned, IClone, Drop {
pub:
	type_id u64
pub mut:
	payload string
}

pub fn (value &Match) clone() Match {
	return Match{ type_id: value.type_id, payload: value.payload.clone() }
}

pub fn (mut value Match) drop() {
	unsafe { value.payload.free() }
}

struct MatchStorage implements Owned, Drop {
	type_id u64
mut:
	values []Match
}

fn (mut storage MatchStorage) drop() {
	for storage.values.len > 0 {
		mut value := storage.values.pop()
		value.drop()
	}
	unsafe { storage.values.free() }
}

pub struct Matches implements Owned, Drop {
	storage arc.Arc[MatchStorage] @[required]
}

pub fn new_matches(type_id u64, values []Match) Matches {
	storage := MatchStorage{ type_id: type_id, values: values }
	for value in storage.values {
		assert value.type_id == type_id, 'match collection contains a different item type'
	}
	return Matches{ storage: arc.new(storage) }
}

pub fn (mut matches Matches) drop() { matches.storage.drop() }

pub fn (matches &Matches) len() uint { return uint(matches.storage.get().values.len) }

pub fn (matches &Matches) type_id() u64 { return matches.storage.get().type_id }

pub fn (matches &Matches) retain() Matches { return Matches{ storage: matches.storage.clone() } }

pub fn (matches &Matches) at(index uint) MatchRef {
	assert index < matches.len(), 'match index out of bounds'
	return MatchRef{ storage: matches.storage.clone(), index: index }
}

pub struct MatchRef implements Owned, Drop {
	storage arc.Arc[MatchStorage] @[required]
	index   uint
}

pub fn (mut value MatchRef) drop() { value.storage.drop() }

pub fn (value &'a MatchRef) get['a]() &'a Match {
	return &value.storage.get().values[int(value.index)]
}

pub fn (value &MatchRef) type_id() u64 { return value.storage.get().type_id }

pub fn (matches &Matches) iterator() MatchIterator {
	mut values := []MatchRef{cap: int(matches.len())}
	for index in 0 .. int(matches.len()) { values << matches.at(uint(index)) }
	return new_match_iterator(values)
}

pub struct MatchIterator implements Owned, Drop {
mut:
	values        []MatchRef
	next_index    int
	expected_type ?u64
}

pub fn new_match_iterator(values []MatchRef) MatchIterator {
	return MatchIterator{ values: values }
}

pub fn (mut iterator MatchIterator) next() ?MatchRef {
	if iterator.next_index == iterator.values.len { return none }
	value := &iterator.values[iterator.next_index]
	iterator.next_index++
	if expected := iterator.expected_type {
		assert value.type_id() == expected, 'search match type mismatch'
	}
	return MatchRef{ storage: value.storage.clone(), index: value.index }
}

pub fn (mut iterator MatchIterator) drop() {
	for iterator.values.len > 0 {
		mut value := iterator.values.pop()
		value.drop()
	}
	unsafe { iterator.values.free() }
}

pub struct MatchesWithToken implements Owned, Drop {
	values Matches @[required]
pub:
	token SearchToken
}

pub fn with_token(matches Matches, token SearchToken) MatchesWithToken {
	return MatchesWithToken{ values: matches, token: token }
}

pub fn (result &MatchesWithToken) matches() Matches { return result.values.retain() }

pub fn into_matches(result MatchesWithToken) Matches { return result.values.retain() }

pub fn (mut result MatchesWithToken) drop() { result.values.drop() }
