// SPDX-License-Identifier: GPL-3.0-or-later
module selectionscollection

import sync.arc

pub fn new() SelectionsCollection {
	return SelectionsCollection{
		next_id:       1
		disjoint:      arc.new(SelectionSlice{})
		pending_value: PendingSelection{ selection: Selection[Anchor]{ id: 0, start: Anchor{ kind: .min }, end: Anchor{ kind: .min } }, mode: SelectMode{ kind: .character } }
	}
}

pub fn (c &SelectionsCollection) clone() SelectionsCollection {
	return SelectionsCollection{ next_id: c.next_id, line_mode_value: c.line_mode_value, disjoint: c.disjoint.clone(), pending_value: c.pending_value, select_mode_value: c.select_mode_value, extending: c.extending }
}

pub fn (mut c SelectionsCollection) clone_state(other &SelectionsCollection) {
	c.next_id = other.next_id
	c.line_mode_value = other.line_mode_value
	c.disjoint = other.disjoint.clone()
	c.pending_value = other.pending_value
}

pub fn (c &SelectionsCollection) count() int {
	return c.disjoint.get().items.len + if c.pending_value != none { 1 } else { 0 }
}

pub fn (c &SelectionsCollection) disjoint_anchors_arc() arc.Arc[selectionscollection.SelectionSlice] {
	return c.disjoint.clone()
}

pub fn (c &'a SelectionsCollection) disjoint_anchors['a]() &'a []Selection[Anchor] {
	return &c.disjoint.get().items
}

// The returned ranges own their scalar anchors. The retained Arc protects the
// same slice throughout traversal, as the Rust move iterator does.
pub fn (c &SelectionsCollection) disjoint_anchor_ranges() []Range[Anchor] {
	disjoint := c.disjoint_anchors_arc()
	mut result := []Range[Anchor]{}
	for s in disjoint.get().items { result << s.range() }
	return result
}

pub fn (c &SelectionsCollection) all_anchors(snapshot &DisplaySnapshot) arc.Arc[selectionscollection.SelectionSlice] {
	if c.pending_value == none { return c.disjoint_anchors_arc() }
	selections := c.all[u64](snapshot)
	mut anchors := []Selection[Anchor]{}
	for s in selections { anchors << selection_to_anchor_selection(s, snapshot) }
	return arc.new(SelectionSlice{ items: anchors })
}

// Selection<Anchor> is scalar-copyable; returning its value avoids a pointer to
// an optional slot while preserving every field of the borrowed Rust selection.
pub fn (c &SelectionsCollection) pending_anchor() ?Selection[Anchor] {
	if p := c.pending_value { return p.selection }
	return none
}

pub fn (c &SelectionsCollection) pending[T](snapshot &DisplaySnapshot) ?Selection[T] {
	if p := c.pending_anchor() {
		selections := resolve_selections_wrapping_blocks[T](&[p], snapshot)
		if selections.len > 0 { return selections[0] }
	}
	return none
}

pub fn (c &SelectionsCollection) all_unexpanded[T](snapshot &DisplaySnapshot) []Selection[T] {
	return c.all_iter[T](snapshot, false)
}

pub fn (c &SelectionsCollection) pending_mode() ?SelectMode {
	if p := c.pending_value { return p.mode }
	return none
}

pub fn (c &SelectionsCollection) all[T](snapshot &DisplaySnapshot) []Selection[T] {
	return c.all_iter[T](snapshot, true)
}

pub fn (c &SelectionsCollection) all_iter[T](snapshot &DisplaySnapshot, expand_blocks bool) []Selection[T] {
	disjoint := resolve_selections[T](&c.disjoint.get().items, snapshot, expand_blocks)
	mut pending := []Selection[T]{}
	if anchor := c.pending_anchor() {
		resolved := resolve_selections[T](&[anchor], snapshot, expand_blocks)
		if resolved.len > 0 { pending << resolved[0] }
	}
	return merge_pending(&disjoint, &pending)
}

