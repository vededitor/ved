// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

import sync

pub struct DebugKey implements IClone {
pub:
	type_id string
	hash    u64
}

// The host supplies its native TypeId and Rust Hash/FxHasher result. Keeping
// this typed boundary avoids substituting a different hash or annotation color.
pub fn DebugKey.new(type_id string, hash u64) DebugKey {
	return DebugKey{type_id, hash}
}

pub struct DebugRange implements IClone {
pub:
	key              DebugKey
	ranges           []Range[Anchor]
	value            SharedText
	occurrence_index int
}

pub struct GlobalDebugRanges {
pub mut:
	ranges []DebugRange
mut:
	key_to_occurrence_index map[string]int
	next_occurrence_index   int
}

struct DebugGlobal {
mut:
	mutex sync.Mutex
	state GlobalDebugRanges
}

__global text_buffer_debug = &DebugGlobal{}

pub fn GlobalDebugRanges.with_locked[R](callback fn (mut GlobalDebugRanges) R) R {
	text_buffer_debug.mutex.lock()
	defer { text_buffer_debug.mutex.unlock() }
	return callback(mut text_buffer_debug.state)
}

pub fn (mut state GlobalDebugRanges) insert(key DebugKey, ranges []Range[Anchor], value SharedText) {
	identity := '${key.type_id}:${key.hash}'
	mut occurrence := state.key_to_occurrence_index[identity] or { -1 }
	if occurrence < 0 {
		occurrence = state.next_occurrence_index
		state.next_occurrence_index++
		state.key_to_occurrence_index[identity] = occurrence
	}
	state.remove_impl(&key)
	state.ranges << DebugRange{key, ranges, value, occurrence}
}

pub fn (mut state GlobalDebugRanges) remove(key &DebugKey) { state.remove_impl(key) }

pub fn (mut state GlobalDebugRanges) remove_impl(key &DebugKey) {
	for i := state.ranges.len - 1; i >= 0; i-- {
		if state.ranges[i].key.type_id == key.type_id && state.ranges[i].key.hash == key.hash {
			state.ranges.delete(i)
			return
		}
	}
}

pub fn (mut state GlobalDebugRanges) remove_all_with_key_type(type_id &string) {
	for i := state.ranges.len - 1; i >= 0; i-- {
		if state.ranges[i].key.type_id == *type_id { state.ranges.delete(i) }
	}
}

// text.rs adapted L2901-L2902
// Visually annotates a position or range with the `Debug` representation of a value. The
// callsite of this function is used as a key - previous annotations will be removed.
// end text.rs adapted
pub fn (s &BufferSnapshot) debug(callsite DebugKey, ranges []Range[int], value SharedText) {
	s.debug_with_key(callsite, ranges, value)
}

// text.rs adapted L2913-L2915
// Visually annotates a position or range with the `Debug` representation of a value. Previous
// debug annotations with the same key will be removed. The key is also used to determine the
// annotation's color.
// end text.rs adapted
pub fn (s &BufferSnapshot) debug_with_key(key DebugKey, ranges []Range[int], value SharedText) {
	mut anchored := []Range[Anchor]{}
	for range in ranges { anchored << s.anchor_range_inside(range) }
	text_buffer_debug.mutex.lock()
	defer { text_buffer_debug.mutex.unlock() }
	text_buffer_debug.state.insert(key, anchored, value)
}

pub interface ToDebugRanges {
	to_debug_ranges(snapshot &BufferSnapshot) []Range[int]
}

pub struct DebugPositions {
pub:
	positions []int
}

pub struct DebugPositionRanges {
pub:
	ranges []Range[int]
}

pub fn (p ByteOffset) to_debug_ranges(snapshot &BufferSnapshot) []Range[int] {
	offset := p.to_offset(snapshot)
	return [Range[int]{offset, offset}]
}

pub fn debug_range_to_ranges(range Range[int], snapshot &BufferSnapshot) []Range[int] {
	return [Range[int]{snapshot.clip_offset(range.start, .left), snapshot.clip_offset(range.end, .left)}]
}

pub fn (positions &DebugPositions) to_debug_ranges(snapshot &BufferSnapshot) []Range[int] {
	return debug_positions_slice(&positions.positions, snapshot)
}

pub fn (ranges &DebugPositionRanges) to_debug_ranges(snapshot &BufferSnapshot) []Range[int] {
	return debug_ranges_slice(&ranges.ranges, snapshot)
}

pub fn debug_positions_slice(positions &[]int, snapshot &BufferSnapshot) []Range[int] {
	mut result := []Range[int]{}
	for p in *positions {
		offset := snapshot.clip_offset(p, .left)
		result << Range[int]{offset, offset}
	}
	return result
}

pub fn debug_ranges_slice(ranges &[]Range[int], snapshot &BufferSnapshot) []Range[int] {
	mut result := []Range[int]{}
	for range in *ranges {
		result << Range[int]{snapshot.clip_offset(range.start, .left), snapshot.clip_offset(range.end, .left)}
	}
	return result
}
