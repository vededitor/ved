// SPDX-License-Identifier: GPL-3.0-or-later
module selectionscollection

pub fn selection_to_anchor_selection(selection Selection[u64], snapshot &DisplaySnapshot) Selection[Anchor] {
	h := snapshot.handle.get()
	end_bias := if selection.start == selection.end { Bias.right } else { Bias.left }
	return Selection[Anchor]{
		id:       selection.id
		start:    (h.api.anchor_at)(h.id, selection.start, .right)
		end:      (h.api.anchor_at)(h.id, selection.end, end_bias)
		reversed: selection.reversed
		goal:     selection.goal
	}
}

pub fn resolve_selections_point(selections &[]Selection[Anchor], snapshot &DisplaySnapshot) []Selection[Point] {
	mut result := []Selection[Point]{cap: selections.len}
	for s in selections {
		start := to_point(s.start, snapshot)
		end := to_point(s.end, snapshot)
		assert !less(end, start), 'anchor start must not resolve after end'
		result << Selection[Point]{ id: s.id, start: start, end: end, reversed: s.reversed, goal: s.goal }
	}
	return result
}

// Panics if passed selections are not in order.
// Resolves the anchors to display positions.
pub fn resolve_selections_display(selections &[]Selection[Anchor], snapshot &DisplaySnapshot) []Selection[DisplayPoint] {
	points := resolve_selections_point(selections, snapshot)
	mut result := []Selection[DisplayPoint]{cap: points.len}
	for s in points {
		start := point_to_display(s.start, .left, snapshot)
		end := point_to_display(s.end, if s.start == s.end { .right } else { .left }, snapshot)
		assert !less(end, start), 'display start must not be after display end'
		result << Selection[DisplayPoint]{ id: s.id, start: start, end: end, reversed: s.reversed, goal: s.goal }
	}
	return coalesce_selections(&result)
}

pub fn resolve_selections_wrapping_blocks[T](selections &[]Selection[Anchor], snapshot &DisplaySnapshot) []Selection[T] {
	return resolve_selections[T](selections, snapshot, true)
}

pub fn resolve_selections[T](selections &[]Selection[Anchor], snapshot &DisplaySnapshot, expand_blocks bool) []Selection[T] {
	// Without collapsed content, coalescing in buffer point space is equivalent to coalescing in
	// display point space, so skip the per-selection display-coordinate round trip.
	h := snapshot.handle.get()
	if !expand_blocks || !(h.api.has_collapsed_content)(h.id) {
		return resolve_selections_without_display_round_trip[T](selections, snapshot)
	}
	return resolve_selections_via_display_round_trip[T](selections, snapshot)
}

pub fn resolve_selections_without_display_round_trip[T](selections &[]Selection[Anchor], snapshot &DisplaySnapshot) []Selection[T] {
	points := resolve_selections_point(selections, snapshot)
	coalesced := coalesce_selections(&points)
	mut result := []Selection[T]{cap: coalesced.len}
	for s in coalesced {
		result << Selection[T]{ id: s.id, start: from_point[T](s.start, snapshot), end: from_point[T](s.end, snapshot), reversed: s.reversed, goal: s.goal }
	}
	return result
}

pub fn resolve_selections_via_display_round_trip[T](selections &[]Selection[Anchor], snapshot &DisplaySnapshot) []Selection[T] {
	// Transforms `Anchor -> DisplayPoint -> Point -> DisplayPoint -> D`
	// todo(lw): We should be able to short circuit the `Anchor -> DisplayPoint -> Point` to `Anchor -> Point`
	displayed := resolve_selections_display(selections, snapshot)
	mut result := []Selection[T]{cap: displayed.len}
	for s in displayed {
		start := display_to_point(s.start, .left, snapshot)
		end := display_to_point(s.end, .right, snapshot)
		assert !less(end, start), 'round-trip start must not be after end'
		converted_start := from_point[T](start, snapshot)
		converted_end := from_point[T](end, snapshot)
		assert !less(converted_end, converted_start)
		result << Selection[T]{ id: s.id, start: converted_start, end: converted_end, reversed: s.reversed, goal: s.goal }
	}
	return result
}

pub fn coalesce_selections[T](selections &[]Selection[T]) []Selection[T] {
	mut result := []Selection[T]{}
	mut index := 0
	for index < selections.len {
		mut selection := selections[index]
		index++
		for index < selections.len {
			next := selections[index]
			if !should_merge(selection.start, selection.end, next.start, next.end, true) { break }
			if selection.reversed == next.reversed {
				if less(selection.end, next.end) { selection.end = next.end }
				index++
			} else {
				selection.end = if less(selection.start, next.start) {
					next.start
				} else {
					selection.start
				}
				break
			}
		}
		assert !less(selection.end, selection.start), 'coalesced selection is reversed without reversed flag'
		result << selection
	}
	return result
}

pub fn should_merge[T](a_start T, a_end T, b_start T, b_end T, sorted bool) bool {
	is_overlapping := if sorted {
		less(b_start, a_end)
	} else {
		less(a_start, b_end) && less(b_start, a_end)
	}
	same_start := a_start == b_start
	is_cursor_a := a_start == a_end
	is_cursor_b := b_start == b_end
	cursor_at_boundary := (is_cursor_a && (a_start == b_start || a_end == b_end)) || (is_cursor_b && (b_start == a_start || b_end == a_end))
	return is_overlapping || same_start || cursor_at_boundary
}

fn merge_pending[T](disjoint &[]Selection[T], pending &[]Selection[T]) []Selection[T] {
	mut result := []Selection[T]{}
	mut index := 0
	if pending.len > 0 {
		mut value := (*pending)[0]
		for index < disjoint.len {
			next := disjoint[index]
			if should_merge(value.start, value.end, next.start, next.end, false) {
				index++
				if less(next.start, value.start) { value.start = next.start }
				if less(value.end, next.end) { value.end = next.end }
			} else if less(next.end, value.start) {
				result << next
				index++
			} else {
				break
			}
		}
		result << value
	}
	for index < disjoint.len {
		result << disjoint[index]
		index++
	}
	return result
}