pub fn (c &SelectionsCollection) all_adjusted(snapshot &DisplaySnapshot) []Selection[Point] {
	mut selections := c.all[Point](snapshot)
	if c.line_mode_value {
		h := snapshot.handle.get()
		for mut s in selections {
			range := (h.api.expand_to_line)(h.id, s.range())
			s.start = range.start
			s.end = range.end
		}
	}
	return selections
}

pub fn (c &SelectionsCollection) newest_adjusted(snapshot &DisplaySnapshot) Selection[Point] {
	mut s := c.newest[Point](snapshot)
	if c.line_mode_value {
		h := snapshot.handle.get()
		range := (h.api.expand_to_line)(h.id, s.range())
		s.start = range.start
		s.end = range.end
	}
	return s
}

pub fn (c &SelectionsCollection) all_adjusted_display(snapshot &DisplaySnapshot) []Selection[DisplayPoint] {
	if !c.line_mode_value { return c.all_display(snapshot) }
	selections := c.all_adjusted(snapshot)
	mut result := []Selection[DisplayPoint]{}
	for s in selections {
		result << Selection[DisplayPoint]{ id: s.id, start: point_to_display(s.start, .left, snapshot), end: point_to_display(s.end, .left, snapshot), reversed: s.reversed, goal: s.goal }
	}
	return result
}

pub fn (c &SelectionsCollection) disjoint_in_row_range[T](range Range[Anchor], snapshot &DisplaySnapshot) []Selection[T] {
	start_row := to_point(range.start, snapshot).row
	end_row := to_point(range.end, snapshot).row
	mut selected := []Selection[Anchor]{}
	for s in c.disjoint.get().items {
		if to_point(s.end, snapshot).row >= start_row && to_point(s.start, snapshot).row <= end_row {
			selected << s
		}
	}
	return resolve_selections_wrapping_blocks[T](&selected, snapshot)
}

pub fn (c &SelectionsCollection) disjoint_in_range[T](range Range[Anchor], snapshot &DisplaySnapshot) []Selection[T] {
	mut selected := []Selection[Anchor]{}
	for s in c.disjoint.get().items {
		if compare_anchors(s.end, range.start, snapshot) >= 0 && compare_anchors(s.start, range.end, snapshot) <= 0 {
			selected << s
		}
	}
	return resolve_selections_wrapping_blocks[T](&selected, snapshot)
}

pub fn (c &SelectionsCollection) all_display(snapshot &DisplaySnapshot) []Selection[DisplayPoint] {
	disjoint := resolve_selections_display(&c.disjoint.get().items, snapshot)
	mut pending := []Selection[DisplayPoint]{}
	if s := c.pending_anchor() {
		resolved := resolve_selections_display(&[s], snapshot)
		if resolved.len > 0 { pending << resolved[0] }
	}
	return merge_pending(&disjoint, &pending)
}

pub fn (c &SelectionsCollection) newest_anchor() Selection[Anchor] {
	if p := c.pending_anchor() { return p }
	items := &c.disjoint.get().items
	assert items.len > 0, 'There must be at least one selection'
	mut result := (*items)[0]
	for s in items { if s.id > result.id { result = s } }
	return result
}

pub fn (c &SelectionsCollection) newest[T](snapshot &DisplaySnapshot) Selection[T] {
	s := c.newest_anchor()
	return resolve_selections_wrapping_blocks[T](&[s], snapshot)[0]
}

pub fn (c &SelectionsCollection) newest_display(snapshot &DisplaySnapshot) Selection[DisplayPoint] {
	s := c.newest_anchor()
	return resolve_selections_display(&[s], snapshot)[0]
}

pub fn (c &SelectionsCollection) oldest_anchor() Selection[Anchor] {
	items := &c.disjoint.get().items
	if items.len == 0 {
		return c.pending_anchor() or { panic('There must be at least one selection') }
	}
	mut result := (*items)[0]
	for s in items { if s.id < result.id { result = s } }
	return result
}

