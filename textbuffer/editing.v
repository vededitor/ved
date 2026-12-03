// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

pub struct BufferSnapshot implements IClone {
pub mut:
	visible_text       string
	deleted_text_value string
	fragments          []Fragment
	insertions         []InsertionFragment
	insertion_slices   []InsertionSlice
	undo_map           UndoMap
	version_value      Global
	remote_id_value    BufferId
	replica_id_value   u16
	line_ending_value  LineEnding
}

pub struct TextEdit implements IClone {
pub:
	range Range[int]
	text  string
}

pub struct FragmentBuilder implements IClone {
pub mut:
	fragments     []Fragment
	summary_value FragmentSummary
}

// text.rs adapted L2934-L2937
// FragmentBuilder consumes an ordered sequence of retained and rewritten fragments. The SumTree placeholder uses independently owned arrays instead of shared tree nodes; this preserves snapshot isolation with different allocation costs.
// end text.rs adapted
pub fn FragmentBuilder.new(init []Fragment) FragmentBuilder {
	mut b := FragmentBuilder{ summary_value: FragmentSummary.default_value() }
	b.append(init)
	return b
}

pub fn (mut b FragmentBuilder) append(items []Fragment) {
	for item in items { b.push(item.clone()) }
}

pub fn (mut b FragmentBuilder) push(fragment Fragment) {
	s := fragment.summary()
	b.summary_value.add_summary(&s)
	b.fragments << fragment
}

// text.rs adapted L2972-L2975
// The native SumTree would graft Arc-backed subtrees and batch loose fragments. The ordered-array placeholder consumes accumulated fragments without changing order or fragment identities; parallel tree construction belongs to that dependency.
// end text.rs adapted
pub fn (b FragmentBuilder) to_sum_tree() []Fragment { return b.fragments }

pub fn (b &FragmentBuilder) summary() FragmentSummary { return b.summary_value.clone() }

pub struct RopeBuilder implements IClone {
mut:
	old_visible    string
	old_deleted    string
	visible_offset int
	deleted_offset int
	new_visible    string
	new_deleted    string
}

pub fn RopeBuilder.new(visible string, deleted string) RopeBuilder {
	return RopeBuilder{ old_visible: visible, old_deleted: deleted }
}

pub fn (mut b RopeBuilder) append(length FragmentTextSummary) {
	b.push(length.visible, true, true)
	b.push(length.deleted, false, false)
}

pub fn (mut b RopeBuilder) push_fragment(f &Fragment, was_visible bool) {
	assert f.len > 0
	b.push(int(f.len), was_visible, f.visible)
}

pub fn (mut b RopeBuilder) push(length int, was_visible bool, is_visible bool) {
	mut text := ''
	if was_visible {
		text = b.old_visible[b.visible_offset..b.visible_offset + length]
		b.visible_offset += length
	} else {
		text = b.old_deleted[b.deleted_offset..b.deleted_offset + length]
		b.deleted_offset += length
	}
	if is_visible { b.new_visible += text } else { b.new_deleted += text }
}

pub fn (mut b RopeBuilder) push_str(text &string) { b.new_visible += *text }

pub fn (b &RopeBuilder) finish() (string, string) {
	return b.new_visible + b.old_visible[b.visible_offset..], b.new_deleted + b.old_deleted[b.deleted_offset..]
}

fn previous_locator(fragments &[]Fragment) Locator {
	return if fragments.len == 0 { locator_min() } else { fragments.last().id.clone() }
}

// Split insertion payloads only at UTF-8 boundaries and keep one logical
// insertion offset across all replacement ranges belonging to this edit.
// text.rs adapted L51-L54
// Insertions are split at UTF-8 boundaries before a fragment exceeds u32::MAX bytes. Each fragment keeps a relative u32 insertion offset, matching the production Rust limit.
// end text.rs adapted
pub fn push_fragments_for_insertion(text &string, timestamp Lamport, offset_value u32, mut fragments []Fragment, mut slices []InsertionSlice, next_id &Locator, edit_timestamp Lamport) u32 {
	mut insertion_offset := offset_value
	mut offset := 0
	for offset < text.len {
		target := min(u64(text.len), u64(offset) + max_insertion_len)
		end := floor_boundary(text, int(target))
		if end == offset { break }
		prev := previous_locator(&fragments)
		fragment := Fragment{ id: locator_between(&prev, next_id), timestamp: timestamp, insertion_offset: insertion_offset, len: u32(end - offset), visible: true, text: (*text)[offset..end] }
		slices << InsertionSlice.from_fragment(edit_timestamp, &fragment)
		fragments << fragment
		insertion_offset += u32(end - offset)
		offset = end
	}
	return insertion_offset
}

