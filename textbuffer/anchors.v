// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

pub fn (s &BufferSnapshot) try_find_fragment(anchor &Anchor) ?InsertionFragment {
	mut candidate := -1
	for i in 0 .. s.insertions.len {
		item := &s.insertions[i]
		comparison := item.timestamp.cmp(anchor.timestamp)
		if comparison > 0 { break }
		if comparison == 0 {
			if item.split_offset > anchor.offset { break }
			if anchor.bias == .left && anchor.offset > 0 && item.split_offset == anchor.offset {
				break
			}
		}
		candidate = i
	}
	if candidate < 0 { return none }
	return s.insertions[candidate].clone()
}

pub fn (s &BufferSnapshot) try_fragment_id_for_anchor(anchor &Anchor) ?Locator {
	if anchor.is_min() { return locator_min() }
	if anchor.is_max() { return locator_max() }
	item := s.try_find_fragment(anchor) or { return none }
	if item.timestamp != anchor.timestamp { return none }
	return item.fragment_id.clone()
}

pub fn (s &BufferSnapshot) fragment_id_for_anchor(anchor &Anchor) Locator {
	return s.try_fragment_id_for_anchor(anchor) or {
		s.panic_bad_anchor(anchor)
		return locator_min()
	}
}

pub fn (s &BufferSnapshot) panic_bad_anchor(anchor &Anchor) {
	if anchor.buffer_id != s.remote_id_value {
		panic('invalid anchor - buffer id does not match: anchor ${anchor.buffer_id.value}; buffer ${s.remote_id_value.value}')
	}
	if !s.version_value.observed(anchor.timestamp) {
		panic('invalid anchor - snapshot has not observed lamport: ${anchor.timestamp.key()}')
	}
	panic('invalid anchor ${anchor.timestamp.key()} offset ${anchor.offset} for buffer ${s.remote_id_value.value}')
}

pub fn (s &BufferSnapshot) offset_for_anchor(anchor &Anchor) int {
	if anchor.is_min() { return 0 }
	if anchor.is_max() { return s.len() }
	if anchor.buffer_id != s.remote_id_value || !s.version_value.observed(anchor.timestamp) {
		s.panic_bad_anchor(anchor)
	}
	insertion := s.try_find_fragment(anchor) or {
		s.panic_bad_anchor(anchor)
		return 0
	}
	if insertion.timestamp != anchor.timestamp { s.panic_bad_anchor(anchor) }
	mut offset := 0
	for f in s.fragments {
		if f.id.cmp(&insertion.fragment_id) == 0 {
			return offset + if f.visible { int(anchor.offset - insertion.split_offset) } else { 0 }
		}
		if f.visible { offset += int(f.len) }
	}
	s.panic_bad_anchor(anchor)
	return 0
}

pub fn (s &BufferSnapshot) summary_for_anchor[T](anchor &Anchor) T {
	return s.text_summary_for_range[T](Range[int]{0, s.offset_for_anchor(anchor)})
}

pub fn (s &BufferSnapshot) summaries_for_anchors[T](anchors &[]Anchor) []T {
	mut result := []T{}
	for anchor in anchors { result << s.summary_for_anchor[T](&anchor) }
	return result
}

pub struct AnchorPayload[T] {
pub:
	anchor  Anchor
	payload T
}

pub struct SummaryPayload[D, T] {
pub:
	summary D
	payload T
}

pub fn (s &BufferSnapshot) summaries_for_anchors_with_payload[D, T](anchors []AnchorPayload[T]) []SummaryPayload[D, T] {
	return s.summaries_for_anchors_with_payload_impl[D, T](anchors, false)
}

pub fn (s &BufferSnapshot) summaries_for_anchors_unordered[T](anchors &[]Anchor) []T {
	return s.summaries_for_anchors[T](anchors)
}

// text.rs adapted L2497-L2498
// Anchor resolution validates the insertion timestamp and reports the buffer identity and anchor when it cannot find a matching insertion, including malformed sentinel anchors.
// end text.rs adapted
// text.rs adapted L2516-L2516
// The SumTree cursor start refers to the preceding locator. The linear adapter resolves the matching fragment directly and enforces forward order for ordered anchor summaries.
// end text.rs adapted
pub fn (s &BufferSnapshot) summaries_for_anchors_with_payload_impl[D, T](anchors []AnchorPayload[T], allow_backwards bool) []SummaryPayload[D, T] {
	mut result := []SummaryPayload[D, T]{}
	mut previous := 0
	for item in anchors {
		offset := s.offset_for_anchor(&item.anchor)
		// The flat adapter does not need cursor rewinds; ordered callers still
		// receive the same monotonicity guard as the forward SumTree cursor.
		assert allow_backwards || item.anchor.is_min() || item.anchor.is_max() || offset >= previous
		result << SummaryPayload[D, T]{ summary: s.summary_for_anchor[D](&item.anchor), payload: item.payload }
		previous = offset
	}
	return result
}

