// SPDX-License-Identifier: GPL-3.0-or-later
module selectionscollection

import sync.arc

pub fn (edit &MutableSelectionsCollection['a]) str['a]() string {
	return 'MutableSelectionsCollection { collection: { next_selection_id: ${edit.collection.next_id}, line_mode: ${edit.collection.line_mode_value}, disjoint: ${edit.collection.disjoint.get().items}, pending: ${edit.collection.pending_value}, select_mode: ${edit.collection.select_mode_value}, is_extending: ${edit.collection.extending} }, selections_changed: ${edit.selections_changed} }'
}

pub fn (mut edit MutableSelectionsCollection['a]) preserve_buffer_positions['a]() {
	edit.preserve_positions = true
}

pub fn (edit &MutableSelectionsCollection['a]) display_snapshot['a]() DisplaySnapshot {
	return edit.snapshot.clone()
}

pub fn (mut edit MutableSelectionsCollection['a]) clear_disjoint['a]() {
	edit.collection.disjoint = arc.new(SelectionSlice{})
}

pub fn (mut edit MutableSelectionsCollection['a]) delete['a](selection_id u64) {
	mut items := []Selection[Anchor]{}
	mut changed := false
	for s in edit.collection.disjoint.get().items {
		if s.id == selection_id { changed = true } else { items << s }
	}
	edit.collection.disjoint = arc.new(SelectionSlice{ items: items })
	edit.selections_changed = edit.selections_changed || changed
}

pub fn (mut edit MutableSelectionsCollection['a]) remove_selections_from_buffer['a](buffer_id u64) {
	mut changed := false
	mut filtered := []Selection[Anchor]{}
	h := edit.snapshot.handle.get()
	for s in edit.collection.disjoint.get().items {
		mut remove := false
		if id := (h.api.anchor_buffer)(h.id, s.start) { remove = id == buffer_id }
		changed = changed || remove
		if !remove { filtered << s }
	}
	if filtered.len == 0 {
		mut anchor := ?Anchor(none)
		excerpts := (h.api.excerpts)(h.id)
		for excerpt in excerpts {
			if excerpt.buffer_id == buffer_id {
				anchor = (h.api.anchor_in_excerpt)(h.id, excerpt.context_start)
				break
			}
		}
		position := anchor or { (h.api.anchor_at)(h.id, 0, .left) }
		filtered << Selection[Anchor]{ id: edit.collection.allocate_selection_id(), start: position, end: position }
	}
	edit.collection.disjoint = arc.new(SelectionSlice{ items: filtered })
	edit.selections_changed = edit.selections_changed || changed
}

pub fn (mut edit MutableSelectionsCollection['a]) clear_pending['a]() {
	if edit.collection.pending_value != none {
		edit.collection.pending_value = none
		edit.selections_changed = true
	}
}

pub fn (mut edit MutableSelectionsCollection['a]) set_pending_anchor_range['a](range Range[Anchor], mode SelectMode) {
	reversed := compare_anchors(range.start, range.end, edit.snapshot) > 0
	edit.collection.pending_value = PendingSelection{
		selection: Selection[Anchor]{
			id:       edit.collection.allocate_selection_id()
			start:    if reversed {
				range.end
			} else {
				range.start
			}
			end:      if reversed { range.start } else { range.end }
			reversed: reversed
		}
		mode:      mode
	}
	edit.selections_changed = true
}

pub fn (mut edit MutableSelectionsCollection['a]) set_pending['a](selection Selection[Anchor], mode SelectMode) {
	edit.collection.pending_value = PendingSelection{ selection: selection, mode: mode }
	edit.selections_changed = true
}

pub fn (mut edit MutableSelectionsCollection['a]) try_cancel['a]() bool {
	if p := edit.collection.pending_value {
		edit.collection.pending_value = none
		if edit.collection.disjoint.get().items.len == 0 {
			edit.collection.disjoint = arc.new(SelectionSlice{ items: [p.selection] })
		}
		edit.selections_changed = true
		return true
	}
	mut oldest := edit.collection.oldest_anchor()
	if edit.collection.count() > 1 {
		edit.collection.disjoint = arc.new(SelectionSlice{ items: [oldest] })
		edit.selections_changed = true
		return true
	}
	if compare_anchors(oldest.start, oldest.end, edit.snapshot) != 0 {
		head := oldest.head()
		oldest.start = head
		oldest.end = head
		edit.collection.disjoint = arc.new(SelectionSlice{ items: [oldest] })
		edit.selections_changed = true
		return true
	}
	return false
}

pub fn (mut edit MutableSelectionsCollection['a]) insert_range['a, T](range Range[T]) {
	mut selections := edit.collection.all[u64](edit.snapshot)
	a := to_offset(range.start, edit.snapshot)
	b := to_offset(range.end, edit.snapshot)
	selections << Selection[u64]{ id: edit.collection.allocate_selection_id(), start: minimum(a, b), end: maximum(a, b), reversed: a > b }
	edit.select_selections(selections)
}

pub fn (mut edit MutableSelectionsCollection['a]) select_selections['a, T](selections []Selection[T]) {
	mut offsets := []Selection[u64]{cap: selections.len}
	for s in selections {
		a := to_offset(s.start, edit.snapshot)
		b := to_offset(s.end, edit.snapshot)
		offsets << Selection[u64]{
			id:       s.id
			start:    minimum(a, b)
			end:      maximum(a, b)
			reversed: if a > b {
				true
			} else {
				s.reversed
			}
			goal:     s.goal
		}
	}
	offsets.sort(a.start < b.start)
	mut index := 1
	for index < offsets.len {
		prev := offsets[index - 1]
		current := offsets[index]
		if should_merge(prev.start, prev.end, current.start, current.end, true) {
			offsets.delete(index)
			offsets[index - 1].start = minimum(prev.start, current.start)
			offsets[index - 1].end = maximum(prev.end, current.end)
		} else {
			index++
		}
	}
	mut anchors := []Selection[Anchor]{cap: offsets.len}
	for s in offsets { anchors << selection_to_anchor_selection(s, edit.snapshot) }
	edit.collection.disjoint = arc.new(SelectionSlice{ items: anchors })
	edit.collection.pending_value = none
	edit.collection.select_mode_value = SelectMode{ kind: .character }
	edit.selections_changed = true
}

pub fn (mut edit MutableSelectionsCollection['a]) select_anchors['a](selections []Selection[Anchor]) {
	resolved := resolve_selections[u64](&selections, edit.snapshot, !edit.preserve_positions)
	edit.select_selections(resolved)
}

pub fn (mut edit MutableSelectionsCollection['a]) select_ranges['a, T](ranges []Range[T]) {
	mut offsets := []Range[u64]{}
	for range in ranges {
		offsets << Range[u64]{to_offset(range.start, edit.snapshot), to_offset(range.end, edit.snapshot)}
	}
	edit.select_offset_ranges(offsets)
}

pub fn (mut edit MutableSelectionsCollection['a]) select_offset_ranges['a](ranges []Range[u64]) {
	mut selections := []Selection[u64]{}
	for range in ranges {
		selections << Selection[u64]{ id: edit.collection.allocate_selection_id(), start: minimum(range.start, range.end), end: maximum(range.start, range.end), reversed: range.start > range.end }
	}
	edit.select_selections(selections)
}

pub fn (mut edit MutableSelectionsCollection['a]) select_anchor_ranges['a](ranges []Range[Anchor]) {
	mut selections := []Selection[Anchor]{}
	for range in ranges {
		reversed := compare_anchors(range.start, range.end, edit.snapshot) > 0
		selections << Selection[Anchor]{
			id:       edit.collection.allocate_selection_id()
			start:    if reversed {
				range.end
			} else {
				range.start
			}
			end:      if reversed { range.start } else { range.end }
			reversed: reversed
		}
	}
	edit.select_anchors(selections)
}

pub fn (mut edit MutableSelectionsCollection['a]) new_selection_id['a]() u64 {
	return edit.collection.allocate_selection_id()
}

pub fn (mut edit MutableSelectionsCollection['a]) select_display_ranges['a](ranges []Range[DisplayPoint]) {
	mut selections := []Selection[Point]{}
	for range in ranges {
		reversed := less(range.end, range.start)
		start := if reversed { range.end } else { range.start }
		end := if reversed { range.start } else { range.end }
		selections << Selection[Point]{ id: edit.collection.allocate_selection_id(), start: display_to_point(start, .left, edit.snapshot), end: display_to_point(end, .left, edit.snapshot), reversed: reversed }
	}
	edit.select_selections(selections)
}

pub fn (mut edit MutableSelectionsCollection['a]) reverse_selections['a]() {
	mut selections := []Selection[Point]{}
	mut disjoint := edit.collection.disjoint.get().items.clone()
	disjoint.sort(a.id > b.id)
	for s in disjoint {
		start := point_to_display(to_point(s.start, edit.snapshot), .left, edit.snapshot)
		end := point_to_display(to_point(s.end, edit.snapshot), .left, edit.snapshot)
		selections << Selection[Point]{ id: edit.new_selection_id(), start: display_to_point(start, .left, edit.snapshot), end: display_to_point(end, .left, edit.snapshot), reversed: s.reversed, goal: s.goal }
	}
	edit.select_selections(selections)
}

pub fn (mut edit MutableSelectionsCollection['a]) move_with['a](move_selection fn (&DisplaySnapshot, mut Selection[DisplayPoint])) {
	mut changed := false
	original := edit.collection.all_display(edit.snapshot)
	mut selections := []Selection[Point]{}
	for s in original {
		mut moved := s
		move_selection(edit.snapshot, mut moved)
		changed = changed || s != moved
		selections << Selection[Point]{ id: moved.id, start: display_to_point(moved.start, .left, edit.snapshot), end: display_to_point(moved.end, .left, edit.snapshot), reversed: moved.reversed, goal: moved.goal }
	}
	if changed { edit.select_selections(selections) }
}

pub fn (mut edit MutableSelectionsCollection['a]) move_offsets_with['a](move_selection fn (&DisplaySnapshot, mut Selection[u64])) {
	mut changed := false
	original := edit.collection.all[u64](edit.snapshot)
	mut selections := []Selection[u64]{}
	for s in original {
		mut moved := s
		move_selection(edit.snapshot, mut moved)
		changed = changed || s != moved
		selections << moved
	}
	if changed { edit.select_selections(selections) }
}

pub fn (mut edit MutableSelectionsCollection['a]) move_heads_with['a](update fn (&DisplaySnapshot, DisplayPoint, SelectionGoal) HeadUpdate) {
	edit.move_with(fn [update] (snapshot &DisplaySnapshot, mut selection Selection[DisplayPoint]) {
		next := update(snapshot, selection.head(), selection.goal)
		set_display_head(mut selection, next.point, next.goal)
	})
}

pub fn (mut edit MutableSelectionsCollection['a]) move_cursors_with['a](update fn (&DisplaySnapshot, DisplayPoint, SelectionGoal) HeadUpdate) {
	edit.move_with(fn [update] (snapshot &DisplaySnapshot, mut selection Selection[DisplayPoint]) {
		next := update(snapshot, selection.head(), selection.goal)
		collapse_display_to(mut selection, next.point, next.goal)
	})
}

pub fn (mut edit MutableSelectionsCollection['a]) maybe_move_cursors_with['a](update fn (&DisplaySnapshot, DisplayPoint, SelectionGoal) ?HeadUpdate) {
	edit.move_cursors_with(fn [update] (snapshot &DisplaySnapshot, point DisplayPoint, goal SelectionGoal) HeadUpdate {
		return update(snapshot, point, goal) or { HeadUpdate{ point: point, goal: goal } }
	})
}

pub fn (mut edit MutableSelectionsCollection['a]) replace_cursors_with['a](find fn (&DisplaySnapshot) []DisplayPoint) {
	points := find(edit.snapshot)
	mut selections := []Selection[Point]{}
	for p in points {
		point := display_to_point(p, .left, edit.snapshot)
		selections << Selection[Point]{ id: edit.collection.allocate_selection_id(), start: point, end: point }
	}
	edit.select_selections(selections)
}

// V forbids an address of an optional slot. A synchronous mutable callback
// borrows an extracted copy and writes it back before returning, preserving
// the Rust Option<&mut Selection<Anchor>> mutation and changed flag.
pub fn (mut edit MutableSelectionsCollection['a]) pending_anchor_mut['a](change fn (mut Selection[Anchor])) bool {
	edit.selections_changed = true
	if pending := edit.collection.pending_value {
		mut selection := pending.selection
		change(mut selection)
		edit.collection.pending_value = PendingSelection{ selection: selection, mode: pending.mode }
		return true
	}
	return false
}

pub fn (mut edit MutableSelectionsCollection['a]) select_anchors_unexpanded['a](selections []Selection[Anchor]) {
	edit.select_selections(selections)
}

pub fn (edit &MutableSelectionsCollection['a]) deref['a]() &'a SelectionsCollection {
	return edit.collection
}

pub fn (mut edit MutableSelectionsCollection['a]) deref_mut['a]() &'a SelectionsCollection {
	return edit.collection
}