fn fragment_piece(f &Fragment, start int, end int, previous &Locator, rekey bool) Fragment {
	assert start >= 0 && end <= int(f.len) && start <= end
	return Fragment{ id: if rekey { locator_between(previous, &f.id) } else { f.id.clone() }, timestamp: f.timestamp, insertion_offset: f.insertion_offset + u32(start), len: u32(end - start), visible: f.visible, deletions: f.deletions.clone(), max_undos: f.max_undos.clone(), text: f.text[start..end] }
}

fn (mut s BufferSnapshot) rebuild_text_and_insertions() {
	mut visible := ''
	mut deleted := ''
	mut insertions := []InsertionFragment{}
	for fragment in s.fragments {
		if fragment.visible { visible += fragment.text } else { deleted += fragment.text }
		insertions << InsertionFragment.new(&fragment)
	}
	insertions.sort_with_compare(fn (a &InsertionFragment, b &InsertionFragment) int {
		c := a.timestamp.cmp(b.timestamp)
		return if c != 0 { c } else { compare(int(a.split_offset), int(b.split_offset)) }
	})
	s.visible_text = visible
	s.deleted_text_value = deleted
	s.insertions = insertions
}

fn (s &BufferSnapshot) visible_to_full(offset int, bias Bias) int {
	assert offset >= 0 && offset <= s.len()
	mut visible := 0
	mut full := 0
	for f in s.fragments {
		if f.visible {
			if visible + int(f.len) > offset || (visible + int(f.len) == offset && bias == .left) {
				return full + offset - visible
			}
			visible += int(f.len)
		} else if visible == offset && bias == .left {
			return full
		}
		full += int(f.len)
	}
	return full
}

pub fn (mut s BufferSnapshot) apply_edit_internal(edits []TextEdit, timestamp Lamport) (EditOperation, []Edit[int]) {
	mut op := EditOperation{ timestamp: timestamp, version: s.version_value.clone() }
	mut previous_end := 0
	for edit in edits {
		assert edit.range.start >= previous_end && edit.range.start <= edit.range.end && edit.range.end <= s.len()
		assert floor_boundary(&s.visible_text, edit.range.start) == edit.range.start && floor_boundary(&s.visible_text, edit.range.end) == edit.range.end
		start := s.visible_to_full(edit.range.start, .right)
		end := if edit.range.start == edit.range.end {
			start
		} else {
			s.visible_to_full(edit.range.end, .left)
		}
		op.ranges << Range[int]{start, end}
		op.new_text << shared_text(normalize_text(&edit.text))
		previous_end = edit.range.end
	}
	if edits.len == 0 { return op, []Edit[int]{} }
	s.apply_remote_edit(&op.version, &op.ranges, &op.new_text, timestamp)
	changes := s.diff_fragments(&op.version, anchor_min(s.remote_id_value), anchor_max(s.remote_id_value))
	mut patch := []Edit[int]{}
	for item in changes { patch << item.edit }
	return op, patch
}

// The ordered-array cursor is the SumTree dependency replacement. Coordinates
// advance only through insertions observed by the remote version. Concurrent
// insertions have zero extent in that coordinate space and survive deletion.
pub fn (mut s BufferSnapshot) apply_remote_edit(version &Global, ranges &[]Range[int], texts &[]SharedText, timestamp Lamport) {
	if ranges.len == 0 { return }
	assert ranges.len == texts.len
	mut result := []Fragment{}
	mut slices := []InsertionSlice{}
	mut cursor := 0
	mut consumed := 0
	mut position := 0
	mut insertion_offset := u32(0)
	for range_index in 0 .. ranges.len {
		range := ranges[range_index]
		assert range.start <= range.end && position <= range.start
		// Reuse every intervening fragment, including zero-extent concurrent
		// insertions. The boundary fragment remains available for splitting.
		for cursor < s.fragments.len {
			f := &s.fragments[cursor]
			observed := version.observed(f.timestamp)
			remaining := int(f.len) - consumed
			end := position + if observed { remaining } else { 0 }
			if end < range.start || (end == range.start && end > position) {
				prev := previous_locator(&result)
				if remaining > 0 { result << fragment_piece(f, consumed, int(f.len), &prev, false) }
				position = end
				cursor++
				consumed = 0
			} else {
				break
			}
		}
		// A higher Lamport timestamp sorts before a concurrent insertion at
		// the same old position, independent of network delivery order.
		for cursor < s.fragments.len && position == range.start {
			f := &s.fragments[cursor]
			if !version.observed(f.timestamp) && f.timestamp.cmp(timestamp) > 0 {
				result << f.clone()
				cursor++
				consumed = 0
			} else {
				break
			}
		}
		if position < range.start {
			assert cursor < s.fragments.len
			f := &s.fragments[cursor]
			assert version.observed(f.timestamp)
			length := range.start - position
			prev := previous_locator(&result)
			result << fragment_piece(f, consumed, consumed + length, &prev, true)
			consumed += length
			position = range.start
		}
		next := if cursor < s.fragments.len {
			s.fragments[cursor].id.clone()
		} else {
			locator_max()
		}
		text := texts[range_index].str()
		insertion_offset = push_fragments_for_insertion(&text, timestamp, insertion_offset, mut result, mut slices, &next, timestamp)
		// Delete only text visible to the edit's source version. A currently
		// hidden fragment can still receive this deletion for later undo.
		for position < range.end {
			assert cursor < s.fragments.len
			f := &s.fragments[cursor]
			observed := version.observed(f.timestamp)
			remaining := int(f.len) - consumed
			length := if observed { min(remaining, range.end - position) } else { remaining }
			prev := previous_locator(&result)
			mut intersection := fragment_piece(f, consumed, consumed + length, &prev, observed)
			if observed && f.was_visible(version, &s.undo_map) {
				intersection.deletions << timestamp
				intersection.visible = false
				slices << InsertionSlice.from_fragment(timestamp, &intersection)
			}
			if length > 0 { result << intersection }
			consumed += length
			if observed { position += length }
			if consumed == int(f.len) {
				cursor++
				consumed = 0
			}
		}
	}
	if cursor < s.fragments.len && consumed > 0 {
		prev := previous_locator(&result)
		result << fragment_piece(&s.fragments[cursor], consumed, int(s.fragments[cursor].len), &prev, false)
		cursor++
	}
	for i in cursor .. s.fragments.len { result << s.fragments[i].clone() }
	s.fragments = result
	for slice in slices { if slice !in s.insertion_slices { s.insertion_slices << slice } }
	s.insertion_slices.sort_with_compare(fn (a &InsertionSlice, b &InsertionSlice) int {
		return a.cmp(*b)
	})
	s.rebuild_text_and_insertions()
}