// text.rs adapted L2651-L2651
// Returns an anchor range for the given input position range that is anchored to the text in the range.
// end text.rs adapted
pub fn (s &BufferSnapshot) anchor_range_inside(range Range[int]) Range[Anchor] {
	return Range[Anchor]{s.anchor_after(range.start), s.anchor_before(range.end)}
}

// text.rs adapted L2656-L2656
// Returns an anchor range for the given input position range that is anchored to the text before and after.
// end text.rs adapted
pub fn (s &BufferSnapshot) anchor_range_outside(range Range[int]) Range[Anchor] {
	return Range[Anchor]{s.anchor_before(range.start), s.anchor_after(range.end)}
}

// text.rs adapted L2661-L2661
// Returns an anchor for the given input position that is anchored to the text before the position.
// end text.rs adapted
pub fn (s &BufferSnapshot) anchor_before(offset int) Anchor { return s.anchor_at(offset, .left) }

// text.rs adapted L2666-L2666
// Returns an anchor for the given input position that is anchored to the text after the position.
// end text.rs adapted
pub fn (s &BufferSnapshot) anchor_after(offset int) Anchor { return s.anchor_at(offset, .right) }

pub fn (s &BufferSnapshot) anchor_at(offset int, bias Bias) Anchor {
	return s.anchor_at_offset(offset, bias)
}

// text.rs adapted L2694-L2694
// An out-of-range byte position clips according to bias and returns the maximum buffer anchor if no fragment remains; valid positions preserve their insertion identity.
// end text.rs adapted
pub fn (s &BufferSnapshot) anchor_at_offset(position int, bias Bias) Anchor {
	if bias == .left && position == 0 { return anchor_min(s.remote_id_value) }
	if bias == .right && position >= s.len() { return anchor_max(s.remote_id_value) }
	offset := s.clip_offset(position, bias)
	mut start := 0
	for f in s.fragments {
		end := start + if f.visible { int(f.len) } else { 0 }
		if offset < end || (offset == end && bias == .left && f.visible) {
			return Anchor.new(f.timestamp, f.insertion_offset + u32(offset - start), bias, s.remote_id_value)
		}
		start = end
	}
	return anchor_max(s.remote_id_value)
}

pub fn (s &BufferSnapshot) can_resolve(anchor &Anchor) bool {
	return s.remote_id_value == anchor.buffer_id && (anchor.is_min() || anchor.is_max() || s.version_value.observed(anchor.timestamp))
}

pub struct AnchoredEdit[T] {
pub mut:
	edit  Edit[T]
	range Range[Anchor]
}

fn (s &BufferSnapshot) fragment_span(f &Fragment, start &Anchor, end &Anchor, start_id &Locator, end_id &Locator) ?Range[int] {
	left := f.id.cmp(start_id)
	right := f.id.cmp(end_id)
	if left < 0 || right > 0 { return none }
	a := if left == 0 && !start.is_min() {
		max(0, int(start.offset) - int(f.insertion_offset))
	} else {
		0
	}
	b := if right == 0 && !end.is_max() {
		min(int(f.len), int(end.offset) - int(f.insertion_offset))
	} else {
		int(f.len)
	}
	return Range[int]{min(a, b), b}
}

fn (s &BufferSnapshot) diff_fragments(since &Global, start Anchor, end Anchor) []AnchoredEdit[int] {
	start_id := s.fragment_id_for_anchor(&start)
	end_id := s.fragment_id_for_anchor(&end)
	mut result := []AnchoredEdit[int]{}
	mut old_offset := 0
	mut new_offset := 0
	mut adjacent := false
	for f in s.fragments {
		span := s.fragment_span(&f, &start, &end, &start_id, &end_id) or { continue }
		length := span.end - span.start
		was_visible := f.was_visible(since, &s.undo_map)
		if was_visible == f.visible {
			if was_visible {
				old_offset += length
				new_offset += length
				if length > 0 { adjacent = false }
			}
			continue
		}
		if length == 0 { continue }
		old_end := old_offset + if was_visible { length } else { 0 }
		new_end := new_offset + if f.visible { length } else { 0 }
		a := Anchor.new(f.timestamp, f.insertion_offset, .right, s.remote_id_value)
		b := Anchor.new(f.timestamp, f.insertion_offset + f.len, .left, s.remote_id_value)
		if adjacent && result.len > 0 {
			result[result.len - 1].edit.old.end = old_end
			result[result.len - 1].edit.new.end = new_end
			result[result.len - 1].range.end = b
		} else {
			result << AnchoredEdit[int]{ edit: Edit[int]{ old: Range[int]{old_offset, old_end}, new: Range[int]{new_offset, new_end} }, range: Range[Anchor]{a, b} }
		}
		old_offset = old_end
		new_offset = new_end
		adjacent = true
	}
	return result
}

