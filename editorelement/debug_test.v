module editorelement

fn test_debug_ranges_filter_clip_project_and_preserve_excerpt_order() {
	mut cx := ElementContext{}
	red := PlayerColor{ cursor: Color{ h: 0.1 }, selection: Color{ h: 0.2 }, background: Color{ h: 0.3 } }
	blue := PlayerColor{ cursor: Color{ h: 0.6 }, selection: Color{ h: 0.7 }, background: Color{ h: 0.8 } }
	ranges := [
		DebugRange{ buffer_id: 1, buffer_range: RowRange{ start: 5, end: 20 }, display_range: PointRange{ start: DisplayPoint{ row: 999 }, end: DisplayPoint{ row: 1000 } }, value: 'first', color: red },
		DebugRange{ buffer_id: 2, buffer_range: RowRange{ start: 55, end: 80 }, value: 'other buffer', color: blue },
		DebugRange{ buffer_id: 1, buffer_range: RowRange{ start: 15, end: 45 }, value: 'overlapping', color: blue },
	]
	excerpts := [
		DebugExcerptRange{ buffer_id: 1, buffer_range: RowRange{ start: 10, end: 40 } },
		DebugExcerptRange{ buffer_id: 2, buffer_range: RowRange{ start: 50, end: 70 } },
		DebugExcerptRange{ buffer_id: 1, buffer_range: RowRange{ start: 30, end: 50 } },
	]
	projections := [
		DebugRangeProjection{ buffer_id: 1, buffer_range: RowRange{ start: 30, end: 45 }, display_range: PointRange{ start: DisplayPoint{ row: 20, column: 2 }, end: DisplayPoint{ row: 23, column: 1 } } },
		DebugRangeProjection{ buffer_id: 1, buffer_range: RowRange{ start: 30, end: 20 }, display_range: none },
		DebugRangeProjection{ buffer_id: 2, buffer_range: RowRange{ start: 55, end: 70 }, display_range: PointRange{ start: DisplayPoint{ row: 11 }, end: DisplayPoint{ row: 14 } } },
		DebugRangeProjection{ buffer_id: 1, buffer_range: RowRange{ start: 15, end: 40 }, display_range: PointRange{ start: DisplayPoint{ row: 7, column: 3 }, end: DisplayPoint{ row: 9, column: 5 } } },
		DebugRangeProjection{ buffer_id: 1, buffer_range: RowRange{ start: 10, end: 20 }, display_range: PointRange{ start: DisplayPoint{ row: 4, column: 2 }, end: DisplayPoint{ row: 5, column: 6 } } },
	]
	mut selections := [SelectionGroup{ selections: [SelectionLayout{ id: 77 }] }]
	EditorElement.layout_debug_ranges(mut selections, ranges, excerpts, projections, mut cx)
	assert !cx.frame.request_pending
	assert cx.effects.len == 0
	assert selections.len == 5
	assert selections[0].selections[0].id == 77
	assert selections[1].selections[0].user_name == ?string('first')
	assert selections[2].selections[0].user_name == ?string('overlapping')
	assert selections[3].selections[0].user_name == ?string('other buffer')
	assert selections[4].selections[0].user_name == ?string('overlapping')
	assert selections[1].color == red
	assert selections[3].color == blue
	for index, row in [4, 7, 11, 20] {
		selection := &selections[index + 1].selections[0]
		assert selection.head.row == row
		assert selection.head == selection.range.start
		assert selection.active_rows == RowRange{ start: selection.range.start.row, end: selection.range.end.row }
		assert selection.id == 0
		assert selection.cursor_shape == .bar
		assert !selection.is_newest
		assert !selection.is_local
	}
	assert selections[1].selections[0].range.start.column == 2
	assert selections[1].selections[0].range.end.column == 6
}

fn test_debug_ranges_distinguish_missing_projection_from_native_none() {
	mut cx := ElementContext{}
	cx.editor.id = 19
	ranges := [
		DebugRange{ buffer_id: 7, buffer_range: RowRange{ start: 4, end: 22 }, display_range: PointRange{ start: DisplayPoint{ row: 1 }, end: DisplayPoint{ row: 2 } }, value: 'missing' },
		DebugRange{ buffer_id: 7, buffer_range: RowRange{ start: 30, end: 40 }, value: 'known none' },
		DebugRange{ buffer_id: 8, buffer_range: RowRange{ start: 10, end: 20 }, value: 'different buffer' },
	]
	excerpts := [DebugExcerptRange{ buffer_id: 7, buffer_range: RowRange{ start: 10, end: 50 } }]
	projections := [DebugRangeProjection{ buffer_id: 7, buffer_range: RowRange{ start: 30, end: 40 }, display_range: none }]
	for _ in 0 .. 2 {
		mut selections := []SelectionGroup{}
		cx.frame.request_pending = false
		cx.effects.clear()
		EditorElement.layout_debug_ranges(mut selections, ranges.clone(), excerpts.clone(), projections.clone(), mut cx)
		assert selections.len == 0
		assert cx.frame.request_pending
		assert cx.effects.len == 1
		assert cx.effects[0].kind == 'display.project_debug_anchor_range'
		assert cx.effects[0].editor_id == 19
		assert cx.effects[0].entity_id == 7
		assert cx.effects[0].data['start'] == '10'
		assert cx.effects[0].data['end'] == '22'
		assert projections[0].display_range == none
	}
}

fn test_debug_ranges_empty_registry_and_native_empty_selection() {
	mut cx := ElementContext{}
	mut selections := []SelectionGroup{}
	excerpts := [DebugExcerptRange{ buffer_id: 1, buffer_range: RowRange{ start: 10, end: 20 } }]
	EditorElement.layout_debug_ranges(mut selections, []DebugRange{}, excerpts.clone(), []DebugRangeProjection{}, mut cx)
	assert selections.len == 0
	assert cx.effects.len == 0
	assert !cx.frame.request_pending
	point := DisplayPoint{ row: 7, column: 9 }
	EditorElement.layout_debug_ranges(mut selections,
		[DebugRange{ buffer_id: 1, buffer_range: RowRange{ start: 15, end: 15 }, value: '' }],
		excerpts,
		[DebugRangeProjection{ buffer_id: 1, buffer_range: RowRange{ start: 15, end: 15 }, display_range: PointRange{ start: point, end: point } }],
		mut cx)
	assert selections.len == 1
	assert selections[0].selections[0].range == PointRange{ start: point, end: point }
	assert selections[0].selections[0].active_rows == RowRange{ start: 7, end: 7 }
	assert selections[0].selections[0].user_name == ?string('')
	assert !cx.frame.request_pending
}