pub fn (s &BufferSnapshot) fragment_ids_for_edits(edit_ids &[]Lamport) []Locator {
	mut result := []Locator{}
	for f in s.fragments {
		mut matches := false
		for slice in s.insertion_slices {
			if slice.edit_id in edit_ids && slice.insertion_id == f.timestamp && slice.range.start < f.insertion_offset + f.len && f.insertion_offset < slice.range.end {
				matches = true
				break
			}
		}
		if matches { result << f.id.clone() }
	}
	return result
}

pub fn (mut s BufferSnapshot) apply_undo(undo &UndoOperation) []Edit[int] {
	mut ids := []Lamport{}
	for count in undo.counts { ids << count.edit_id }
	affected := s.fragment_ids_for_edits(&ids)
	s.undo_map.insert(undo)
	mut patch := []Edit[int]{}
	mut old_offset := 0
	mut new_offset := 0
	for i in 0 .. s.fragments.len {
		old_visible := s.fragments[i].visible
		length := int(s.fragments[i].len)
		mut changed := false
		for id in affected {
			if s.fragments[i].id.cmp(&id) == 0 {
				changed = true
				break
			}
		}
		if changed {
			s.fragments[i].visible = s.fragments[i].is_visible(&s.undo_map)
			s.fragments[i].max_undos.observe(undo.timestamp)
		}
		new_visible := s.fragments[i].visible
		if old_visible != new_visible {
			patch << Edit[int]{
				old: Range[int]{old_offset, old_offset + if old_visible {
					length
				} else {
					0
				}}
				new: Range[int]{new_offset, new_offset + if new_visible { length } else { 0 }}
			}
		}
		if old_visible { old_offset += length }
		if new_visible { new_offset += length }
	}
	s.rebuild_text_and_insertions()
	return coalesce_edits(patch)
}

fn coalesce_edits(items []Edit[int]) []Edit[int] {
	mut result := []Edit[int]{}
	for item in items {
		if result.len > 0 && result.last().new.end == item.new.start && result.last().old.end == item.old.start {
			result[result.len - 1].old.end = item.old.end
			result[result.len - 1].new.end = item.new.end
		} else {
			result << item
		}
	}
	return result
}

// text.rs adapted L1743-L1744
// The production adapter exposes validate_fragment_index for checking strictly ordered locators and corresponding insertion index entries. The original test-only random invariant helper is excluded.
// end text.rs adapted
pub fn (s &BufferSnapshot) validate_fragment_index() bool {
	mut previous := locator_min()
	mut visible := 0
	mut deleted := 0
	for fragment in s.fragments {
		if fragment.id.cmp(&previous) <= 0 || fragment.len == 0 || fragment.len != u32(fragment.text.len) {
			return false
		}
		mut found := false
		for item in s.insertions {
			if item.timestamp == fragment.timestamp && item.split_offset == fragment.insertion_offset && item.fragment_id.cmp(&fragment.id) == 0 {
				found = true
				break
			}
		}
		if !found { return false }
		previous = fragment.id.clone()
		if fragment.visible { visible += int(fragment.len) } else { deleted += int(fragment.len) }
	}
	return visible == s.visible_text.len && deleted == s.deleted_text_value.len
}