fn (s &BufferSnapshot) version_text_in_range(version &Global, range Range[Anchor], current bool) string {
	start_id := s.fragment_id_for_anchor(&range.start)
	end_id := s.fragment_id_for_anchor(&range.end)
	mut text := ''
	for f in s.fragments {
		span := s.fragment_span(&f, &range.start, &range.end, &start_id, &end_id) or { continue }
		if (current && f.visible) || (!current && f.was_visible(version, &s.undo_map)) {
			text += f.text[span.start..span.end]
		}
	}
	return text
}

pub fn (s &BufferSnapshot) anchored_edits_since_in_range[T](since &Global, range Range[Anchor]) []AnchoredEdit[T] {
	if s.version_value.observed_all(since) && since.observed_all(&s.version_value) {
		return []AnchoredEdit[T]{}
	}
	changes := s.diff_fragments(since, range.start, range.end)
	old_text := s.version_text_in_range(since, range, false)
	new_text := s.version_text_in_range(since, range, true)
	mut result := []AnchoredEdit[T]{}
	for change in changes {
		oa := old_text[..change.edit.old.start]
		ob := old_text[..change.edit.old.end]
		na := new_text[..change.edit.new.start]
		nb := new_text[..change.edit.new.end]
		result << AnchoredEdit[T]{ edit: Edit[T]{ old: Range[T]{summary_dimension[T](summary_of(&oa)), summary_dimension[T](summary_of(&ob))}, new: Range[T]{summary_dimension[T](summary_of(&na)), summary_dimension[T](summary_of(&nb))} }, range: change.range }
	}
	return result
}

pub fn (s &BufferSnapshot) edits_since_in_range[T](since &Global, range Range[Anchor]) []Edit[T] {
	changes := s.anchored_edits_since_in_range[T](since, range)
	mut result := []Edit[T]{}
	for item in changes { result << item.edit }
	return result
}

pub fn (s &BufferSnapshot) edits_since[T](since &Global) []Edit[T] {
	return s.edits_since_in_range[T](since, Range[Anchor]{anchor_min(s.remote_id_value), anchor_max(s.remote_id_value)})
}

pub fn (s &BufferSnapshot) anchored_edits_since[T](since &Global) []AnchoredEdit[T] {
	return s.anchored_edits_since_in_range[T](since, Range[Anchor]{anchor_min(s.remote_id_value), anchor_max(s.remote_id_value)})
}

pub fn (s &BufferSnapshot) has_edits_since(since &Global) bool {
	for f in s.fragments { if f.was_visible(since, &s.undo_map) != f.visible { return true } }
	return false
}

pub fn (s &BufferSnapshot) has_edits_since_in_range(since &Global, range Range[Anchor]) bool {
	start := s.fragment_id_for_anchor(&range.start)
	end := s.fragment_id_for_anchor(&range.end)
	for f in s.fragments {
		if f.id.cmp(&end) > 0 { break }
		if f.id.cmp(&start) > 0 && f.was_visible(since, &s.undo_map) != f.visible { return true }
	}
	return false
}

// text.rs adapted L2870-L2871
// Converts the given sequence of offsets into their corresponding offsets
// at a prior version of this buffer.
// end text.rs adapted
pub fn (s &BufferSnapshot) offsets_to_version(offsets &[]int, version &Global) []int {
	edits := s.edits_since[int](version)
	mut result := []int{}
	mut cursor := 0
	mut last_old_end := 0
	mut last_new_end := 0
	for offset in *offsets {
		mut mapped := -1
		for cursor < edits.len {
			edit := edits[cursor]
			if edit.new.start > offset { break }
			if edit.new.end <= offset {
				last_new_end = edit.new.end
				last_old_end = edit.old.end
				cursor++
				continue
			}
			mapped = min(edit.old.start + offset - edit.new.start, edit.old.end)
			break
		}
		result << if mapped >= 0 { mapped } else { last_old_end + max(0, offset - last_new_end) }
	}
	return result
}

pub fn (s &BufferSnapshot) range_to_version(range Range[int], version &Global) Range[int] {
	offsets := [range.start, range.end]
	result := s.offsets_to_version(&offsets, version)
	return Range[int]{result[0], result[1]}
}

// The compiler currently misses loans returned inside iterator records. Keep
// an independently owned sequence of immutable edit records instead, so moving
// or destroying the source snapshot cannot invalidate iteration.
pub struct Edits {
mut:
	items []AnchoredEdit[int]
	index int
}

pub fn (s &BufferSnapshot) edits_iterator(since &Global, range Range[Anchor]) Edits {
	return Edits{ items: s.diff_fragments(since, range.start, range.end) }
}

pub fn (mut edits Edits) next() ?AnchoredEdit[int] {
	if edits.index >= edits.items.len { return none }
	item := edits.items[edits.index]
	edits.index++
	return item
}

pub fn (edits &Edits) len() int { return edits.items.len - edits.index }
