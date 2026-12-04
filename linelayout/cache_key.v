// SPDX-License-Identifier: Apache-2.0
module linelayout

import math
import sync.arc

pub struct CacheKey implements Owned, Drop {
pub mut:
	text        arc.Arc[SharedText]
	font_size   f32
	runs        []FontRun
	wrap_width  ?f32
	max_lines   ?int
	force_width ?f32
}

pub fn (mut key CacheKey) drop() {
	key.text.drop()
	key.runs = []FontRun{}
}

pub struct CacheKeyRef['a] implements Copy {
pub:
	text        &'a string
	font_size   f32
	runs        &'a []FontRun
	wrap_width  ?f32
	max_lines   ?int
	force_width ?f32
	// Retain provenance of an owned-key projection through the borrowed view.
	owner ?&'a CacheKey
}

pub fn (key &'a CacheKey) as_cache_key_ref['a]() CacheKeyRef['a] {
	return CacheKeyRef['a]{
		text:        &key.text.get().text
		font_size:   key.font_size
		runs:        &key.runs
		wrap_width:  key.wrap_width
		max_lines:   key.max_lines
		force_width: key.force_width
		owner:       key
	}
}

pub fn (view CacheKeyRef['a]) as_cache_key_ref['a]() CacheKeyRef['a] { return view }

pub fn eq_cache_key_refs['a, 'b](left &CacheKeyRef['a], right &CacheKeyRef['b]) bool {
	return *left.text == *right.text && left.font_size == right.font_size
		&& *left.runs == *right.runs && left.wrap_width == right.wrap_width
		&& left.max_lines == right.max_lines && left.force_width == right.force_width
}

pub fn (key &CacheKey) equals(other &CacheKey) bool {
	left := key.as_cache_key_ref()
	right := other.as_cache_key_ref()
	return eq_cache_key_refs(&left, &right)
}

pub fn borrow_cache_key['a](key &'a arc.Arc[CacheKey]) &'a CacheKey { return key.get() }

// Concrete Hasher adapter. Every equality field participates, and signed zero
// is canonicalized to preserve the Pixels equality/hash contract.
pub struct CacheHasher {
pub mut:
	value u64 = u64(14695981039346656037)
}

fn (mut state CacheHasher) byte(value u8) {
	state.value = (state.value ^ u64(value)) * u64(1099511628211)
}

fn (mut state CacheHasher) word(value u64) {
	for i in 0 .. 8 { state.byte(u8(value >> (i * 8))) }
}

fn (mut state CacheHasher) pixel(value f32) {
	state.word(if value == f32(0) { u64(0) } else { u64(math.f32_bits(value)) })
}

fn (mut state CacheHasher) optional_pixel(value ?f32) {
	if present := value {
		state.byte(1)
		state.pixel(present)
	} else {
		state.byte(0)
	}
}

pub fn hash_cache_key_ref['a](key &CacheKeyRef['a], mut state CacheHasher) {
	state.word(u64(key.text.len))
	for i in 0 .. key.text.len { state.byte((*key.text)[i]) }
	state.pixel(key.font_size)
	state.word(u64(key.runs.len))
	for run in key.runs {
		state.word(u64(run.len))
		state.word(run.font_id)
	}
	state.optional_pixel(key.wrap_width)
	if count := key.max_lines {
		state.byte(1)
		state.word(u64(count))
	} else {
		state.byte(0)
	}
	state.optional_pixel(key.force_width)
}

pub fn (key &CacheKey) hash(mut state CacheHasher) {
	view := key.as_cache_key_ref()
	hash_cache_key_ref(&view, mut state)
}

fn key_ref_hash['a](key &CacheKeyRef['a]) u64 {
	mut state := CacheHasher{}
	hash_cache_key_ref(key, mut state)
	return state.value
}
