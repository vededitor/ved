// vtest vflags: -ownership
module tabmap

fn snapshot_for(text string, size u32) TabSnapshot {
	return TabSnapshot{ fold_snapshot: plain_text_snapshot(text, 1), tab_size: size }
}

fn rendered(snapshot &TabSnapshot, range TabRange) string {
	mut result := ''
	mut chunks := snapshot.chunks(range)
	for {
		chunk := chunks.next() or { break }
		result += chunk.text
	}
	return result
}

fn full_text(snapshot &TabSnapshot) string {
	return rendered(snapshot, TabRange{ start: TabPoint.zero(), end: snapshot.max_point() })
}

fn test_unicode_expansion_collapse_and_clipping() {
	snapshot := snapshot_for('a\té\tz\n\txyz', 4)
	assert full_text(&snapshot) == 'a   é   z\n    xyz'
	assert snapshot.line_len(0) == 10
	assert snapshot.line_len(1) == 7
	assert snapshot.max_point() == TabPoint.new(1, 7)
	assert snapshot.fold_point_to_tab_point(Point{ column: 4 }) == TabPoint.new(0, 6)
	left := snapshot.tab_point_to_fold_point(TabPoint.new(0, 2), .left)
	right := snapshot.tab_point_to_fold_point(TabPoint.new(0, 2), .right)
	assert left.point.column == 1 && left.to_next_stop == 2 && left.expanded_char_column == 2
	assert right.point.column == 2 && right.to_next_stop == 0
	assert snapshot.clip_point(TabPoint.new(0, 5), .left) == TabPoint.new(0, 4)
	assert snapshot.clip_point(TabPoint.new(0, 5), .right) == TabPoint.new(0, 6)
	assert snapshot.point_to_tab_point(Point{ row: 1, column: 1 }, .left) == TabPoint.new(1, 4)
	assert snapshot.tab_point_to_point(TabPoint.new(1, 2), .right) == Point{ row: 1, column: 1 }
	assert snapshot.buffer_snapshot().text == 'a\té\tz\n\txyz'
}

fn test_partial_chunks_seek_and_style_retention() {
	text := 'a\té\tz'.to_owned()
	fold := new_fold_snapshot(text.clone(), 1, [StyleRun{ start: 0, end: text.len, style: 7 }], MultiBufferSnapshot{ text: text }, '', fn (_ &string, _ Conversion, p Point, _ Bias) !Point {
		return p
	})
	snapshot := TabSnapshot{ fold_snapshot: fold, tab_size: 4 }
	range := TabRange{ start: TabPoint.new(0, 2), end: TabPoint.new(0, 8) }
	assert rendered(&snapshot, range) == '  é  '
	mut chunks := snapshot.chunks(TabRange{ start: TabPoint.zero(), end: snapshot.max_point() })
	first := chunks.next() or { panic('missing prefix') }
	assert first.text == 'a' && first.style == 7 && !first.is_tab
	second := chunks.next() or { panic('missing tab') }
	assert second.text == '   ' && second.style == 7 && second.is_tab
	chunks.seek(range)
	restarted := chunks.next() or { panic('missing leading partial tab') }
	assert restarted.text == '  ' && restarted.is_tab
}

fn test_cursor_reuses_rows_and_resets_for_backward_points() {
	text := 'x'.repeat(125) + '💛\tq\n\tend\nlast\t'
	snapshot := snapshot_for(text, 4)
	mut cursor := snapshot.tab_point_cursor()
	points := [Point{ column: 125 }, Point{ column: 129 }, Point{ column: 130 }, Point{ row: 1, column: 0 },
		Point{ row: 1, column: 1 }, Point{ row: 2, column: 5 }, Point{ row: 0, column: 1 }]
	for point in points {
		assert cursor.map(point) == snapshot.fold_point_to_tab_point(point)
	}
	cursor.reset()
	assert cursor.map(Point{ column: 130 }) == TabPoint.new(0, 131)
	cursor.max_scan_chunks = 0
	assert cursor.map(Point{ row: 1, column: 1 }) == TabPoint.new(1, 4)
	assert full_text(&snapshot) == 'x'.repeat(125) + '💛  q\n    end\nlast    '
}