pub fn (c &SelectionsCollection) oldest[T](snapshot &DisplaySnapshot) Selection[T] {
	s := c.oldest_anchor()
	return resolve_selections_wrapping_blocks[T](&[s], snapshot)[0]
}

pub fn (c &SelectionsCollection) first_anchor() Selection[Anchor] {
	if p := c.pending_anchor() { return p }
	return c.disjoint.get().items[0]
}

pub fn (c &SelectionsCollection) first[T](snapshot &DisplaySnapshot) Selection[T] {
	if c.pending_value == none && c.disjoint.get().items.len > 0 {
		s := c.disjoint.get().items[0]
		return resolve_selections_wrapping_blocks[T](&[s], snapshot)[0]
	}
	return c.all_iter[T](snapshot, true)[0]
}

pub fn (c &SelectionsCollection) last[T](snapshot &DisplaySnapshot) Selection[T] {
	if c.pending_value == none && c.disjoint.get().items.len > 0 {
		s := c.disjoint.get().items.last()
		return resolve_selections_wrapping_blocks[T](&[s], snapshot)[0]
	}
	return c.all_iter[T](snapshot, true).last()
}

pub fn (c &SelectionsCollection) next_selection_id() u64 { return c.next_id }

pub fn (c &SelectionsCollection) line_mode() bool { return c.line_mode_value }

pub fn (mut c SelectionsCollection) set_line_mode(enabled bool) { c.line_mode_value = enabled }

pub fn (c &SelectionsCollection) select_mode() SelectMode { return c.select_mode_value }

pub fn (mut c SelectionsCollection) set_select_mode(mode SelectMode) { c.select_mode_value = mode }

pub fn (c &SelectionsCollection) is_extending() bool { return c.extending }

pub fn (mut c SelectionsCollection) set_is_extending(enabled bool) { c.extending = enabled }

pub fn (mut c SelectionsCollection) allocate_selection_id() u64 {
	id := c.next_id
	c.next_id = id + u64(1)
	return id
}

pub fn (mut c 'a SelectionsCollection) change_with['a, R](snapshot &'a DisplaySnapshot, change fn (mut MutableSelectionsCollection['a]) R) (bool, R) {
	mut edit := MutableSelectionsCollection['a]{ collection: c, snapshot: snapshot }
	result := change(mut edit)
	edit.validate()
	return edit.selections_changed, result
}

pub fn (mut c 'a SelectionsCollection) edit['a](snapshot &'a DisplaySnapshot) MutableSelectionsCollection['a] {
	return MutableSelectionsCollection['a]{ collection: c, snapshot: snapshot }
}

pub fn (edit &MutableSelectionsCollection['a]) validate['a]() {
	c := edit.collection
	snapshot := edit.snapshot
	h := snapshot.handle.get()
	items := &c.disjoint.get().items
	assert items.len > 0 || c.pending_value != none, 'There must be at least one selection'
	$if !prod {
		for index, s in items {
			assert compare_anchors(s.start, s.end, snapshot) <= 0, 'disjoint selection has start > end'
			assert (h.api.can_resolve)(h.id, s.start), 'disjoint selection start is not resolvable'
			assert (h.api.can_resolve)(h.id, s.end), 'disjoint selection end is not resolvable'
			if index > 0 {
				assert compare_anchors((*items)[index - 1].end, s.start, snapshot) <= 0, 'disjoint selections are not sorted'
			}
		}
		if p := c.pending_value {
			assert compare_anchors(p.selection.start, p.selection.end, snapshot) <= 0, 'pending selection has start > end'
			assert (h.api.can_resolve)(h.id, p.selection.start), 'pending selection start is not resolvable'
			assert (h.api.can_resolve)(h.id, p.selection.end), 'pending selection end is not resolvable'
		}
	}
}
