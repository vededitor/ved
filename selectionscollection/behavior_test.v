module selectionscollection

__global snapshot_releases = 0

fn release_snapshot(_ u64) { snapshot_releases++ }

fn anchor_point(_ u64, anchor Anchor) Point {
	value := if anchor.kind == .min { u64(0) } else { anchor.value }
	return Point{ row: u32(value / 100), column: u32(value % 100) }
}

fn point_offset(_ u64, point Point) u64 { return u64(point.row) * 100 + point.column }

fn offset_point(_ u64, offset u64) Point {
	return Point{ row: u32(offset / 100), column: u32(offset % 100) }
}

fn make_anchor(_ u64, offset u64, bias Bias) Anchor {
	return Anchor{ kind: .position, value: offset, buffer_id: 7, excerpt_id: 1, bias: bias }
}

fn anchor_compare(_ u64, a Anchor, b Anchor) int {
	return if a.value < b.value {
		-1
	} else if a.value > b.value {
		1
	} else {
		0
	}
}

fn to_display(id u64, point Point, _ Bias) DisplayPoint {
	column := if id == 2 && point.column >= 3 && point.column <= 7 { u32(3) } else { point.column }
	return DisplayPoint{ row: point.row, column: column }
}

fn to_buffer(id u64, point DisplayPoint, bias Bias) Point {
	column := if id == 2 && point.column == 3 && bias == .right { u32(7) } else { point.column }
	return Point{ row: point.row, column: column }
}

fn expand_line(_ u64, range Range[Point]) Range[Point] {
	return Range[Point]{Point{ row: range.start.row }, Point{ row: range.end.row + 1 }}
}

fn collapsed(id u64) bool { return id == 2 }

fn can_resolve(_ u64, anchor Anchor) bool { return anchor.value < 1000 }

fn anchor_buffer(_ u64, anchor Anchor) ?u64 { return anchor.buffer_id }

fn fixture_excerpts(_ u64) []Excerpt {
	return [Excerpt{ buffer_id: 7, context_start: Anchor{ kind: .position, value: 204, buffer_id: 7 } }]
}

fn excerpt_anchor(_ u64, a Anchor) ?Anchor { return a }

fn block_line(_ u64, row u32) bool { return row == 1 }

fn row_len(_ u64, row u32) u32 { return if row == 2 { 1 } else { 9 } }

fn closest(_ u64, _ u32, x f32, _ TextLayoutDetails) u32 { return u32(x) }

fn fixture_max_row(_ u64) u32 { return 6 }

fn tab_row(_ u64, point Point, _ Bias) u32 { return point.row }

fn hidden_rows(_ u64, row u32) ?Range[u32] {
	if row == 2 { return Range[u32]{2, 3} }
	return none
}

fn fixture_snapshot(id u64) DisplaySnapshot {
	return new_snapshot(id, SnapshotApi{
		release:                 release_snapshot
		anchor_to_point:         anchor_point
		point_to_offset:         point_offset
		offset_to_point:         offset_point
		anchor_at:               make_anchor
		compare_anchors:         anchor_compare
		point_to_display:        to_display
		display_to_point:        to_buffer
		expand_to_line:          expand_line
		has_collapsed_content:   collapsed
		can_resolve:             can_resolve
		anchor_buffer:           anchor_buffer
		excerpts:                fixture_excerpts
		anchor_in_excerpt:       excerpt_anchor
		is_block_line:           block_line
		line_len:                row_len
		closest_index_for_x:     closest
		max_tab_row:             fixture_max_row
		point_to_tab_row:        tab_row
		fully_replaced_tab_rows: hidden_rows
	})
}

fn test_merge_boundaries_and_direction() {
	assert !should_merge(u64(1), u64(3), u64(3), u64(5), true)
	assert should_merge(u64(1), u64(3), u64(3), u64(3), true)
	assert should_merge(u64(3), u64(3), u64(1), u64(3), false)
	assert should_merge(u64(1), u64(4), u64(1), u64(8), true)
	assert !should_merge(u64(9), u64(11), u64(1), u64(3), false)
	input := [Selection[u64]{ id: 1, start: 1, end: 7 },
		Selection[u64]{ id: 2, start: 3, end: 9, reversed: true },
		Selection[u64]{ id: 3, start: 8, end: 10, reversed: true }]
	result := coalesce_selections(&input)
	assert result.len == 2
	assert result[0].start == 1 && result[0].end == 3
	assert result[1].id == 2 && result[1].end == 10 && result[1].reversed
}