fn test_expansion_boundary_and_incremental_edits() {
	original := snapshot_for('x'.repeat(254) + '\t\tX', 4)
	assert full_text(&original) == 'x'.repeat(254) + '      X'
	shifted := snapshot_for('x'.repeat(255) + '\t\tX', 4)
	assert full_text(&shifted) == 'x'.repeat(255) + '  X'
	map_value, initial := TabMap.new(plain_text_snapshot('a\tb', 1), 4)
	mut tab_map := map_value
	updated := tab_map.sync(plain_text_snapshot('za\tb', 2), [FoldEdit{ old: OffsetRange{ start: 0, end: 0 }, new: OffsetRange{ start: 0, end: 1 } }], 4)
	assert initial.version == 0 && updated.snapshot.version == 1
	assert updated.edits.len == 1
	assert updated.edits[0].old == TabRange{ start: TabPoint.zero(), end: TabPoint.new(0, 4) }
	assert updated.edits[0].new == TabRange{ start: TabPoint.zero(), end: TabPoint.new(0, 4) }
	assert full_text(&initial) == 'a   b'
	assert full_text(&updated.snapshot) == 'za  b'
	unchanged := tab_map.sync(plain_text_snapshot('za\tb', 2), []FoldEdit{}, 4)
	assert unchanged.edits.len == 0 && unchanged.snapshot.version == 1
	resized := tab_map.sync(plain_text_snapshot('za\tb', 3), []FoldEdit{}, 8)
	assert resized.snapshot.version == 2 && resized.edits.len == 1
	assert resized.edits[0].old.end == TabPoint.new(0, 5)
	assert resized.edits[0].new.end == TabPoint.new(0, 9)
}

fn test_summary_join_and_ranges() {
	first := 'ab\nγ'
	second := 'δ\nxyz'
	mut sum := TextSummary.from(&first)
	other := TextSummary.from(&second)
	sum.add_assign(&other)
	assert sum.lines == Point{ row: 2, column: 3 }
	assert sum.first_line_chars == 2 && sum.last_line_chars == 3
	assert sum.longest_row == 2 && sum.longest_row_chars == 3
	snapshot := snapshot_for('a\té\tz\n\txyz', 4)
	summary := snapshot.text_summary()
	assert summary.first_line_chars == 9 && summary.last_line_chars == 7
	assert summary.lines == Point{ row: 1, column: 7 }
	partial := snapshot.text_summary_for_range(TabRange{ start: TabPoint.new(0, 2), end: TabPoint.new(0, 8) })
	assert partial.first_line_chars == 5 && partial.last_line_chars == 5
	assert snapshot.rows(0).len == 2
}

fn test_chunk_masks_across_half_boundary_and_character_counts() {
	text := 'x'.repeat(63) + '\t' + 'y'.repeat(62) + '\n'
	snapshot := plain_text_snapshot(text, 1)
	mut chunks := snapshot.chunks(OffsetRange{ end: snapshot.len() })
	chunk := chunks.next() or { panic('missing chunk') }
	assert chunk.tabs.has(63) && chunk.newlines.has(126)
	assert count_chars_in_byte_range(62, 65, chunk.chars) == 4
	mut cursor := TabStopCursor.new(snapshot.chunks(OffsetRange{ end: snapshot.len() }))
	stop := cursor.seek_forward(100) or { panic('missing tab') }
	assert stop.byte_offset == 64 && stop.char_offset == 64
	assert cursor.advance_rows(1, 8)
	assert cursor.byte_offset() == 0 && cursor.char_offset() == 0
}

fn cursor_after_owner_scope() TabPointCursor {
	snapshot := snapshot_for('a\tb', 4)
	return snapshot.tab_point_cursor()
}

fn chunks_after_owner_scope() TabChunks {
	snapshot := snapshot_for('a\tb', 4)
	return snapshot.chunks(TabRange{ start: TabPoint.zero(), end: snapshot.max_point() })
}

fn chunk_after_owner_scope() Chunk {
	mut chunks := chunks_after_owner_scope()
	return chunks.next() or { panic('missing owned chunk') }
}

fn test_retained_cursors_and_chunk_values_outlive_original_snapshot() {
	mut cursor := cursor_after_owner_scope()
	assert cursor.map(Point{ column: 2 }) == TabPoint.new(0, 4)
	mut chunks := chunks_after_owner_scope()
	first := chunks.next() or { panic('missing prefix') }
	second := chunks.next() or { panic('missing tab') }
	assert first.text == 'a' && second.text == '   '
	detached := chunk_after_owner_scope()
	assert *detached.text_view() == 'a'
}

fn test_explicit_highlight_and_language_aware_chunk_options() {
	text := 'a\tb'.to_owned()
	fold := new_fold_snapshot(text.clone(), 1, [StyleRun{ start: 0, end: 3, style: 7 }], MultiBufferSnapshot{ text: text }, '', fn (_ &string, _ Conversion, p Point, _ Bias) !Point {
		return p
	})
	snapshot := TabSnapshot{ fold_snapshot: fold, tab_size: 4 }
	range := TabRange{ start: TabPoint.zero(), end: snapshot.max_point() }
	mut plain := snapshot.chunks(range, language_aware: LanguageAwareStyling{})
	unstyled := plain.next() or { panic('missing text') }
	assert unstyled.style == 0
	mut highlighted := snapshot.chunks(range,
		highlights: Highlights{ ranges: [StyleRun{ start: 0, end: 3, style: 22, kind: .highlight }] }
	)
	styled := highlighted.next() or { panic('missing styled text') }
	assert styled.style == 22
}