fn test_initial_pending_and_arc_snapshot_replacement() {
	s := fixture_snapshot(1)
	mut collection := new()
	assert collection.count() == 1 && collection.next_selection_id() == 1
	assert (collection.pending_mode() or { panic('pending') }).kind == .character
	assert (collection.pending[u64](&s) or { panic('pending offset') }).start == 0
	assert (collection.pending[Point](&s) or { panic('pending point') }).start == Point{}
	assert collection.newest[u64](&s).start == 0
	{
		mut edit := collection.edit(&s)
		edit.select_offset_ranges([Range[u64]{1, 3}, Range[u64]{3, 5}, Range[u64]{9, 7}])
		edit.validate()
	}
	old := collection.disjoint_anchors_arc()
	assert old.strong_count() == 2
	assert old.get().items.len == 3
	assert old.get().items[2].reversed
	{
		mut edit := collection.edit(&s)
		edit.insert_range(Range[u64]{2, 8})
	}
	assert collection.count() == 1
	assert old.get().items.len == 3 && old.strong_count() == 1
	assert collection.first[u64](&s).start == 1 && collection.last[u64](&s).end == 9
	assert collection.first_anchor().start.bias == .right
	assert collection.first_anchor().end.bias == .left
}

fn test_pending_merge_priority_and_clone_state() {
	s := fixture_snapshot(1)
	mut c := new()
	{
		mut edit := c.edit(&s)
		edit.select_offset_ranges([Range[u64]{1, 3}, Range[u64]{7, 9}])
		edit.set_pending_anchor_range(Range[Anchor]{make_anchor(0, 8, .left), make_anchor(0, 2, .left)}, SelectMode{ kind: .word, original_range: Range[Anchor]{make_anchor(0, 2, .left), make_anchor(0, 8, .left)} })
		edit.validate()
	}
	all := c.all[u64](&s)
	assert all.len == 1 && all[0].start == 1 && all[0].end == 9 && all[0].reversed
	assert c.newest_anchor().id == 3 && c.oldest_anchor().id == 1
	assert c.all_anchors(&s).get().items.len == 1
	mut other := new()
	other.set_select_mode(SelectMode{ kind: .line })
	other.set_is_extending(true)
	other.clone_state(&c)
	assert other.count() == c.count()
	assert other.select_mode().kind == .line && other.is_extending()
	assert other.disjoint_anchor_ranges().len == 2
}

fn test_collapsed_roundtrip_and_preserve_positions() {
	s := fixture_snapshot(2)
	mut c := new()
	anchors := [Selection[Anchor]{ id: 10, start: make_anchor(0, 4, .right), end: make_anchor(0, 6, .left) }]
	{
		mut edit := c.edit(&s)
		edit.select_anchors(anchors.clone())
	}
	assert c.all_unexpanded[u64](&s)[0].start == 3
	assert c.all_unexpanded[u64](&s)[0].end == 7
	{
		mut edit := c.edit(&s)
		edit.preserve_buffer_positions()
		edit.select_anchors(anchors.clone())
	}
	assert c.all_unexpanded[u64](&s)[0].start == 4
	assert c.all_unexpanded[u64](&s)[0].end == 6
	assert c.all[u64](&s)[0].start == 3 && c.all[u64](&s)[0].end == 7
	assert c.all_display(&s)[0].start.column == 3
}

fn test_cancellation_deletion_and_buffer_fallback() {
	s := fixture_snapshot(1)
	mut c := new()
	{
		mut edit := c.edit(&s)
		assert edit.try_cancel()
		assert !edit.try_cancel()
		edit.select_offset_ranges([Range[u64]{3, 7}, Range[u64]{9, 11}])
		assert edit.try_cancel()
		assert edit.try_cancel()
		assert !edit.try_cancel()
		edit.delete(999)
		edit.remove_selections_from_buffer(7)
		edit.validate()
	}
	assert c.count() == 1 && c.first[u64](&s).start == 204
}

fn test_line_mode_row_queries_and_id_order() {
	s := fixture_snapshot(1)
	mut c := new()
	{
		mut edit := c.edit(&s)
		edit.select_offset_ranges([Range[u64]{103, 107}, Range[u64]{201, 203}])
	}
	c.set_line_mode(true)
	assert c.all_adjusted(&s)[0].start == Point{ row: 1 }
	assert c.newest_adjusted(&s).end == Point{ row: 3 }
	assert c.all_adjusted_display(&s)[0].end == DisplayPoint{ row: 2 }
	assert c.disjoint_in_row_range[u64](Range[Anchor]{make_anchor(0, 100, .left), make_anchor(0, 150, .left)}, &s).len == 1
	assert c.disjoint_in_range[u64](Range[Anchor]{make_anchor(0, 107, .left), make_anchor(0, 201, .left)}, &s).len == 2
	{
		mut edit := c.edit(&s)
		edit.reverse_selections()
	}
	assert c.newest[u64](&s).start == 103
}

fn test_cursor_callbacks_pending_mutation_and_change_result() {
	s := fixture_snapshot(1)
	mut c := new()
	{
		mut edit := c.edit(&s)
		assert edit.pending_anchor_mut(fn (mut selection Selection[Anchor]) { selection.id = 77 })
		edit.clear_pending()
		edit.select_display_ranges([Range[DisplayPoint]{DisplayPoint{ column: 2 }, DisplayPoint{ column: 5 }}])
		edit.move_heads_with(fn (_ &DisplaySnapshot, _ DisplayPoint, goal SelectionGoal) HeadUpdate {
			return HeadUpdate{ point: DisplayPoint{ column: 1 }, goal: goal }
		})
		edit.maybe_move_cursors_with(fn (_ &DisplaySnapshot, _ DisplayPoint, _ SelectionGoal) ?HeadUpdate {
			return none
		})
	}
	assert c.first[u64](&s).start == 1 && c.first[u64](&s).end == 1
	changed, result := c.change_with(&s, fn (mut edit MutableSelectionsCollection) int {
		edit.replace_cursors_with(fn (_ &DisplaySnapshot) []DisplayPoint {
			return [DisplayPoint{ column: 8 }]
		})
		return 42
	})
	assert changed && result == 42
	assert c.first[u64](&s).start == 8
}

struct TestRows {
mut:
	visited []u32
}

fn (mut rows TestRows) points_for_rows(queries &[]RowQuery) []OptionalPointRange {
	mut result := []OptionalPointRange{}
	for q in queries {
		rows.visited << q.row
		if q.row == 1 {
			result << OptionalPointRange{}
		} else {
			result << OptionalPointRange{ value: Range[Point]{Point{ row: q.row, column: q.columns.start }, Point{ row: q.row, column: q.columns.end }} }
		}
	}
	return result
}

fn test_columnar_display_walk_and_empty_past_end() {
	s := fixture_snapshot(1)
	mut c := new()
	assert c.build_columnar_selection(&s, 1, Range[f32]{2, 3}, false, TextLayoutDetails{}) == none
	assert c.build_columnar_selection(&s, 2, Range[f32]{2, 3}, false, TextLayoutDetails{}) == none
	point := c.build_columnar_selection(&s, 2, Range[f32]{7, 7}, true, TextLayoutDetails{}) or { panic('cursor') }
	assert point.start.column == 1 && point.end.column == 1
	assert point.goal.kind == .horizontal_range
	next := c.find_next_columnar_selection_by_display_row(&s, 0, 4, false, Range[f32]{2, 3}, false, TextLayoutDetails{}) or { panic('next') }
	assert next.start.row == 3
}

fn test_columnar_buffer_walk_batches_hidden_rows_and_boundaries() {
	s := fixture_snapshot(1)
	mut c := new()
	mut rows := TestRows{}
	queries := [
		NextColumnarQuery{ selection: Selection[Point]{ start: Point{}, end: Point{}, reversed: true }, columns: Range[u32]{2, 4} },
		NextColumnarQuery{ selection: Selection[Point]{ start: Point{ row: 5 }, end: Point{ row: 5 } }, columns: Range[u32]{3, 2} },
	]
	result := c.find_next_columnar_selections_by_buffer_row(&s, mut rows, &queries, false)
	assert result.len == 2 && result[1].value == none
	answer := result[0].value or { panic('answer') }
	assert answer.start.row == 4 && answer.reversed
	assert rows.visited == [u32(1), 4]
	mut above_rows := TestRows{}
	above := c.find_next_columnar_selections_by_buffer_row(&s, mut above_rows, &[NextColumnarQuery{ selection: Selection[Point]{}, columns: Range[u32]{0, 0} }], true)
	assert above[0].value == none
	columnar := c.build_columnar_selections_from_tab_expanded_columns(mut rows, &[ColumnarQuery{ row: 4, columns: Range[u32]{1, 2}, reversed: true }])
	assert (columnar[0].value or { panic('tab') }).reversed
}

fn test_native_snapshot_arc_drop_and_copy() {
	snapshot_releases = 0
	{
		first := fixture_snapshot(1)
		second := first.clone()
		assert first.handle.strong_count() == 2
		drop_owned(first)
		assert snapshot_releases == 0 && second.handle.strong_count() == 1
		drop_owned(second)
	}
	assert snapshot_releases == 1
}
